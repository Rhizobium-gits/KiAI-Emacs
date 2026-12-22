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
(require 'subr-x)
(require 'kiai-i18n)

(defconst kiai-version "0.5.0"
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

(defun kiai-json-read (string)
  "Parse STRING: objects become plists and arrays vectors; null and false nil."
  (json-parse-string string :object-type 'plist :array-type 'array
                     :null-object nil :false-object nil))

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

;;;; The kernel

(defun kiai-socket-live-p (socket)
  "Non-nil if a kernel is listening on SOCKET."
  (and (file-exists-p socket)
       (condition-case nil
           (progn (delete-process (make-network-process
                                   :name "kiai-probe" :family 'local :service socket
                                   :noquery t))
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
  (let ((log (kiai-log-file root)))
    (make-directory (file-name-directory log) t)
    ;; nohup: it outlives the terminal; &: sh returns at once, and the
    ;; kernel is left in a process group of its own.  SIGPIPE is ignored:
    ;; a batch Emacs would die of it when a client hangs up while the
    ;; kernel writes to it, instead of getting an error it can handle.
    ;; The kernel speaks the editor's language (KIAI_LANG).
    (let ((process-environment (cons (format "KIAI_LANG=%s" (kiai-i18n-current)) process-environment)))
     (apply #'call-process "/bin/sh" nil nil nil "-c"
           (format "trap '' PIPE; nohup \"$0\" \"$@\" >>%s 2>&1 </dev/null &" (shell-quote-argument log))
           (kiai-kernel-command root)))))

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
                   (make-network-process
                    :name "kiai-rpc" :family 'local :service socket :noquery t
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
                                              err (plist-get m :error)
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
