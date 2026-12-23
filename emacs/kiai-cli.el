;;; kiai-cli.el --- The `kiai' command  -*- lexical-binding: t; -*-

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

;; The `kiai' command (bin/kiai) runs this in a batch Emacs:
;;
;;   emacs -Q --batch -L <kiai> -l kiai-cli -f kiai-cli-main -- ARGS...
;;
;; It starts and stops kernels, and is a client of a project's kernel for
;; scripts and agents: create tasks, wait for them, read their transcripts.
;;
;; `kiai sh' reads the lines of the agent shell (kiai-shell.el): one short
;; line per action, each of them one of the commands here.  The shell runs
;; them in an Emacs that goes on, so a command ends with `kiai-cli--die' or
;; `kiai-cli--exit', never with `kill-emacs' itself.

;;; Code:

(require 'kiai-base)

(declare-function kiai-kernel-serve "kiai-kernel")
(declare-function kiai-kernel-agents-view "kiai-kernel")
(declare-function kiai-kernel-load-config "kiai-kernel")
(declare-function json-pretty-print-buffer "json")
(declare-function kiai-shell-execute "kiai-shell")
(autoload 'kiai-stats-text "kiai-stats")
(defvar kiai-shell-prompt)

(defconst kiai-cli--help "kiai — hand your issues to AI agents; get back merged work that another AI checked

USAGE
  kiai                                write the journal: what happened since last time, recorded
                                       on the issue \"kiAI journal\" (or in the project memory);
                                       the model on this computer writes it, with no cloud tokens
  kiai auto [--wait]                  take on every open issue: work, kiAI runs the tests, another
                                       agent checks, the judge decides, merge; :parallel at a time
  kiai auto \"GOAL\" [--agent A] [--merge ai|human] [--rounds N] [--wait]
                                       the same, for one goal (kiAI opens its issue)
  kiai auto '#12,#15' [--wait]        the same, for those open issues and no other (I3: an issue
                                       of the project memory); the quotes keep # from your shell
  kiai auto list | auto log ID | auto stop ID
  kiai stats [--json]                 what kiAI measured in this project: each agent's time and
                                       tokens by role, how the runs went, how often plan B was kept
  kiai sh [-t]                        the agent shell, in this terminal (MS-Windows needs -t): one
                                       short line per action (@codex TEXT a task, >ID TEXT more for
                                       it, #12 an issue for the autopilot, ?TEXT your notes, ??TEXT
                                       the project memory, !CMD a shell command, ls the tasks;
                                       `help' there lists them)
  kiai sh -c \"LINE\"                   run one such line
  kiai sh < FILE                      run each line of the standard input
  kiai journal [--dry-run] | journal list
  kiai edit [PATH...] [-t]            open PATH in kiAI Emacs, the app on macOS (-t: in this terminal)
  kiai doctor [--json]                check git, the agents and the editor
  kiai version
  kiai serve [-w DIR] [--init]        run the kernel in the foreground
  kiai up [-w DIR] [--init] / kiai stop  start / stop the kernel in the background
  kiai status                         tasks, agents, memory
  kiai task \"PROMPT\" [--agent A] [--role R] [--title T] [--after ID,ID] [--draft]
  kiai plan \"GOAL\" [--template design-implement-review|research|lead]
  kiai compare \"PROMPT\" --agents claude,codex [--test \"CMD\"] [--title T]
  kiai send ID \"TEXT\" | start ID | cancel ID | rm ID
  kiai log ID | diff ID | adopt ID
  kiai mem add KIND \"TITLE\" [\"BODY\"] | mem search \"Q\" | mem brief | mem list [KIND]
  kiai lesson \"TEXT\" [--all]          teach kiAI a lesson: the agents that work on this project are told it (--all: on all your projects)
  kiai lesson list | lesson drop ID
  kiai review N [--agent A]           review pull request N and post the review on it
  kiai review list
  kiai brain \"QUERY\" [--limit N]      search your own notes (:brain in config.eld), read only
  kiai claims                         who is doing what (also in .kiai/claims.md)
  kiai claim \"WHAT\" [--who NAME]      say you take WHAT on, so no one does it twice
  kiai release ID                     withdraw claim ID
  kiai ext list                       project extensions (.kiai/ext/*.el, loaded by Emacs)
  kiai wait ID [--until finished|done|blocked] [--timeout SECS]
                                       wait until task ID finishes (done, failed or
                                       stopped), is done, or waits for a human answer;
                                       exit 0 when reached, 1 if it ended otherwise, 2 on timeout
  kiai watch                          stream kernel events
  kiai call METHOD [JSON]             raw kernel request

The workspace is the git repository containing the current directory (or -w DIR).
You need not use Emacs: this command runs kiAI, which is Emacs Lisp, in a batch Emacs.")

(defvar kiai-cli--pos nil "Positional arguments.")
(defvar kiai-cli--flags nil "Alist of (NAME . VALUE).")

(defvar kiai-cli--no-exit nil
  "Non-nil where a command must not end Emacs, as in the agent shell.
`kiai-cli--die' then signals an error, and `kiai-cli--exit' throws the
exit status to `kiai-cli-exit'.")

(defun kiai-cli--parse (args)
  "Set `kiai-cli--pos' and `kiai-cli--flags' from the arguments ARGS.
After an argument --, the rest are positional whatever they begin
with: a text that begins with a hyphen is given that way."
  (setq kiai-cli--pos nil kiai-cli--flags nil)
  (let (rest)
    (while args
      (let* ((a (pop args))
             (name (cond (rest nil)
                         ((string-prefix-p "--" a) (substring a 2))
                         ((and (string-prefix-p "-" a) (= (length a) 2)) (substring a 1)))))
        (cond ((null name) (push a kiai-cli--pos))
              ((string-empty-p name) (setq rest t))
              ((or (member name '("init" "draft" "json" "h" "help" "t" "terminal" "version" "wait" "dry-run" "all"))
                   (null args))
               (push (cons name "1") kiai-cli--flags))
              (t (push (cons name (pop args)) kiai-cli--flags))))))
  (setq kiai-cli--pos (nreverse kiai-cli--pos)))

(defun kiai-cli--flag (name) (cdr (assoc name kiai-cli--flags)))
(defun kiai-cli--arg (i) (or (nth i kiai-cli--pos) ""))
(defun kiai-cli--list (name)
  (vconcat (split-string (or (kiai-cli--flag name) "") "," t "[ \t]+")))

(defun kiai-cli--print (text)
  "Print TEXT as it is.
In a batch Emacs it goes to the standard output of the process.  Where
`standard-output' is bound to something else, it goes there: that is
how the agent shell collects what a command says."
  (if (and noninteractive (eq standard-output t))
      (send-string-to-terminal text)
    (princ text)))

(defun kiai-cli--out (fmt &rest args)
  "Print FMT, formatted with ARGS, and a newline."
  (kiai-cli--print (concat (apply #'format fmt args) "\n")))

(defun kiai-cli--die (fmt &rest args)
  "Say what went wrong, FMT formatted with ARGS, and end with status 1.
With `kiai-cli--no-exit', signal it as an error instead."
  (let ((text (apply #'format fmt args)))
    (when kiai-cli--no-exit (error "%s" text))
    (message "kiai: %s" text)
    (kill-emacs 1)))

(defun kiai-cli--exit (status)
  "End the command with the exit status STATUS.
With `kiai-cli--no-exit', throw STATUS to `kiai-cli-exit' instead."
  (if kiai-cli--no-exit
      (throw 'kiai-cli-exit status)
    (kill-emacs status)))

(defun kiai-cli--dir ()
  (let ((w (or (kiai-cli--flag "w") (kiai-cli--flag "workspace") (getenv "KIAI_WORKSPACE"))))
    (if w (expand-file-name w) default-directory)))

(defun kiai-cli--up ()
  "(ROOT . SOCKET) of the project here, its kernel started if needed."
  (condition-case nil
      (kiai-ensure-kernel (kiai-cli--dir) (kiai-cli--flag "init"))
    (kiai-not-a-repository
     (kiai-cli--die "%s is not a git repository (pass --init to create one)" (kiai-cli--dir)))))

(defun kiai-cli--s (plist key) (let ((v (plist-get plist key))) (if (stringp v) v (format "%s" (or v "")))))

(defun kiai-cli--call (socket method params)
  "The answer of the kernel at SOCKET to METHOD, as indented JSON.
PARAMS is JSON text, or empty for none.  False and null stay as the
kernel and PARAMS give them."
  (let ((kiai-json-as-is t))
    (kiai-cli--pretty (kiai-rpc socket method (if (string-empty-p params) nil (kiai-json-read params))))))

(defun kiai-cli--pretty (v)
  (require 'json)
  (with-temp-buffer
    (insert (kiai-json-write v))
    (ignore-errors (json-pretty-print-buffer))
    (buffer-string)))

;;;; Finding kiAI Emacs.app

(defun kiai-cli--app ()
  "Where kiAI Emacs.app is.
$KIAI_APP, the bundle this runs from, /Applications or ~/Applications."
  (let ((ok (lambda (p) (and p (file-exists-p (expand-file-name "Contents/Resources/kiai/init.el" p)) p))))
    (or (funcall ok (and (getenv "KIAI_APP") (expand-file-name (getenv "KIAI_APP"))))
        (funcall ok (and (string-match "\\`\\(.*\\.app\\)/Contents/" kiai-lisp-directory)
                         (match-string 1 kiai-lisp-directory)))
        (funcall ok "/Applications/kiAI Emacs.app")
        (funcall ok (expand-file-name "~/Applications/kiAI Emacs.app")))))

;;;; Commands

(defun kiai-cli--edit ()
  (let ((paths (mapcar #'expand-file-name (cdr kiai-cli--pos))))
    (if (eq system-type 'darwin)
        (let ((app (or (kiai-cli--app)
                       (kiai-cli--die "kiAI Emacs.app is not installed (scripts/make-app.sh --install), or use `kiai edit -t'"))))
          (unless (eq 0 (apply #'call-process "open" nil nil nil "-a" app paths))
            (kiai-cli--die "open -a %s failed" app)))
      ;; Elsewhere kiAI Emacs is this Emacs with kiAI's init directory.
      ;; With 0 for its output, call-process leaves it running on its own.
      (apply #'call-process (kiai-emacs-program) nil 0 nil
             (concat "--init-directory=" (directory-file-name kiai-lisp-directory)) paths))))

(defun kiai-cli--doctor ()
  (require 'kiai-kernel)
  (let* ((root (kiai-git-toplevel default-directory))
         (c (kiai-kernel-load-config root))
         (agents (kiai-kernel-agents-view (car c)))
         (git (with-temp-buffer
                (and (eq 0 (ignore-errors (call-process "git" nil t nil "--version")))
                     (string-trim (buffer-string)))))
         (running (and root (kiai-socket-live-p (kiai-socket-for root))))
         ;; Elsewhere than macOS, `kiai edit' runs this Emacs.
         (app (if (eq system-type 'darwin) (kiai-cli--app) (kiai-emacs-program))))
    (if (kiai-cli--flag "json")
        (kiai-cli--out "%s" (kiai-json-ascii
                             (list :version kiai-version :emacs (kiai-emacs-program) :lisp kiai-lisp-directory
                                   :git (or git :null) :agents agents :workspace (or root :null)
                                   :kernel_running (if running t :false)
                                   :config_errors (vconcat (cdr c)) :app (or app :null)
                                   :transport (if (kiai-unix-sockets-p) "unix" "tcp"))))
      (let ((mark (lambda (ok) (if ok "ok" "--"))))
        (kiai-cli--out "kiai %s  (GNU Emacs %s, %s)" kiai-version emacs-version (abbreviate-file-name kiai-lisp-directory))
        (kiai-cli--out "  %s  git      %s" (funcall mark git) (or git "not found"))
        (kiai-cli--out "  %s  editor   %s" (funcall mark app)
                       (if app (abbreviate-file-name app) "kiAI Emacs.app not installed (scripts/make-app.sh --install)"))
        (kiai-cli--out "  ok  kernels  %s" (if (kiai-unix-sockets-p)
                                               "Unix-domain sockets"
                                             "TCP on 127.0.0.1, with a secret"))
        (seq-doseq (a agents)
          (let ((note (plist-get a :note)))
            (kiai-cli--out "  %s  %-8s %s%s" (funcall mark (and (eq (plist-get a :available) t) (string-empty-p note)))
                           (plist-get a :name) (plist-get a :label)
                           (if (string-empty-p note) "" (concat " — " note)))))
        (if root
            (kiai-cli--out "  %s  kernel   %s for %s" (funcall mark running)
                           (if running "running" "not running") (abbreviate-file-name root))
          (kiai-cli--out "      (not in a git repository)"))
        (dolist (e (cdr c)) (kiai-cli--out "  !!  config   %s" e))))))

(defun kiai-cli--subscribe (socket on-message)
  "Subscribe to the kernel at SOCKET; call ON-MESSAGE with each message plist."
  (let* ((buf "")
         (proc (kiai-open-connection
                socket "kiai-watch" :noquery t :coding 'utf-8-unix
                :filter (lambda (_p s)
                          (setq buf (concat buf s))
                          (while (string-match "\n" buf)
                            (let ((line (substring buf 0 (match-beginning 0))))
                              (setq buf (substring buf (match-end 0)))
                              (unless (string-empty-p line)
                                (funcall on-message (kiai-json-read line)))))))))
    (process-send-string proc (concat (kiai-json-write (list :jsonrpc "2.0" :id 1 :method "subscribe")) "\n"))
    proc))

(defun kiai-cli--watch (up)
  (let ((proc (kiai-cli--subscribe
               (cdr up)
               (lambda (m)
                 (if (plist-get m :id)
                     (kiai-cli--out "subscribed to %s" (car up))
                   (let ((ev (plist-get m :params)))
                     (pcase (plist-get ev :type)
                       ("entry"
                        (let ((e (plist-get ev :entry)))
                          (kiai-cli--out "[%s] %7s %s" (plist-get ev :task) (kiai-cli--s e :kind)
                                         (truncate-string-to-width
                                          (replace-regexp-in-string "\n" " " (kiai-cli--s e :text)) 140 nil nil "…"))))
                       ("task" (kiai-cli--out "[%s] status → %s" (plist-get (plist-get ev :task) :id)
                                              (plist-get (plist-get ev :task) :status)))
                       (_ (kiai-cli--out "%s" (truncate-string-to-width (kiai-json-write ev) 200 nil nil "…"))))))))))
    ;; In the agent shell this ends with a quit, and Emacs goes on.
    (unwind-protect
        (while (process-live-p proc) (accept-process-output proc 1))
      (delete-process proc))
    (kiai-cli--die "the kernel closed the connection")))

(defun kiai-cli--wait (up)
  "Like herdr's `agent wait': for scripts, and agents that need another's result."
  (let* ((id (or (nth 1 kiai-cli--pos) (kiai-cli--die "usage: kiai wait ID [--until finished|done|blocked] [--timeout SECS]")))
         (until (or (kiai-cli--flag "until") "finished"))
         (timeout (and (kiai-cli--flag "timeout")
                       (let ((n (string-to-number (kiai-cli--flag "timeout"))))
                         (if (> n 0) n (kiai-cli--die "--timeout takes seconds")))))
         (deadline (and timeout (+ (float-time) timeout)))
         result)
    (unless (member until '("finished" "done" "blocked"))
      (kiai-cli--die "--until must be finished, done or blocked"))
    (let* ((judge (lambda (status)
                    ;; t: reached; `no': ended in a way that cannot reach it.
                    (pcase (list until status)
                      ('("blocked" "needs_you") t)
                      (`("blocked" ,(or "done" "failed" "stopped")) 'no)
                      ('("done" "done") t)
                      (`("done" ,(or "failed" "stopped")) 'no)
                      (`("finished" ,(or "done" "failed" "stopped")) t))))
           (proc (kiai-cli--subscribe
                  (cdr up)
                  (lambda (m)
                    (unless result
                      (let* ((ev (plist-get m :params))
                             (status
                              (cond
                               ((plist-get m :id)
                                (let ((tk (seq-find (lambda (x) (equal (plist-get x :id) id))
                                                    (plist-get (plist-get m :result) :tasks))))
                                  (if tk (plist-get tk :status) (setq result (list 'error (format "no task %s" id))) nil)))
                               ((and (equal (plist-get ev :type) "task") (equal (plist-get (plist-get ev :task) :id) id))
                                (plist-get (plist-get ev :task) :status))
                               ((and (equal (plist-get ev :type) "task.deleted") (equal (plist-get ev :id) id))
                                (setq result (list 'error (format "task %s was deleted" id))) nil))))
                        (when-let* ((v (and status (funcall judge status))))
                          (setq result (list v status)))))))))
      (unwind-protect
          (progn
            (while (and (not result) (process-live-p proc)
                        (or (null deadline) (< (float-time) deadline)))
              (accept-process-output proc (if deadline (max 0.01 (min 1 (- deadline (float-time)))) 1)))
            (pcase result
              ('nil (if (process-live-p proc)
                        (progn (kiai-cli--out "%s timeout" id) (kiai-cli--exit 2))
                      (kiai-cli--die "the kernel closed the connection")))
              (`(error ,msg) (kiai-cli--die "%s" msg))
              (`(t ,status) (kiai-cli--out "%s %s" id status) (kiai-cli--exit 0))
              (`(no ,status) (kiai-cli--out "%s %s" id status) (kiai-cli--exit 1))))
        (delete-process proc)))))

(defun kiai-cli--status (s)
  (kiai-cli--out "%s (%s)" (plist-get s :workspace) (plist-get s :branch))
  (seq-doseq (a (plist-get s :agents))
    (kiai-cli--out "  agent %-8s %s%s" (plist-get a :name)
                   (if (eq (plist-get a :available) t) "ready" "unavailable")
                   (let ((n (kiai-cli--s a :note))) (if (string-empty-p n) "" (concat " — " n)))))
  (kiai-cli--out "  memory %s" (kiai-json-write (or (plist-get (plist-get s :memory) :counts) (make-hash-table))))
  (seq-doseq (tk (plist-get s :tasks))
    (let ((deps (append (plist-get tk :depends_on) nil)))
      (kiai-cli--out "  %s %-9s %-7s %-11s %s%s" (plist-get tk :id) (plist-get tk :status) (plist-get tk :agent)
                     (plist-get tk :role) (plist-get tk :title)
                     (if deps (format "  (after %s)" (string-join deps ",")) ""))))
  (seq-doseq (p (plist-get s :permissions))
    (kiai-cli--out "  ! permission %s for %s: %s" (plist-get p :id) (plist-get p :task) (plist-get p :title))))

(defun kiai-cli--journal (up dry)
  "Write the journal of the project UP, wait for it, and show it.
With DRY, it is written but not recorded."
  (let* ((call (lambda (m &optional p) (kiai-rpc (cdr up) m p)))
         (e (funcall call "journal.write" (list :dry (if dry t :false))))
         (id (plist-get e :id))
         (deadline (+ (float-time) 600)))
    (while (and (equal (plist-get e :status) "writing") (< (float-time) deadline))
      (sleep-for 0.5)
      (setq e (or (seq-find (lambda (x) (equal (plist-get x :id) id)) (funcall call "journal.list")) e)))
    (kiai-cli--out "%s" (plist-get e :text))
    (pcase (plist-get e :status)
      ("posted" (kiai-cli--out "\n→ %s%s" (plist-get e :where)
                               (if (string-empty-p (kiai-cli--s e :url)) "" (concat "  " (plist-get e :url)))))
      ("dry" (kiai-cli--out "\n(a dry run: not recorded)"))
      ("nothing" nil)
      ("writing" (kiai-cli--die "the journal is still being written (`kiai journal list')"))
      (_ (kiai-cli--die "could not record the journal: %s" (kiai-cli--s e :error))))))

(defun kiai-cli--lesson (socket what &optional arg all)
  "Do `kiai lesson' with the kernel at SOCKET; return what to print.
WHAT is \"list\", \"drop\" with the id ARG, or the text of a lesson to
teach: to this project, or with ALL to every project of yours."
  (pcase what
    ("list"
     (let* ((l (kiai-rpc socket "lesson.list"))
            (own (append (plist-get l :own) nil))
            (project (append (plist-get l :project) nil)))
       (if (and (null own) (null project))
           "No lessons yet. Teach one with `kiai lesson \"TEXT\"'."
         (string-join
          (append
           (mapcar (lambda (x) (format "%-4s %-10s %s" (plist-get x :id) "you, all" (plist-get x :text))) own)
           (mapcar (lambda (r)
                     (let ((author (kiai-cli--s r :author)))
                       (format "%-4s %-10s %s%s" (plist-get r :id)
                               ;; Who taught it, or the run it was learned in.
                               (if (string-match "\\`kiAI (\\(.*\\))\\'" author) (match-string 1 author) author)
                               (plist-get r :title)
                               (if (equal (plist-get r :status) "active") ""
                                 (format "  (%s)" (plist-get r :status))))))
                   project))
          "\n"))))
    ("drop"
     (when (string-empty-p (or arg "")) (kiai-cli--die "usage: kiai lesson drop ID"))
     (let ((r (kiai-rpc socket "lesson.drop" (list :id arg))))
       (format "dropped %s: %s" (plist-get r :id) (or (plist-get r :title) (plist-get r :text)))))
    ("" (kiai-cli--die "usage: kiai lesson \"TEXT\" [--all] | lesson list | lesson drop ID"))
    (text
     (let ((r (kiai-rpc socket "lesson.add" (list :text text :all (if all t :false)))))
       (format "%s %s%s" (plist-get r :id) (or (plist-get r :title) (plist-get r :text))
               (if all "  (for all your projects)" ""))))))

(defun kiai-cli--wait-runs (up ids)
  "Wait until the autopilot runs IDS of the project UP have ended.
Say what each does as it goes; exit 0 if all were merged, 1 if not."
  (let ((seen (make-hash-table :test #'equal))
        runs)
    (while (progn
             (setq runs (seq-filter (lambda (r) (member (plist-get r :id) ids))
                                    (append (kiai-rpc (cdr up) "auto.list") nil)))
             (dolist (r runs)
               (let ((now (format "%s %s" (plist-get r :status) (plist-get r :step))))
                 (unless (equal (gethash (plist-get r :id) seen) now)
                   (puthash (plist-get r :id) now seen)
                   (let ((log (plist-get r :log)))
                     (kiai-cli--out "%s  %-9s %s" (plist-get r :id) (plist-get r :status)
                                    (if (> (length log) 0) (plist-get (aref log (1- (length log))) :text) ""))))))
             (cl-some (lambda (r) (member (plist-get r :status) '("running" "queued"))) runs))
      (sleep-for 5))
    (kiai-cli--exit (if (cl-every (lambda (r) (equal (plist-get r :status) "done")) runs) 0 1))))

(defun kiai-cli--issue-refs (text)
  "The issues TEXT names, as a list of references, or nil.
TEXT names issues when it is nothing but references with commas or
spaces between them: #12 is an issue of the host, I3 one of the project
memory (i3 is read as I3).  Anything else, a goal in words, is nil."
  (let ((case-fold-search nil)
        (parts (split-string text "[, \t\n]+" t))
        refs)
    (when (and parts
               (cl-every (lambda (p) (string-match-p "\\`\\(?:#[0-9]+\\|[Ii][0-9]+\\)\\'" p)) parts))
      (dolist (p parts) (cl-pushnew (upcase p) refs :test #'equal))
      (nreverse refs))))

(defun kiai-cli--client (cmd)
  (let* ((up (kiai-cli--up))
         (call (lambda (m &optional p) (kiai-rpc (cdr up) m p))))
    (pcase cmd
      ("status" (kiai-cli--status (funcall call "state")))
      ("task"
       (let ((tk (funcall call "task.create"
                          (list :prompt (kiai-cli--arg 1) :title (or (kiai-cli--flag "title") "")
                                :agent (or (kiai-cli--flag "agent") "") :role (or (kiai-cli--flag "role") "")
                                :depends_on (kiai-cli--list "after")
                                :start (if (kiai-cli--flag "draft") :false t)))))
         (kiai-cli--out "%s %s (%s, %s)" (plist-get tk :id) (plist-get tk :title) (plist-get tk :agent) (plist-get tk :status))))
      ("plan"
       (seq-doseq (tk (funcall call "plan.create" (list :goal (kiai-cli--arg 1) :template (or (kiai-cli--flag "template") ""))))
         (kiai-cli--out "%s %s (%s / %s)" (plist-get tk :id) (plist-get tk :title) (plist-get tk :agent) (plist-get tk :role))))
      ("compare"
       (let ((c (funcall call "compare.create"
                         (append (list :prompt (kiai-cli--arg 1) :agents (kiai-cli--list "agents")
                                       :title (or (kiai-cli--flag "title") ""))
                                 (and (kiai-cli--flag "test") (list :test (kiai-cli--flag "test")))))))
         (kiai-cli--out "%s comparing %s → tasks %s" (plist-get c :id) (kiai-json-write (plist-get c :agents))
                        (kiai-json-write (plist-get c :tasks)))))
      ("send" (funcall call "task.send" (list :id (kiai-cli--arg 1) :text (kiai-cli--arg 2))))
      ("start" (funcall call "task.start" (list :id (kiai-cli--arg 1))))
      ("cancel" (funcall call "task.cancel" (list :id (kiai-cli--arg 1))))
      ("rm" (funcall call "task.delete" (list :id (kiai-cli--arg 1))))
      ("adopt" (kiai-cli--out "%s" (kiai-cli--pretty (funcall call "task.adopt" (list :id (kiai-cli--arg 1))))))
      ("log"
       (seq-doseq (e (funcall call "task.transcript" (list :id (kiai-cli--arg 1))))
         (let ((status (kiai-cli--s e :status)))
           (kiai-cli--out "── %s%s\n%s\n" (kiai-cli--s e :kind) (if (string-empty-p status) "" (format " [%s]" status))
                          (kiai-cli--s e :text)))))
      ("diff" (kiai-cli--out "%s" (kiai-cli--s (funcall call "task.diff" (list :id (kiai-cli--arg 1))) :diff)))
      ("mem"
       (let ((line (lambda (r) (kiai-cli--out "[%s] (%s, %s) %s" (plist-get r :id) (plist-get r :kind)
                                              (plist-get r :status) (plist-get r :title)))))
         (pcase (kiai-cli--arg 1)
           ("add" (kiai-cli--out "%s" (kiai-cli--pretty (funcall call "memory.add" (list :kind (kiai-cli--arg 2) :title (kiai-cli--arg 3)
                                                                                         :body (kiai-cli--arg 4))))))
           ("search" (seq-doseq (r (funcall call "memory.search" (list :query (kiai-cli--arg 2)))) (funcall line r)))
           ("list" (seq-doseq (r (funcall call "memory.list" (list :kind (kiai-cli--arg 2)))) (funcall line r)))
           ("brief" (kiai-cli--out "%s" (plist-get (funcall call "memory.brief") :brief)))
           (_ (kiai-cli--die "usage: kiai mem add|search|list|brief")))))
      ("lesson"
       (kiai-cli--out "%s" (kiai-cli--lesson (cdr up) (kiai-cli--arg 1) (kiai-cli--arg 2) (kiai-cli--flag "all"))))
      ("auto"
       (pcase (kiai-cli--arg 1)
         ("list"
          (let ((runs (funcall call "auto.list")))
            (if (= (length runs) 0) (kiai-cli--out "No autopilot runs.")
              (seq-doseq (r runs)
                (kiai-cli--out "%s  %-9s %-8s round %d  %s  %s%s" (plist-get r :id) (plist-get r :status)
                               (plist-get r :step) (plist-get r :round) (plist-get r :issue) (plist-get r :title)
                               (if (string-empty-p (plist-get r :pr)) "" (concat "  " (plist-get r :pr))))))))
         ("log"
          (let ((r (seq-find (lambda (r) (equal (plist-get r :id) (kiai-cli--arg 2))) (funcall call "auto.list"))))
            (unless r (kiai-cli--die "no run %s" (kiai-cli--arg 2)))
            (seq-doseq (e (plist-get r :log))
              (kiai-cli--out "%s  %s" (substring (plist-get e :ts) 11 19) (plist-get e :text)))))
         ("stop" (funcall call "auto.stop" (list :id (kiai-cli--arg 2))))
         (goal
          (let* ((opts (list :agent (or (kiai-cli--flag "agent") "") :merge (or (kiai-cli--flag "merge") "")
                             :rounds (and (kiai-cli--flag "rounds") (string-to-number (kiai-cli--flag "rounds")))))
                 ;; `kiai auto '#12,#15'' and `kiai auto I3 I4': those issues.
                 (refs (kiai-cli--issue-refs (string-join (cdr kiai-cli--pos) ",")))
                 (runs (cond ((and (not refs) (kiai-cli--issue-refs goal))
                              ;; Not a goal that happens to read "#12".
                              (kiai-cli--die "after %s, `%s' names no issue (kiai auto '#12,#15', or one goal in quotes)"
                                             goal (string-join (cddr kiai-cli--pos) " ")))
                             (refs (append (funcall call "auto.issues" (append (list :only (vconcat refs)) opts)) nil))
                             ((string-empty-p goal) (append (funcall call "auto.issues" opts) nil))
                             (t (list (funcall call "auto.start" (append (list :goal goal) opts)))))))
            (if (null runs)
                (kiai-cli--out "No open issue to take on (issues with a label in :skip-labels, and those a run took on, are left out).")
              (dolist (r runs)
                (kiai-cli--out "%s  %-8s %s %s" (plist-get r :id) (plist-get r :status) (plist-get r :issue)
                               (plist-get r :title)))
              (if (kiai-cli--flag "wait")
                  (kiai-cli--wait-runs up (mapcar (lambda (r) (plist-get r :id)) runs))
                (kiai-cli--out "`kiai auto list' shows how they go, `kiai auto log ID' what one did.")))))))
      ("stats"
       (let ((s (funcall call "stats")))
         (if (kiai-cli--flag "json")
             ;; What was read as false is written as false again.
             (let ((pb (plist-get s :plan_b)))
               (kiai-cli--out "%s" (kiai-json-write
                                    (plist-put s :plan_b (plist-put pb :off (if (eq (plist-get pb :off) t) t :false))))))
           (kiai-cli--out "%s" (kiai-stats-text s)))))
      ("journal"
       (if (equal (kiai-cli--arg 1) "list")
           (let ((es (funcall call "journal.list")))
             (if (= (length es) 0) (kiai-cli--out "No journal entries yet.")
               (seq-doseq (e es)
                 (kiai-cli--out "%s  %-8s %s  %s" (plist-get e :id) (plist-get e :status)
                                (substring (plist-get e :until) 0 16) (plist-get e :where)))))
         (kiai-cli--journal up (kiai-cli--flag "dry-run"))))
      ("review"
       (if (equal (kiai-cli--arg 1) "list")
           (let ((rs (funcall call "review.list")))
             (if (= (length rs) 0) (kiai-cli--out "No reviews.")
               (seq-doseq (r rs)
                 (kiai-cli--out "%s  #%-5d %-9s %-8s %s  %s" (plist-get r :id) (plist-get r :number)
                                (plist-get r :status) (plist-get r :verdict) (plist-get r :agent) (plist-get r :title)))))
         (let* ((n (string-to-number (string-remove-prefix "#" (kiai-cli--arg 1))))
                (r (funcall call "review.start" (list :number n :agent (or (kiai-cli--flag "agent") "")))))
           (kiai-cli--out "%s reviewing #%d (task %s); the review goes on the pull request"
                          (plist-get r :agent) (plist-get r :number) (plist-get r :task)))))
      ("brain"
       (let ((hs (funcall call "brain.search"
                          (list :query (kiai-cli--arg 1)
                                :limit (and (kiai-cli--flag "limit") (string-to-number (kiai-cli--flag "limit")))))))
         (if (= (length hs) 0) (kiai-cli--out "No notes match.")
           (seq-doseq (h hs)
             (kiai-cli--out "%s:%d  %s\n    %s" (abbreviate-file-name (plist-get h :path)) (plist-get h :line)
                            (plist-get h :title) (plist-get h :snippet))))))
      ("claims"
       (let ((cs (funcall call "claims.list")))
         (if (= (length cs) 0) (kiai-cli--out "Nothing is claimed.")
           (seq-doseq (c cs)
             (kiai-cli--out "%s  %-8s %s" (plist-get c :id) (plist-get c :who) (plist-get c :what))))))
      ("claim"
       (let ((c (funcall call "claim.add" (list :what (kiai-cli--arg 1) :who (or (kiai-cli--flag "who") "human")))))
         (kiai-cli--out "%s %s: %s" (plist-get c :id) (plist-get c :who) (plist-get c :what))))
      ("release" (funcall call "claim.release" (list :id (kiai-cli--arg 1))))
      ("ext" (kiai-cli--out "%s" (kiai-cli--pretty (funcall call "ext.list"))))
      ("call" (kiai-cli--out "%s" (kiai-cli--call (cdr up) (kiai-cli--arg 1) (kiai-cli--arg 2))))
      ("watch" (kiai-cli--watch up))
      ("wait" (kiai-cli--wait up))
      (_ (kiai-cli--die "unknown command `%s' (see `kiai help')" cmd)))))

(defun kiai-cli--sh ()
  "Run lines of the agent shell: the one after -c, or the standard input's.
Each line is one action, as `kiai-shell-parse' reads it.  A line of the
standard input is shown after the prompt, then what it says.  Errors go
to the standard error, as those of every command do.  End with status 0
if every line ran, 1 if one was an error or ran something that failed.

In a terminal the launcher (bin/kiai) opens the shell in Emacs instead,
with `kiai-shell-command-line': a batch Emacs cannot tell whether its
input is a terminal."
  (require 'kiai-shell)
  (when (or (kiai-cli--flag "t") (kiai-cli--flag "terminal"))
    (kiai-cli--die (if (kiai-cli--flag "c")
                       "`kiai sh' takes -t (the shell, in this terminal) or -c \"LINE\" (one line), not both"
                     "`kiai sh -t' needs the launcher (bin/kiai), which opens Emacs in the terminal")))
  (when (cdr kiai-cli--pos)
    (kiai-cli--die "usage: kiai sh [-c \"LINE\"]  (without -c: the lines of the standard input)"))
  (let* ((dir (file-name-as-directory (kiai-cli--dir)))
         (one (kiai-cli--flag "c"))
         (failed nil)
         (run (lambda (line)
                ;; Nil once the line said to leave.
                (let ((r (kiai-shell-execute line dir)))
                  (cond ((eq r 'exit) nil)
                        ((stringp r) (message "kiai: %s" r) (setq failed t))
                        ((eql r 0) t)
                        (t (setq failed t)))))))
    (when (kiai-cli--flag "init") (kiai-project-root dir t))
    (if one
        (funcall run one)
      (let (line)
        (while (and (setq line (condition-case nil (read-from-minibuffer "") (error nil)))
                    (progn (kiai-cli--out "%s%s" kiai-shell-prompt line)
                           (funcall run line))))))
    (kiai-cli--exit (if failed 1 0))))

(defun kiai-cli--run (cmd)
  "Run the command CMD, with the arguments `kiai-cli--parse' has set."
  (cond
   ((or (kiai-cli--flag "version") (equal cmd "version")) (kiai-cli--out "kiai %s" kiai-version))
   ((or (equal cmd "help") (kiai-cli--flag "h") (kiai-cli--flag "help")
        (and (equal cmd "") (not (kiai-git-toplevel (kiai-cli--dir)))))
    (kiai-cli--out "%s" kiai-cli--help))
   ((equal cmd "")
    (kiai-cli--out "kiai: writing the journal of %s (`kiai help' lists the commands)"
                   (abbreviate-file-name (kiai-git-toplevel (kiai-cli--dir))))
    (kiai-cli--journal (kiai-cli--up) nil))
   ((equal cmd "serve")
    (require 'kiai-kernel)
    (kiai-kernel-serve (condition-case nil
                           (kiai-project-root (kiai-cli--dir) (kiai-cli--flag "init"))
                         (kiai-not-a-repository
                          (kiai-cli--die "%s is not a git repository (pass --init to create one)" (kiai-cli--dir))))))
   ((equal cmd "up")
    (let ((up (kiai-cli--up)))
      (kiai-cli--out "kernel running for %s (%s)" (car up) (cdr up))))
   ((equal cmd "stop")
    (let ((root (kiai-project-root (kiai-cli--dir))))
      (kiai-rpc (kiai-socket-for root) "shutdown")
      (kiai-cli--out "stopped")))
   ((equal cmd "edit") (kiai-cli--edit))
   ((equal cmd "doctor") (kiai-cli--doctor))
   ((equal cmd "sh") (kiai-cli--sh))
   (t (kiai-cli--client cmd))))

(defun kiai-cli-main ()
  "Run the `kiai' command with the arguments after `--'."
  (let ((args command-line-args-left))
    (setq command-line-args-left nil)
    (when (equal (car args) "--") (pop args))
    (kiai-prefer-utf-8)
    (kiai-cli--parse args)
    (condition-case err
        (kiai-cli--run (kiai-cli--arg 0))
      (kiai-not-a-repository (kiai-cli--die "%s is not a git repository" (cadr err)))
      (error (kiai-cli--die "%s" (error-message-string err))))
    (kill-emacs 0)))

(provide 'kiai-cli)
;;; kiai-cli.el ends here
