;;; init.el --- kiAI Emacs: GNU Emacs for working with AI agents  -*- lexical-binding: t; -*-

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

;; early-init.el arranges for this file to load where Emacs would load its
;; site start file, before it would look for ~/.emacs (which kiAI skips).
;; The order is:
;;
;;   1. the site start file of this Emacs build, if it has one
;;   2. kiAI (kiai-editor: agents, C-c k, the Tools menu; kiai-doctor)
;;   3. ~/.kiai/custom.el and ~/.kiai/init.el, your settings
;;
;; Nothing here changes how Emacs looks or behaves.  A module that fails to
;; load is reported as a warning; the rest still load.  Start with
;; --debug-init to get a backtrace instead.

;;; Code:

(defvar kiai-distribution-directory)
(defvar kiai-user-directory)
(declare-function kiai-write-user-init "kiai-editor")

(load "site-start" t t)

(add-to-list 'load-path kiai-distribution-directory)
(add-to-list 'load-path (expand-file-name "lisp" kiai-distribution-directory))

(defvar kiai-modules '(kiai-editor kiai-doctor)
  "kiAI's modules, loaded in this order.")

(defvar kiai-user-init-file (expand-file-name "init.el" kiai-user-directory)
  "Your kiAI settings: ordinary Emacs Lisp, read after kiAI's own.")

(defvar kiai-init-errors nil
  "Errors met while starting, newest first (M-x kiai-doctor lists them).")

(defun kiai--try (what thunk)
  "Call THUNK; if it signals, show a warning naming WHAT and go on."
  (condition-case-unless-debug err
      (funcall thunk)
    (error
     (let ((msg (format "%s: %s" what (error-message-string err))))
       (push msg kiai-init-errors)
       (display-warning 'kiai msg :error)))))

(dolist (module kiai-modules)
  (kiai--try module (lambda () (require module))))

(setq custom-file (expand-file-name "custom.el" kiai-user-directory))
(kiai--try custom-file (lambda () (load custom-file t t)))

(unless (file-exists-p kiai-user-init-file)
  (kiai--try kiai-user-init-file #'kiai-write-user-init))
(kiai--try kiai-user-init-file (lambda () (load kiai-user-init-file t t)))
(setq user-init-file kiai-user-init-file)

;;; init.el ends here
