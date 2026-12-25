;;; kiai-i18n-tests.el --- Tests for kiai-i18n.el and its catalogs  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -L emacs/lisp -l emacs/test/kiai-i18n-tests.el -f ert-run-tests-batch-and-exit

;;; Code:

(require 'ert)
(require 'kiai-i18n)
(require 'kiai)
(require 'kiai-kernel)
(require 'kiai-editor)

(defconst kiai-i18n-tests--sources
  '("kiai.el" "kiai-flow.el" "kiai-kernel.el" "kiai-local.el" "kiai-team.el" "kiai-autopilot.el" "kiai-review.el" "kiai-journal.el" "kiai-base.el" "kiai-cli.el" "kiai-mcp.el"
    "kiai-brain.el" "kiai-shell.el" "kiai-lesson.el"
    "lisp/kiai-doctor.el" "lisp/kiai-editor.el")
  "The files whose texts go through `kiai-t'.")

(defun kiai-i18n-tests--walk (form acc)
  "Push onto (car ACC) every literal text FORM gives to `kiai-t'."
  (cond ((and (consp form) (eq (car form) 'kiai-t))
         (let ((arg (car-safe (cdr form))))
           (cond ((stringp arg) (push arg (car acc)))
                 ((eq (car-safe arg) 'if)
                  (dolist (x (cddr arg)) (when (stringp x) (push x (car acc)))))))
         (kiai-i18n-tests--walk (cddr form) acc))
        ((consp form)
         (while (consp form) (kiai-i18n-tests--walk (pop form) acc))
         (when form (kiai-i18n-tests--walk form acc)))
        ((vectorp form) (mapc (lambda (x) (kiai-i18n-tests--walk x acc)) form))))

(defun kiai-i18n-tests--keys ()
  "Every text kiAI translates: the literal ones and those kept in data."
  (let ((acc (list nil))
        (dir (file-name-directory (locate-library "kiai-i18n.el"))))
    (dolist (f kiai-i18n-tests--sources)
      (with-temp-buffer
        (insert-file-contents (expand-file-name f dir))
        (condition-case nil
            (while t (kiai-i18n-tests--walk (read (current-buffer)) acc))
          (end-of-file nil))))
    (delete-dups
     (append (car acc)
             (mapcar #'cdr kiai--state-labels)
             (apply #'append (mapcar (lambda (i) (and (consp i) (delq nil (list (nth 0 i) (nth 2 i)))))
                                     kiai-menu-items))
             ;; The groups and labels of `kiai-dispatch'.
             (apply #'append (mapcar (lambda (g) (cons (car g) (mapcar #'cadr (cdr g))))
                                     kiai-dispatch-groups))
             (let ((agents (plist-get (kiai-kernel-default-config) :agents)) r)
               (while agents
                 (push (plist-get (cadr agents) :setup) r)
                 (setq agents (cddr agents)))
               (delq nil r))
             (list kiai-kernel--ext-sample kiai-kernel--config-template)))))

(defun kiai-i18n-tests--specs (s)
  "The format specs of S (%s, %d, %1$s...), as conversion letters."
  (let (r (i 0))
    (while (string-match "%\\(?:[0-9]+\\$\\)?[-+ #0]*[0-9]*\\(?:\\.[0-9]+\\)?\\([a-zA-Z%]\\)" s i)
      (push (match-string 1 s) r)
      (setq i (match-end 0)))
    (nreverse r)))

(defun kiai-i18n-tests--commands (s)
  "The \\[command] sequences of S, sorted."
  (let (r (i 0))
    (while (string-match "\\\\\\[[^]]+\\]" s i)
      (push (match-string 0 s) r)
      (setq i (match-end 0)))
    (sort r #'string<)))

(ert-deftest kiai-i18n-english-by-default ()
  (let ((kiai-language 'en))
    (should (equal (kiai-t "%s finished" "claude") "claude finished"))
    (should (equal (kiai-t "No such text, kept as is") "No such text, kept as is"))))

(ert-deftest kiai-i18n-japanese ()
  (let ((kiai-language 'ja))
    (should (equal (kiai-t "%s finished" "claude") "claude が終わりました"))
    (should (equal (kiai-state-label 'blocked) "あなた待ち"))
    (should (equal (kiai-t "No such text, kept as is") "No such text, kept as is"))))

(ert-deftest kiai-i18n-auto-follows-language-environment ()
  (let ((kiai-language 'auto))
    (let ((current-language-environment "Japanese")) (should (eq (kiai-i18n-current) 'ja)))
    (let ((current-language-environment "UTF-8")) (should (eq (kiai-i18n-current) 'en)))))

(ert-deftest kiai-i18n-names-of-languages ()
  (should (eq (kiai-i18n--from-name "ja_JP.UTF-8") 'ja))
  (should (eq (kiai-i18n--from-name "German") 'de))
  (should (eq (kiai-i18n--from-name "") nil))
  (should (eq (kiai-i18n--from-name "tlh") nil)))

(ert-deftest kiai-i18n-every-text-is-in-every-catalog ()
  "Each catalog translates every text, and only those, keeping the
format specs and \\[command] sequences."
  (let ((keys (kiai-i18n-tests--keys)))
    (should (> (length keys) 100))
    (dolist (lang (mapcar #'car (cdr kiai-i18n-languages)))
      (let ((catalog (kiai-i18n-catalog lang))
            problems)
        (should (hash-table-p catalog))
        (dolist (k keys)
          (let ((tr (gethash k catalog)))
            (cond ((null tr) (push (list 'missing k) problems))
                  ((not (equal (if (string-search "$" tr)
                                   (sort (kiai-i18n-tests--specs tr) #'string<)
                                 (kiai-i18n-tests--specs tr))
                               (if (string-search "$" tr)
                                   (sort (kiai-i18n-tests--specs k) #'string<)
                                 (kiai-i18n-tests--specs k))))
                   (push (list 'specs k tr) problems))
                  ((not (equal (kiai-i18n-tests--commands k) (kiai-i18n-tests--commands tr)))
                   (push (list 'commands k tr) problems)))))
        (maphash (lambda (k _) (unless (member k keys) (push (list 'unused k) problems))) catalog)
        (should (equal (list lang nil) (list lang (nreverse problems))))))))

(ert-deftest kiai-i18n-missing-catalog-falls-back-to-english ()
  (let ((kiai-i18n-languages (cons '(xx . "Test") kiai-i18n-languages))
        (kiai-language 'xx))
    (should (equal (kiai-t "%s finished" "a") "a finished"))
    (should (hash-table-p (gethash 'xx kiai-i18n--catalogs)))
    (remhash 'xx kiai-i18n--catalogs)))

(ert-deftest kiai-i18n-kernel-takes-the-language-from-config-or-env ()
  (let* ((root (make-temp-file "kiai-i18n" t))
         (kiai-kernel-root root)
         (kiai-language 'en)
         (process-environment (append (list "KIAI_LANG=ja_JP.UTF-8" (concat "KIAI_HOME=" root))
                                      process-environment)))
    (unwind-protect
        (progn
          (kiai-kernel-reload-config)
          (should (eq kiai-language 'ja))
          (make-directory (expand-file-name ".kiai" root))
          (with-temp-file (expand-file-name ".kiai/config.eld" root) (insert "(:language fr)"))
          (kiai-kernel-reload-config)
          (should (eq kiai-language 'fr)))
      (delete-directory root t))))

(provide 'kiai-i18n-tests)
;;; kiai-i18n-tests.el ends here
