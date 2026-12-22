;;; kiai-doctor.el --- kiAI: check the setup  -*- lexical-binding: t; -*-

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

;; M-x kiai-doctor (C-c k d) lists what kiAI relies on and whether it is
;; there: Emacs, git, the kernel, each agent (with how to set up the
;; missing ones), and any error from starting up.  g checks again.

;;; Code:

(require 'kiai)
(require 'kiai-kernel)

(defvar kiai-user-init-file)
(defvar kiai-init-errors)

(define-derived-mode kiai-doctor-mode special-mode "kiAI-Doctor"
  "The result of `kiai-doctor'.  \\<kiai-doctor-mode-map>\\[revert-buffer] checks again."
  (setq-local revert-buffer-function (lambda (&rest _) (kiai-doctor)))
  (setq-local word-wrap-by-category t)
  (visual-line-mode 1))

(defun kiai-doctor--row (state label detail)
  "Insert a row: STATE is t (fine), nil (missing) or `info'."
  (insert "  "
          (pcase state
            ('info (propertize "·" 'face 'shadow))
            ('nil (propertize "✗" 'face 'error))
            (_ (propertize "✓" 'face 'success)))
          " " label
          (propertize " " 'display '(space :align-to 26))
          (or detail "") "\n"))

;;;###autoload
(defun kiai-doctor ()
  "Check what kiAI needs and show the result."
  (interactive)
  (let* ((buf (get-buffer-create "*kiAI Doctor*"))
         (root (kiai-git-toplevel default-directory))
         (config (kiai-kernel-load-config root))
         (git (with-temp-buffer
                (and (eq 0 (ignore-errors (call-process "git" nil t nil "--version")))
                     (string-trim (buffer-string))))))
    (with-current-buffer buf
      (kiai-doctor-mode)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert "\n  " (propertize (kiai-t "kiAI %s: checking the setup" kiai-version) 'face 'bold) "\n\n")

        (insert (propertize "  Emacs\n" 'face 'font-lock-keyword-face))
        (kiai-doctor--row (version<= "29.1" emacs-version) "GNU Emacs"
                           (format "%s%s" emacs-version
                                   (if (version<= "29.1" emacs-version) "" (kiai-t " (29.1 or later is needed)"))))
        (kiai-doctor--row 'info (kiai-t "Startup") (kiai-t "%s s" (emacs-init-time "%.2f")))
        (kiai-doctor--row 'info (kiai-t "kiAI's Lisp") (abbreviate-file-name kiai-lisp-directory))

        (insert (propertize (concat "\n  " (kiai-t "Kernel and agents") "\n") 'face 'font-lock-keyword-face))
        (kiai-doctor--row (and git t) "git" (or git (kiai-t "not found")))
        (kiai-doctor--row 'info (kiai-t "Kernel")
                           (kiai-t "%s runs kiai-kernel.el" (abbreviate-file-name (kiai-emacs-program))))
        (seq-doseq (a (kiai-kernel-agents-view (car config)))
          (let ((note (plist-get a :note)))
            (kiai-doctor--row (and (eq (plist-get a :available) t) (string-empty-p note))
                               (plist-get a :label)
                               (if (string-empty-p note) (kiai-t "ready") (kiai-t note)))))
        (when root
          (kiai-doctor--row 'info (kiai-t "This project")
                             (kiai-t (if (kiai-socket-live-p (kiai-socket-for root))
                                         "%s (its kernel is running)" "%s (its kernel is not running yet)")
                                     (abbreviate-file-name root))))
        (dolist (e (cdr config))
          (kiai-doctor--row nil (kiai-t "Settings") e))

        (insert (propertize (concat "\n  " (kiai-t "Other") "\n") 'face 'font-lock-keyword-face))
        (kiai-doctor--row (file-exists-p kiai-user-init-file) (kiai-t "Settings")
                           (abbreviate-file-name kiai-user-init-file))
        (if (bound-and-true-p kiai-init-errors)
            (dolist (e kiai-init-errors)
              (kiai-doctor--row nil (kiai-t "Errors at startup") e))
          (kiai-doctor--row t (kiai-t "Errors at startup") (kiai-t "none")))
        (goto-char (point-min))))
    (pop-to-buffer buf)))

(provide 'kiai-doctor)
;;; kiai-doctor.el ends here
