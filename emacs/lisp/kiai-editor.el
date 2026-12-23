;;; kiai-editor.el --- kiAI Emacs: agents in the editor, the prefix key and settings  -*- lexical-binding: t; -*-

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

;; Ties kiai.el (agents, worktrees, project memory) and kiai-flow.el (the
;; sidebar, the jump to what needs you, the quick window) into the editor,
;; without changing anything Emacs does by itself:
;;
;; - C-c k is the kiAI prefix (C-c k k board, C-c k t new task, C-c k a ask
;;   about the region, C-c k j what needs you...), and the Tools menu has a
;;   kiAI submenu.  No other key is bound.
;; - Opening a file in a project that has a .kiai folder connects to its
;;   kernel in the background, so the mode line shows running tasks and
;;   questions waiting for you (`kiai-auto-connect').
;; - ~/.kiai/init.el, your settings, is written on first start;
;;   M-x kiai-open-user-init opens it.

;;; Code:

(require 'kiai)

(defvar kiai-user-init-file)
(defvar kiai-user-directory)
(declare-function kiai-doctor "kiai-doctor")

(defgroup kiai-editor nil
  "kiAI as an editor."
  :group 'kiai
  :prefix "kiai-")

(defcustom kiai-auto-connect t
  "Connect to a project's kernel when you open a file in it.
Only projects that already have a .kiai folder; nothing is asked."
  :type 'boolean)

;;;; The prefix key and the menu

(keymap-global-set "C-c k" 'kiai-command-map)
(keymap-set kiai-command-map "," #'kiai-open-user-init)
(keymap-set kiai-command-map "d" #'kiai-doctor)
(autoload 'kiai-local-stop "kiai-local" "Stop the local model's server now." t)

(defconst kiai-menu-items
  '(("What needs you next" kiai-next-attention "Questions waiting for you, then finished tasks you have not seen")
    ("Sidebar" kiai-sidebar-toggle "The agents of every connected project")
    ("Quick question" kiai-quick "Ask about where you are, in a window from the top")
    ("Go to a task..." kiai-goto)
    "---"
    ("Board" kiai "The tasks and questions of this project")
    ("Agent shell" kiai-shell "One short line per action: a task for an agent, an issue for the autopilot, a search")
    ("New task..." kiai-new-task)
    ("Ask about the selection..." kiai-ask)
    ("Plan..." kiai-plan)
    ("Compare agents..." kiai-compare)
    ("Autopilot..." kiai-autopilot "Take a goal to a merged pull request: issue, work, checks, review, merge")
    ("Review Pull Request..." kiai-review-pull-request "Have an agent review a pull request and comment on it")
    ("Answer a question" kiai-answer)
    "---"
    ("Memory" kiai-memory)
    ("Search memory..." kiai-memory-search)
    ("Record in memory..." kiai-memory-record)
    ("Search my notes..." kiai-brain-search "Search your own notes (Obsidian or another folder), read only")
    "---"
    ("Extensions folder" kiai-extensions)
    ("Check the setup" kiai-doctor)
    ("Open my settings" kiai-open-user-init))
  "The items of the kiAI menu: (NAME COMMAND [HELP]) in English, or \"---\".")

(defvar kiai-menu-map nil "The kiAI submenu of the Tools menu.")

(defun kiai-editor--build-menu ()
  "Build the kiAI menu in the current language and put it under Tools."
  (setq kiai-menu-map
        (easy-menu-create-menu
         "kiAI"
         (mapcar (lambda (item)
                   (if (stringp item) item
                     (vconcat (list (kiai-t (nth 0 item)) (nth 1 item))
                              (and (nth 2 item) (list :help (kiai-t (nth 2 item)))))))
                 kiai-menu-items)))
  (easy-menu-add-item global-map '("menu-bar" "tools") kiai-menu-map "games"))

(kiai-editor--build-menu)
(add-hook 'kiai-language-change-hook #'kiai-editor--build-menu)
;; Again once your init file has run, in case it set `kiai-language' with setq.
(add-hook 'after-init-hook #'kiai-editor--build-menu)

;;;; Connecting by itself

(defvar kiai--auto-seen nil "Project roots `kiai-auto-connect' has looked at.")

(defun kiai--auto-connect ()
  "Connect in the background if this buffer's project uses kiAI."
  (when-let* ((kiai-auto-connect)
              (pr (project-current))
              (root (expand-file-name (project-root pr))))
    (unless (or (member root kiai--auto-seen)
                ;; An agent's worktree is part of its task, not a project.
                (string-match-p "/\\.kiai/workspaces/" root))
      (push root kiai--auto-seen)
      (when (file-directory-p (expand-file-name ".kiai" root))
        (run-with-idle-timer
         0.3 nil
         (lambda ()
           (condition-case err
               (kiai-connect root t)
             (error (message "kiAI: %s" (error-message-string err))))))))))

(add-hook 'find-file-hook #'kiai--auto-connect)
(add-hook 'dired-mode-hook #'kiai--auto-connect)

;;;; Your settings

(defconst kiai--user-init-template
  ";;; init.el --- my kiAI Emacs settings  -*- lexical-binding: t; -*-

;; kiAI Emacs reads this file every time it starts, after its own setup.  It is
;; ordinary Emacs Lisp: what you would put in ~/.emacs works here, and kiAI
;; Emacs starts out exactly like GNU Emacs.  Remove the \";; \" in front of a
;; line to use it.  C-h v explains a variable; M-x kiai-doctor checks your setup.

;;; Agents (C-c k is the kiAI prefix; C-c k C-h lists its keys)
;; (setopt kiai-language 'ja)          ; en (the default) ja zh ko es fr de, or auto
;; (setq kiai-auto-connect nil)        ; connect only when you open the board (C-c k k)
;; (setq kiai-notify t)                ; notify even while Emacs is in front (nil: never)
;; (setq kiai-sidebar-side 'right)     ; the sidebar on the right
;; (kiai-setup-keys)                   ; also bind Command-key chords (s-j, s-b, s-i ...)

;;; Packages (GNU ELPA and NonGNU ELPA; M-x list-packages)
;; (add-to-list 'package-archives '(\"melpa\" . \"https://melpa.org/packages/\") t)
"
  "What a new ~/.kiai/init.el contains.")

(defun kiai-write-user-init ()
  "Write `kiai-user-init-file' with commented examples."
  (make-directory (file-name-directory kiai-user-init-file) t)
  (with-temp-file kiai-user-init-file
    (insert kiai--user-init-template)))

(defun kiai-open-user-init ()
  "Open your kiAI settings, ~/.kiai/init.el."
  (interactive)
  (unless (file-exists-p kiai-user-init-file)
    (kiai-write-user-init))
  (find-file kiai-user-init-file))

(provide 'kiai-editor)
;;; kiai-editor.el ends here
