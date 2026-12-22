;;; bench-kernel.el --- How long kiAI itself takes, with no AI  -*- lexical-binding: t -*-

;; Copyright (C) 2026 Auralune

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

;; From the top of the source:
;;
;;   emacs -Q --batch -L emacs -L emacs/lisp -l scripts/bench-kernel.el
;;
;; It makes a repository and a kiAI home of its own, starts a kernel there
;; with scripts/fake-agent.py as the agent, and measures the kernel, not an
;; AI.  The pretend agent takes 4.1 s to answer by itself; that is taken
;; away from the times of whole tasks.

;;; Code:

(require 'kiai-kernel)

(defconst bench-agent-seconds 4.1 "How long fake-agent.py takes to answer by itself.")

(defun bench-median (xs) (nth (/ (length xs) 2) (sort (copy-sequence xs) #'<)))
(defun bench-p90 (xs)
  (let ((s (sort (copy-sequence xs) #'<))) (nth (min (1- (length s)) (floor (* 0.9 (length s)))) s)))

(defun bench-finished-p (socket id)
  (member (plist-get (kiai-rpc socket "task.get" (list :id id)) :status) '("done" "failed")))

(let* ((top (file-name-directory (directory-file-name kiai-lisp-directory)))
       (agent (expand-file-name "scripts/fake-agent.py" top))
       (cli (expand-file-name (if (eq system-type 'windows-nt) "bin/kiai.cmd" "bin/kiai") top))
       (home (make-temp-file "kiai-bench-home-" t))
       (repo (make-temp-file "kiai-bench-repo-" t))
       (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
       (default-directory (file-name-as-directory repo)))
  (call-process "git" nil nil nil "init" "-q")
  (with-temp-file "README" (insert "bench\n"))
  (make-directory ".kiai")
  (with-temp-file ".kiai/config.eld"
    (insert (format "(:agents (:fake (:command \"python3\" :args (\"-u\" %S) :permissions \"allow\")))" agent)))
  (call-process "git" nil nil nil "add" "-A")
  (call-process "git" nil nil nil "-c" "user.name=bench" "-c" "user.email=bench@example.invalid"
                "commit" "-qm" "bench")
  (let* ((t0 (float-time))
         (socket (cdr (kiai-ensure-kernel repo)))
         (start (- (float-time) t0))
         calls cli-times first whole all)
    (unwind-protect
        (progn
          (dotimes (_ 200)
            (let ((a (float-time)))
              (kiai-rpc socket "claims.list")
              (push (* 1000 (- (float-time) a)) calls)))
          (dotimes (_ 7)
            (let ((a (float-time)))
              (call-process cli nil nil nil "status")
              (push (- (float-time) a) cli-times)))
          (dotimes (i 10)
            (let* ((a (float-time))
                   (id (plist-get (kiai-rpc socket "task.create"
                                            (list :prompt (format "write greeting %d" i) :agent "fake"))
                                  :id))
                   f)
              (while (not (bench-finished-p socket id))
                (unless f
                  (when (kiai-rpc socket "task.transcript" (list :id id))
                    (setq f (- (float-time) a))))
                (sleep-for 0.02))
              (push (* 1000 (or f (- (float-time) a))) first)
              (push (- (float-time) a bench-agent-seconds) whole)))
          (let* ((a (float-time))
                 (ids (mapcar (lambda (i)
                                (plist-get (kiai-rpc socket "task.create"
                                                     (list :prompt (format "write note %d" i) :agent "fake"))
                                           :id))
                              (number-sequence 1 8))))
            (while (seq-some (lambda (id) (not (bench-finished-p socket id))) ids)
              (sleep-for 0.05))
            (setq all (- (float-time) a))))
      (kiai-rpc socket "shutdown"))
    (princ (format "load average %.1f on %d cores
a kernel starts:                     %.2f s
a call to the kernel, from Emacs:    %.1f ms (median of 200; 90%% within %.1f ms)
`kiai status', from a terminal:      %.2f s (median of 7)
task made to its first event:        %.0f ms (median of 10)
task made to done, less the agent:   %.2f s (median of 10)
8 tasks made at once, to all done:   %.1f s
"
                   (car (load-average t)) (num-processors) start
                   (bench-median calls) (bench-p90 calls) (bench-median cli-times)
                   (bench-median first) (bench-median whole) all))))

;;; bench-kernel.el ends here
