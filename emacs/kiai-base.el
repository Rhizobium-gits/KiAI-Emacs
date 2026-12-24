;;; kiai-base.el --- What kiAI's editor, kernel and command line share  -*- lexical-binding: t; -*-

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

;; kiAI is written in Emacs Lisp, like the rest of Emacs.  It runs as three
;; kinds of Emacs:
;;
;;   your Emacs           kiai.el: the board, task buffers, the sidebar
;;   the kernel           kiai-kernel.el in a batch Emacs, one per project:
;;                        tasks, agents, worktrees and project memory
;;   small helpers        kiai-mcp.el (the MCP server agents talk to) and
;;                        kiai-cli.el (the `kiai' command), also batch Emacs
;;
;; They talk JSON-RPC over a Unix socket, ~/.kiai/run/<hash>.sock.  This
;; file holds what all of them need: where things are, how to find a
;; project's kernel or start one, and a blocking client for the socket.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-i18n)

(defconst kiai-version "0.6.0"
  "Version of kiAI.")

(defvar kiai-lisp-directory
  (file-name-directory (or load-file-name buffer-file-name default-directory))
  "Directory of kiai-base.el and the rest of kiAI's Emacs Lisp.")

(defun kiai-home ()
  "The per-user kiAI folder: sockets, logs, worktrees and transcripts."
  (file-name-as-directory (expand-file-name (or (getenv "KIAI_HOME") "~/.kiai"))))

(defun kiai-emacs-program ()
  "The Emacs executable running now; kiAI starts its helpers with it."
  (expand-file-name invocation-name invocation-directory))

;;;; Names

(defun kiai-path-hash (path)
  "Stable 12-hex-digit hash of PATH (FNV-1a 64, low 48 bits)."
  (let ((h #xcbf29ce484222325)
        (mask (1- (ash 1 64))))
    (dolist (b (string-to-list (encode-coding-string path 'utf-8 t)))
      (setq h (logand (* (logxor h b) #x100000001b3) mask)))
    (format "%012x" (logand h #xffffffffffff))))

(defun kiai-slug (s)
  "Lowercase ASCII letters and digits of S joined by dashes, at most 32."
  (let ((out ""))
    (cl-loop for c across s
             until (>= (length out) 32)
             do (cond ((or (<= ?a c ?z) (<= ?0 c ?9)) (setq out (concat out (string c))))
                      ((<= ?A c ?Z) (setq out (concat out (string (downcase c)))))
                      ((and (not (string-empty-p out)) (not (string-suffix-p "-" out)))
                       (setq out (concat out "-")))))
    (setq out (string-trim out "-+" "-+"))
    (if (string-empty-p out) "task" out)))

(defun kiai-socket-for (root)
  "The kernel socket of the project at ROOT."
  (expand-file-name (concat (kiai-path-hash root) ".sock")
                    (expand-file-name "run" (kiai-home))))

(defun kiai-run-directory (root)
  "Where the kernel of ROOT keeps tasks, transcripts and worktrees."
  (expand-file-name (format "%s-%s" (kiai-slug (file-name-nondirectory root)) (kiai-path-hash root))
                    (expand-file-name "workspaces" (kiai-home))))

(defun kiai-log-file (root)
  (expand-file-name (concat (kiai-path-hash root) ".log") (expand-file-name "logs" (kiai-home))))

;;;; Projects

(defun kiai-git-toplevel (dir)
  "The root of the git repository containing DIR, or nil."
  (let ((default-directory (file-name-as-directory (expand-file-name dir))))
    (with-temp-buffer
      (when (and (file-directory-p default-directory)
                 (eq 0 (ignore-errors
                         (call-process "git" nil (list t nil) nil "rev-parse" "--show-toplevel"))))
        (directory-file-name (file-truename (string-trim (buffer-string))))))))

(defun kiai-project-root (dir &optional init)
  "The kiAI project for DIR: the git repository containing it.
With INIT, run git init in DIR when it is not in a repository;
otherwise signal `kiai-not-a-repository'."
  (or (kiai-git-toplevel dir)
      (if init
          (let ((default-directory (file-name-as-directory (expand-file-name dir))))
            (unless (eq 0 (call-process "git" nil nil nil "init" "-q"))
              (error "kiAI: git init failed in %s" dir))
            (kiai-git-toplevel dir))
        (signal 'kiai-not-a-repository (list (expand-file-name dir))))))

(define-error 'kiai-not-a-repository "Not a git repository")

;;;; JSON

(defvar kiai-json-as-is nil
  "Non-nil: `kiai-json-read' keeps null and false, as :null and :false.
For JSON that is written out again as it came, as `kiai call' does.")

(defun kiai-json-read (string)
  "Parse STRING: objects become plists and arrays vectors; null and false nil.
With `kiai-json-as-is', null and false become :null and :false."
  (json-parse-string string :object-type 'plist :array-type 'array
                     :null-object (and kiai-json-as-is :null)
                     :false-object (and kiai-json-as-is :false)))

(defun kiai-json-write (object)
  "OBJECT as JSON text (a multibyte string).
Plists are objects, vectors arrays, nil {} and :false false."
  (let ((s (json-serialize object :null-object :null :false-object :false)))
    (if (multibyte-string-p s) s (decode-coding-string s 'utf-8 t))))

(defun kiai-json-ascii (object)
  "OBJECT as JSON text in ASCII only, with \\uXXXX for everything else.
For programs whose output encoding is not known (stdout of batch Emacs)."
  (replace-regexp-in-string
   "[^[:ascii:]]"
   (lambda (m)
     (let ((c (string-to-char m)))
       (if (< c #x10000)
           (format "\\u%04x" c)
         (let ((v (- c #x10000)))
           (format "\\u%04x\\u%04x" (+ #xd800 (ash v -10)) (+ #xdc00 (logand v #x3ff)))))))
   (kiai-json-write object) t t))

(defun kiai-json-string (s)
  "S as a quoted JSON (and TOML) string."
  (let ((a (kiai-json-write (vector s))))
    (substring a 1 -1)))

;;;; Other systems

;; kiAI runs on macOS, GNU/Linux and MS-Windows.  What differs between
;; them is here: how to reach a kernel, how to run a shell command, and
;; how to start a program that outlives the Emacs that started it.

(defun kiai-unix-sockets-p ()
  "Non-nil if kernels listen on Unix-domain sockets here.
Where this Emacs has none (MS-Windows), or KIAI_TCP is set to anything
but 0, a kernel listens on a TCP port of 127.0.0.1 instead: its socket
file then holds the port and a secret that every connection must give
first, and only you can read it."
  (and (member (getenv "KIAI_TCP") '(nil "" "0"))
       (featurep 'make-network-process '(:family local))))

(defconst kiai-socket-path-max 103
  "The longest path a Unix-domain socket can have, in bytes.
104 on macOS and 108 on GNU/Linux, with the final NUL.")

(defun kiai-unix-socket-fits-p (socket)
  "Non-nil if a kernel can listen at SOCKET on a Unix-domain socket.
Not where there are none (see `kiai-unix-sockets-p'), nor when the
path of SOCKET is too long for one, as in a kiAI folder deep in the
disk: the kernel then listens on TCP, as it does on MS-Windows."
  (and (kiai-unix-sockets-p)
       (<= (string-bytes (encode-coding-string (expand-file-name socket) 'utf-8)) kiai-socket-path-max)))

(defun kiai--tcp-endpoint (socket)
  "The (PORT . SECRET) that SOCKET holds, if a kernel listens on TCP."
  (when (file-regular-p socket)
    (with-temp-buffer
      (insert-file-contents socket)
      ;; The whole secret, or a file still being written: then not yet.
      (when (looking-at "kiai-tcp \\([0-9]+\\) \\([0-9a-f]\\{64\\}\\)$")
        (cons (string-to-number (match-string 1)) (match-string 2))))))

(defun kiai-tcp-secret ()
  "A new secret for a kernel that listens on TCP: 64 hex digits."
  (secure-hash 'sha256 (format "%s %s %s %s %s" (random t) (random) (float-time) (emacs-pid)
                               (and (file-readable-p "/dev/urandom")
                                    (with-temp-buffer
                                      (set-buffer-multibyte nil)
                                      (insert-file-contents-literally "/dev/urandom" nil nil 32)
                                      (buffer-string))))))

(defun kiai-write-private-file (file text)
  "Write TEXT to FILE, which only you may read.
It is written beside FILE and then renamed, so that no one reads half
of it."
  (let ((modes (default-file-modes))
        (tmp (format "%s.%d.tmp" file (emacs-pid))))
    (unwind-protect
        (progn (set-default-file-modes #o600)
               (let ((coding-system-for-write 'utf-8-unix))
                 (with-temp-file tmp (insert text)))
               (rename-file tmp file t))
      (set-default-file-modes modes)
      (when (file-exists-p tmp) (delete-file tmp)))))

(defun kiai-open-connection (socket name &rest props)
  "Connect to the kernel at SOCKET; return the network process NAME.
PROPS go to `make-network-process' (:filter, :sentinel, :coding...)."
  (let ((tcp (kiai--tcp-endpoint socket)))
    (if (null tcp)
        (apply #'make-network-process :name name :family 'local :service socket props)
      (let ((p (apply #'make-network-process :name name :family 'ipv4 :host "127.0.0.1"
                      :service (car tcp) props)))
        (process-send-string p (concat (kiai-json-write (list :jsonrpc "2.0" :method "hello"
                                                              :params (list :secret (cdr tcp))))
                                       "\n"))
        p))))

(defvar kiai-start-path nil
  "PATH as the kernel was started with it, before kiAI added to it.
A kernel started from a terminal has the terminal's, with a virtual
environment the person activated there, say; one started by the app
has the short PATH of the system.  See `kiai-shell-args'.")

(defun kiai-start-path-first ()
  "The folders of `kiai-start-path' that a login shell is to search first.
All but those of the system itself (/usr/bin, /bin, /usr/sbin, /sbin)."
  (when (stringp kiai-start-path)
    (seq-remove (lambda (d) (member (directory-file-name d) '("/usr/bin" "/bin" "/usr/sbin" "/sbin")))
                (split-string kiai-start-path path-separator t))))

(defun kiai-shell-args (command &optional login)
  "The program and arguments that run the shell COMMAND.
With LOGIN, in a login shell, which sets PATH as a terminal does: zsh
on macOS, bash (or sh) on GNU/Linux.  The folders the kernel's own PATH
had when it started come first (`kiai-start-path-first'): a login shell
would otherwise leave out a virtual environment activated in the
terminal that started the kernel.  On MS-Windows, `shell-file-name'."
  (cond ((eq system-type 'windows-nt) (list shell-file-name shell-command-switch command))
        ((not login) (list "/bin/sh" "-c" command))
        (t (let ((first (kiai-start-path-first)))
             (list (cond ((and (eq system-type 'darwin) (file-executable-p "/bin/zsh")) "/bin/zsh")
                         ((executable-find "bash"))
                         (t "/bin/sh"))
                   "-lc"
                   (if first
                       (format "PATH=%s:\"$PATH\"; export PATH; %s"
                               (shell-quote-argument (string-join first path-separator)) command)
                     command))))))

(defun kiai--w32-quote (arg)
  "ARG quoted for a command line of MS-Windows, as its C runtime reads it."
  (if (and (not (string-empty-p arg)) (not (string-match-p "[ \t\"]" arg)))
      arg
    (concat "\""
            (replace-regexp-in-string
             "\\(\\\\*\\)\\(\"\\|\\'\\)"
             (lambda (m) (let ((bs (match-string 1 m)))
                           (concat bs bs (if (string-empty-p (match-string 2 m)) "" "\\\""))))
             arg t t)
            "\"")))

(defun kiai-spawn-detached (program args log &optional pid-file)
  "Start PROGRAM with ARGS apart from this Emacs, and return at once.
It keeps running when this Emacs exits.  Its output goes to the file
LOG; with PID-FILE, its process id is written there.  SIGPIPE and
SIGHUP are ignored: a batch Emacs would die of SIGPIPE when a client
hangs up while it writes, instead of getting an error it can handle."
  (make-directory (file-name-directory log) t)
  (if (eq system-type 'windows-nt)
      ;; Start-Process gives it a console of its own, hidden, so that it
      ;; outlives the window it was started from.  The script goes in
      ;; encoded, out of reach of any quoting.
      (let* ((q (lambda (s) (concat "'" (string-replace "'" "''" s) "'")))
             (script (format "$p = Start-Process -FilePath %s -ArgumentList %s -WindowStyle Hidden -PassThru -RedirectStandardOutput %s -RedirectStandardError %s%s"
                             (funcall q (convert-standard-filename program))
                             (funcall q (mapconcat #'kiai--w32-quote args " "))
                             (funcall q (concat log ".out")) (funcall q log)
                             (if pid-file (format "; Set-Content -Path %s -Value $p.Id" (funcall q pid-file)) ""))))
        (call-process "powershell.exe" nil nil nil "-NoProfile" "-NonInteractive" "-EncodedCommand"
                      (base64-encode-string (encode-coding-string script 'utf-16le) t)))
    ;; Ignoring SIGHUP, it outlives the terminal; &: sh returns at once.
    ;; Not nohup: the one of GNU/Linux sets SIGPIPE back to its default.
    (apply #'call-process "/bin/sh" nil nil nil "-c"
           (format "trap '' HUP PIPE; \"$0\" \"$@\" >>%s 2>&1 </dev/null &%s"
                   (shell-quote-argument log)
                   (if pid-file (format " echo $! >%s" (shell-quote-argument pid-file)) ""))
           program args)))

(defvar w32-start-process-share-console)

(defun kiai-delete-process (process)
  "Delete PROCESS, as `delete-process' does, without ending this Emacs.
On MS-Windows, Emacs ends a program it started by closing the window
of the program's console, when it finds one.  A kernel is started with
no window, and the console that is found can be the kernel's own: the
kernel then ended with the program it meant to stop, without a word in
its log.  Bound to t, `w32-start-process-share-console' makes Emacs
end the program itself instead."
  (let ((w32-start-process-share-console t))
    (delete-process process)))

(defun kiai-prefer-utf-8 ()
  "On MS-Windows, read and write UTF-8 unless told otherwise.
Elsewhere the system's language already says UTF-8."
  (when (eq system-type 'windows-nt)
    (prefer-coding-system 'utf-8)))

;;;; The kernel

(defun kiai-socket-live-p (socket)
  "Non-nil if a kernel is listening on SOCKET."
  (and (file-exists-p socket)
       (condition-case nil
           (progn (delete-process (kiai-open-connection socket "kiai-probe" :noquery t))
                  t)
         (error nil))))

(defun kiai-kernel-command (root)
  "The command line that runs the kernel of ROOT."
  (list (kiai-emacs-program) "-Q" "--batch"
        "-L" (directory-file-name kiai-lisp-directory)
        "-l" "kiai-kernel"
        "--eval" (format "(kiai-kernel-serve %S)" root)))

(defun kiai-start-kernel (root)
  "Start the kernel of ROOT in the background, detached from this Emacs.
It keeps running when this Emacs exits; `kiai stop' or the board stops it."
  ;; The kernel speaks the editor's language (KIAI_LANG).
  (let ((process-environment (cons (format "KIAI_LANG=%s" (kiai-i18n-current)) process-environment))
        (command (kiai-kernel-command root)))
    (kiai-spawn-detached (car command) (cdr command) (kiai-log-file root))))

(defun kiai-ensure-kernel (dir &optional init timeout)
  "Return (ROOT . SOCKET) for the project at DIR, starting its kernel if needed.
INIT is as for `kiai-project-root'.  Wait up to TIMEOUT seconds (10)."
  (let* ((root (kiai-project-root dir init))
         (socket (kiai-socket-for root)))
    (unless (kiai-socket-live-p socket)
      (kiai-start-kernel root)
      (unless (with-timeout ((or timeout 10) nil)
                (while (not (kiai-socket-live-p socket)) (sleep-for 0.1))
                t)
        (error "kiAI: the kernel did not start; see %s" (abbreviate-file-name (kiai-log-file root)))))
    (cons root socket)))

(defun kiai-rpc (socket method &optional params timeout)
  "Call METHOD with PARAMS (a plist) on the kernel at SOCKET and return the result.
Blocks; for the command line and the MCP server.  Signals `error' with the
kernel's message when the call fails."
  (let* ((buf "") result err done
         (proc (condition-case e
                   (kiai-open-connection
                    socket "kiai-rpc" :noquery t
                    :coding 'utf-8-unix
                    :filter (lambda (_p s)
                              (setq buf (concat buf s))
                              (while (string-match "\n" buf)
                                (let ((line (substring buf 0 (match-beginning 0))))
                                  (setq buf (substring buf (match-end 0)))
                                  (unless (string-empty-p line)
                                    (let ((m (kiai-json-read line)))
                                      (when (equal (plist-get m :id) 1)
                                        (setq result (plist-get m :result)
                                              err (let ((e (plist-get m :error))) (and (consp e) e))
                                              done t))))))))
                 (file-error (error "kiAI: no kernel at %s (%s)" socket (error-message-string e))))))
    (unwind-protect
        (progn
          (process-send-string proc (concat (kiai-json-write (list :jsonrpc "2.0" :id 1 :method method
                                                                    :params (or params (make-hash-table))))
                                            "\n"))
          (with-timeout ((or timeout 600) (error "kiAI: %s timed out" method))
            (while (and (not done) (process-live-p proc))
              (accept-process-output proc 0.1)))
          (cond (err (error "%s" (plist-get err :message)))
                ((not done) (error "kiAI: the kernel closed the connection"))
                (t result)))
      (delete-process proc))))

(provide 'kiai-base)
;;; kiai-base.el ends here
