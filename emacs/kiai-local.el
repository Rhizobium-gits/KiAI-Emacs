;;; kiai-local.el --- A local model as a kiAI agent  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Auralune

;; Author: Auralune

;; This file is not part of GNU Emacs.

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; The `local' agent works without a network: the kernel runs the agent
;; loop itself, against a llama.cpp server on this computer (its
;; OpenAI-compatible /v1/chat/completions, streamed), and carries out the
;; model's tool calls in the task's worktree.
;;
;; One server is shared by every project.  kiAI starts it the first time a
;; local task needs it and stops it after `:idle' minutes without use, to
;; give its memory back.  It is set in config.eld:
;;
;;   (:local (:model "~/.kiai/models/NAME.gguf"   ; else the first .gguf there
;;            :port 47181 :ctx 65536 :slots 2
;;            :thinking nil                       ; t: let the model think first
;;            :idle 15))
;;
;; Edits stay in the task's worktree and branch, so they need no
;; permission (as Claude's acceptEdits); commands ask, unless the agent's
;; :permissions is "allow".

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)
(require 'kiai-mcp)

(defvar kiai-kernel--config)
(defvar kiai-kernel--tasks)
(defvar kiai-kernel-checker-roles)
(defvar kiai-kernel-answer-roles)
(declare-function kiai-kernel--str "kiai-kernel")
(declare-function kiai-kernel--num "kiai-kernel")
(declare-function kiai-kernel--tail "kiai-kernel")
(declare-function kiai-kernel--send-all "kiai-kernel")
(declare-function kiai-kernel--head "kiai-kernel")
(declare-function kiai-kernel--expand "kiai-kernel")
(declare-function kiai-kernel--which "kiai-kernel")
(declare-function kiai-kernel--short-id "kiai-kernel")
(declare-function kiai-kernel--content-text "kiai-kernel")
(declare-function kiai-kernel--call-tool "kiai-kernel")
(declare-function kiai-brain-allowed-p "kiai-brain")
(declare-function kiai-kernel--task "kiai-kernel")
(declare-function kiai-kernel-answer-task-p "kiai-kernel")
(defvar kiai-local--recording-tools)
(declare-function kiai-kernel--conn-handler "kiai-kernel")
(declare-function kiai-kernel--conn-sessions "kiai-kernel")

;;;; Settings

(defun kiai-local--default-model ()
  "The first .gguf file in ~/.kiai/models, or nil."
  (let ((dir (expand-file-name "models" (kiai-home))))
    (car (and (file-directory-p dir)
              (directory-files dir t "\\.gguf\\'")))))

(defun kiai-local-settings (&optional cfg)
  "The settings of the local model in CFG (the kernel's), defaults filled in."
  (let* ((l (plist-get (or cfg kiai-kernel--config) :local))
         (model (plist-get l :model)))
    (list :model (if (and (stringp model) (not (string-empty-p model)))
                     (kiai-kernel--expand model)
                   (kiai-local--default-model))
          :server (or (plist-get l :server) "llama-server")
          :port (or (plist-get l :port) 47181)
          :ctx (or (plist-get l :ctx) 65536)
          :slots (or (plist-get l :slots) 2)
          :thinking (eq (plist-get l :thinking) t)
          :idle (or (plist-get l :idle) 15)
          :start-wait (or (plist-get l :start-wait) 15)
          :steps (or (plist-get l :steps) 60)
          :check-steps (or (plist-get l :check-steps) 30)
          ;; A check may read files with its tools, as before 0.7.
          :check-reads (eq (plist-get l :check-reads) t)
          :max-tokens (or (plist-get l :max-tokens) 8192)
          :temperature (or (plist-get l :temperature) 0.6)
          :args (append (plist-get l :args) nil))))

(defun kiai-local--url (s path)
  "The address of PATH on the server of settings S."
  (format "http://127.0.0.1:%d%s" (plist-get s :port) path))

(defun kiai-local--run-file (name)
  "The file NAME among kiAI's run-time files."
  (expand-file-name name (expand-file-name "run" (kiai-home))))

(defun kiai-local-unavailable (&optional cfg)
  "Why the local agent of CFG cannot run here, or nil when it can."
  (let ((s (kiai-local-settings cfg)))
    (cond ((not (plist-get s :model))
           (kiai-t "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"))
          ((not (file-exists-p (plist-get s :model)))
           (kiai-t "The model %s does not exist" (abbreviate-file-name (plist-get s :model))))
          ((not (kiai-kernel--which (plist-get s :server)))
           (kiai-t "Install llama.cpp (%s) for llama-server"
                   (pcase system-type
                     ('darwin "`brew install llama.cpp`")
                     ('windows-nt "`winget install llama.cpp`")
                     (_ "https://github.com/ggml-org/llama.cpp/releases")))))))

;;;; The server

(defun kiai-local--curl ()
  "The curl program."
  (or (executable-find "curl") "/usr/bin/curl"))

(defun kiai-local--health (s callback)
  "Call CALLBACK with t if the server of S is ready, else nil.
A second argument says whether anything answered at all: a server that
is still loading its model answers, but is not ready."
  (let ((out ""))
    (make-process
     :name "kiai-local-health" :noquery t :connection-type 'pipe :coding 'utf-8-unix
     :command (list (kiai-local--curl) "-s" "-m" "2" (kiai-local--url s "/health"))
     :filter (lambda (_p x) (setq out (concat out x)))
     :sentinel (lambda (p _e)
                 (unless (process-live-p p)
                   (let ((answered (eq 0 (process-exit-status p))))
                     (funcall callback (and answered (string-match-p "\"ok\"" out) t) answered)))))))

(defun kiai-local--server-command (s)
  "The command line to start the server of settings S."
  (append (list (kiai-kernel--which (plist-get s :server))
                "-m" (plist-get s :model)
                "--host" "127.0.0.1" "--port" (number-to-string (plist-get s :port))
                "-c" (number-to-string (* (plist-get s :ctx) (plist-get s :slots)))
                "-np" (number-to-string (plist-get s :slots))
                "--jinja" "-ngl" "999" "-fa" "on"
                "--cache-reuse" "256" "--reasoning-format" "auto")
          (mapcar (lambda (x) (format "%s" x)) (plist-get s :args))))

(defun kiai-local--start-server (s)
  "Start the server of S in the background, apart from this kernel."
  (let ((log (expand-file-name "logs/llama-server.log" (kiai-home)))
        (pid (kiai-local--run-file "llama-server.pid")))
    (make-directory (file-name-directory pid) t)
    (with-temp-file (kiai-local--run-file "llama-server.starting") (insert (format "%d" (float-time))))
    ;; A start is a use: a kernel of an older kiAI, which knows no
    ;; starting lock, then does not stop the server as it loads.
    (kiai-local--touch)
    ;; The log holds this start only, so that its errors are the ones to read.
    (ignore-errors (delete-file log))
    (let ((command (kiai-local--server-command s)))
      (kiai-spawn-detached (car command) (cdr command) log pid))))

(defvar kiai-local-grace 5
  "Seconds to wait after the server stopped and nothing answers its port.")

(defun kiai-local-ensure-server (callback)
  "Make sure the server answers; call CALLBACK with nil, or an error text."
  (let ((s (kiai-local-settings)))
    (kiai-local--health
     s (lambda (ok &rest _)
         (cond
          (ok (kiai-local--touch) (funcall callback nil))
          ((kiai-local-unavailable) (funcall callback (kiai-local-unavailable)))
          (t
           (when (kiai-local--start-needed-p s) (kiai-local--start-server s))
           ;; A big model on a busy computer can take minutes to load: wait
           ;; while the server runs, and give up soon after it stops.
           (let ((deadline (+ (float-time) (* 60 (plist-get s :start-wait))))
                 (log (expand-file-name "logs/llama-server.log" (kiai-home)))
                 (lock (kiai-local--run-file "llama-server.starting"))
                 (silent-since nil))
             (cl-labels ((poll ()
                           (kiai-local--health
                            s (lambda (ok answered)
                                ;; Since when the server kiAI started has stopped
                                ;; and nothing answers on its port.  Something
                                ;; that answers is a server still loading,
                                ;; perhaps one started by someone else.
                                (setq silent-since (and (not answered) (not (kiai-local--server-alive-p))
                                                        (or silent-since (float-time))))
                                (cond (ok (ignore-errors (delete-file lock))
                                          (kiai-local--touch)
                                          (funcall callback nil))
                                      ((and silent-since (> (- (float-time) silent-since) kiai-local-grace))
                                       (ignore-errors (delete-file lock))
                                       (funcall callback
                                                (kiai-t "llama-server stopped while it was starting. The end of %s:\n\n%s"
                                                        (abbreviate-file-name log)
                                                        (if (file-readable-p log)
                                                            (with-temp-buffer
                                                              (insert-file-contents log)
                                                              (kiai-kernel--tail (string-trim (buffer-string)) 1500))
                                                          ""))))
                                      ((> (float-time) deadline)
                                       (funcall callback
                                                (kiai-t "llama-server did not start in %d minutes%s; see %s"
                                                        (plist-get s :start-wait) (kiai-local--busy-text)
                                                        (abbreviate-file-name log))))
                                      (t (run-at-time 1 nil #'poll)))))))
               (run-at-time 1 nil #'poll)))))))))

(defun kiai-local--starting-p (s)
  "Non-nil if the server of settings S was started a short while ago.
It may still be loading its model; it is neither started again nor
stopped as idle."
  (let ((lock (kiai-local--run-file "llama-server.starting")))
    (and (file-exists-p lock)
         (< (- (float-time) (float-time (file-attribute-modification-time (file-attributes lock))))
            (* 60 (plist-get s :start-wait))))))

(defun kiai-local--server-pid ()
  "The process id of the server kiAI started, or nil."
  (let ((pidf (kiai-local--run-file "llama-server.pid")))
    (when (file-exists-p pidf)
      (let ((pid (string-to-number (with-temp-buffer (insert-file-contents pidf) (buffer-string)))))
        (and (> pid 0) pid)))))

(defvar kiai-local-pid-wait 30
  "Seconds after a start in which the server may still lack its pid file.")

(defun kiai-local--server-alive-p ()
  "Nil if the server kiAI started has stopped; t when it runs or may run.
Its pid file is written as it starts and taken away when it is stopped,
perhaps by another kernel: without one, the server is taken to run only
in the first `kiai-local-pid-wait' seconds of its start."
  (let ((pid (kiai-local--server-pid))
        (lock (kiai-local--run-file "llama-server.starting")))
    (if pid
        (and (process-attributes pid) t)
      (and (file-exists-p lock)
           (< (- (float-time) (float-time (file-attribute-modification-time (file-attributes lock))))
              kiai-local-pid-wait)))))

(defun kiai-local--start-needed-p (s)
  "Non-nil unless another kernel is starting the server of S already.
A start whose server stopped is over, even if its lock is left behind
by a kernel that stopped while it waited."
  (not (and (kiai-local--starting-p s) (kiai-local--server-alive-p))))

(defun kiai-local--busy-text ()
  "Say that the computer is busy, if it is; or the empty string."
  (let ((load (ignore-errors (car (load-average t))))
        (cores (and (fboundp 'num-processors) (num-processors))))
    (if (and (numberp load) cores (> load cores))
        (kiai-t " (the computer is busy: a load of %.0f on %d cores)" load cores)
      "")))

(defun kiai-local--touch ()
  "Note that the server was used now."
  (let ((f (kiai-local--run-file "llama-server.used")))
    (ignore-errors (make-directory (file-name-directory f) t)
                   (with-temp-file f (insert (format "%d" (float-time)))))))

(defvar kiai-local--busy 0 "Turns of this kernel waiting on the server.")

(defun kiai-local-stop-idle-server ()
  "Stop the server when no one has used it for `:idle' minutes.
Every kernel does this once a minute.  While a turn of this one waits on
the server, it notes the server as used instead: kernels of other
projects do not see this one's turns, and must not stop the server as
it loads or answers."
  (let* ((s (kiai-local-settings))
         (pidf (kiai-local--run-file "llama-server.pid"))
         (used (kiai-local--run-file "llama-server.used")))
    (cond ((> kiai-local--busy 0) (kiai-local--touch))
          ((and (file-exists-p pidf) (file-exists-p used)
                (not (kiai-local--starting-p s))
                (> (- (float-time) (float-time (file-attribute-modification-time (file-attributes used))))
                   (* 60 (plist-get s :idle))))
           (kiai-local--kill-server)))))

(defun kiai-local--kill-server ()
  "Stop the server kiAI started, if it is running; return non-nil if so."
  (let ((pidf (kiai-local--run-file "llama-server.pid")))
    (when (file-exists-p pidf)
      (let ((pid (string-to-number (with-temp-buffer (insert-file-contents pidf) (buffer-string)))))
        (delete-file pidf)
        ;; Only a process that is still llama-server: pids are reused.
        (when (and (> pid 0)
                   (string-match-p "llama-server"
                                   (or (cdr (assq 'comm (process-attributes pid))) "")))
          (signal-process pid 'SIGTERM)
          t)))))

(defun kiai-local-kernel-ending (own-socket)
  "This kernel, of OWN-SOCKET, is ending: stop the server if no one is left.
Kernels stop it when it has been idle; with no kernel left running, no
one would, and it would keep its memory."
  ;; Its own turns end with it: only other kernels count.
  (when (and (not (seq-some (lambda (f) (and (not (equal (expand-file-name f) (expand-file-name own-socket)))
                                             (kiai-socket-live-p f)))
                            (directory-files (expand-file-name "run" (kiai-home)) t "\\.sock\\'"))))
    (kiai-local--kill-server)))

;;;###autoload
(defun kiai-local-stop ()
  "Stop the local model's server now, to give its memory back.
kiAI starts it again when a local task needs it."
  (interactive)
  (message "%s" (if (kiai-local--kill-server)
                    (kiai-t "kiAI: stopped the local model")
                  (kiai-t "kiAI: the local model is not running"))))

;;;; Tools

(defconst kiai-local--tools
  '(("read_file" "Read a text file of the worktree. Lines are numbered."
     (:path (:type "string" :description "Relative to the worktree")
      :start_line (:type "integer") :end_line (:type "integer"))
     ["path"])
    ("list_files" "List the files git tracks under a folder of the worktree."
     (:path (:type "string" :description "A folder; empty for the whole worktree"))
     [])
    ("search" "Search the worktree's files (git grep, extended regex). Returns file:line:text."
     (:pattern (:type "string") :path (:type "string" :description "Optional folder or file"))
     ["pattern"])
    ("write_file" "Create a file, or replace all of it."
     (:path (:type "string") :content (:type "string"))
     ["path" "content"])
    ("edit_file" "Replace old_text, which must occur exactly once in the file, with new_text."
     (:path (:type "string") :old_text (:type "string") :new_text (:type "string"))
     ["path" "old_text" "new_text"])
    ("run" "Run a shell command in the worktree (tests, builds, git). Returns the exit status and the output."
     (:command (:type "string"))
     ["command"]))
  "The tools the local agent has besides kiAI's own.
Each is (NAME DESCRIPTION PROPERTIES REQUIRED).")

(defconst kiai-local--kiai-tools
  '("project_brief" "memory_search" "memory_get" "memory_add" "memory_update"
    "task_list" "task_get" "task_create" "claim" "release" "notify_human"
    "brain_search" "brain_read")
  "The MCP tools of kiAI that the local agent gets too.
They are the same as the other agents get.")

(defun kiai-local--tool-specs (&optional without)
  "The tools, in the form of the chat completions API, but those in WITHOUT."
  (seq-remove
   (lambda (tl) (member (plist-get (plist-get tl :function) :name) without))
   (vconcat
   (mapcar (lambda (tl)
             (list :type "function"
                   :function (list :name (nth 0 tl) :description (nth 1 tl)
                                   :parameters (list :type "object" :properties (nth 2 tl)
                                                     :required (nth 3 tl)))))
           kiai-local--tools)
   (delq nil
         (mapcar (lambda (tl)
                   (when (member (plist-get tl :name) kiai-local--kiai-tools)
                     (list :type "function"
                           :function (list :name (plist-get tl :name)
                                           :description (plist-get tl :description)
                                           :parameters (plist-get tl :inputSchema)))))
                 (append (kiai-mcp--tools) (kiai-mcp--brain-tools)))))))

(defun kiai-local--path (cwd p)
  "P inside the worktree CWD, or an error."
  (let ((f (expand-file-name (if (stringp p) p "") cwd)))
    (unless (and (file-in-directory-p f cwd)
                 (not (string-match-p "\\(\\`\\|/\\)\\.git\\(/\\|\\'\\)"
                                      (file-relative-name f cwd))))
      (error "%s is outside the worktree" p))
    f))

(defun kiai-local--git (cwd &rest args)
  "Run git with ARGS in CWD; return (EXIT-STATUS OUTPUT)."
  (with-temp-buffer
    (let ((default-directory (file-name-as-directory cwd)))
      (list (apply #'call-process "git" nil t nil args) (buffer-string)))))

(defun kiai-local--read (f)
  "Return (TEXT . CODING): the text of the file F, read as UTF-8, and the
coding system that writes it back with the line ends it had."
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8))
      (insert-file-contents f))
    (cons (buffer-string)
          (coding-system-change-eol-conversion
           'utf-8 (let ((eol (coding-system-eol-type last-coding-system-used)))
                    (if (integerp eol) eol 0))))))

(defun kiai-local--write (f text &optional coding)
  "Write TEXT to the file F as UTF-8, with the line ends of CODING.
Without CODING, those the file has, or LF for a new file."
  (let ((coding-system-for-write (or coding (and (file-exists-p f) (cdr (kiai-local--read f)))
                                     'utf-8-unix)))
    (write-region text nil f nil 'silent)))

(defun kiai-local--sync-tool (cwd name a)
  "Run the tool NAME (not `run') with arguments A in CWD; return text."
  (let ((arg (lambda (k) (let ((v (plist-get a k))) (if (stringp v) v "")))))
    (pcase name
      ("read_file"
       (let* ((f (kiai-local--path cwd (funcall arg :path)))
              ;; A final newline ends the last line; it does not start another.
              (lines (split-string (string-remove-suffix "\n" (car (kiai-local--read f))) "\n"))
              (n (length lines))
              (from (max 1 (or (and (natnump (plist-get a :start_line)) (plist-get a :start_line)) 1)))
              (to (min n (or (and (natnump (plist-get a :end_line)) (plist-get a :end_line)) (+ from 399)))))
         (concat (mapconcat #'identity
                            (cl-loop for i from from to to
                                     collect (format "%5d  %s" i (nth (1- i) lines)))
                            "\n")
                 (if (< to n) (format "\n… %d more lines (start_line %d)" (- n to) (1+ to)) ""))))
      ("list_files"
       (let* ((p (funcall arg :path))
              (r (apply #'kiai-local--git cwd "ls-files" (and (not (string-empty-p p)) (list "--" p))))
              (files (split-string (cadr r) "\n" t)))
         (if (null files) "No files."
           (concat (string-join (seq-take files 400) "\n")
                   (if (> (length files) 400) (format "\n… %d more" (- (length files) 400)) "")))))
      ("search"
       (let* ((p (funcall arg :path))
              (r (apply #'kiai-local--git cwd "grep" "-n" "-I" "-E" "-e" (funcall arg :pattern)
                        (and (not (string-empty-p p)) (list "--" p))))
              (hits (split-string (cadr r) "\n" t)))
         (if (null hits) "No matches."
           (concat (string-join (mapcar (lambda (h) (kiai-kernel--head h 300)) (seq-take hits 150)) "\n")
                   (if (> (length hits) 150) (format "\n… %d more matches" (- (length hits) 150)) "")))))
      ("write_file"
       (let ((f (kiai-local--path cwd (funcall arg :path))))
         (make-directory (file-name-directory f) t)
         (kiai-local--write f (funcall arg :content))
         (format "Wrote %s (%d lines)." (funcall arg :path)
                 (length (split-string (funcall arg :content) "\n")))))
      ("edit_file"
       (let* ((f (kiai-local--path cwd (funcall arg :path)))
              (old (funcall arg :old_text))
              (read (kiai-local--read f))
              (text (car read))
              (n (if (string-empty-p old) 0 (cl-loop with i = 0 for j = (string-search old text i)
                                                     while j count t do (setq i (1+ j))))))
         (unless (= n 1)
           (error (if (= n 0) "old_text is not in %s" "old_text occurs %d times in %s; give more context")
                  (if (= n 0) (funcall arg :path) n) (funcall arg :path)))
         (let ((i (string-search old text)))
           (kiai-local--write f (concat (substring text 0 i) (funcall arg :new_text)
                                        (substring text (+ i (length old))))
                              (cdr read)))
         (format "Edited %s." (funcall arg :path))))
      (_ (plist-get (kiai-kernel--call-tool (plist-get a :kiai-task) name a) :text)))))

(defvar kiai-local-run-timeout 600 "Seconds a command of the local agent may run.")

(defun kiai-local--run-command (cwd command callback)
  "Run COMMAND in CWD; call CALLBACK with (OK TEXT).  Return the process."
  (let* ((out "") (limit 400000) (timed-out nil)
         (default-directory (file-name-as-directory cwd))
         (proc (make-process
                :name "kiai-local-run" :noquery t :connection-type 'pipe :coding 'utf-8-unix
                :command (kiai-shell-args command)
                :filter (lambda (_p x) (when (< (length out) limit) (setq out (concat out x))))
                :sentinel (lambda (p _e)
                            (unless (process-live-p p)
                              (let ((code (process-exit-status p)))
                                (funcall callback (and (eq code 0) (not timed-out))
                                         (format "%s\n%s"
                                                 (if timed-out (format "stopped after %d s" kiai-local-run-timeout)
                                                   (format "exit %s" code))
                                                 (kiai-kernel--tail (string-trim out) 6000)))))))))
    (run-at-time kiai-local-run-timeout nil
                 (lambda () (when (process-live-p proc) (setq timed-out t) (delete-process proc))))
    proc))

;;;; The agent: ACP answered in the kernel

(defun kiai-local-request (conn method params callback)
  "Answer the ACP request METHOD with PARAMS for the local agent of CONN.
CALLBACK gets (RESULT ERROR)."
  (let ((answer (lambda (r &optional e) (run-at-time 0 nil callback r e))))
    (pcase method
      ("initialize" (funcall answer (list :protocolVersion 1 :agentInfo (list :name "kiai-local"))))
      ("session/new"
       (let ((sid (kiai-kernel--short-id "lc-")))
         (puthash sid (list :cwd (kiai-kernel--str params :cwd) :messages nil
                            :process nil :cancelled nil :always nil
                            ;; A verifier, a judge or a reviewer reads and runs,
                            ;; and changes nothing: no files and no records.
                            ;; kiAI records what it found from its answer.
                            :banned (let ((task (alist-get 'task (kiai-local--conn-meta conn))))
                                      (append (and (kiai-local--checker-p task)
                                                   (append '("write_file" "edit_file") kiai-local--recording-tools))
                                              ;; The human's notes, only if they are open to it.
                                              (and (not (kiai-brain-allowed-p task))
                                                   '("brain_search" "brain_read")))))
                  (kiai-kernel--conn-sessions conn))
         (funcall answer (list :sessionId sid))))
      ("session/prompt" (kiai-local--prompt conn params callback))
      (_ (funcall answer (list :ok t))))))

(defun kiai-local-notify (conn method params)
  "Act on the ACP notification METHOD with PARAMS for the local agent of CONN."
  (when (equal method "session/cancel")
    (when-let* ((s (gethash (plist-get params :sessionId) (kiai-kernel--conn-sessions conn))))
      (plist-put s :cancelled t)
      (when-let* ((p (plist-get s :process)))
        (when (process-live-p p) (delete-process p))))))

(defconst kiai-local--answer-system-prompt
  "You answer one request about code, in one reply. Everything you need is in the request: there are no tools, and you cannot read files or run commands. Answer exactly in the form the request asks for."
  "The standing instructions of a local agent that answers at once.
See `kiai-kernel-answer-roles'.")

(defun kiai-local--system-prompt (cwd)
  "The short standing instructions of a local agent working in CWD."
  (format "You are a coding agent. You work in the git worktree %s, on a branch of your own: change files there with the tools. Read and search before you edit; do not guess what a file contains. Keep changes small and focused, follow the code's style, and run the tests when the project has them. Call one tool at a time and wait for its result. When you are done, answer with a short report: what you changed, how you checked it, what is left."
          cwd))

(defun kiai-local--prompt (conn params callback)
  "Run one turn of the local agent of CONN on the prompt in PARAMS.
CALLBACK gets (RESULT ERROR) when the turn ends."
  (let* ((sid (kiai-kernel--str params :sessionId))
         (s (gethash sid (kiai-kernel--conn-sessions conn)))
         (task (cdr (assq 'task (kiai-local--conn-meta conn)))))
    (if (null s)
        (run-at-time 0 nil callback nil (format "unknown session %s" sid))
      (let ((text (mapconcat #'kiai-kernel--content-text (append (plist-get params :prompt) nil) "\n\n")))
        (plist-put s :answer (and (kiai-local--answer-only-p task) t))
        (unless (plist-get s :messages)
          (plist-put s :messages (list (list :role "system"
                                             :content (if (plist-get s :answer) kiai-local--answer-system-prompt
                                                        (kiai-local--system-prompt (plist-get s :cwd)))))))
        (plist-put s :messages (append (plist-get s :messages) (list (list :role "user" :content text))))
        (plist-put s :cancelled nil)
        (plist-put s :stats (list :steps 0 :in 0 :new 0 :out 0 :prefill-ms 0 :gen-ms 0 :start (float-time)))
        (plist-put s :recorded 0)
        (plist-put s :wrapping nil)
        (plist-put s :made-room nil)
        (plist-put s :reasked nil)
        (plist-put s :cut nil)
        (plist-put s :refusals 0)
        (when (kiai-local--nearly-full-p s (kiai-local-settings))
          ;; A new turn in a full conversation: what the tools said in
          ;; the turns before goes, so this one can use them too.
          (kiai-local--make-room s 0))
        (cl-incf kiai-local--busy)
        (kiai-local-ensure-server
         (lambda (err)
           (let ((done (lambda (r e) (cl-decf kiai-local--busy) (funcall callback r e))))
             (cond ((and err (kiai-local--tests-instead-p task))
                    (kiai-local--tests-instead conn sid s err done))
                   (err (funcall done nil err))
                   ((plist-get s :answer)
                    ;; Everything it needs is in the prompt: one answer, no tools.
                    (plist-put s :wrapping t)
                    (kiai-local--ask conn sid s task (kiai-local-settings) done))
                   (t (kiai-local--step conn sid s task done))))))))))

(defun kiai-local--answer-only-p (task)
  "Non-nil if TASK is to be answered at once, with no tools.
See `kiai-kernel-answer-roles'."
  (kiai-kernel-answer-task-p (kiai-kernel--task task)))

(defun kiai-local--tests-instead-p (task)
  "Non-nil if TASK checks work and the project has a test command.
When the model cannot run, such a check runs the tests itself."
  (and (equal (plist-get (kiai-kernel--task task) :role) "verifier")
       (not (string-empty-p (string-trim (kiai-kernel--str kiai-kernel--config :test))))))

(defun kiai-local--tests-instead (conn sid s err done)
  "Run the project's tests for the check of session S; the model cannot run.
ERR says why.  Failing tests fail the check; passing tests give no
verdict, since no one read the code.  CONN is the local agent, SID the
session; DONE gets the result."
  (let ((test (string-trim (kiai-kernel--str kiai-kernel--config :test)))
        (why (car (split-string err "\n")))
        (t0 (float-time)))
    (kiai-local--update conn sid
                        (list :sessionUpdate "agent_thought_chunk"
                              :content (list :type "text" :text (concat err "\n"))))
    (kiai-local--run-command
     (plist-get s :cwd) test
     (lambda (ok text)
       (let* ((secs (- (float-time) t0))
              (head (car (split-string text "\n")))
              (out (string-trim (substring text (length head))))
              (note (kiai-t "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
                            why))
              (report
               (if ok
                   (concat (kiai-t "Tests run by kiAI (`%s`): passed in %.1f s." test secs) "\n\n" note)
                 (concat "VERDICT: FAIL\n- "
                         (if (string-match "\\`exit \\([0-9]+\\)" head)
                             (kiai-t "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
                                     test (string-to-number (match-string 1 head)) secs)
                           (format "`%s`: %s" test head))
                         "\n\n" note
                         (if (string-empty-p out) ""
                           (concat "\n\n```\n" (kiai-kernel--tail out 1500) "\n```"))))))
         (kiai-local--update conn sid
                             (list :sessionUpdate "agent_message_chunk"
                                   :content (list :type "text" :text report)))
         (funcall done (list :stopReason "end_turn"
                             :usage (list :totalTokens 0 :inputTokens 0 :outputTokens 0))
                  nil))))))

(defvar kiai-local--meta (make-hash-table :test #'eq :weakness 'key)
  "Conn -> alist of what the local agent needs to know (its task).")

(defun kiai-local--conn-meta (conn)
  "What the local agent of CONN knows about its task."
  (gethash conn kiai-local--meta))

(defun kiai-local-attach (conn task)
  "Note that CONN is the local agent of TASK."
  (puthash conn (list (cons 'task task)) kiai-local--meta)
  conn)

(defun kiai-local--update (conn sid u)
  "Hand the session update U of session SID to the kernel.
CONN is the local agent; this is what an ACP agent would send."
  (funcall (kiai-kernel--conn-handler conn) 'notification "session/update"
           (list :sessionId sid :update u)))

(defun kiai-local--step (conn sid s task done)
  "Ask the model for the next message of session S, then act on it.
CONN is the local agent, SID the session id, TASK the task id; DONE is
called with (RESULT ERROR) when the turn ends."
  (let* ((st (plist-get s :stats))
         (settings (kiai-local-settings))
         (limit (plist-get settings (if (kiai-local--checker-p task) :check-steps :steps)))
         (full (or (kiai-local--nearly-full-p s settings)
                   ;; A check that goes round in circles: see
                   ;; `kiai-local--note-call'.
                   (and (plist-get s :stuck) 'stuck))))
    (cond
     ((plist-get s :wrapping)
      (kiai-local--finish conn sid s done "max_turn_requests"))
     (t
      (when (or full (>= (plist-get st :steps) limit))
        ;; Out of steps, or of room, or going round in circles: one
        ;; last request, with no tools, for the answer.
        (kiai-local--wrap-up s task limit full))
      (plist-put st :steps (1+ (plist-get st :steps)))
      (kiai-local--ask conn sid s task settings done)))))

(defun kiai-local--ask (conn sid s task settings done)
  "Ask the model of session S for its next message, and act on it.
CONN is the local agent, SID the session id, TASK the task id and
SETTINGS the local settings; DONE is called with (RESULT ERROR) when
the turn ends."
  (plist-put s :overflow nil)
  (kiai-local--complete
   conn sid s settings
   (lambda (msg err)
     (cond
      ((plist-get s :cancelled) (funcall done (list :stopReason "cancelled") nil))
      ((and err (plist-get s :overflow) (not (plist-get s :made-room)))
       ;; The conversation no longer fits: shorten what the tools said
       ;; before, and ask for the answer, once.
       (plist-put s :made-room t)
       (kiai-local--make-room s 2)
       (unless (plist-get s :wrapping)
         (kiai-local--wrap-up s task 0 t))
       (kiai-local--ask conn sid s task settings done))
      (err (funcall done nil err))
      (t
       (let* ((calls (append (plist-get msg :tool_calls) nil))
              ;; A reply that ran on to :max-tokens and was cut off.
              (cut (and (null calls) (equal (plist-get s :finish) "length"))))
         (when (and calls (plist-get s :wrapping))
           ;; Calls it may no longer make: keep only what it said.
           (setq msg (list :role "assistant" :content (or (plist-get msg :content) ""))
                 calls nil))
         (when cut
           ;; Its beginning is enough to go on from, and keeps the context small.
           (setq msg (list :role "assistant" :content (kiai-kernel--head (or (plist-get msg :content) "") 4000)))
           (kiai-local--update conn sid
                               (list :sessionUpdate "agent_thought_chunk"
                                     :content (list :type "text"
                                                    :text (concat "\n" (kiai-t "Local model: the reply ran past %d tokens and was cut off"
                                                                               (plist-get settings :max-tokens))
                                                                  "\n")))))
         (plist-put s :messages (append (plist-get s :messages) (list msg)))
         (cond
          ((and cut (plist-get s :cut))
           ;; Cut off twice: the turn ends with what it has.
           (kiai-local--finish conn sid s done "max_tokens"))
          (cut
           ;; Once: ask for the answer, briefly and with no tools.
           (plist-put s :cut t)
           (plist-put s :wrapping t)
           (plist-put s :messages (append (plist-get s :messages)
                                          (list (list :role "user"
                                                      :content (kiai-local--cut-text task (plist-get settings :max-tokens))))))
           (kiai-local--ask conn sid s task settings done))
          ((and (null calls) (not (plist-get s :reasked))
                (kiai-local--verdict-missing-p task (plist-get msg :content)))
           ;; An answer with no verdict (a plan, say): ask once more.
           (plist-put s :reasked t)
           (plist-put s :messages (append (plist-get s :messages)
                                          (list (list :role "user"
                                                      :content (kiai-local--reask-text task (plist-get s :wrapping))))))
           (if (plist-get s :wrapping)
               (kiai-local--ask conn sid s task settings done)
             (kiai-local--step conn sid s task done)))
          ((and (plist-get s :wrapping)
                (string-empty-p (string-trim (or (plist-get msg :content) ""))))
           (kiai-local--finish conn sid s done "max_turn_requests"))
          ((null calls) (kiai-local--finish conn sid s done "end_turn"))
          (t (kiai-local--do-calls conn sid s task calls
                                   (lambda () (kiai-local--step conn sid s task done)))))))))))

(defun kiai-local--wrap-up (s task limit full)
  "Ask the model of session S for its answer, with no more tools.
TASK is its task and LIMIT its number of steps; FULL is non-nil when
the reason is that its context is nearly full, and `stuck' when it is
that its calls bring nothing new.  The tools are still sent, so the
prompt cache stays whole."
  (plist-put s :wrapping t)
  (plist-put s :messages (append (plist-get s :messages)
                                 (list (list :role "user" :content (kiai-local--wrap-up-text task limit full))))))

(defconst kiai-local-check-refusals 8
  "How many commands a check may have refused before it must answer.
More than 6: a review may have that many refused and still run the
tests, as a test of kiAI has it do.")

(defconst kiai-local-check-repeats 6
  "How many times a check may make one call before it must answer.
A call is a tool and what it is about: a command, or a file.")

(defun kiai-local--note-call (s title refused)
  "Count the call TITLE of the check of session S; REFUSED if it was.
A check changes nothing, so a call it repeats brings it nothing new.
Measured on 7 checks of real work, the model had up to 28 commands
refused, 27 of them the same one, or read one file 30 times, until its
steps ran out, 48 to 56 minutes later.  So a check that had
`kiai-local-check-refusals' commands refused, or made one call
`kiai-local-check-repeats' times, is stuck: its next request is for
its answer, with no tools.  Return non-nil when it is."
  (if refused
      (when (>= (or (plist-get s :refusals) 0) kiai-local-check-refusals)
        (plist-put s :stuck t))
    (let ((cell (assoc title (plist-get s :calls))))
      (unless cell
        (setq cell (cons title 0))
        (plist-put s :calls (cons cell (plist-get s :calls))))
      (setcdr cell (1+ (cdr cell)))
      (when (>= (cdr cell) kiai-local-check-repeats)
        (plist-put s :stuck t))))
  (plist-get s :stuck))

(defun kiai-local--nearly-full-p (s settings)
  "Non-nil if session S used 3/4 of its context at its last request.
SETTINGS gives the size of the context."
  (let ((used (plist-get s :context)))
    (and (numberp used) (>= (* 4 used) (* 3 (plist-get settings :ctx))))))

(defconst kiai-local--room-note
  "(kiAI: this tool result was removed to make room in the model's context.)"
  "What an old tool result says once it is removed to make room.")

(defun kiai-local--make-room (s keep)
  "Remove what the tools of session S said, but for the last KEEP results.
The model keeps its own messages, so it still knows what it did."
  (let ((n (cl-count-if (lambda (m) (equal (plist-get m :role) "tool")) (plist-get s :messages))))
    (dolist (m (plist-get s :messages))
      (when (equal (plist-get m :role) "tool")
        (when (> n keep) (plist-put m :content kiai-local--room-note))
        (setq n (1- n))))
    (plist-put s :context nil)))

(defun kiai-local--failure-text (e)
  "Return the message of the error E from the server, or E itself."
  (let ((m (and (consp e) (plist-get e :message))))
    (cond ((stringp m) m)
          ((stringp e) e)
          (t (kiai-json-write e)))))

(defun kiai-local--overflow-p (e)
  "Non-nil if the error E from the server is a context that is too small."
  (or (and (consp e) (equal (plist-get e :type) "exceed_context_size_error"))
      (string-match-p "context \\(?:size\\|length\\|window\\)" (kiai-local--failure-text e))))

(defun kiai-local--before-tool-call (text)
  "TEXT up to the first tool call written in it as text, if any."
  (let ((i (string-match "<tool_call>\\|<function=" text)))
    (if i (substring text 0 i) text)))

(defconst kiai-local--verdicts
  '(("verifier" kiai-team-verdict "`VERDICT: PASS` or `VERDICT: FAIL`")
    ("judge" kiai-autopilot-decision "`MERGE: YES` or `MERGE: NO`")
    ("picker" kiai-autopilot-pick-answer "`PICK: A` or `PICK: B`")
    ("pr-reviewer" kiai-review-verdict "`REVIEW: LOOKS GOOD` or `REVIEW: CHANGES SUGGESTED`")
    ("resolver" kiai-autopilot-resolutions "`=== RESOLVED 1`"))
  "The roles whose answer is a verdict.
For each: the function that reads the verdict, and its lines.")

(defun kiai-local--verdict-lines (task)
  "The lines TASK's answer must start with, or nil if it needs none."
  (nth 2 (assoc (plist-get (kiai-kernel--task task) :role) kiai-local--verdicts)))

(defun kiai-local--verdict-missing-p (task text)
  "Non-nil if TASK must answer with a verdict, and TEXT gives none."
  (let ((v (assoc (plist-get (kiai-kernel--task task) :role) kiai-local--verdicts)))
    (and v (fboundp (nth 1 v)) (not (funcall (nth 1 v) (or text ""))))))

(defun kiai-local--wrap-up-text (task limit &optional full)
  "Return the request for an answer, to the model of TASK at its limit.
LIMIT is the number of steps it had; FULL is non-nil when its context
is nearly full instead."
  (concat (cond
           ((eq full 'stuck)
            "Your last calls brought nothing new, so no more tools can run. Give your answer now, from what you have found.")
           (full
              "Your conversation fills most of the model's context, so no more tools can run. Give your answer now, from what you have found.")
           (t
            (format "You have used the %d steps of this turn, so no more tools can run. Give your answer now, from what you have found." limit)))
          (let ((lines (kiai-local--verdict-lines task)))
            (if lines (format " Start it with %s." lines) " Say what is done and what is not."))))

(defun kiai-local--cut-text (task limit)
  "Return the request for TASK's answer, after a reply cut off at LIMIT tokens."
  (concat (format "Your reply ran past %d tokens and was cut off. Stop thinking aloud, and run no more tools: give your answer now, in a few lines."
                  limit)
          (let ((lines (kiai-local--verdict-lines task)))
            (if lines (format " Start it with %s." lines) " Say what is done and what is not."))))

(defun kiai-local--reask-text (task wrapping)
  "Return the request for TASK's verdict, after an answer with none.
WRAPPING is non-nil when no more tools can run."
  (concat (if wrapping
              "That is not a verdict, and no more tools can run: do not plan more work. Answer now, from what you have found."
            "That is not a verdict yet. Finish the work you need for it, then answer.")
          (if (equal (plist-get (kiai-kernel--task task) :role) "resolver")
              " Write each conflict as `=== RESOLVED N`, the lines that take its place, and `=== END`, and nothing else."
            (format " The first line of your answer must be %s; then give your reasons."
                    (kiai-local--verdict-lines task)))))

(defun kiai-local--finish (conn sid s done reason)
  "End the turn of session S with REASON, noting how fast the model was.
CONN is the local agent, SID the session id; DONE gets the result."
  (let* ((st (plist-get s :stats))
         (secs (- (float-time) (plist-get st :start)))
         (in (plist-get st :in)) (new (plist-get st :new)) (out (plist-get st :out))
         (rate (lambda (n ms) (if (> ms 0) (/ (* 1000.0 n) ms) 0.0))))
    (kiai-local--update conn sid
                        (list :sessionUpdate "agent_thought_chunk"
                              :content (list :type "text"
                                             :text (concat "\n" (kiai-t "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
                                                                       (plist-get st :steps) new
                                                                       (funcall rate new (plist-get st :prefill-ms))
                                                                       (max 0 (- in new))
                                                                       out (funcall rate out (plist-get st :gen-ms))
                                                                       secs)
                                                   "\n"))))
    (funcall done (list :stopReason reason
                        :usage (list :totalTokens (+ in out) :inputTokens in :outputTokens out))
             nil)))

(defun kiai-local--complete (conn sid s settings callback)
  "Stream one chat completion for session S, with SETTINGS.
Show it as it comes in the session SID of CONN, then call CALLBACK
with (MESSAGE ERROR)."
  (let* ((body (kiai-json-write
                (append
                 (list :model "local"
                       :messages (vconcat (plist-get s :messages)))
                 ;; A task that is answered at once is sent no tools, or
                 ;; the model may try to call one, in text.
                 (unless (plist-get s :answer)
                   (list :tools (vconcat (kiai-local--tool-specs (plist-get s :banned)))
                         :tool_choice (if (plist-get s :wrapping) "none" "auto")))
                 (list :stream t
                       :stream_options (list :include_usage t)
                       ;; A reply that runs on stops here (#80).
                       :max_tokens (plist-get settings :max-tokens)
                       :temperature (plist-get settings :temperature)
                       :top_p 0.95
                       :cache_prompt t
                       :chat_template_kwargs (list :enable_thinking (if (plist-get settings :thinking) t :false))))))
         (partial "") (raw "") (content "") (calls nil) (finish nil) (timings nil) (usage nil)
         (failure nil)
         (said (plist-get s :said))
         ;; The reply is held back until it is clear whether it starts with
         ;; thinking the server did not separate (text that ends in </think>).
         (held t) (start 0) (shown 0)
         ;; What was shown as the answer since START, exactly as sent.
         (sent "")
         (flush
          (lambda (final)
            (when held
              (let ((i (string-search "</think>" content)))
                (cond (i (let ((thought (string-trim (string-remove-prefix "<think>" (substring content 0 i)))))
                           (unless (string-empty-p thought)
                             (kiai-local--update conn sid (list :sessionUpdate "agent_thought_chunk"
                                                                :content (list :type "text" :text (concat thought "\n"))))))
                         (setq start (+ i (length "</think>")) shown start held nil))
                      ;; An answer asked for with no tools is held whole: it
                      ;; may turn out to be a tool call written as text.
                      ((or final (and (not (plist-get s :wrapping)) (> (length content) 400)))
                       (setq held nil)))))
            (unless held
              (let ((i (string-search "</think>" content start)))
                (when i
                  ;; The </think> came after the answer began to show: what
                  ;; was shown was thinking.  Have the kernel move it there.
                  (let ((thought (string-trim (string-remove-prefix "<think>" (string-trim-left (substring content start i))))))
                    (unless (string-empty-p sent)
                      (kiai-local--update conn sid (list :sessionUpdate "kiai_rethink" :text sent :thought thought)))
                    (setq start (+ i (length "</think>")) shown start sent ""))))
              (let ((x (substring content (min shown (length content)))))
                (when (= shown start) (setq x (string-trim-left x)))
                (unless (string-empty-p x)
                  (let ((piece (if (and said (= shown start)) (concat "\n\n" x) x)))
                    (kiai-local--update conn sid (list :sessionUpdate "agent_message_chunk"
                                                       :content (list :type "text" :text piece)))
                    (setq sent (concat sent piece)))
                  (setq shown (length content)))))))
         (on-chunk
          (lambda (c)
            (when (plist-get c :timings) (setq timings (plist-get c :timings)))
            (when (plist-get c :usage) (setq usage (plist-get c :usage)))
            (let* ((choice (let ((ch (plist-get c :choices))) (and (> (length ch) 0) (aref ch 0))))
                   (delta (plist-get choice :delta)))
              (when (plist-get choice :finish_reason) (setq finish (plist-get choice :finish_reason)))
              (let ((r (plist-get delta :reasoning_content)))
                (when (and (stringp r) (not (string-empty-p r)))
                  (kiai-local--update conn sid (list :sessionUpdate "agent_thought_chunk"
                                                     :content (list :type "text" :text r)))))
              (let ((x (plist-get delta :content)))
                (when (and (stringp x) (not (string-empty-p x)))
                  (setq content (concat content x))
                  (funcall flush nil)))
              (seq-doseq (tc (or (plist-get delta :tool_calls) []))
                (let* ((i (or (plist-get tc :index) 0))
                       (cell (or (assq i calls) (car (push (list i "" "" "") calls))))
                       (fn (plist-get tc :function)))
                  (when (stringp (plist-get tc :id)) (setf (nth 1 cell) (plist-get tc :id)))
                  (when (stringp (plist-get fn :name)) (setf (nth 2 cell) (concat (nth 2 cell) (plist-get fn :name))))
                  (when (stringp (plist-get fn :arguments))
                    (setf (nth 3 cell) (concat (nth 3 cell) (plist-get fn :arguments)))))))))
         ;; One line of the reply.  An error comes as `data: {"error":…}',
         ;; as `error: {…}', or, when the server fails before it streams,
         ;; as one line of JSON with no newline after it.
         (on-line
          (lambda (line)
            (cond ((string-prefix-p "data: " line)
                   (let ((d (substring line 6)))
                     (unless (equal d "[DONE]")
                       (when-let* ((c (ignore-errors (kiai-json-read d))))
                         (if (and (consp c) (plist-get c :error))
                             (setq failure (plist-get c :error))
                           (funcall on-chunk c))))))
                  ((not (string-empty-p line))
                   (setq raw (kiai-kernel--tail (concat raw line "\n") 2000))
                   (let* ((sse (string-prefix-p "error: " line))
                          (c (ignore-errors (kiai-json-read (if sse (substring line 7) line)))))
                     (when (consp c)
                       (setq failure (or (if sse c (plist-get c :error)) failure))))))))
         (proc
          (make-process
           :name "kiai-local-chat" :noquery t :connection-type 'pipe :coding 'utf-8-unix
           :command (list (kiai-local--curl) "-sS" "-N" "--no-buffer"
                          "-H" "Content-Type: application/json" "--data-binary" "@-"
                          (kiai-local--url settings "/v1/chat/completions"))
           :filter (lambda (_p x)
                     (setq partial (concat partial x))
                     (let ((start 0) nl)
                       (while (setq nl (string-search "\n" partial start))
                         (funcall on-line (string-trim-right (substring partial start nl)))
                         (setq start (1+ nl)))
                       (setq partial (substring partial start))))
           :sentinel
           (lambda (p _e)
             (unless (process-live-p p)
               (run-at-time
                0 nil
                (lambda ()
                  (plist-put s :process nil)
                  (kiai-local--touch)
                  (unless (string-empty-p (string-trim partial))
                    (funcall on-line (string-trim partial))
                    (setq partial ""))
                  (when (or usage timings)
                    ;; How much of the context the conversation now takes.
                    (plist-put s :context
                               (or (plist-get usage :total_tokens)
                                   (+ (kiai-kernel--num timings :cache_n) (kiai-kernel--num timings :prompt_n)
                                      (kiai-kernel--num timings :predicted_n)))))
                  (let ((st (plist-get s :stats)))
                    (plist-put st :in (+ (plist-get st :in)
                                         (or (plist-get usage :prompt_tokens) (kiai-kernel--num timings :prompt_n))))
                    (plist-put st :out (+ (plist-get st :out)
                                          (or (plist-get usage :completion_tokens) (kiai-kernel--num timings :predicted_n))))
                    (plist-put st :new (+ (plist-get st :new) (kiai-kernel--num timings :prompt_n)))
                    (plist-put st :prefill-ms (+ (plist-get st :prefill-ms) (kiai-kernel--num timings :prompt_ms)))
                    (plist-put st :gen-ms (+ (plist-get st :gen-ms) (kiai-kernel--num timings :predicted_ms)))
                    (when usage
                      (kiai-local--update conn sid (list :sessionUpdate "usage_update"
                                                         :used (or (plist-get usage :total_tokens) 0)
                                                         :size (plist-get settings :ctx)))))
                  (when (plist-get s :wrapping)
                    ;; Asked for its answer with no tools, a model may still
                    ;; write a tool call, as text: that is no answer.
                    (setq content (kiai-local--before-tool-call content)))
                  (funcall flush t)
                  (setq content (string-trim (substring content (min start (length content)))))
                  (unless (string-empty-p content) (plist-put s :said t))
                  (plist-put s :finish finish)
                  (cond
                   ((plist-get s :cancelled) (funcall callback nil nil))
                   (failure
                    (plist-put s :overflow (kiai-local--overflow-p failure))
                    (funcall callback nil (kiai-t "Local model: %s" (kiai-local--failure-text failure))))
                   ((and (null finish) (string-empty-p content) (null calls))
                    (funcall callback nil (kiai-t "Local model: %s"
                                                  (let ((r (string-trim raw)))
                                                    (if (string-empty-p r)
                                                        (format "no answer (curl exited %s)" (process-exit-status p))
                                                      r)))))
                   (t
                    (funcall callback
                             (append (list :role "assistant" :content content)
                                     (and calls
                                          (list :tool_calls
                                                (vconcat
                                                 (mapcar (lambda (c)
                                                           (list :id (if (string-empty-p (nth 1 c))
                                                                         (kiai-kernel--short-id "call-") (nth 1 c))
                                                                 :type "function"
                                                                 :function (list :name (nth 2 c) :arguments (nth 3 c))))
                                                         (sort calls (lambda (a b) (< (car a) (car b)))))))))
                             nil))))))))))
    (plist-put s :process proc)
    (kiai-kernel--send-all proc body)))

(defun kiai-local--title (cwd name a)
  "A short line for the transcript: what the tool NAME does with A in CWD."
  (let* ((arg (lambda (k) (let ((v (plist-get a k))) (if (stringp v) v ""))))
         ;; Paths as the human knows them: relative to the worktree.
         (path (let ((p (funcall arg :path)))
                 (cond ((string-empty-p p) ".")
                       ((and (file-name-absolute-p p) (file-in-directory-p p cwd))
                        (let ((r (file-relative-name p cwd))) (if (equal r "./") "." r)))
                       (t p)))))
    (pcase name
      ("read_file" (format "read %s" path))
      ("list_files" (format "list %s" path))
      ("search" (format "search %s" (funcall arg :pattern)))
      ("write_file" (format "write %s" path))
      ("edit_file" (format "edit %s" path))
      ("run" (funcall arg :command))
      (_ (format "kiai.%s" name)))))

(defun kiai-local--kind (name)
  "The ACP kind of the tool NAME."
  (pcase name
    ((or "read_file" "list_files") "read") ("search" "search")
    ((or "write_file" "edit_file") "edit") ("run" "execute") (_ "other")))

(defconst kiai-local--recording-tools
  '("memory_add" "memory_update" "task_create" "claim" "notify_human")
  "Tools that record something.")

(defconst kiai-local-max-records 6
  "How many records the local agent may make in one turn.
A small model can keep recording, each time something new, and never
answer; after this many, the tools that record are taken away.")

(defun kiai-local--do-calls (conn sid s task pending next)
  "Carry out the tool requests in PENDING for session S, then call NEXT.
CONN is the local agent, SID the session id, TASK the task id."
  (if (or (null pending) (plist-get s :cancelled))
      (funcall next)
    (let* ((c (car pending))
           (id (plist-get c :id))
           (name (plist-get (plist-get c :function) :name))
           (a (condition-case nil
                  (let ((v (kiai-json-read (let ((x (plist-get (plist-get c :function) :arguments)))
                                             (if (string-empty-p x) "{}" x)))))
                    (if (listp v) v nil))
                (error :bad)))
           (title (if (eq a :bad) name (kiai-local--title (plist-get s :cwd) name a)))
           (streak (plist-get s :streak))
           (recording (member name kiai-local--recording-tools))
           ;; Records made in this turn, this one included.
           (recorded (+ (or (plist-get s :recorded) 0) (if recording 1 0)))
           (reply (lambda (ok text)
                    ;; Small models can call one tool over and over; say so.
                    (let ((n (cond ((eq ok 'refused) 0)
                                   ((or (eq ok 'skipped) (equal (car streak) (cons name text))) (1+ (cdr streak)))
                                   (t 1))))
                      ;; A refusal is not a result: it neither starts nor
                      ;; ends a streak, so it cannot take the tool away.
                      (unless (eq ok 'refused)
                        (plist-put s :streak (cons (if (eq ok 'skipped) (car streak) (cons name text)) n)))
                      (plist-put s :recorded recorded)
                      (cond
                       ((>= n 3)
                        (setq text (format "%s\n\n(kiAI: this is call %d of %s in a row with the same result. Do not call it again; go on with the task.)"
                                           text n name)))
                       ((and recording (>= recorded 4) (not (eq ok 'skipped)))
                        (setq text (format "%s\n\n(kiAI: that is %d records in this turn. Record only what matters, then finish the task.)"
                                           text recorded)))))
                    (kiai-local--update conn sid (list :sessionUpdate "tool_call_update" :toolCallId id
                                                       :status (if (memq ok '(nil skipped refused)) "failed" "completed")
                                                       :content (vector (list :type "content"
                                                                              :content (list :type "text"
                                                                                             :text (kiai-kernel--tail text 1500))))))
                    (plist-put s :messages
                               (append (plist-get s :messages)
                                       (list (list :role "tool" :tool_call_id id
                                                   :content (kiai-kernel--tail text 12000)))))
                    (kiai-local--do-calls conn sid s task (cdr pending) next))))
      (kiai-local--update conn sid (list :sessionUpdate "tool_call" :toolCallId id :title title
                                         :kind (kiai-local--kind name) :status "in_progress"
                                         :rawInput (if (eq a :bad) nil a)))
      (cond
       ((eq a :bad) (funcall reply nil "The arguments were not valid JSON. Call the tool again with a JSON object."))
       ((and recording (> recorded kiai-local-max-records))
        ;; Recording without end (a small model can, also by turns
        ;; between tools): stop it here.
        (plist-put s :banned (append kiai-local--recording-tools (plist-get s :banned)))
        (funcall reply 'skipped (format "Not run: that would be record %d in this turn, so the tools that record are no longer among your tools for this task. Finish the task now: give your answer."
                                   recorded)))
       ((member name (plist-get s :banned))
        (funcall reply nil (format "Not run: %s is not among your tools for this task." name)))
       ((and (equal (car (car streak)) name) (>= (cdr streak) 5))
        ;; Told and not listening: take the tool away for the rest of the task.
        (plist-put s :banned (cons name (plist-get s :banned)))
        (funcall reply 'skipped (format "Not run: %s gave the same result %d times in a row, so it is no longer among your tools for this task. Go on with the task."
                                   name (cdr streak))))
       ((and (equal name "run") (kiai-local--checker-p task)
             (not (kiai-local--no-asking-p (kiai-kernel--str a :command))))
        ;; A check never waits for a person: it runs what needs no asking.
        (let ((r (1+ (or (plist-get s :refusals) 0))))
          (plist-put s :refusals r)
          (kiai-local--note-call s title t)
          (funcall reply 'refused
                   (concat (kiai-local--checker-refusal)
                           (if (>= r 3)
                               (format "\n\n(kiAI: that is %d commands refused in this turn. Do not try other commands.)" r)
                             "")))))
       ((equal name "run")
        (when (kiai-local--checker-p task) (kiai-local--note-call s title nil))
        (kiai-local--with-permission
         conn sid s id title a
         (lambda (allowed)
           (if (not allowed)
               (funcall reply nil "The human did not allow this command.")
             (plist-put s :process
                        (kiai-local--run-command (plist-get s :cwd) (kiai-kernel--str a :command)
                                                 (lambda (ok text)
                                                   (plist-put s :process nil)
                                                   (funcall reply ok text))))))))
       (t
        (when (kiai-local--checker-p task) (kiai-local--note-call s title nil))
        (let ((default-directory (file-name-as-directory (plist-get s :cwd))))
          (condition-case e
              (funcall reply t (kiai-local--sync-tool (plist-get s :cwd) name
                                                      (plist-put (copy-sequence a) :kiai-task (or task ""))))
            (error (funcall reply nil (format "Error: %s" (error-message-string e)))))))))))

(defconst kiai-local--reading-git
  "\\`git \\(?:diff\\|log\\|show\\|status\\)\\(?: [^;&|<>`$()\n\\\\]*\\)?\\'"
  "Git commands that only read, with no shell syntax.")

(defun kiai-local--no-asking-p (command)
  "Return non-nil if COMMAND may run without asking.
That is the project's `:test' command, which the human wrote in
config.eld, and git commands that only read (diff, log, show, status),
but not with options that write a file or run a program; also several
of those, joined by `&&'."
  (let ((c (string-trim command))
        (test (string-trim (kiai-kernel--str kiai-kernel--config :test))))
    (or (and (not (string-empty-p test)) (equal c test))
        (cl-every (lambda (part)
                    (let ((p (string-trim part)))
                      (and (string-match-p kiai-local--reading-git p)
                           (not (string-match-p "--output\\|--ext-diff" p)))))
                  (split-string c "&&")))))

(defun kiai-local--checker-p (task)
  "Non-nil if TASK is a check, a judgment or a review.
Those must not wait for a person."
  (member (plist-get (kiai-kernel--task task) :role) kiai-kernel-checker-roles))

(defun kiai-local--checker-refusal ()
  "Return what a check is told when a command would need asking."
  (let ((test (string-trim (kiai-kernel--str kiai-kernel--config :test))))
    (concat "Not run: a check runs only "
            (if (string-empty-p test) "" (format "the project's test command, `%s`, and " test))
            "git diff, log, show and status (one, or several joined by `&&`), without asking anyone, in its worktree (the current folder: no `cd` is needed). "
            "To look at files, use list_files, read_file and search.")))

(defun kiai-local--with-permission (conn sid s tool-id title a callback)
  "Ask before running A, then call CALLBACK with t or nil.
The human answers, or the agent's :permissions does.  CONN, SID and S
are the local agent, the session id and the session; TOOL-ID and TITLE
name the tool call."
  (if (or (plist-get s :always) (kiai-local--no-asking-p (kiai-kernel--str a :command)))
      (funcall callback t)
    (funcall (kiai-kernel--conn-handler conn) 'request "session/request_permission"
             (list :sessionId sid
                   :toolCall (list :toolCallId tool-id :title title :kind "execute" :rawInput a)
                   :options (vector (list :optionId "allow_once" :name "Allow" :kind "allow_once")
                                    (list :optionId "allow_always" :name "Allow for this task" :kind "allow_always")
                                    (list :optionId "reject_once" :name "Reject" :kind "reject_once")))
             (lambda (result &optional _err)
               (let* ((o (plist-get result :outcome))
                      (opt (and (equal (plist-get o :outcome) "selected") (plist-get o :optionId))))
                 (when (equal opt "allow_always") (plist-put s :always t))
                 (funcall callback (member opt '("allow_once" "allow_always"))))))))

(provide 'kiai-local)
;;; kiai-local.el ends here
