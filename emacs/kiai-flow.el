;;; kiai-flow.el --- kiAI: the sidebar, what needs you, the quick window  -*- lexical-binding: t; -*-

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

;; The flow of work with several agents, after herdr and Ghostty:
;;
;; - The sidebar (`kiai-sidebar-toggle', C-c k b): every connected project and
;;   its tasks with their state mark, most urgent first, the way herdr
;;   lists its workspaces and agents.  It follows the agents by itself.
;;
;;       ●  waits for you     ◐  working     ◌  queued
;;       ◉  done, unseen      ✕  failed, unseen     ○  nothing to do
;;
;; - `kiai-next-attention' (C-c k j): go to what needs you next.  A
;;   question is shown with its task and asked at once; a finished task
;;   is opened, which marks it seen.  Repeat with j.
;;
;; - `kiai-goto' (C-c k g): pick any task of any project, by state.
;;
;; - `kiai-quick' (C-c k i): like Ghostty's quick terminal, a window
;;   drops down from the top with a question about where you are (file,
;;   line, region, errors are filled in), then shows the agent's answer.
;;   The same key puts it away and brings it back.
;;
;; - `kiai-setup-keys': Command-key chords for the above (s-j, s-b, s-i)
;;   and for windows, after Ghostty.  Nothing calls it: Emacs keeps its own
;;   keys unless you call it in your settings.

;;; Code:

(require 'kiai)
(require 'seq)

(defgroup kiai-flow nil
  "The sidebar, the jump to what needs you, and the quick window."
  :group 'kiai
  :prefix "kiai-")

;;;; Helpers

(defun kiai--main-window ()
  "The window to show a task in: the last used window that is not a side
window or the minibuffer."
  (or (seq-find (lambda (w) (not (window-parameter w 'window-side)))
                (cons (selected-window)
                      (sort (window-list nil 'nomini)
                            (lambda (a b) (> (window-use-time a) (window-use-time b))))))
      (selected-window)))

(defun kiai--show-in-main (conn id)
  "Show task ID of CONN in the main window and select it."
  (select-window (kiai--main-window))
  (let ((kiai--hook-root (kiai--conn-root conn)))
    (kiai-show-task id)))

;;;; What needs you

(defvar-keymap kiai-attention-repeat-map
  :doc "Repeat `kiai-next-attention' with j."
  :repeat t
  "j" #'kiai-next-attention)

;;;###autoload
(defun kiai-next-attention ()
  "Go to what needs you next, across every connected project.
First a question an agent waits on: its task is shown and the question
asked.  Then a failed task, then a finished one you have not seen, each
oldest first; opening it marks it seen."
  (interactive)
  (let ((items (kiai-attention)))
    (if (null items)
        (let ((working (plist-get (kiai-attention-counts) :working)))
          (message "%s" (kiai-t "kiAI: nothing is waiting for you%s"
                                (if (> working 0) (kiai-t " (%d working)" working) ""))))
      (pcase-let ((`(,state ,conn ,task ,perm) (car items)))
        (kiai--show-in-main conn (plist-get task :id))
        (let ((left (1- (length items))))
          (if (eq state 'blocked)
              (let ((kiai--hook-root (kiai--conn-root conn)))
                (kiai-answer (plist-get perm :id)))
            (message "%s" (kiai-t (if (eq state 'failed) "kiAI: %s %s failed%s" "kiAI: %s %s finished%s")
                                  (plist-get task :id) (plist-get task :agent)
                                  (if (> left 0) (kiai-t "  %d more (j for the next)" left) "")))))))))

;;;###autoload
(defun kiai-goto ()
  "Open any task of any connected project, chosen by its state and title."
  (interactive)
  (let* ((rank '((blocked . 0) (failed . 1) (unseen . 2) (working . 3) (queued . 4) (idle . 5)))
         (rows nil))
    (dolist (c kiai--conns)
      (let ((conn (cdr c)))
        (dolist (x (kiai--conn-tasks conn))
          (let ((st (kiai-task-state conn x)))
            (push (list (format "%s %s  %-7s %-12s %s"
                                (kiai--state-glyph st) (plist-get x :id) (plist-get x :agent)
                                (truncate-string-to-width (kiai--conn-name conn) 12 nil nil "…")
                                (plist-get x :title))
                        (cdr (assq st rank)) (or (plist-get x :created) "") conn (plist-get x :id))
                  rows)))))
    (unless rows (user-error "%s" (kiai-t "kiAI: no tasks (not connected to any project)")))
    (setq rows (sort rows (lambda (a b) (if (= (nth 1 a) (nth 1 b)) (string> (nth 2 a) (nth 2 b))
                                          (< (nth 1 a) (nth 1 b))))))
    (let* ((table (lambda (s pred action)
                    (if (eq action 'metadata)
                        '(metadata (display-sort-function . identity) (category . kiai-task))
                      (complete-with-action action (mapcar #'car rows) s pred))))
           (row (assoc (completing-read (kiai-t "Task: ") table nil t) rows)))
      (kiai--show-in-main (nth 3 row) (nth 4 row)))))

;;;; Sidebar

(defcustom kiai-sidebar-side 'left
  "Which side of the frame the sidebar is on."
  :type '(choice (const left) (const right)))

(defcustom kiai-sidebar-width 36
  "Width of the sidebar in columns."
  :type 'natnum)

(defcustom kiai-sidebar-idle-tasks 4
  "How many finished, seen tasks each project lists (the newest)."
  :type 'natnum)

(defcustom kiai-sidebar-other-projects t
  "List projects kiAI has worked in but is not connected to (RET connects)."
  :type 'boolean)

(defvar kiai-sidebar-buffer-name "*kiai-sidebar*")

(defvar-keymap kiai-sidebar-mode-map
  :doc "Keys of the kiAI sidebar."
  :parent special-mode-map
  "RET" #'kiai-sidebar-visit
  "<mouse-1>" #'kiai-sidebar-click
  "n" #'kiai-sidebar-next
  "p" #'kiai-sidebar-previous
  "TAB" #'kiai-sidebar-next
  "<backtab>" #'kiai-sidebar-previous
  "j" #'kiai-next-attention
  "i" #'kiai-quick
  "t" #'kiai-sidebar-new-task
  "k" #'kiai-sidebar-board
  "y" #'kiai-sidebar-answer
  "=" #'kiai-sidebar-diff
  "g" #'kiai-sidebar-refresh
  "q" #'kiai-sidebar-hide)

(define-derived-mode kiai-sidebar-mode special-mode "kiAI-Sidebar"
  "The kiAI sidebar: every connected project and its tasks.

\\{kiai-sidebar-mode-map}"
  (setq-local truncate-lines t)
  (setq-local revert-buffer-function (lambda (&rest _) (kiai-sidebar--render))))

(defun kiai-sidebar--window ()
  (when-let* ((buf (get-buffer kiai-sidebar-buffer-name)))
    (get-buffer-window buf)))

(defun kiai-sidebar--rank (state)
  (pcase state ('blocked 0) ('working 1) ('queued 2) ('failed 3) ('unseen 4) (_ 5)))

(defun kiai-sidebar--line (props &rest parts)
  "Insert PARTS as one line carrying the text properties PROPS."
  (let ((start (point)))
    (apply #'insert parts)
    (insert "\n")
    (add-text-properties start (point) (append props '(mouse-face highlight)))))

(defun kiai-sidebar--project-mark (conn)
  "The state of CONN as a whole: the most urgent state of its tasks."
  (let ((best 'idle))
    (dolist (x (kiai--conn-tasks conn))
      (let ((st (kiai-task-state conn x)))
        (when (< (kiai-sidebar--rank st) (kiai-sidebar--rank best)) (setq best st))))
    best))

(defun kiai-sidebar--other-projects ()
  "Project roots kiAI has worked in, minus the connected ones."
  (let ((dir (expand-file-name "workspaces" (or (bound-and-true-p kiai-user-directory) "~/.kiai/")))
        out)
    (when (file-directory-p dir)
      (dolist (d (directory-files dir t "\\`[^.]"))
        (let ((f (expand-file-name "workspace" d)))
          (when (file-readable-p f)
            (let ((root (kiai--normalize (with-temp-buffer
                                                     (let ((coding-system-for-read 'utf-8-unix))
                                                       (insert-file-contents f))
                                                     (string-trim (buffer-string))))))
              (when (and (file-directory-p root) (not (assoc root kiai--conns)))
                (push root out)))))))
    (sort out #'string<)))

(defun kiai-sidebar--render ()
  (let* ((inhibit-read-only t)
         (win (get-buffer-window (current-buffer)))
         (width (if win (window-body-width win) kiai-sidebar-width))
         (item (get-text-property (point) 'kiai-sidebar-item))
         (line (line-number-at-pos)))
    (erase-buffer)
    (insert "\n")
    (if (null kiai--conns)
        (insert (propertize (kiai-t " No project is\n connected.\n\n") 'face 'kiai-label)
                (propertize (substitute-command-keys
                             (kiai-t " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"))
                            'face 'kiai-label))
      (dolist (c (reverse kiai--conns))
        (let* ((conn (cdr c))
               (tasks (kiai--conn-tasks conn))
               (sorted (sort (mapcar (lambda (x) (cons (kiai-task-state conn x) x)) tasks)
                             (lambda (a b)
                               (let ((ra (kiai-sidebar--rank (car a))) (rb (kiai-sidebar--rank (car b))))
                                 (if (= ra rb)
                                     (string> (or (plist-get (cdr a) :created) "") (or (plist-get (cdr b) :created) ""))
                                   (< ra rb))))))
               (idle 0))
          (kiai-sidebar--line
           (list 'kiai-sidebar-item (cons 'project (kiai--conn-root conn)) 'kiai-root (kiai--conn-root conn))
           " " (kiai--state-glyph (kiai-sidebar--project-mark conn)) " "
           (propertize (kiai--conn-name conn) 'face 'bold) " "
           (propertize (or (kiai--conn-branch conn) "") 'face 'kiai-branch))
          (dolist (sx sorted)
            (let* ((st (car sx)) (x (cdr sx)) (id (plist-get x :id)))
              (if (and (eq st 'idle) (>= idle kiai-sidebar-idle-tasks))
                  (cl-incf idle)
                (when (eq st 'idle) (cl-incf idle))
                (let* ((perm (cl-find id (kiai--conn-perms conn) :key (lambda (p) (plist-get p :task)) :test #'equal))
                       (text (if perm (plist-get perm :title) (plist-get x :title))))
                  (kiai-sidebar--line
                   (list 'kiai-sidebar-item (cons 'task id) 'kiai-root (kiai--conn-root conn)
                         'help-echo (format "%s  %s\n%s" id (kiai-state-label st) (plist-get x :title)))
                   "   " (kiai--state-glyph st) " "
                   (propertize id 'face 'kiai-id) " "
                   (kiai--agent (plist-get x :agent) 6) " "
                   (propertize (truncate-string-to-width (or text "") (max 6 (- width 20)) nil nil "…")
                               'face (if perm 'kiai-needs-you (if (eq st 'idle) 'kiai-label 'default))))))))
          (when (> idle kiai-sidebar-idle-tasks)
            (kiai-sidebar--line
             (list 'kiai-sidebar-item (cons 'project (kiai--conn-root conn)) 'kiai-root (kiai--conn-root conn))
             "     " (propertize (kiai-t "%d more (k for the board)" (- idle kiai-sidebar-idle-tasks)) 'face 'kiai-label)))
          (insert "\n"))))
    (when kiai-sidebar-other-projects
      (let ((others (kiai-sidebar--other-projects)))
        (when others
          (insert " " (propertize (kiai-t "Other projects") 'face 'kiai-label) "\n")
          (dolist (root others)
            (kiai-sidebar--line (list 'kiai-sidebar-item (cons 'connect root)
                                      'help-echo (concat (abbreviate-file-name root) "\n" (kiai-t "RET connects")))
                                "   " (propertize (file-name-nondirectory root) 'face 'kiai-label))))))
    (set-buffer-modified-p nil)
    (goto-char (point-min))
    (if (and item (text-property-any (point-min) (point-max) 'kiai-sidebar-item item))
        (goto-char (text-property-any (point-min) (point-max) 'kiai-sidebar-item item))
      (forward-line (1- line)))))

(defvar kiai-sidebar--timer nil)

(defun kiai-sidebar--refresh-soon (&rest _)
  "Redraw the sidebar shortly, if it is on screen."
  (when (and (kiai-sidebar--window) (not kiai-sidebar--timer))
    (setq kiai-sidebar--timer
          (run-at-time 0.1 nil
                       (lambda ()
                         (setq kiai-sidebar--timer nil)
                         (when-let* ((buf (get-buffer kiai-sidebar-buffer-name)))
                           (with-current-buffer buf
                             (let ((w (get-buffer-window buf)))
                               (if w (with-selected-window w (kiai-sidebar--render))
                                 (kiai-sidebar--render))))))))))

(add-hook 'kiai-refresh-functions #'kiai-sidebar--refresh-soon)
(add-hook 'kiai-connected-functions #'kiai-sidebar--refresh-soon)

;;;###autoload
(defun kiai-sidebar-show ()
  "Show the sidebar without moving to it."
  (interactive)
  (let ((buf (get-buffer-create kiai-sidebar-buffer-name)))
    (with-current-buffer buf
      (unless (derived-mode-p 'kiai-sidebar-mode) (kiai-sidebar-mode)))
    (let ((w (display-buffer-in-side-window
              buf `((side . ,kiai-sidebar-side) (slot . 0)
                    (window-width . ,kiai-sidebar-width)
                    (preserve-size . (t . nil))
                    (window-parameters . ((no-delete-other-windows . t)))))))
      (set-window-dedicated-p w t)
      (with-selected-window w (kiai-sidebar--render))
      w)))

(defun kiai-sidebar-hide ()
  "Put the sidebar away."
  (interactive)
  (when-let* ((w (kiai-sidebar--window))) (delete-window w)))

;;;###autoload
(defun kiai-sidebar-toggle ()
  "Show or hide the sidebar.  When it is shown, move to it."
  (interactive)
  (if (kiai-sidebar--window)
      (if (eq (selected-window) (kiai-sidebar--window))
          (kiai-sidebar-hide)
        (select-window (kiai-sidebar--window)))
    (select-window (kiai-sidebar-show))
    (goto-char (point-min))
    (kiai-sidebar-next)))

(defun kiai-sidebar-refresh ()
  "Redraw the sidebar."
  (interactive)
  (kiai-sidebar--render))

(defun kiai-sidebar-next (&optional n)
  "Move to the next line of the sidebar."
  (interactive "p")
  (dotimes (_ (or n 1))
    (forward-line 1)
    (while (and (not (eobp)) (not (get-text-property (point) 'kiai-sidebar-item)))
      (forward-line 1))))

(defun kiai-sidebar-previous (&optional n)
  "Move to the previous line of the sidebar."
  (interactive "p")
  (dotimes (_ (or n 1))
    (forward-line -1)
    (while (and (not (bobp)) (not (get-text-property (point) 'kiai-sidebar-item)))
      (forward-line -1))))

(defun kiai-sidebar--at ()
  (or (get-text-property (point) 'kiai-sidebar-item) (user-error "%s" (kiai-t "Nothing here"))))

(defun kiai-sidebar--conn ()
  (or (cdr (assoc (get-text-property (point) 'kiai-root) kiai--conns))
      (user-error "%s" (kiai-t "Not a connected project"))))

(defun kiai-sidebar-visit ()
  "Open the task at point, answer its question, or connect the project."
  (interactive)
  (pcase (kiai-sidebar--at)
    (`(task . ,id)
     (let* ((conn (kiai-sidebar--conn))
            (perm (cl-find id (kiai--conn-perms conn) :key (lambda (p) (plist-get p :task)) :test #'equal)))
       (kiai--show-in-main conn id)
       (when perm
         (let ((kiai--hook-root (kiai--conn-root conn)))
           (kiai-answer (plist-get perm :id))))))
    (`(project . ,root)
     (select-window (kiai--main-window))
     (kiai root))
    (`(connect . ,root)
     (message "%s" (kiai-t "kiAI: connecting to %s…" (file-name-nondirectory root)))
     (kiai-connect root t))))

(defun kiai-sidebar-click (event)
  "Visit what was clicked."
  (interactive "e")
  (mouse-set-point event)
  (kiai-sidebar-visit))

(defmacro kiai-sidebar--in-project (&rest body)
  "Run BODY with the sidebar line's project as the current one."
  `(let ((kiai--hook-root (kiai--conn-root (kiai-sidebar--conn))))
     (select-window (kiai--main-window))
     ,@body))

(defun kiai-sidebar-new-task ()
  "New task in the project at point."
  (interactive)
  (kiai-sidebar--in-project (kiai-new-task)))

(defun kiai-sidebar-board ()
  "The board of the project at point."
  (interactive)
  (let ((root (kiai--conn-root (kiai-sidebar--conn))))
    (select-window (kiai--main-window))
    (kiai root)))

(defun kiai-sidebar-answer ()
  "Answer the question of the task at point."
  (interactive)
  (pcase (kiai-sidebar--at)
    (`(task . ,id)
     (let* ((conn (kiai-sidebar--conn))
            (perm (cl-find id (kiai--conn-perms conn) :key (lambda (p) (plist-get p :task)) :test #'equal)))
       (unless perm (user-error "%s" (kiai-t "%s is not waiting for you" id)))
       (let ((kiai--hook-root (kiai--conn-root conn)))
         (kiai-answer (plist-get perm :id)))))
    (_ (user-error "%s" (kiai-t "Not a task")))))

(defun kiai-sidebar-diff ()
  "The changes of the task at point."
  (interactive)
  (pcase (kiai-sidebar--at)
    (`(task . ,id) (kiai-sidebar--in-project (kiai-diff id)))
    (_ (user-error "%s" (kiai-t "Not a task")))))

;;;; Quick window (after Ghostty's quick terminal)

(defcustom kiai-quick-height 0.38
  "Height of the quick window, as a fraction of the frame."
  :type 'number)

(defcustom kiai-quick-agent ""
  "Agent for quick questions; empty for the project's default."
  :type 'string)

(defvar kiai--quick-buffer nil "The buffer last shown in the quick window.")

(defun kiai--quick-window ()
  (seq-find (lambda (w) (buffer-local-value 'kiai--quick (window-buffer w)))
            (window-list nil 'nomini)))

(defun kiai--quick-display (buf)
  "Show BUF in the quick window at the top of the frame and select it."
  (with-current-buffer buf (setq kiai--quick t))
  (setq kiai--quick-buffer buf)
  (let ((w (display-buffer-in-side-window
            buf `((side . top) (slot . 0) (window-height . ,kiai-quick-height)
                  (preserve-size . (nil . t))
                  (window-parameters . ((no-delete-other-windows . t)))))))
    (select-window w)
    w))

(defun kiai--quick-show-task (conn id)
  "Show task ID of CONN in the quick window, following the agent."
  (let* ((kiai--hook-root (kiai--conn-root conn))
         (buf (save-window-excursion (kiai-show-task id))))
    (with-current-buffer buf
      (setq kiai--quick t)
      (goto-char (point-max)))
    (kiai--quick-display buf)))

(defun kiai--quick-reopen-p (buf)
  "Non-nil if BUF, the last quick buffer, is worth showing again:
an unsent question, or a task that is still going or not yet seen."
  (and (buffer-live-p buf)
       (with-current-buffer buf
         (cond ((derived-mode-p 'kiai-compose-mode) t)
               ((derived-mode-p 'kiai-task-mode)
                (when-let* ((conn (kiai--conn t)) (task (kiai--task conn kiai--task-id)))
                  (not (eq (kiai-task-state conn task) 'idle))))))))

;;;###autoload
(defun kiai-quick (&optional new)
  "Drop down a window to ask an agent about where you are.
Like Ghostty's quick terminal: the same key puts the window away and
brings it back.  The question starts with the context (file, line,
function, region, errors; see `kiai-context'); write above it and send
with \\<kiai-compose-mode-map>\\[kiai-compose-send].  The agent's answer then follows in the
same window.  With a prefix argument NEW, always start a new question."
  (interactive "P")
  (let ((w (kiai--quick-window)))
    (cond
     ((and w (not new)) (delete-window w))
     ((and (not new) (kiai--quick-reopen-p kiai--quick-buffer))
      (kiai--quick-display kiai--quick-buffer))
     (t
      (let* ((region (use-region-p))
             (beg (and region (region-beginning)))
             (end (and region (region-end)))
             (conn (kiai--conn))
             (context (kiai-context beg end (kiai--conn-root conn)))
             (kiai--compose-display-function #'kiai--quick-display))
        (deactivate-mark)
        (with-current-buffer
            (kiai--compose 'task (kiai-t "Quick question") `(("Agent" . ,kiai-quick-agent))
                           (if (string-empty-p context) "" (concat "\n\n" context)))
          (goto-char (point-min))
          (search-forward kiai--separator)
          (forward-line 1)))))))

;;;; Keys

(keymap-set kiai-command-map "j" #'kiai-next-attention)
(keymap-set kiai-command-map "b" #'kiai-sidebar-toggle)
(keymap-set kiai-command-map "i" #'kiai-quick)
(keymap-set kiai-command-map "g" #'kiai-goto)

(defcustom kiai-super-keys
  '(("s-j" . kiai-next-attention)
    ("s-b" . kiai-sidebar-toggle)
    ("s-i" . kiai-quick)
    ("s-d" . split-window-right)
    ("s-D" . split-window-below)
    ("s-[" . kiai-previous-window)
    ("s-]" . other-window)
    ("s-<return>" . toggle-frame-fullscreen))
  "Command-key chords that `kiai-setup-keys' binds.
After herdr (sidebar, next agent) and Ghostty (⌘D and ⌘⇧D split,
⌘[ and ⌘] move between windows, ⌘↩ full screen).  Of the Mac bindings
Emacs has, s-d (also C-r), s-D (also C-x d) and s-j (also C-x C-x) are
replaced."
  :type '(alist :key-type string :value-type function))

(defun kiai--key-for (command)
  "The shortest key for COMMAND: its Command-key chord if bound, else C-c k ..."
  (or (seq-some (lambda (kv) (and (eq (cdr kv) command)
                                  (eq (keymap-global-lookup (car kv)) command)
                                  (car kv)))
                kiai-super-keys)
      (substitute-command-keys (format "\\[%s]" command))))

(defun kiai-previous-window ()
  "Select the previous window (as Ghostty's goto_split:previous)."
  (interactive)
  (other-window -1))

;;;###autoload
(defun kiai-setup-keys ()
  "Bind `kiai-super-keys' globally."
  (interactive)
  (pcase-dolist (`(,key . ,cmd) kiai-super-keys)
    (keymap-global-set key cmd)))

(provide 'kiai-flow)
;;; kiai-flow.el ends here
