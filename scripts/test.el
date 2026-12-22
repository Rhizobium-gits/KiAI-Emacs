;;; test.el --- Run kiAI's tests, each file in an Emacs of its own  -*- lexical-binding: t -*-

;; Copyright (C) 2026 Auralune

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

;; The same on every system, with nothing but Emacs:
;;
;;   emacs -Q --batch -l scripts/test.el              every file in emacs/test
;;   emacs -Q --batch -l scripts/test.el kernel local  only these
;;
;; Each file runs in an Emacs of its own, from emacs/, as its Run: line
;; says.  The exit status is 0 only if every test passed.

;;; Code:

(let* ((root (file-name-directory (directory-file-name (file-name-directory load-file-name))))
       (dir (expand-file-name "emacs" root))
       (emacs (expand-file-name invocation-name invocation-directory))
       (only command-line-args-left)
       (files (seq-filter (lambda (f)
                            (or (null only)
                                (member (replace-regexp-in-string
                                         "\\`kiai-?\\(.*?\\)-?tests\\.el\\'" "\\1" (file-name-nondirectory f))
                                        only)))
                          (directory-files (expand-file-name "test" dir) t "\\`kiai.*-tests\\.el\\'")))
       (failed nil))
  (setq command-line-args-left nil)
  (dolist (f files)
    (let ((default-directory (file-name-as-directory dir))
          (t0 (float-time)))
      (with-temp-buffer
        ;; As early-init.el does in kiAI Emacs.
        (let* ((code (call-process emacs nil t nil "-Q" "--batch" "-L" "." "-L" "lisp"
                                   "--eval" "(when (eq system-type 'windows-nt) (prefer-coding-system 'utf-8))"
                                   "-l" (concat "test/" (file-name-nondirectory f))
                                   "-f" "ert-run-tests-batch-and-exit"))
               (summary (save-excursion
                          (goto-char (point-max))
                          (and (re-search-backward "^Ran [0-9]+ tests?.*$" nil t) (match-string 0)))))
          (message "%-28s %s  (%.1f s)" (file-name-nondirectory f)
                   (or summary (format "exit %s" code)) (- (float-time) t0))
          (unless (eq code 0)
            (push f failed)
            (message "%s" (buffer-string)))))))
  (message "%d files, %d failed%s" (length files) (length failed)
           (if failed (concat ": " (mapconcat #'file-name-nondirectory (nreverse failed) " ")) ""))
  (kill-emacs (if failed 1 0)))

;;; test.el ends here
