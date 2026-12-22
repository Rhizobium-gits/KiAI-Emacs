;;; kiai-editor-tests.el --- Tests for the kiAI distribution  -*- lexical-binding: t; -*-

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

;; Run: emacs -Q --batch -L . -L lisp -l test/kiai-editor-tests.el -f ert-run-tests-batch-and-exit
;;
;; kiAI Emacs promises to look and work like GNU Emacs: these check that
;; loading it adds C-c k and a Tools submenu, and changes nothing else.

;;; Code:

(require 'ert)
(require 'cl-lib)
(defvar kiai-user-directory (make-temp-file "kiai-test-home" t))
(defvar kiai-user-init-file (expand-file-name "init.el" kiai-user-directory))
(defvar kiai-distribution-directory)
(defvar kiai-state-directory)

(defun kiai-test--bindings (map &optional prefix depth)
  "Every key bound in MAP, as (KEY . DEFINITION), menus left out."
  (let (out)
    (map-keymap
     (lambda (ev def)
       (let ((key (vconcat prefix (vector ev))))
         (cond ((eq ev 'menu-bar) nil)
               ((and (keymapp def) (< (or depth 0) 4)
                     ;; Follow Emacs's own prefixes (C-c, C-x...), not kiAI's.
                     (not (and (symbolp def) (string-prefix-p "kiai" (symbol-name def)))))
                (setq out (nconc out (kiai-test--bindings def key (1+ (or depth 0))))))
               (t (push (cons key def) out)))))
     map)
    out))

(defconst kiai-test--global-before (kiai-test--bindings global-map)
  "The global keys of plain Emacs, taken before kiAI loads.")

(defun kiai-test--modes ()
  "Whether each global minor mode kiAI could have turned on is on."
  (mapcar (lambda (m) (and (boundp m) (symbol-value m)))
          '(delete-selection-mode electric-pair-mode global-display-line-numbers-mode fido-vertical-mode icomplete-mode repeat-mode which-key-mode savehist-mode recentf-mode global-auto-revert-mode tool-bar-mode menu-bar-mode)))

(defconst kiai-test--modes-before
  (kiai-test--modes)
  "Global minor modes of plain Emacs, taken before kiAI loads.")

(require 'kiai-editor)

(ert-deftest kiai-user-init-template ()
  (let ((kiai-user-init-file (expand-file-name "init.el" (make-temp-file "kiai-init" t))))
    (kiai-write-user-init)
    (with-temp-buffer
      (insert-file-contents kiai-user-init-file)
      (should (string-match-p "lexical-binding: t" (buffer-string)))
      (should (string-match-p ";; (kiai-setup-keys)" (buffer-string)))
      (should-not (string-match-p "kiai-theme" (buffer-string)))
      ;; Every example is commented out: the file changes nothing as written.
      (goto-char (point-min))
      (should-not (re-search-forward "^(" nil t)))))

(ert-deftest kiai-early-init-keeps-away-from-other-configs ()
  (let ((init-file-user "") (site-run-file "site-start")
        (user-emacs-directory "~/.emacs.d/")
        (default-frame-alist nil) (initial-frame-alist nil)
        (inhibit-startup-screen nil))
    (cl-letf (((symbol-function 'make-directory) #'ignore))
      (load (expand-file-name "../early-init.el" (file-name-directory (or load-file-name buffer-file-name
                                                                           (locate-library "kiai-editor"))))
            nil t))
    (should (null init-file-user))
    (should (string-suffix-p "/init" site-run-file))
    ;; State goes under the kiAI folder (a temporary one in this test).
    (should (equal user-emacs-directory kiai-state-directory))
    (should (string-prefix-p (expand-file-name kiai-user-directory) user-emacs-directory))
    ;; The frames are Emacs's own: no tool bar, font or size is changed,
    ;; and the startup screen is left alone.
    (should (null default-frame-alist))
    (should (null initial-frame-alist))
    (should-not inhibit-startup-screen)))

(ert-deftest kiai-adds-only-its-prefix-key ()
  (let* ((after (kiai-test--bindings global-map))
         (added (cl-set-difference after kiai-test--global-before :test #'equal))
         (removed (cl-set-difference kiai-test--global-before after :test #'equal)))
    (should (equal (mapcar (lambda (b) (cons (key-description (car b)) (cdr b))) added)
                   '(("C-c k" . kiai-command-map))))
    (should (null removed))
    ;; The Command-key chords stay Emacs's unless you ask for them.
    (should-not (eq (keymap-global-lookup "s-d") #'split-window-right))
    (should-not (eq (keymap-global-lookup "s-j") #'kiai-next-attention))))

(ert-deftest kiai-changes-no-global-mode ()
  (should (equal kiai-test--modes-before
                 (kiai-test--modes))))

(ert-deftest kiai-menu-is-under-tools ()
  (should (keymapp (lookup-key global-map [menu-bar tools kiAI])))
  (should-not (lookup-key global-map [menu-bar kiAI])))

(ert-deftest kiai-mode-line-says-only-the-state ()
  (cl-letf (((symbol-function 'kiai-attention-summary) (lambda (&rest _) "●1 ◉2")))
    (kiai--update-mode-line)
    (should (equal (substring-no-properties kiai--mode-line-string) " ●1 ◉2"))
    (should-not (string-search "気" kiai--mode-line-string))))

(ert-deftest kiai-command-map-has-editor-keys ()
  (should (eq (keymap-lookup kiai-command-map "k") #'kiai))
  (should (eq (keymap-lookup kiai-command-map "d") #'kiai-doctor))
  (should (eq (keymap-lookup kiai-command-map ",") #'kiai-open-user-init))
  (should (eq (keymap-lookup kiai-command-map "j") #'kiai-next-attention))
  (should (eq (keymap-lookup kiai-command-map "b") #'kiai-sidebar-toggle))
  (should (eq (keymap-lookup kiai-command-map "i") #'kiai-quick))
  (should (eq (keymap-global-lookup "C-c k") 'kiai-command-map)))

(provide 'kiai-editor-tests)
;;; kiai-editor-tests.el ends here
