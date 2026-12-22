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
        (insert "\n  " (propertize (format "kiAI %s の点検" kiai-version) 'face 'bold) "\n\n")

        (insert (propertize "  Emacs\n" 'face 'font-lock-keyword-face))
        (kiai-doctor--row (version<= "29.1" emacs-version) "GNU Emacs"
                           (format "%s%s" emacs-version
                                   (if (version<= "29.1" emacs-version) "" "（29.1 以上が要ります）")))
        (kiai-doctor--row 'info "起動" (format "%s 秒" (emacs-init-time "%.2f")))
        (kiai-doctor--row 'info "kiAI の Lisp" (abbreviate-file-name kiai-lisp-directory))

        (insert (propertize "\n  カーネルとエージェント\n" 'face 'font-lock-keyword-face))
        (kiai-doctor--row (and git t) "git" (or git "見つかりません"))
        (kiai-doctor--row 'info "カーネル"
                           (format "%s で kiai-kernel.el を動かします" (abbreviate-file-name (kiai-emacs-program))))
        (seq-doseq (a (kiai-kernel-agents-view (car config)))
          (let ((note (plist-get a :note)))
            (kiai-doctor--row (and (eq (plist-get a :available) t) (string-empty-p note))
                               (plist-get a :label)
                               (if (string-empty-p note) "使えます" note))))
        (when root
          (kiai-doctor--row 'info "このプロジェクト"
                             (format "%s（カーネル%s）" (abbreviate-file-name root)
                                     (if (kiai-socket-live-p (kiai-socket-for root))
                                         "は動いています" "はまだ起動していません"))))
        (dolist (e (cdr config))
          (kiai-doctor--row nil "設定" e))

        (insert (propertize "\n  そのほか\n" 'face 'font-lock-keyword-face))
        (kiai-doctor--row (file-exists-p kiai-user-init-file) "設定"
                           (abbreviate-file-name kiai-user-init-file))
        (if (bound-and-true-p kiai-init-errors)
            (dolist (e kiai-init-errors)
              (kiai-doctor--row nil "起動時のエラー" e))
          (kiai-doctor--row t "起動時のエラー" "ありません"))
        (goto-char (point-min))))
    (pop-to-buffer buf)))

(provide 'kiai-doctor)
;;; kiai-doctor.el ends here
