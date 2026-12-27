;;; kiai.el --- Agents, worktrees and project memory for Emacs  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Auralune

;; Author: Auralune
;; URL: https://github.com/Rhizobium-gits/KiAI-Emacs
;; Version: 0.6.0
;; Package-Requires: ((emacs "29.1"))
;; Keywords: tools, processes, convenience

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

;; kiAI Emacs lets a human and several AI agents (Claude, Codex, Gemini, any
;; agent that speaks the Agent Client Protocol) work on one project together,
;; from inside Emacs.
;;
;; The heavy lifting is done by the kiAI kernel, kiai-kernel.el running in a
;; batch Emacs of its own (one per project): it starts agents, gives every
;; task its own git worktree and branch, hands one task's result to the
;; next, compares agents on the same job, and keeps the project's memory
;; (decisions with their reasons, open issues, experiment results) as
;; Markdown files under .kiai/memory.  This file is the client: it talks to
;; the kernel over a Unix socket, so agents keep working while you edit, and
;; after you quit Emacs.
;;
;; Emacs is the whole user interface, and stays Emacs: everything is a buffer,
;; every action is a command you can find with M-x and rebind, input happens in
;; the minibuffer or in a compose buffer finished with C-c C-c, state shows in
;; the mode line, and you extend it in Emacs Lisp.  Agents can propose
;; extensions too; they are shown to you and only load if you accept.
;;
;; Start with M-x kiai in a git repository.  Bind the command map if you like:
;;
;;   (keymap-global-set "C-c k" 'kiai-command-map)
;;
;; then C-c k k opens the board, C-c k t a new task, C-c k a asks about the
;; region, C-c k p plans, C-c k c compares, C-c k m browses memory.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'project)
(require 'kiai-base)
(require 'tabulated-list)
(require 'diff-mode)
(require 'grep)

(declare-function kiai--key-for "kiai-flow")

;;;; Customization

(defgroup kiai nil
  "AI agents, worktrees and project memory."
  :group 'tools
  :prefix "kiai-")

(defcustom kiai-load-project-extensions 'ask
  "Whether to load a project's .kiai/ext/*.el when connecting.
`ask' asks once per session unless the project is in
`kiai-trusted-projects'; t always loads; nil never does."
  :type '(choice (const :tag "Ask" ask) (const :tag "Always" t) (const :tag "Never" nil)))

(defcustom kiai-trusted-projects nil
  "Project roots whose extensions load without asking."
  :type '(repeat directory))

(defcustom kiai-mode-line t
  "Show running tasks and pending permission requests in the mode line."
  :type 'boolean)

(defcustom kiai-notify-on-permission t
  "Beep and show a message when an agent asks for permission."
  :type 'boolean)

(defcustom kiai-agent-faces
  '(("claude" . font-lock-function-name-face)
    ("codex" . font-lock-type-face)
    ("gemini" . font-lock-builtin-face))
  "Face for each agent's name.
Agents not listed use `font-lock-variable-name-face'."
  :type '(alist :key-type string :value-type face))

;;;; Faces (all inherit from standard faces, so they follow your theme)

(defface kiai-section '((t :inherit font-lock-keyword-face :weight bold))
  "Section headings.")
(defface kiai-label '((t :inherit shadow))
  "Field labels.")
(defface kiai-id '((t :inherit font-lock-constant-face))
  "Task and record ids.")
(defface kiai-branch '((t :inherit font-lock-variable-name-face))
  "Branch names.")
(defface kiai-running '((t :inherit warning))
  "Tasks at work.")
(defface kiai-needs-you '((t :inherit error :weight bold))
  "Tasks waiting for the human.")
(defface kiai-done '((t :inherit success))
  "Finished tasks.")
(defface kiai-failed '((t :inherit error))
  "Failed tasks.")
(defface kiai-idle '((t :inherit shadow))
  "Queued, draft or stopped tasks.")
(defface kiai-thought '((t :inherit (shadow italic)))
  "Agent reasoning.")
(defface kiai-tool '((t :inherit font-lock-comment-face))
  "Tool calls.")
(defface kiai-added '((t :inherit diff-indicator-added))
  "Inserted lines count.")
(defface kiai-removed '((t :inherit diff-indicator-removed))
  "Deleted lines count.")
(defface kiai-code '((t :inherit font-lock-constant-face))
  "`Inline code' in agent text.")

;;;; Hooks

(defvar kiai-task-created-functions nil
  "Functions called when a task is created.
Each gets one argument, the event plist (:task TASK).")
(defvar kiai-task-done-functions nil
  "Functions called with the event plist (:task TASK) when a turn ends.")
(defvar kiai-task-failed-functions nil
  "Functions called with the event plist (:task TASK) when a task fails.")
(defvar kiai-task-stopped-functions nil
  "Functions called with the event plist (:task TASK) when a task is stopped.")
(defvar kiai-memory-added-functions nil
  "Functions called with the event plist (:record RECORD) when memory is recorded.")
(defvar kiai-compare-done-functions nil
  "Functions called when a comparison has been evaluated.
Each gets the event plist (:compare COMPARE).")
(defvar kiai-permission-functions nil
  "Functions called when an agent asks for permission.
Each gets the event plist (:permission PERM).")

(defconst kiai--hook-alist
  '(("task.created" . kiai-task-created-functions)
    ("task.done" . kiai-task-done-functions)
    ("task.failed" . kiai-task-failed-functions)
    ("task.stopped" . kiai-task-stopped-functions)
    ("memory.added" . kiai-memory-added-functions)
    ("compare.done" . kiai-compare-done-functions)
    ("permission.requested" . kiai-permission-functions)))

;;;; Connection to the kernel

(cl-defstruct (kiai--conn (:constructor kiai--conn-create) (:copier nil))
  root name socket process (partial "") (pending (make-hash-table)) (next-id 0)
  branch tasks perms compares agents roles memory-counts extensions test claims autos
  (transcripts (make-hash-table :test #'equal))
  (dirty nil) timer
  ;; Task id -> index of the first transcript entry that changed since the
  ;; last redraw: task buffers redraw from there, not from the top.
  (entry-dirty (make-hash-table :test #'equal)))

(defvar kiai--conns nil "Alist of (ROOT . CONN) for connected projects.")
(defvar-local kiai--root nil "Project root of the current kiAI buffer.")
(defvar-local kiai--task-id nil "Task shown in the current task buffer.")
(defvar-local kiai--expanded nil "Transcript entries whose details are shown.")
(defvar-local kiai--peeked nil
  "The ids of the tasks whose peek is open in this board.")
(defvar kiai--hook-root nil "Project root while running a kiAI hook.")

(defun kiai--parse (string)
  (json-parse-string string :object-type 'plist :array-type 'list
                     :null-object nil :false-object nil))

(defun kiai--encode (object)
  (json-serialize object :null-object :null :false-object :false))

(defun kiai--filter (proc string)
  (let ((conn (process-get proc 'kiai-conn)))
    (setf (kiai--conn-partial conn) (concat (kiai--conn-partial conn) string))
    (let ((lines (split-string (kiai--conn-partial conn) "\n")))
      (setf (kiai--conn-partial conn) (car (last lines)))
      (dolist (line (butlast lines))
        (unless (string-empty-p line)
          (condition-case err
              (kiai--handle conn (kiai--parse line))
            (error (message "%s" (kiai-t "kiAI: bad message from kernel: %S" err)))))))))

(defun kiai--sentinel (proc event)
  (let ((conn (process-get proc 'kiai-conn)))
    (when (and conn (memq (process-status proc) '(closed failed exit signal)))
      (setq kiai--conns (cl-remove (kiai--conn-root conn) kiai--conns :key #'car :test #'equal))
      (kiai--update-mode-line)
      (run-hooks 'kiai-refresh-functions)
      (message "%s" (kiai-t "kiAI: disconnected from %s (%s)" (kiai--conn-name conn) (string-trim event))))))

(defun kiai--handle (conn msg)
  (let ((id (plist-get msg :id)))
    (if (and id (not (plist-get msg :method)))
        (when-let* ((cb (gethash id (kiai--conn-pending conn))))
          (remhash id (kiai--conn-pending conn))
          (funcall cb (plist-get msg :result) (plist-get msg :error)))
      (when (equal (plist-get msg :method) "event")
        (kiai--on-event conn (plist-get msg :params))))))

(defun kiai--send (conn method &optional params callback)
  "Send METHOD with PARAMS (a plist) to CONN; call CALLBACK with (RESULT ERROR)."
  (let ((id (cl-incf (kiai--conn-next-id conn))))
    (when callback (puthash id callback (kiai--conn-pending conn)))
    (process-send-string
     (kiai--conn-process conn)
     (concat (kiai--encode (list :jsonrpc "2.0" :id id :method method
                                  :params (or params (make-hash-table))))
             "\n"))
    id))

(defun kiai--call (conn method &optional params timeout)
  "Call METHOD on CONN and wait for the result (signals `user-error' on error)."
  (let (done result err)
    (kiai--send conn method params (lambda (r e) (setq done t result r err e)))
    (with-timeout ((or timeout 60) (user-error "%s" (kiai-t "kiAI: %s timed out" method)))
      (while (not done)
        (accept-process-output (kiai--conn-process conn) 0.05)))
    (when err (user-error "kiAI: %s" (plist-get err :message)))
    result))

(defun kiai--async (conn method params &optional success)
  "Call METHOD without waiting; report errors in the echo area."
  (kiai--send conn method params
               (lambda (r e)
                 (if e (message "kiAI: %s" (plist-get e :message))
                   (when success (funcall success r))))))

(defun kiai--normalize (dir)
  (directory-file-name (file-truename (expand-file-name dir))))

(defun kiai--up (dir &optional init quiet)
  "Start (or find) the kernel for DIR.  Return (ROOT . SOCKET).
Offer to run git init when DIR is not a repository, unless QUIET, in
which case return nil."
  (condition-case nil
      (let ((up (kiai-ensure-kernel dir init)))
        (cons (kiai--normalize (car up)) (cdr up)))
    (kiai-not-a-repository
     (cond (quiet nil)
           ((y-or-n-p (format "%s is not a git repository.  Run git init? " dir))
            (kiai--up dir t))
           (t (user-error "%s" (kiai-t "kiAI needs a git repository")))))))

(defvar kiai--connecting nil
  "Directories whose kernel is being started in the background.")

(defun kiai--up-async (dir callback)
  "Start (or find) the kernel for DIR without waiting.
Call CALLBACK with (ROOT . SOCKET), or with nil if it did not start."
  (let ((root (kiai-git-toplevel dir)))
    (if (null root)
        (funcall callback nil)
      (let ((socket (kiai-socket-for root))
            (deadline (+ (float-time) 10))
            timer)
        (if (kiai-socket-live-p socket)
            (funcall callback (cons (kiai--normalize root) socket))
          (kiai-start-kernel root)
          (setq timer
                (run-at-time 0.1 0.1
                             (lambda ()
                               (cond ((kiai-socket-live-p socket)
                                      (cancel-timer timer)
                                      (funcall callback (cons (kiai--normalize root) socket)))
                                     ((> (float-time) deadline)
                                      (cancel-timer timer)
                                      (message (kiai-t "kiAI: the kernel did not start; see %s")
                                               (abbreviate-file-name (kiai-log-file root)))
                                      (funcall callback nil)))))))))))

(defun kiai--open (root socket &optional async quiet)
  "Connect to the kernel listening on SOCKET for ROOT; return the connection.
With ASYNC, return at once and take in the kernel's state when it comes."
  (or (cdr (assoc root kiai--conns))
      (let* ((conn (kiai--conn-create :root root :socket socket
                                       :name (file-name-nondirectory root)))
             (proc (kiai-open-connection
                    socket (format "kiai<%s>" (kiai--conn-name conn))
                    :coding 'utf-8-unix
                    :noquery t :filter #'kiai--filter :sentinel #'kiai--sentinel))
             (ready (lambda (snapshot)
                      (kiai--apply-snapshot conn snapshot)
                      (kiai--seen-baseline conn)
                      (when kiai-mode-line
                        (add-to-list 'global-mode-string '(:eval kiai--mode-line-string) t))
                      (kiai--update-mode-line)
                      (kiai--load-project-extensions conn quiet)
                      (run-hook-with-args 'kiai-connected-functions conn))))
        (process-put proc 'kiai-conn conn)
        (setf (kiai--conn-process conn) proc)
        (push (cons root conn) kiai--conns)
        (if async
            (kiai--send conn "subscribe" nil
                        (lambda (r e)
                          (if e (message "kiAI: %s" (plist-get e :message)) (funcall ready r))))
          (funcall ready (kiai--call conn "subscribe")))
        conn)))

(defvar kiai-connected-functions nil
  "Functions called with the connection when kiAI connects to a project.")

(defun kiai-connect (dir &optional quiet)
  "Connect to the kiAI kernel for the project at DIR, starting it if needed.
Return the connection.  With QUIET (as when kiAI connects by itself on
opening a file), ask nothing and do not wait: the kernel starts in the
background, folders that are not git repositories are skipped, and the
question about project extensions is left for the board.  Then the return
value is nil; `kiai-connected-functions' run once connected."
  (interactive (list (read-directory-name (kiai-t "kiAI project: ") (kiai--guess-root))))
  (let ((key (kiai--normalize dir)))
    (cond
     ((cdr (assoc key kiai--conns)))
     (quiet
      (unless (member key kiai--connecting)
        (push key kiai--connecting)
        (condition-case err
            (kiai--up-async dir (lambda (up)
                                  (setq kiai--connecting (delete key kiai--connecting))
                                  (when up (kiai--open (car up) (cdr up) t t))))
          (error (setq kiai--connecting (delete key kiai--connecting))
                 (message "kiAI: %s" (error-message-string err)))))
      nil)
     (t
      ;; Started in the background a moment ago: wait for that one.
      (with-timeout (15 nil)
        (while (member key kiai--connecting)
          (accept-process-output nil 0.05)))
      (or (cdr (assoc key kiai--conns))
          (when-let* ((up (kiai--up dir nil quiet)))
            (kiai--open (car up) (cdr up) nil quiet)))))))

(defun kiai--guess-root ()
  (if-let* ((pr (project-current))) (project-root pr) default-directory))

(defun kiai--conn (&optional noconnect)
  "The connection for the current buffer or project.  Connect unless NOCONNECT."
  (or (and kiai--hook-root (cdr (assoc kiai--hook-root kiai--conns)))
      (and kiai--root (cdr (assoc kiai--root kiai--conns)))
      (when-let* ((pr (project-current)))
        (cdr (assoc (kiai--normalize (project-root pr)) kiai--conns)))
      (and (= (length kiai--conns) 1) (cdar kiai--conns))
      (and (not noconnect)
           (if-let* ((pr (project-current)))
               (kiai-connect (project-root pr))
             (call-interactively #'kiai-connect)))))

(defun kiai-root ()
  "Root directory of the current kiAI project."
  (file-name-as-directory (kiai--conn-root (kiai--conn))))

(defun kiai-call (method &optional params)
  "Call kernel METHOD with PARAMS (a plist) for the current project.
Return the result."
  (kiai--call (kiai--conn) method params))

;;;; State

(defun kiai--apply-snapshot (conn s)
  (setf (kiai--conn-branch conn) (plist-get s :branch)
        (kiai--conn-tasks conn) (plist-get s :tasks)
        (kiai--conn-perms conn) (plist-get s :permissions)
        (kiai--conn-compares conn) (plist-get s :compares)
        (kiai--conn-agents conn) (plist-get s :agents)
        (kiai--conn-roles conn) (plist-get s :roles)
        (kiai--conn-test conn) (plist-get s :test)
        (kiai--conn-extensions conn) (plist-get s :extensions)
        (kiai--conn-claims conn) (append (plist-get s :claims) nil)
        (kiai--conn-autos conn) (append (plist-get s :autos) nil)
        (kiai--conn-memory-counts conn) (plist-get (plist-get s :memory) :counts))
  (kiai--schedule-refresh conn t))

(defun kiai--upsert (list item key)
  "Replace the element of LIST with ITEM's KEY, or append ITEM."
  (let ((id (plist-get item key)) (found nil))
    (setq list (mapcar (lambda (x) (if (equal (plist-get x key) id) (progn (setq found t) item) x)) list))
    (if found list (append list (list item)))))

(defun kiai--task (conn id)
  (cl-find id (kiai--conn-tasks conn) :key (lambda (x) (plist-get x :id)) :test #'equal))

(defun kiai-tasks ()
  "All tasks of the current project, as plists."
  (kiai--conn-tasks (kiai--conn)))

(defun kiai--on-event (conn ev)
  (pcase (plist-get ev :type)
    ("task"
     (let* ((task (plist-get ev :task))
            (before (plist-get (kiai--task conn (plist-get task :id)) :status)))
       (setf (kiai--conn-tasks conn) (kiai--upsert (kiai--conn-tasks conn) task :id))
       (kiai--schedule-refresh conn (plist-get task :id))
       (unless (equal before (plist-get task :status))
         (kiai--status-changed conn task before))))
    ("task.deleted"
     (setf (kiai--conn-tasks conn)
           (cl-remove (plist-get ev :id) (kiai--conn-tasks conn) :key (lambda (x) (plist-get x :id)) :test #'equal))
     (kiai--schedule-refresh conn t))
    ("entry"
     (let* ((tid (plist-get ev :task)) (e (plist-get ev :entry)) (i (plist-get e :i))
            (tr (gethash tid (kiai--conn-transcripts conn) 'none)))
       (unless (eq tr 'none)
         (cond ((< i (length tr)) (setf (nth i tr) e) (kiai--schedule-entry conn tid i))
               ((= i (length tr))
                (puthash tid (nconc tr (list e)) (kiai--conn-transcripts conn))
                (kiai--schedule-entry conn tid i))
               (t (remhash tid (kiai--conn-transcripts conn))
                  (kiai--schedule-refresh conn tid))))))
    ("usage"
     (when-let* ((task (kiai--task conn (plist-get ev :task))))
       (plist-put task :usage (plist-get ev :usage))))
    ("permissions"
     (setf (kiai--conn-perms conn) (plist-get ev :permissions))
     (kiai--schedule-refresh conn t))
    ("permission"
     (let* ((p (plist-get ev :permission)) (task (kiai--task conn (plist-get p :task))))
       (when kiai-notify-on-permission
         (ding t)
         (message "%s" (kiai-t "kiAI: %s asks: %s  (%s to answer)"
                               (plist-get task :agent) (plist-get p :title)
                               (kiai--key-for 'kiai-next-attention))))
       (kiai--notify 'blocked
                     (kiai-t "%s is waiting for you" (plist-get task :agent))
                     (format "%s  %s" (plist-get p :title) (or (plist-get task :title) "")))))
    ("compare"
     (setf (kiai--conn-compares conn) (kiai--upsert (kiai--conn-compares conn) (plist-get ev :compare) :id))
     (kiai--schedule-refresh conn t))
    ("memory"
     (let* ((r (plist-get ev :record)) (kind (intern (concat ":" (plist-get r :kind))))
            (counts (kiai--conn-memory-counts conn)))
       (unless (plist-get r :updated)
         (setf (kiai--conn-memory-counts conn) (plist-put counts kind (1+ (or (plist-get counts kind) 0))))))
     (kiai--refresh-memory-buffers conn)
     (kiai--schedule-refresh conn t))
    ("memory.reloaded" (kiai--refresh-memory-buffers conn))
    ("claims"
     (setf (kiai--conn-claims conn) (append (plist-get ev :claims) nil))
     (kiai--schedule-refresh conn t))
    ("auto"
     (let* ((run (plist-get ev :run))
            (before (plist-get (cl-find (plist-get run :id) (kiai--conn-autos conn)
                                        :key (lambda (x) (plist-get x :id)) :test #'equal)
                               :status)))
       (setf (kiai--conn-autos conn) (kiai--upsert (kiai--conn-autos conn) run :id))
       (kiai--schedule-refresh conn t)
       (unless (equal before (plist-get run :status))
         (run-hook-with-args 'kiai-run-status-functions conn run before))))
    ("notice" (message "kiAI: %s" (plist-get ev :text)))
    ("extension.proposed" (run-at-time 0 nil #'kiai--review-extension conn ev))
    ("hook" (run-at-time 0 nil #'kiai--run-hook conn ev))
    ("resync" (kiai--send conn "state" nil (lambda (r _e) (when r (kiai--apply-snapshot conn r)))))))

(defun kiai--run-hook (conn ev)
  (when-let* ((hook (cdr (assoc (plist-get ev :event) kiai--hook-alist))))
    (let ((kiai--hook-root (kiai--conn-root conn)))
      (with-demoted-errors "kiAI hook error: %S"
        (run-hook-with-args hook (plist-get ev :payload))))))

;;;; Attention: what needs you
;;
;; As in herdr, every task is in one of a few states, and a finished task
;; stays "unseen" until you have looked at it:
;;
;;   blocked  ●  waits for your answer (a permission request)
;;   working  ◐  the agent is at work
;;   queued   ◌  waits for the tasks before it
;;   unseen   ◉  finished while you were elsewhere
;;   failed   ✕  failed while you were elsewhere
;;   idle     ○  seen, stopped, a draft: nothing to do
;;
;; Showing a task buffer in a window of the active frame marks it seen.
;; `kiai-next-attention' walks through blocked, failed and unseen tasks,
;; oldest first, so the agents never wait on you longer than needed.

(defcustom kiai-state-glyphs
  '((blocked . "●") (working . "◐") (queued . "◌") (unseen . "◉") (failed . "✕") (idle . "○"))
  "The mark shown for each task state in the sidebar, mode line and lists."
  :type '(alist :key-type symbol :value-type string))

(defconst kiai--state-labels
  '((blocked . "Waits for you") (working . "Working") (queued . "Queued")
    (unseen . "Done, not seen") (failed . "Failed, not seen") (idle . "Seen"))
  "The name of each task state, in English (shown through `kiai-state-label').")

(defun kiai-state-label (state)
  "The name of STATE in the current language."
  (kiai-t (or (cdr (assq state kiai--state-labels)) (format "%s" state))))

(defcustom kiai-seen-file (locate-user-emacs-file "kiai-seen.eld")
  "Where kiAI remembers which finished tasks you have looked at."
  :type 'file)

(defvar kiai--seen nil
  "Hash table: \"ROOT\\0ID\" -> the :finished time of the run you saw.
\"ROOT\\0\" (no id) marks a project whose earlier tasks count as seen.")
(defvar kiai--seen-timer nil)

(defun kiai--seen-table ()
  (or kiai--seen
      (setq kiai--seen
            (let ((h (make-hash-table :test #'equal)))
              (when (file-readable-p kiai-seen-file)
                (ignore-errors
                  (with-temp-buffer
                    (insert-file-contents kiai-seen-file)
                    (dolist (kv (read (current-buffer)))
                      (puthash (car kv) (cdr kv) h)))))
              h))))

(defun kiai--seen-save ()
  (setq kiai--seen-timer nil)
  (when kiai--seen
    (let (alist)
      (maphash (lambda (k v) (push (cons k v) alist)) kiai--seen)
      (ignore-errors
        (make-directory (file-name-directory kiai-seen-file) t)
        (with-temp-file kiai-seen-file
          (let ((print-length nil) (print-level nil))
            (prin1 alist (current-buffer))))))))

(defun kiai--seen-key (conn id)
  (concat (kiai--conn-root conn) "\0" id))

(defun kiai--seen-baseline (conn)
  "The first time kiAI sees a project, count its finished tasks as seen.
Later, tasks that finish while you are away stay unseen, even across
restarts of Emacs."
  (let ((h (kiai--seen-table)))
    (unless (gethash (kiai--seen-key conn "") h)
      (puthash (kiai--seen-key conn "") t h)
      (dolist (x (kiai--conn-tasks conn))
        (puthash (kiai--seen-key conn (plist-get x :id)) (or (plist-get x :finished) "") h))
      (kiai--seen-save))))

(defun kiai-task-seen-p (conn task)
  "Non-nil if TASK has not finished, or you saw how it ended."
  (or (not (member (plist-get task :status) '("done" "failed")))
      (equal (gethash (kiai--seen-key conn (plist-get task :id)) (kiai--seen-table))
             (or (plist-get task :finished) ""))))

(defun kiai-mark-seen (conn task)
  "Remember that you saw TASK as it is now."
  (unless (kiai-task-seen-p conn task)
    (puthash (kiai--seen-key conn (plist-get task :id)) (or (plist-get task :finished) "")
             (kiai--seen-table))
    (unless kiai--seen-timer
      (setq kiai--seen-timer (run-with-idle-timer 1 nil #'kiai--seen-save)))
    (kiai--update-mode-line)
    (run-hooks 'kiai-refresh-functions)))

(defun kiai-task-state (conn task)
  "TASK's state: blocked, working, queued, unseen, failed or idle."
  (let ((s (plist-get task :status)) (id (plist-get task :id)))
    (cond ((or (equal s "needs_you")
               (cl-find id (kiai--conn-perms conn) :key (lambda (p) (plist-get p :task)) :test #'equal))
           'blocked)
          ((member s '("running" "testing")) 'working)
          ((equal s "queued") 'queued)
          ((kiai-task-seen-p conn task) 'idle)
          ((equal s "failed") 'failed)
          (t 'unseen))))

(defun kiai--state-face (state)
  (pcase state
    ('blocked 'kiai-needs-you) ('working 'kiai-running) ('unseen 'kiai-done)
    ('failed 'kiai-failed) (_ 'kiai-idle)))

(defun kiai--state-glyph (state)
  (propertize (or (cdr (assq state kiai-state-glyphs)) "?")
              'face (kiai--state-face state)
              'help-echo (kiai-state-label state)))

(defun kiai-attention ()
  "Everything that needs you, most urgent first, as (STATE CONN TASK PERM).
First questions waiting for an answer, then failed tasks, then finished
ones you have not looked at; each group oldest first."
  (let (blocked failed unseen)
    (dolist (c kiai--conns)
      (let ((conn (cdr c)))
        (dolist (p (kiai--conn-perms conn))
          (push (list 'blocked conn (kiai--task conn (plist-get p :task)) p) blocked))
        (dolist (x (kiai--conn-tasks conn))
          (pcase (kiai-task-state conn x)
            ('failed (push (list 'failed conn x nil) failed))
            ('unseen (push (list 'unseen conn x nil) unseen))))))
    (let ((by-time (lambda (a b) (string< (or (plist-get (nth 2 a) :finished) "")
                                          (or (plist-get (nth 2 b) :finished) "")))))
      (append (nreverse blocked) (sort failed by-time) (sort unseen by-time)))))

(defun kiai-attention-counts ()
  "A plist (:blocked N :working N :unseen N) over every connected project.
Failed tasks count as unseen until you look at them."
  (let ((blocked 0) (working 0) (unseen 0))
    (dolist (c kiai--conns)
      (let ((conn (cdr c)))
        (dolist (x (kiai--conn-tasks conn))
          (pcase (kiai-task-state conn x)
            ('blocked (cl-incf blocked))
            ('working (cl-incf working))
            ((or 'unseen 'failed) (cl-incf unseen))))))
    (list :blocked blocked :working working :unseen unseen)))

(defun kiai-attention-summary (&optional short)
  "Marks and counts such as \"●1 ◐2 ◉1\", or \"\" when nothing is going on.
With SHORT, leave out tasks that are only working."
  (let ((c (kiai-attention-counts)))
    (string-join
     (delq nil (list (when (> (plist-get c :blocked) 0)
                       (concat (kiai--state-glyph 'blocked) (number-to-string (plist-get c :blocked))))
                     (when (and (not short) (> (plist-get c :working) 0))
                       (concat (kiai--state-glyph 'working) (number-to-string (plist-get c :working))))
                     (when (> (plist-get c :unseen) 0)
                       (concat (kiai--state-glyph 'unseen) (number-to-string (plist-get c :unseen))))))
     " ")))

(defun kiai--frame-focused-p ()
  "Non-nil if a kiAI frame is the one you are using."
  (seq-some (lambda (f) (memq (frame-focus-state f) '(t unknown))) (frame-list)))

(defun kiai--seen-if-visible ()
  "In a task buffer: mark its task seen if it is on screen and Emacs is in use."
  (when (and kiai--task-id (get-buffer-window (current-buffer) 'visible)
             (kiai--frame-focused-p))
    (when-let* ((conn (kiai--conn t)) (task (kiai--task conn kiai--task-id)))
      (kiai-mark-seen conn task))))

(defun kiai--status-changed (conn task before)
  "TASK of CONN changed status from BEFORE."
  (run-hook-with-args 'kiai-task-status-functions conn task before)
  (let ((agent (plist-get task :agent)) (title (or (plist-get task :title) "")))
    (pcase (plist-get task :status)
      ("done" (kiai--notify 'done (kiai-t "%s finished" agent) title))
      ("failed" (kiai--notify 'failed (kiai-t "%s failed" agent)
                               (concat title "  " (or (plist-get task :error) ""))))
      ("running" (when (member before '("draft" "queued" nil))
                   (run-hook-with-args 'kiai-task-started-functions conn task))))))

(defvar kiai-task-started-functions nil
  "Functions called with CONN and TASK when a task starts to run.")

(defvar kiai-task-status-functions nil
  "Functions called with CONN, TASK and BEFORE when a task changes status.
BEFORE is the status it had, nil for a task that is new.  The agent
shell says there what its tasks have become.")

(defvar kiai-run-status-functions nil
  "Functions called with CONN, RUN and BEFORE when a run changes status.
RUN is a run of the autopilot; BEFORE is the status it had, nil for a
run that is new.")

(defun kiai--seen-visible-buffers ()
  "Mark the tasks of visible task buffers seen (when Emacs is in use)."
  (when (kiai--frame-focused-p)
    (dolist (w (window-list-1 nil 'nomini 'visible))
      (with-current-buffer (window-buffer w)
        (when (derived-mode-p 'kiai-task-mode) (kiai--seen-if-visible))))))

(add-function :after after-focus-change-function #'kiai--seen-visible-buffers)

;;;; Notifications (outside Emacs)

(defcustom kiai-notify 'unfocused
  "When to tell you, outside Emacs, that an agent finished or waits for you.
`unfocused' (as Ghostty's notify-on-command-finish): only while you are
in another app; t: always; nil: never."
  :type '(choice (const :tag "Only while Emacs is in the background" unfocused)
                 (const :tag "Always" t) (const :tag "Never" nil)))

(defcustom kiai-notify-sounds '((blocked . "Ping") (done . "Glass") (failed . "Basso"))
  "macOS sound for each kind of notification (nil for silence)."
  :type '(alist :key-type symbol :value-type (choice string (const nil))))

(defcustom kiai-notify-function #'kiai-notify-system
  "Function that shows a notification: called with TITLE, BODY and KIND.
KIND is blocked, done or failed."
  :type 'function)

(defvar kiai--w32-note nil "The notification shown now on MS-Windows.")
(declare-function w32-notification-notify "w32fns.c")
(declare-function w32-notification-close "w32fns.c")

(defun kiai-notify-system (title body kind)
  "Show TITLE and BODY as a system notification, without waiting for it."
  (let ((sound (or (cdr (assq kind kiai-notify-sounds)) "")))
    (cond
     ((and (eq system-type 'darwin) (executable-find "osascript"))
      ;; The text goes in as arguments, so quotes in it need no escaping.
      (let ((process-connection-type nil))
        (start-process "kiai-notify" nil "osascript"
                       "-e" "on run argv"
                       "-e" "if item 3 of argv is \"\" then"
                       "-e" "display notification (item 2 of argv) with title \"kiAI Emacs\" subtitle (item 1 of argv)"
                       "-e" "else"
                       "-e" "display notification (item 2 of argv) with title \"kiAI Emacs\" subtitle (item 1 of argv) sound name (item 3 of argv)"
                       "-e" "end if"
                       "-e" "end run"
                       title (truncate-string-to-width body 200 nil nil "…") sound)))
     ((and (eq system-type 'windows-nt) (fboundp 'w32-notification-notify) (display-graphic-p))
      ;; One balloon at a time in the notification area; it goes after a while.
      (ignore-errors
        (when kiai--w32-note (w32-notification-close kiai--w32-note))
        (let ((id (w32-notification-notify :title (concat "kiAI Emacs: " title)
                                           :body (truncate-string-to-width body 200 nil nil "…"))))
          (setq kiai--w32-note id)
          (run-at-time 15 nil (lambda ()
                                (when (eq kiai--w32-note id)
                                  (ignore-errors (w32-notification-close id))
                                  (setq kiai--w32-note nil)))))))
     ((and (require 'notifications nil t) (fboundp 'notifications-notify))
      (ignore-errors (notifications-notify :title (concat "kiAI Emacs: " title) :body body)))
     (t (message "kiAI: %s — %s" title body)))))

(defun kiai--notify (kind title body)
  (when (and kiai-notify kiai-notify-function
             (or (eq kiai-notify t) (not (kiai--frame-focused-p))))
    (funcall kiai-notify-function title body kind)))

;;;; Refresh

(defun kiai--buffers (conn &optional mode)
  (cl-remove-if-not (lambda (b) (and (equal (buffer-local-value 'kiai--root b) (kiai--conn-root conn))
                                     (or (null mode) (eq (buffer-local-value 'major-mode b) mode))))
                    (buffer-list)))

(defvar kiai-refresh-functions nil
  "Functions called with no arguments after kiAI redraws its buffers.
The sidebar and the frame title use it to follow the agents.")

(defun kiai--schedule-refresh (conn what)
  "Redraw CONN's buffers soon.  WHAT is a task id, t for everything, or
nil when only transcripts changed (see `kiai--schedule-entry').
Events arrive in bursts while agents work; they are gathered for 0.15 s
and drawn once."
  (when what
    (setf (kiai--conn-dirty conn) (if (eq what t) t
                                     (if (eq (kiai--conn-dirty conn) t) t
                                       (cl-adjoin what (kiai--conn-dirty conn) :test #'equal))))
    (kiai--update-mode-line))
  (unless (kiai--conn-timer conn)
    (setf (kiai--conn-timer conn)
          (run-at-time 0.15 nil #'kiai--refresh-now conn))))

(defun kiai--schedule-entry (conn tid i)
  "Note that entry I of task TID's transcript changed, and redraw soon."
  (let ((h (kiai--conn-entry-dirty conn)))
    (puthash tid (min i (gethash tid h most-positive-fixnum)) h))
  (kiai--schedule-refresh conn nil))

(defun kiai--refresh-now (conn)
  (let ((dirty (kiai--conn-dirty conn))
        (entries (kiai--conn-entry-dirty conn)))
    (setf (kiai--conn-timer conn) nil (kiai--conn-dirty conn) nil
          (kiai--conn-entry-dirty conn) (make-hash-table :test #'equal))
    (dolist (b (kiai--buffers conn))
      (with-current-buffer b
        (pcase major-mode
          ('kiai-board-mode (when dirty (kiai--redraw #'kiai--render-board)))
          ('kiai-compare-mode (when dirty (kiai--redraw #'kiai--render-compare)))
          ('kiai-task-mode
           (cond ((or (eq dirty t) (member kiai--task-id dirty))
                  (kiai--redraw #'kiai--render-task))
                 ((gethash kiai--task-id entries)
                  (kiai--redraw-entries-from (gethash kiai--task-id entries))))
           (kiai--seen-if-visible)))))
    (when dirty (run-hooks 'kiai-refresh-functions))))

(defun kiai--language-changed ()
  "Redraw kiAI's buffers in the language just chosen."
  (dolist (conn kiai--conns) (kiai--schedule-refresh conn t))
  (force-mode-line-update t))

(add-hook 'kiai-language-change-hook #'kiai--language-changed)

(defvar-local kiai--item-at-point nil)

(defun kiai--redraw (render)
  "Erase and call RENDER, keeping point on the same item (or at the end)."
  (let* ((inhibit-read-only t)
         (at-end (and (eq (current-buffer) (window-buffer)) (>= (point) (1- (point-max)))))
         (item (get-text-property (point) 'kiai-item))
         (line (line-number-at-pos))
         (col (current-column))
         (win-start (and (get-buffer-window) (window-start (get-buffer-window)))))
    (erase-buffer)
    (funcall render)
    (set-buffer-modified-p nil)
    (cond
     ((and at-end (derived-mode-p 'kiai-task-mode)) (goto-char (point-max)))
     ((and item (text-property-any (point-min) (point-max) 'kiai-item item))
      (goto-char (text-property-any (point-min) (point-max) 'kiai-item item))
      (move-to-column col))
     (t (goto-char (point-min)) (forward-line (1- line)) (move-to-column col)))
    (when (and win-start (not at-end))
      (set-window-start (get-buffer-window) (min win-start (point-max)) t))))

;;;; Formatting helpers

(defun kiai--pad (s width)
  (truncate-string-to-width (or s "") width nil ?\s "…"))

(defun kiai--status-label (status)
  (pcase status
    ("draft" (kiai-t "Draft")) ("queued" (kiai-t "Queued")) ("running" (kiai-t "Working"))
    ("needs_you" (kiai-t "Needs you")) ("done" (kiai-t "Done")) ("failed" (kiai-t "Failed"))
    ("stopped" (kiai-t "Stopped")) ("testing" (kiai-t "Testing")) (_ status)))

(defun kiai--status-face (status)
  (pcase status
    ((or "running" "testing") 'kiai-running) ("needs_you" 'kiai-needs-you)
    ("done" 'kiai-done) ("failed" 'kiai-failed) (_ 'kiai-idle)))

(defun kiai--status (status)
  (propertize (kiai--status-label status) 'face (kiai--status-face status)))

(defun kiai--at (column)
  "A space that reaches COLUMN; it keeps columns straight with any font."
  (propertize " " 'display `(space :align-to ,column)))

(defun kiai--agent (name &optional width)
  (propertize (if (eq width 0) (or name "") (kiai--pad name (or width 7)))
              'face (or (cdr (assoc name kiai-agent-faces)) 'font-lock-variable-name-face)))

(defun kiai--role-label (role)
  (pcase role
    ("general" (kiai-t "General")) ("architect" (kiai-t "Design")) ("implementer" (kiai-t "Implement"))
    ("researcher" (kiai-t "Research")) ("reviewer" (kiai-t "Review")) ("lead" (kiai-t "Lead"))
    ("verifier" (kiai-t "Verify")) ("judge" (kiai-t "Judge")) ("picker" (kiai-t "Pick"))
    ("pr-reviewer" (kiai-t "Review PR"))
    (_ role)))

(defun kiai--duration (secs)
  (let ((s (round (or secs 0))))
    (cond ((zerop s) "") ((< s 60) (format "%ds" s))
          (t (format "%dm%02ds" (/ s 60) (% s 60))))))

(defun kiai--diffstat (task)
  (let ((d (plist-get task :diffstat)))
    (if (or (null d) (zerop (or (plist-get d :files) 0))) ""
      (concat (propertize (format "+%d" (plist-get d :insertions)) 'face 'kiai-added) " "
              (propertize (format "-%d" (plist-get d :deletions)) 'face 'kiai-removed)))))

(defun kiai--short-time (iso)
  (if (and iso (>= (length iso) 16)) (concat (substring iso 5 10) " " (substring iso 11 16)) (or iso "")))

(defun kiai--width ()
  (let ((w (get-buffer-window (current-buffer) t)))
    (max 80 (if w (window-body-width w) 120))))

;;;; Board

(defvar-keymap kiai-board-mode-map
  :doc "Keys for the kiAI board."
  :parent special-mode-map
  "RET" #'kiai-visit
  "o" #'kiai-visit-other-window
  "n" #'kiai-next-item
  "p" #'kiai-previous-item
  "TAB" #'kiai-toggle-peek
  "<backtab>" #'kiai-toggle-peek-all
  "?" #'kiai-dispatch
  "g" #'kiai-refresh
  "t" #'kiai-new-task
  "P" #'kiai-plan
  "C" #'kiai-compare
  "A" #'kiai-autopilot
  "R" #'kiai-review-pull-request
  "!" #'kiai-shell
  "$" #'kiai-stats
  "L" #'kiai-lesson
  "B" #'kiai-brain-search
  "j" #'kiai-next-attention
  "b" #'kiai-sidebar-toggle
  "G" #'kiai-goto
  "s" #'kiai-send
  "S" #'kiai-start
  "k" #'kiai-cancel
  "D" #'kiai-delete
  "a" #'kiai-adopt
  "=" #'kiai-diff
  "f" #'kiai-find-worktree
  "w" #'kiai-copy-branch
  "y" #'kiai-answer
  "m" #'kiai-memory
  "/" #'kiai-memory-search
  "r" #'kiai-memory-record
  "e" #'kiai-extensions)

(define-derived-mode kiai-board-mode special-mode "kiAI"
  "Major mode for the kiAI board: agents, tasks, plans and comparisons.

Every line that names a task is an item; the commands below act on
the task at point, and \\[kiai-start], \\[kiai-cancel] and \\[kiai-delete] on every task of the
region when it is active.  \\[kiai-toggle-peek] shows a task's branch, check, tokens
and report under its line, and \\[kiai-dispatch] lists every command with its key.

\\{kiai-board-mode-map}"
  (setq-local revert-buffer-function (lambda (&rest _) (kiai-refresh)))
  (setq-local truncate-lines t)
  (setq-local header-line-format
              (substitute-command-keys
               (kiai-t " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"))))

;;;###autoload
(defun kiai (&optional dir)
  "Open the kiAI board for the project at DIR (the current project by default)."
  (interactive (list (and current-prefix-arg (read-directory-name (kiai-t "kiAI project: ")))))
  (let* ((conn (if dir (kiai-connect dir) (kiai--conn)))
         (buf (get-buffer-create (format "*kiai: %s*" (kiai--conn-name conn)))))
    (kiai--load-project-extensions conn)
    (with-current-buffer buf
      (unless (derived-mode-p 'kiai-board-mode) (kiai-board-mode))
      (setq kiai--root (kiai--conn-root conn))
      (setq default-directory (file-name-as-directory (kiai--conn-root conn)))
      (kiai--redraw #'kiai--render-board))
    (pop-to-buffer-same-window buf)))

(defvar kiai-cli--pos)
(defvar kiai-cli--flags)
(declare-function kiai-cli--parse "kiai-cli")
(declare-function kiai-cli--dir "kiai-cli")
(declare-function kiai-cli--flag "kiai-cli")

(defun kiai-board-command-line ()
  "Open the board as `kiai board' does in a terminal: alone in its frame.
For the command line of Emacs, as the launcher bin/kiai writes it:

  emacs -nw --init-directory=DIR -f kiai-board-command-line -- ARGS

ARGS are those of `kiai board': -w DIR for another folder than the
current one, --init to make it a git repository."
  (let ((args command-line-args-left)
        kiai-cli--pos kiai-cli--flags)
    (setq command-line-args-left nil)
    (when (equal (car args) "--") (pop args))
    (require 'kiai-cli)
    (kiai-cli--parse args)
    (let ((dir (kiai-cli--dir)))
      (when (kiai-cli--flag "init")
        (ignore-errors (kiai-project-root dir t)))
      (kiai dir)
      (delete-other-windows))))

(defun kiai-refresh ()
  "Fetch the whole state from the kernel and redraw."
  (interactive)
  (let ((conn (kiai--conn)))
    (kiai--apply-snapshot conn (kiai--call conn "state"))
    (clrhash (kiai--conn-transcripts conn))
    (kiai--schedule-refresh conn t)))

(defun kiai--field (label value)
  "Insert a line: LABEL and VALUE.
LABEL stays English in every language: it is also the name of the
field in the compose buffers (Agent, After, Test...)."
  (insert (propertize (kiai--pad label 9) 'face 'kiai-label) value "\n"))

(defun kiai--render-board ()
  (let* ((conn (kiai--conn t))
         (tasks (kiai--conn-tasks conn))
         (perms (kiai--conn-perms conn)))
    (insert (propertize "kiAI" 'face 'kiai-section) "  "
            (propertize (kiai--conn-name conn) 'face 'bold) "  "
            (propertize (format "[%s]" (kiai--conn-branch conn)) 'face 'kiai-branch) "  "
            (propertize (abbreviate-file-name (kiai--conn-root conn)) 'face 'kiai-label) "\n\n")
    (kiai--field "Agents"
                  (mapconcat (lambda (a)
                               (let ((busy (cl-count-if (lambda (x) (and (equal (plist-get x :agent) (plist-get a :name))
                                                                         (member (plist-get x :status) '("running" "needs_you"))))
                                                        tasks)))
                                 (concat (kiai--agent (plist-get a :name) (length (plist-get a :name))) " "
                                         (cond ((not (plist-get a :available)) (propertize (kiai-t "unavailable") 'face 'kiai-failed))
                                               ((not (string-empty-p (or (plist-get a :note) "")))
                                                (propertize (kiai-t "needs setup") 'face 'kiai-running 'help-echo (kiai-t (plist-get a :note))))
                                               ((> busy 0) (propertize (kiai-t "%d working" busy) 'face 'kiai-running))
                                               (t (propertize (kiai-t "ready") 'face 'kiai-label))))))
                             (kiai--conn-agents conn) "   "))
    (kiai--field "Roles"
                  (let (out (r (kiai--conn-roles conn)))
                    (while r
                      (let ((role (substring (symbol-name (car r)) 1)))
                        (unless (equal role "general")
                          (push (concat (kiai--role-label role) " " (kiai--agent (cadr r) (length (cadr r)))) out)))
                      (setq r (cddr r)))
                    (string-join (nreverse out) "   ")))
    (kiai--field "Memory"
                  (let ((c (kiai--conn-memory-counts conn)))
                    (concat (mapconcat (lambda (k) (format "%s %d" (kiai--kind-label k) (or (plist-get c (intern (concat ":" k))) 0)))
                                       '("decision" "issue" "experiment" "research" "note" "lesson") "   ")
                            (propertize (substitute-command-keys (kiai-t "   (\\[kiai-memory] list  \\[kiai-memory-search] search)")) 'face 'kiai-label))))
    (let ((spent (kiai--tokens-by-agent conn)))
      (when spent
        (kiai--field "Tokens"
                     (mapconcat (lambda (a)
                                  (concat (kiai--agent (car a) 0) " " (kiai--count (cadr a))
                                          (if (nth 2 a)
                                              (propertize (concat " " (kiai-t "(this computer)")) 'face 'kiai-label)
                                            "")))
                                spent "   "))))
    (let ((ext (kiai--conn-extensions conn)))
      (when ext
        (kiai--field "Ext" (mapconcat (lambda (e) (plist-get e :name)) ext "  "))))
    ;; Claims beyond the tasks on the board: who said they would do what.
    (let ((claims (cl-remove-if (lambda (c) (equal (plist-get c :id) (plist-get c :task)))
                                (kiai--conn-claims conn))))
      (when claims
        (kiai--field "Claims"
                     (mapconcat (lambda (c)
                                  (concat (propertize (plist-get c :id) 'face 'kiai-id) " "
                                          (kiai--agent (plist-get c :who) 0) " " (plist-get c :what)))
                                claims "   "))))
    (insert "\n")
    ;; Needs you
    (when perms
      (insert (propertize (kiai-t "Needs you (%d)" (length perms)) 'face 'kiai-section) "\n")
      (dolist (p perms)
        (let ((task (kiai--task conn (plist-get p :task))))
          (insert (propertize
                   (concat "  " (propertize (plist-get p :task) 'face 'kiai-id)
                           (kiai--at 10) (propertize (plist-get p :title) 'face 'kiai-needs-you)
                           (kiai--at 50) (kiai--agent (plist-get task :agent) 0) "  "
                           (propertize (truncate-string-to-width (plist-get task :title) 50 nil nil "…") 'face 'kiai-label))
                   'kiai-item (plist-get p :task) 'kiai-task (plist-get p :task) 'kiai-perm (plist-get p :id))
                  "\n")))
      (insert "\n"))
    (if (null tasks)
        (insert (substitute-command-keys
                 (kiai-t "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n")))
      (dolist (group (kiai--groups conn))
        (kiai--render-group conn (car group) (cdr group))))))

(defun kiai--groups (conn)
  "Tasks grouped into (TITLE . TASKS), active groups first, newest first."
  (let ((table (make-hash-table :test #'equal)) order)
    (dolist (task (kiai--conn-tasks conn))
      (let ((g (or (plist-get task :group) "")))
        (unless (gethash g table) (push g order))
        (puthash g (append (gethash g table) (list task)) table)))
    (let ((groups (mapcar (lambda (g) (cons g (gethash g table))) order)))
      (sort groups
            (lambda (a b)
              (let ((aa (cl-some (lambda (x) (member (plist-get x :status) '("running" "needs_you" "queued"))) (cdr a)))
                    (ba (cl-some (lambda (x) (member (plist-get x :status) '("running" "needs_you" "queued"))) (cdr b))))
                (if (eq (not aa) (not ba))
                    (string> (kiai--group-time (cdr a)) (kiai--group-time (cdr b)))
                  aa)))))))

(defun kiai--group-time (tasks)
  (seq-reduce (lambda (acc x) (let ((c (or (plist-get x :created) ""))) (if (string> c acc) c acc))) tasks ""))

(defun kiai--group-title (conn gid tasks)
  (cond
   ((string-empty-p gid) (kiai-t "Tasks"))
   ((string-prefix-p "c" gid)
    (let ((c (cl-find gid (kiai--conn-compares conn) :key (lambda (x) (plist-get x :id)) :test #'equal)))
      (kiai-t "Compare %s  %s  %s%s" gid (or (plist-get c :title) "")
              (kiai--status-label (or (plist-get c :status) ""))
              (if (string-empty-p (or (plist-get c :memory_id) "")) "" (format "  → %s" (plist-get c :memory_id))))))
   ((string-prefix-p "a" gid)
    (let ((r (cl-find gid (kiai--conn-autos conn) :key (lambda (x) (plist-get x :id)) :test #'equal)))
      (concat (kiai-t "Autopilot %s  %s" gid (or (plist-get r :title) ""))
              "  " (kiai--autopilot-state r))))
   ((string-prefix-p "p" gid)
    (let ((title (plist-get (car tasks) :title)))
      (kiai-t "Plan %s  %s" gid (if (string-match ": \\(.*\\)" title) (match-string 1 title) title))))
   (t (kiai-t "From %s" gid))))

(defun kiai--autopilot-state (run)
  "Where RUN is, in a few words."
  (let ((status (or (plist-get run :status) "")))
    (concat
     (if (equal status "running")
         (pcase (plist-get run :step)
           ("issue" (kiai-t "opening the issue"))
           ("work" (if (> (or (plist-get run :round) 0) 0)
                       (kiai-t "fixing, round %d" (plist-get run :round))
                     (kiai-t "working")))
           ("check" (kiai-t "checking"))
           ("judging" (kiai-t "judging"))
           ("picking" (kiai-t "comparing two attempts"))
           ((or "ship" "judge" "merge") (kiai-t "merging"))
           (s s))
       (kiai--status-label status))
     (let ((pr (or (plist-get run :pr) "")))
       (if (string-empty-p pr) "" (concat "  " pr))))))

(defun kiai-autopilot (goal &optional agent)
  "Take GOAL to a merged pull request, without you.
kiAI opens an issue, has an agent do the work and another check it,
sends it back with what the check found (each problem an issue too),
makes one commit on a branch named after the issue, opens a pull
request, and squash-merges it if a judge agrees.  With a prefix
argument, choose the AGENT that does the work."
  (interactive
   (list (read-string (kiai-t "Goal for the autopilot: "))
         (when current-prefix-arg
           (completing-read (kiai-t "Agent: ")
                            (mapcar (lambda (a) (plist-get a :name)) (kiai--conn-agents (kiai--conn t)))
                            nil t))))
  (let ((conn (kiai--conn t)))
    (kiai--send conn "auto.start" (list :goal goal :agent (or agent ""))
                (lambda (r e)
                  (if e (message "kiAI: %s" (plist-get e :message))
                    (message "%s" (kiai-t "kiAI: autopilot %s started: %s" (plist-get r :id) (plist-get r :title))))))))

(defun kiai-review-pull-request (number &optional agent)
  "Have an agent review pull request NUMBER and comment on it.
The agent reads the pull request's head in a worktree of its own,
runs the tests and changes nothing; what it found is posted on the
pull request as a review comment.  The model on this computer reviews
when it is free.  With a prefix argument, choose the AGENT."
  (interactive
   (list (read-number (kiai-t "Pull request number: "))
         (when current-prefix-arg
           (completing-read (kiai-t "Agent: ")
                            (mapcar (lambda (a) (plist-get a :name)) (kiai--conn-agents (kiai--conn t)))
                            nil t))))
  (let ((conn (kiai--conn t)))
    (kiai--send conn "review.start" (list :number number :agent (or agent ""))
                (lambda (r e)
                  (if e (message "kiAI: %s" (plist-get e :message))
                    (message "%s" (kiai-t "kiAI: %s is reviewing #%d; the review goes on the pull request"
                                          (plist-get r :agent) (plist-get r :number))))))))

(defun kiai--render-group (conn gid tasks)
  (insert (propertize (kiai--group-title conn gid tasks) 'face 'kiai-section) "\n")
  (let* ((ids (mapcar (lambda (x) (plist-get x :id)) tasks))
         (parent-of (lambda (x)
                      (or (cl-find-if (lambda (d) (member d ids)) (plist-get x :depends_on))
                          (and (member (plist-get x :parent) ids) (plist-get x :parent)))))
         (roots (cl-remove-if (lambda (x) (funcall parent-of x)) tasks)))
    (when (string-empty-p gid)
      (setq roots (sort (copy-sequence roots) (lambda (a b) (string> (plist-get a :created) (plist-get b :created))))))
    (cl-labels ((walk (task depth)
                  (kiai--insert-task-line task depth)
                  (dolist (child (cl-remove-if-not (lambda (x) (equal (funcall parent-of x) (plist-get task :id))) tasks))
                    (walk child (1+ depth)))))
      (dolist (r roots) (walk r 0))))
  (insert "\n"))

(defun kiai--column-width (labels most)
  "Columns for the widest of LABELS and a space, at most MOST."
  (min most (1+ (apply #'max 4 (mapcar #'string-width labels)))))

(defun kiai--insert-task-line (task depth)
  (let* ((width (kiai--width))
         (tree (if (zerop depth) "" (concat (make-string (* 3 (1- depth)) ?\s) "└─ ")))
         ;; The status and role columns fit the words of the current language.
         (c-agent (+ 10 (kiai--column-width
                         (mapcar #'kiai--status-label
                                 '("draft" "queued" "running" "needs_you" "done" "failed" "stopped" "testing"))
                         18)))
         (c-role (+ c-agent 8))
         (c-title (+ c-role (kiai--column-width
                             (mapcar #'kiai--role-label
                                     '("general" "architect" "implementer" "researcher" "reviewer" "lead" "verifier" "judge"
                                       "picker" "pr-reviewer"))
                             14)))
         (c-diff (max (+ c-title 32) (- width 26)))
         (c-time (+ c-diff 13))
         (usage (plist-get task :usage))
         (line (concat "  "
                       (propertize (plist-get task :id) 'face 'kiai-id)
                       (kiai--at 10) (truncate-string-to-width (kiai--status (plist-get task :status))
                                                               (- c-agent 11) nil nil "…")
                       (kiai--at c-agent) (kiai--agent (plist-get task :agent) 0)
                       (kiai--at c-role) (propertize (truncate-string-to-width
                                                      (kiai--role-label (plist-get task :role))
                                                      (- c-title c-role 1) nil nil "…")
                                                     'face 'kiai-label)
                       (kiai--at c-title) (propertize tree 'face 'kiai-label)
                       (truncate-string-to-width (plist-get task :title) (- c-diff c-title 2 (string-width tree)) nil nil "…")
                       (kiai--at c-diff) (kiai--diffstat task)
                       (kiai--at c-time) (propertize (kiai--duration (plist-get task :elapsed)) 'face 'kiai-label)
                       (if (and usage (plist-get usage :size) (> (plist-get usage :size) 0)
                                (member (plist-get task :status) '("running" "needs_you")))
                           (propertize (format "  ctx %d%%" (/ (* 100 (plist-get usage :used)) (plist-get usage :size))) 'face 'kiai-label)
                         ""))))
    (insert (propertize line 'kiai-item (plist-get task :id) 'kiai-task (plist-get task :id)) "\n")
    (when (member (plist-get task :id) kiai--peeked)
      (kiai--insert-peek task))))

;;;; Peek: a task's branch, check, tokens and report, under its line

(defcustom kiai-peek-lines 6
  "Lines of a task's report that \\[kiai-toggle-peek] shows on the board."
  :type 'natnum)

(defun kiai--count (n)
  "N tokens, in short: 940, 284 k, 1.8 M."
  (let ((n (or n 0)))
    (cond ((< n 1000) (number-to-string n))
          ((< n 999500) (format "%d k" (round n 1000.0)))
          (t (format "%.1f M" (/ n 1000000.0))))))

(defun kiai--tokens-by-agent (conn)
  "What each agent of CONN spent: a list of (AGENT TOKENS LOCAL).
In the order of the agents, without those that spent nothing; LOCAL is
non-nil for the model on this computer."
  (let (out)
    (dolist (a (append (kiai--conn-agents conn) nil))
      (let ((sum 0))
        (dolist (x (kiai--conn-tasks conn))
          (when (equal (plist-get x :agent) (plist-get a :name))
            (setq sum (+ sum (or (plist-get x :tokens) 0)))))
        (when (> sum 0)
          (push (list (plist-get a :name) sum (eq (plist-get a :local) t)) out))))
    (nreverse out)))

(defun kiai--peek-lines (task)
  "What a peek shows of TASK: a list of lines.
The first names its branch, check and tokens; the rest are the first
lines of its report, or of what it was asked while it has none."
  (let* ((branch (or (plist-get task :branch) ""))
         (check (or (plist-get task :check) ""))
         (by (or (plist-get task :checked_by) ""))
         (tokens (or (plist-get task :tokens) 0))
         (report (string-trim (or (plist-get task :summary) "")))
         (text (if (string-empty-p report) (string-trim (or (plist-get task :prompt) "")) report))
         (facts (delq nil
                      (list (and (not (string-empty-p branch))
                                 (concat (propertize "Branch " 'face 'kiai-label)
                                         (propertize branch 'face 'kiai-branch)))
                            (and (not (string-empty-p check))
                                 (concat (propertize "Check " 'face 'kiai-label)
                                         (pcase check
                                           ("pass" (propertize (kiai-t "passed") 'face 'kiai-done))
                                           ("fail" (propertize (kiai-t "found problems") 'face 'kiai-failed))
                                           ("pending" (propertize (kiai-t "checking") 'face 'kiai-running))
                                           (_ check))
                                         (if (string-empty-p by) "" (concat " (" by ")"))))
                            (and (> tokens 0)
                                 (concat (propertize "Tokens " 'face 'kiai-label) (kiai--count tokens))))))
         (lines (seq-take (seq-remove #'string-empty-p (mapcar #'string-trim-right (split-string text "\n")))
                          kiai-peek-lines)))
    (append (and facts (list (string-join facts "   ")))
            (mapcar (lambda (l) (propertize l 'face (if (string-empty-p report) 'kiai-label 'default)))
                    lines))))

(defun kiai--insert-peek (task)
  "Insert the peek of TASK: its lines belong to the task's item."
  (let ((width (- (kiai--width) 12))
        (id (plist-get task :id)))
    (dolist (l (kiai--peek-lines task))
      (insert (propertize (concat "          " (truncate-string-to-width l width nil nil "…"))
                          'kiai-item id 'kiai-task id 'kiai-peek t)
              "\n"))))

(defun kiai-toggle-peek ()
  "Show or hide, under its line, what the task at point is and said."
  (interactive nil kiai-board-mode)
  (let ((id (kiai--task-at-point)))
    (setq kiai--peeked (if (member id kiai--peeked) (delete id kiai--peeked) (cons id kiai--peeked)))
    (kiai--redraw #'kiai--render-board)
    (when-let* ((pos (text-property-any (point-min) (point-max) 'kiai-item id)))
      (goto-char pos))))

(defun kiai-toggle-peek-all ()
  "Open the peek of every task of the board, or close them all."
  (interactive nil kiai-board-mode)
  (setq kiai--peeked (and (null kiai--peeked)
                          (mapcar (lambda (x) (plist-get x :id)) (kiai--conn-tasks (kiai--conn t)))))
  (kiai--redraw #'kiai--render-board))

;;;; Item navigation

(defun kiai--task-at-point (&optional noerror)
  (or (get-text-property (point) 'kiai-task)
      (and (derived-mode-p 'kiai-task-mode) kiai--task-id)
      (unless noerror (user-error "%s" (kiai-t "No task here")))))

(defun kiai-next-item (&optional n)
  "Move to the next task (or record) line."
  (interactive "p")
  (dotimes (_ (or n 1))
    (let ((here (get-text-property (point) 'kiai-item)))
      (when-let* ((pos (next-single-property-change (point) 'kiai-item)))
        (goto-char pos)
        (when (and (null (get-text-property (point) 'kiai-item)) (not (eobp)))
          (when-let* ((p2 (next-single-property-change (point) 'kiai-item))) (goto-char p2))))
      (ignore here)))
  (beginning-of-line))

(defun kiai-previous-item (&optional n)
  "Move to the previous task (or record) line."
  (interactive "p")
  (dotimes (_ (or n 1))
    (beginning-of-line)
    (let ((pos (previous-single-property-change (point) 'kiai-item)))
      (when pos
        (goto-char pos)
        (unless (get-text-property (point) 'kiai-item)
          (when-let* ((p2 (previous-single-property-change (point) 'kiai-item))) (goto-char p2))))))
  (beginning-of-line))

(defun kiai-visit (&optional other-window)
  "Open the task at point (in another window with OTHER-WINDOW)."
  (interactive "P")
  (let ((id (kiai--task-at-point)))
    (if (get-text-property (point) 'kiai-perm)
        (kiai-answer (get-text-property (point) 'kiai-perm))
      (kiai-show-task id other-window))))

(defun kiai-visit-other-window ()
  "Open the task at point in another window."
  (interactive)
  (kiai-visit t))

;;;; Task buffers


(defvar-keymap kiai-task-mode-map
  :doc "Keys for a kiAI task buffer."
  :parent special-mode-map
  "s" #'kiai-send
  "C-c C-c" #'kiai-send
  "S" #'kiai-start
  "k" #'kiai-cancel
  "D" #'kiai-delete
  "a" #'kiai-adopt
  "=" #'kiai-diff
  "f" #'kiai-find-worktree
  "w" #'kiai-copy-branch
  "y" #'kiai-answer
  "P" #'kiai-show-prompt
  "TAB" #'kiai-toggle-entry
  "RET" #'kiai-toggle-entry
  "n" #'kiai-next-entry
  "p" #'kiai-previous-entry
  "^" #'kiai
  "m" #'kiai-memory)

(define-derived-mode kiai-task-mode special-mode "kiAI-Task"
  "Major mode for one task: what was asked, what the agent did and said.

The transcript follows the agent live.  Tool calls and reasoning are
folded to one line; \\[kiai-toggle-entry] shows them in full.

\\{kiai-task-mode-map}"
  (setq-local revert-buffer-function
              (lambda (&rest _)
                (let ((conn (kiai--conn)))
                  (remhash kiai--task-id (kiai--conn-transcripts conn))
                  (kiai--redraw #'kiai--render-task))))
  (setq-local word-wrap-by-category t)
  (visual-line-mode 1)
  ;; Looking at a finished task is what makes it "seen".
  (add-hook 'window-buffer-change-functions (lambda (_) (kiai--seen-if-visible)) nil t)
  (add-hook 'window-selection-change-functions (lambda (_) (kiai--seen-if-visible)) nil t)
  (setq-local header-line-format
              (substitute-command-keys
               (kiai-t " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"))))

(defun kiai-show-task (id &optional other-window)
  "Show task ID in its own buffer."
  (interactive (list (kiai--read-task "Task: ")))
  (let* ((conn (kiai--conn))
         (task (or (kiai--task conn id) (user-error "%s" (kiai-t "No task %s" id))))
         (buf (get-buffer-create (format "*kiai: %s %s*" id (truncate-string-to-width (plist-get task :title) 30 nil nil "…")))))
    (with-current-buffer buf
      (unless (derived-mode-p 'kiai-task-mode) (kiai-task-mode))
      (setq kiai--root (kiai--conn-root conn) kiai--task-id id)
      (setq default-directory (file-name-as-directory
                               (let ((wt (plist-get task :worktree)))
                                 (if (and wt (file-directory-p wt)) wt (kiai--conn-root conn)))))
      (kiai--redraw #'kiai--render-task)
      (goto-char (point-max)))
    (if other-window (pop-to-buffer buf) (pop-to-buffer-same-window buf))
    ;; You asked to see it: that is looking at it.
    (kiai-mark-seen conn task)
    buf))

(defun kiai--transcript (conn id)
  (let ((tr (gethash id (kiai--conn-transcripts conn) 'none)))
    (when (eq tr 'none)
      (setq tr (kiai--call conn "task.transcript" (list :id id)))
      (puthash id tr (kiai--conn-transcripts conn)))
    tr))

(defvar-local kiai--entries-end nil
  "Where the transcript ends in a task buffer (the footer follows).")

(defun kiai--render-task ()
  (let* ((conn (kiai--conn t))
         (task (kiai--task conn kiai--task-id)))
    (if (null task)
        (insert (kiai-t "This task was deleted.") "\n")
      (let* ((id (plist-get task :id))
             (deps (plist-get task :depends_on))
             (next (cl-remove-if-not (lambda (x) (or (member id (plist-get x :depends_on)) (equal (plist-get x :parent) id)))
                                     (kiai--conn-tasks conn)))
             (usage (plist-get task :usage))
             (d (plist-get task :diffstat)))
        (kiai--field "Task" (concat (propertize id 'face 'kiai-id) "  " (propertize (plist-get task :title) 'face 'bold)))
        (kiai--field "Agent" (concat (kiai--agent (plist-get task :agent) 0)
                                      (kiai--at 18) (kiai--role-label (plist-get task :role))
                                      "    " (propertize "Status" 'face 'kiai-label)
                                      "  " (kiai--status (plist-get task :status))))
        (unless (string-empty-p (or (plist-get task :branch) ""))
          (kiai--field "Branch" (concat (propertize (plist-get task :branch) 'face 'kiai-branch)
                                         (propertize (format "  from %s" (or (plist-get task :base_label) "")) 'face 'kiai-label))))
        (when deps
          (kiai--field "After" (mapconcat (lambda (d) (kiai--task-ref conn d)) deps "   ")))
        (unless (or (string-empty-p (or (plist-get task :parent) "")) (member (plist-get task :parent) deps))
          (kiai--field "From" (kiai--task-ref conn (plist-get task :parent))))
        (when next
          (kiai--field "Next" (mapconcat (lambda (x) (kiai--task-ref conn (plist-get x :id))) next "   ")))
        (kiai--field "Stats" (string-join
                               (delq nil (list (let ((s (kiai--duration (plist-get task :elapsed)))) (unless (string-empty-p s) s))
                                               (format "%d turn%s" (plist-get task :turns) (if (= 1 (plist-get task :turns)) "" "s"))
                                               (when (and d (> (or (plist-get d :files) 0) 0))
                                                 (format "%d file%s %s" (plist-get d :files) (if (= 1 (plist-get d :files)) "" "s") (kiai--diffstat task)))
                                               (when (and usage (plist-get usage :size) (> (plist-get usage :size) 0))
                                                 (format "context %d%%" (/ (* 100 (plist-get usage :used)) (plist-get usage :size))))))
                               " · "))
        (unless (string-empty-p (or (plist-get task :check) ""))
          (kiai--field "Check"
                       (concat (pcase (plist-get task :check)
                                 ("pass" (propertize (kiai-t "passed") 'face 'kiai-done))
                                 ("fail" (propertize (kiai-t "found problems") 'face 'kiai-failed))
                                 ("pending" (propertize (kiai-t "checking") 'face 'kiai-running))
                                 (_ (propertize (kiai-t "no verdict") 'face 'kiai-label)))
                               (let ((by (or (plist-get task :checked_by) "")))
                                 (if (string-empty-p by) "" (concat "   " (kiai--task-ref conn by)))))))
        (unless (string-empty-p (or (plist-get task :note) ""))
          (kiai--field "Note" (propertize (plist-get task :note) 'face 'kiai-running)))
        (when (and (equal (plist-get task :status) "failed") (not (string-empty-p (or (plist-get task :error) ""))))
          (kiai--field "Error" (propertize (plist-get task :error) 'face 'kiai-failed)))
        (dolist (p (cl-remove-if-not (lambda (p) (equal (plist-get p :task) id)) (kiai--conn-perms conn)))
          (insert "\n" (propertize (concat (kiai-t "Needs you") "  ") 'face 'kiai-needs-you) (propertize (plist-get p :title) 'face 'bold)
                  (propertize (substitute-command-keys (kiai-t "   \\[kiai-answer] to answer")) 'face 'kiai-label) "\n")
          (unless (string-empty-p (or (plist-get p :detail) ""))
            (insert (propertize (concat "  " (plist-get p :detail)) 'face 'kiai-label) "\n")))
        (insert "\n")
        (let ((tr (kiai--transcript conn id)))
          (dolist (e tr)
            (kiai--insert-entry e (plist-get task :agent) (eq e (car tr)))))
        (if (markerp kiai--entries-end)
            (set-marker kiai--entries-end (point))
          (setq kiai--entries-end (copy-marker (point))))
        (kiai--insert-task-footer task)))))

(defun kiai--insert-task-footer (task)
  (pcase (plist-get task :status)
    ("running" (insert "\n" (propertize (kiai-t "%s is working…" (plist-get task :agent)) 'face 'kiai-running) "\n"))
    ("queued" (insert (propertize (concat (kiai-t "Starts when the tasks it waits for are done.") "\n") 'face 'kiai-label)))
    ("draft" (insert (propertize (substitute-command-keys (concat (kiai-t "A draft: \\[kiai-start] starts it.") "\n")) 'face 'kiai-label)))))

(defun kiai--redraw-entries-from (k)
  "Redraw the transcript from entry K on; leave everything above it alone.
An agent streams many small updates to its last entries; drawing only
those keeps long transcripts as quick as short ones.  Windows that were
at the end stay at the end, so they follow the agent."
  (let* ((conn (kiai--conn t))
         (task (and conn (kiai--task conn kiai--task-id)))
         (tr (and task (gethash kiai--task-id (kiai--conn-transcripts conn))))
         (start (and tr (markerp kiai--entries-end)
                     (or (text-property-any (point-min) (point-max) 'kiai-entry k)
                         (marker-position kiai--entries-end)))))
    (if (null start)
        (kiai--redraw #'kiai--render-task)
      (let* ((inhibit-read-only t)
             (wins (mapcar (lambda (w) (list w (window-point w) (window-start w)
                                             (>= (window-point w) (1- (point-max)))))
                           (get-buffer-window-list (current-buffer) nil t)))
             (pt (point))
             (follow (>= pt (1- (point-max)))))
        (delete-region start (point-max))
        (goto-char start)
        (dolist (e (nthcdr k tr))
          (kiai--insert-entry e (plist-get task :agent) (eq e (car tr))))
        (set-marker kiai--entries-end (point))
        (kiai--insert-task-footer task)
        (set-buffer-modified-p nil)
        (goto-char (if follow (point-max) (min pt (point-max))))
        (pcase-dolist (`(,w ,wp ,ws ,at-end) wins)
          (set-window-point w (if at-end (point-max) (min wp (point-max))))
          (unless at-end (set-window-start w (min ws (point-max)) t)))))))

(defun kiai--task-ref (conn id)
  (let ((x (kiai--task conn id)))
    (concat (propertize id 'face 'kiai-id) " "
            (if x (concat (kiai--status (plist-get x :status)) " "
                          (truncate-string-to-width (plist-get x :title) 36 nil nil "…"))
              ""))))

(defun kiai--fontify-text (text)
  "Light Markdown highlighting that leaves the text itself untouched."
  (let ((s (copy-sequence text)) (start 0))
    (while (string-match "`\\([^`\n]+\\)`" s start)
      (add-face-text-property (match-beginning 0) (match-end 0) 'kiai-code nil s)
      (setq start (match-end 0)))
    (setq start 0)
    (while (string-match "\\*\\*\\([^*\n]+\\)\\*\\*" s start)
      (add-face-text-property (match-beginning 0) (match-end 0) 'bold nil s)
      (setq start (match-end 0)))
    (setq start 0)
    (while (string-match "^#+ .*$" s start)
      (add-face-text-property (match-beginning 0) (match-end 0) 'bold nil s)
      (setq start (match-end 0)))
    s))

(defun kiai--insert-entry (e agent first)
  (let* ((i (plist-get e :i)) (kind (plist-get e :kind))
         (text (string-trim (or (plist-get e :text) "")))
         (open (memq i kiai--expanded))
         (start (point)))
    (pcase kind
      ("user"
       (insert "\n" (propertize (if first (kiai-t "Request") (kiai-t "You")) 'face 'kiai-section) "\n" text "\n"))
      ("agent"
       (insert "\n" (propertize agent 'face (list (or (cdr (assoc agent kiai-agent-faces)) 'font-lock-variable-name-face) 'bold))
               "\n" (kiai--fontify-text text) "\n"))
      ("thought"
       (let ((lines (split-string text "\n" t)))
         (insert (propertize (concat "  " (kiai-t "Thinking") "  " (if open text
                                                  (let ((head (truncate-string-to-width (or (car lines) "") (- (kiai--width) 12) nil nil "…")))
                                                    (concat head (if (and (cdr lines) (equal head (car lines))) " …" "")))))
                             'face 'kiai-thought)
                 "\n")))
      ("tool"
       (let* ((status (plist-get e :status))
              (lines (split-string text "\n"))
              (room (- (kiai--width) 16))
              (head (truncate-string-to-width (car lines) room nil nil "…"))
              (more (or (cdr lines) (not (equal head (car lines)))
                        (not (string-empty-p (or (plist-get e :detail) ""))))))
         (insert "  "
                 (propertize (pcase status ("completed" "✓") ("failed" "✗") (_ "…"))
                             'face (pcase status ("completed" 'kiai-done) ("failed" 'kiai-failed) (_ 'kiai-running)))
                 " " (propertize (pcase (plist-get e :tool_kind) ((or 'nil "" "other") "tool") (k k)) 'face 'kiai-label)
                 (kiai--at 13) (propertize (if open (car lines) head) 'face 'kiai-tool)
                 (if (and more (not open)) (propertize " …" 'face 'kiai-label) "")
                 "\n")
         (when open
           (let ((rest (string-trim (concat (string-join (cdr lines) "\n") "\n" (or (plist-get e :detail) "")))))
             (unless (string-empty-p rest)
               (insert (propertize (replace-regexp-in-string "^" "      " rest) 'face 'kiai-label) "\n"))))))
      ("plan"
       (insert "\n" (propertize (kiai-t "Plan") 'face 'kiai-section) "\n")
       (dolist (l (split-string text "\n" t))
         (insert "  " (propertize l 'face (if (string-prefix-p "[x]" l) 'kiai-label 'default)) "\n")))
      ("error" (insert (propertize text 'face 'kiai-failed) "\n"))
      (_ (insert (propertize (concat "  " text) 'face 'kiai-label) "\n")))
    (put-text-property start (point) 'kiai-item (format "e%d" i))
    (put-text-property start (point) 'kiai-entry i)))

(defun kiai-toggle-entry ()
  "Show or fold the tool output or reasoning at point."
  (interactive)
  (when-let* ((i (get-text-property (point) 'kiai-entry)))
    (setq kiai--expanded (if (memq i kiai--expanded) (delq i kiai--expanded) (cons i kiai--expanded)))
    (let ((pos (point)))
      (kiai--redraw #'kiai--render-task)
      (goto-char (min pos (point-max))))))

(defun kiai-next-entry ()
  "Move to the next transcript entry."
  (interactive)
  (when-let* ((pos (next-single-property-change (point) 'kiai-entry)))
    (goto-char pos)
    (unless (get-text-property (point) 'kiai-entry)
      (when-let* ((p2 (next-single-property-change (point) 'kiai-entry))) (goto-char p2)))
    (skip-chars-forward "\n")))

(defun kiai-previous-entry ()
  "Move to the previous transcript entry."
  (interactive)
  (when-let* ((pos (previous-single-property-change (point) 'kiai-entry)))
    (goto-char pos)
    (unless (get-text-property (point) 'kiai-entry)
      (when-let* ((p2 (previous-single-property-change (point) 'kiai-entry))) (goto-char p2)))
    (when-let* ((p3 (previous-single-property-change (1+ (point)) 'kiai-entry))) (goto-char p3))
    (skip-chars-forward "\n")))

(defun kiai-show-prompt (id)
  "Show the full first prompt kiAI sends to task ID's agent."
  (interactive (list (kiai--task-at-point)))
  (let ((p (plist-get (kiai-call "task.prompt" (list :id id)) :prompt)))
    (with-current-buffer (get-buffer-create (format "*kiai-prompt: %s*" id))
      (let ((inhibit-read-only t)) (erase-buffer) (insert p))
      (goto-char (point-min))
      (view-mode 1)
      (pop-to-buffer (current-buffer)))))

;;;; Task commands

(defun kiai--read-task (prompt &optional pred)
  (let* ((conn (kiai--conn))
         (tasks (cl-remove-if-not (or pred #'identity) (kiai--conn-tasks conn)))
         (cands (mapcar (lambda (x) (cons (format "%s  %s  %s  %s" (plist-get x :id) (kiai--status-label (plist-get x :status))
                                                  (plist-get x :agent) (plist-get x :title))
                                          (plist-get x :id)))
                        (reverse tasks))))
    (or (and (null cands) (user-error "%s" (kiai-t "No tasks")))
        (cdr (assoc (completing-read prompt cands nil t) cands)))))

(defun kiai--this-task (prompt &optional pred)
  (or (kiai--task-at-point t) (kiai--read-task prompt pred)))

(defun kiai--region-tasks ()
  "The ids of the tasks whose lines the region touches, in their order."
  (let ((pos (region-beginning)) (end (region-end)) ids)
    (while (< pos end)
      (when-let* ((id (get-text-property pos 'kiai-task)))
        (unless (member id ids) (push id ids)))
      (setq pos (or (next-single-property-change pos 'kiai-task nil end) end)))
    (nreverse ids)))

(defun kiai--these-tasks (prompt)
  "The tasks a command acts on: those of the region on a board, or one.
One is the task at point, or one read with PROMPT.  Always a list."
  (if (and (use-region-p) (derived-mode-p 'kiai-board-mode))
      (or (prog1 (kiai--region-tasks) (deactivate-mark))
          (user-error "%s" (kiai-t "No task here")))
    (list (kiai--this-task prompt))))

(defun kiai-send (id)
  "Write a follow-up message to task ID's agent in a compose buffer."
  (interactive (list (kiai--this-task "Send to task: ")))
  (let ((task (kiai--task (kiai--conn) id)))
    (kiai--compose 'send (kiai-t "More for %s" (plist-get task :agent))
                    `(("Task" . ,(format "%s  %s" id (plist-get task :title))))
                    "" id)))

(defun kiai-start (id)
  "Start a draft task, or resume a stopped or failed one.
ID is a task's id or a list of ids: on a board with an active region,
every task of the region."
  (interactive (list (kiai--these-tasks "Start task: ")))
  (dolist (id (ensure-list id))
    (kiai--async (kiai--conn) "task.start" (list :id id) (lambda (_) (message "%s" (kiai-t "kiAI: started %s" id))))))

(defun kiai-cancel (id)
  "Stop task ID (or remove it from the queue).
ID is a task's id or a list of ids: on a board with an active region,
every task of the region."
  (interactive (list (kiai--these-tasks "Stop task: ")))
  (dolist (id (ensure-list id))
    (kiai--async (kiai--conn) "task.cancel" (list :id id) (lambda (_) (message "%s" (kiai-t "kiAI: stopped %s" id))))))

(defun kiai-delete (id)
  "Delete task ID with its worktree and branch.
ID is a task's id or a list of ids: on a board with an active region,
every task of the region, after one question."
  (interactive (list (kiai--these-tasks "Delete task: ")))
  (let ((ids (ensure-list id)))
    (when (yes-or-no-p (if (cdr ids)
                           (format "Delete %d tasks (%s) with their worktrees and branches? "
                                   (length ids) (string-join ids ", "))
                         (format "Delete task %s with its worktree and branch? " (car ids))))
      (dolist (id ids)
        (kiai--async (kiai--conn) "task.delete" (list :id id) (lambda (_) (message "%s" (kiai-t "kiAI: deleted %s" id))))))))

(defun kiai-adopt (id)
  "Bring task ID's branch into the current branch as one squashed commit."
  (interactive (list (kiai--this-task "Adopt task: " (lambda (x) (equal (plist-get x :status) "done")))))
  (let* ((conn (kiai--conn))
         (task (kiai--task conn id)))
    (when (y-or-n-p (format "Squash %s into %s? " (plist-get task :branch) (kiai--conn-branch conn)))
      (let ((r (kiai--call conn "task.adopt" (list :id id))))
        (kiai--revert-project-buffers (kiai--conn-root conn))
        (message "%s" (kiai-t "kiAI: adopted %s as %s" id (substring (plist-get r :commit) 0 8)))))))

(defun kiai--revert-project-buffers (root)
  (dolist (b (buffer-list))
    (let ((f (buffer-file-name b)))
      (when (and f (string-prefix-p (file-name-as-directory root) (file-truename f))
                 (not (buffer-modified-p b)) (file-exists-p f))
        (with-current-buffer b (revert-buffer t t t))))))

(defun kiai-diff (id)
  "Show what task ID changed, in `diff-mode'."
  (interactive (list (kiai--this-task "Diff of task: ")))
  (let* ((conn (kiai--conn))
         (task (kiai--task conn id))
         (r (kiai--call conn "task.diff" (list :id id)))
         (buf (get-buffer-create (format "*kiai-diff: %s*" id))))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (or (plist-get r :diff) "")))
      (diff-mode)
      (setq kiai--root (kiai--conn-root conn))
      (let ((wt (plist-get task :worktree)))
        (when (and wt (file-directory-p wt)) (setq default-directory (file-name-as-directory wt))))
      (setq buffer-read-only t)
      (goto-char (point-min))
      (when (= (point-min) (point-max)) (message "%s" (kiai-t "kiAI: no changes yet"))))
    (pop-to-buffer buf)
    (kiai-mark-seen conn task)))

(defun kiai-find-worktree (id)
  "Open task ID's worktree in Dired."
  (interactive (list (kiai--this-task "Worktree of task: ")))
  (let ((wt (plist-get (kiai--task (kiai--conn) id) :worktree)))
    (if (and wt (file-directory-p wt)) (dired wt) (user-error "%s" (kiai-t "Task %s has no worktree yet" id)))))

(defun kiai-copy-branch (id)
  "Copy task ID's branch name."
  (interactive (list (kiai--this-task "Branch of task: ")))
  (let ((b (plist-get (kiai--task (kiai--conn) id) :branch)))
    (kill-new b)
    (message "%s" (kiai-t "Copied %s" b))))

(defun kiai-answer (&optional perm-id)
  "Answer a pending permission request (PERM-ID, or choose one)."
  (interactive)
  (let* ((conn (kiai--conn))
         (perms (kiai--conn-perms conn))
         (task-here (kiai--task-at-point t))
         (p (cond (perm-id (cl-find perm-id perms :key (lambda (x) (plist-get x :id)) :test #'equal))
                  ((null perms) (user-error "%s" (kiai-t "No permission requests")))
                  ((and task-here (cl-find task-here perms :key (lambda (x) (plist-get x :task)) :test #'equal)))
                  ((null (cdr perms)) (car perms))
                  (t (let ((cands (mapcar (lambda (x) (cons (format "%s  %s" (plist-get x :task) (plist-get x :title)) x)) perms)))
                       (cdr (assoc (completing-read (kiai-t "Answer: ") cands nil t) cands))))))
         (task (kiai--task conn (plist-get p :task)))
         (keys '(("allow_once" . ?y) ("allow_always" . ?a) ("reject_once" . ?n) ("reject_always" . ?N)))
         (n 0)
         (choices (mapcar (lambda (o)
                            (list (or (cdr (assoc (plist-get o :kind) keys)) (+ ?1 (cl-incf n)))
                                  (plist-get o :name) (plist-get o :optionId)))
                          (plist-get p :options)))
         (pick (read-multiple-choice
                (format "%s (%s) asks: %s" (plist-get task :agent) (plist-get p :task) (plist-get p :title))
                (mapcar (lambda (c) (list (nth 0 c) (nth 1 c))) choices)
                (plist-get p :detail))))
    (kiai--async conn "permission.respond"
                  (list :id (plist-get p :id) :option (nth 2 (assq (car pick) choices))))))

;;;; Compose buffers (message-mode style: headers, separator, body, C-c C-c)

(defvar-local kiai--quick nil
  "Non-nil in buffers shown in the quick window (see `kiai-quick').")

(defconst kiai--separator "--text follows this line--")
(defvar-local kiai--compose-kind nil)
(defvar-local kiai--compose-target nil)

(defvar-keymap kiai-compose-mode-map
  :doc "Keys for kiAI compose buffers."
  "C-c C-c" #'kiai-compose-send
  "C-c C-k" #'kiai-compose-abort
  "C-M-i" #'completion-at-point)

(define-derived-mode kiai-compose-mode text-mode "kiAI-Compose"
  "Write a task, a plan, a comparison, a follow-up or a memory record.

The lines above the separator are fields; complete their values with
\\[completion-at-point].  Write the text below the separator, then
\\[kiai-compose-send] sends it and \\[kiai-compose-abort] throws it away.

\\{kiai-compose-mode-map}"
  (add-hook 'completion-at-point-functions #'kiai--compose-capf nil t)
  (setq-local header-line-format
              (substitute-command-keys (kiai-t " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"))))

(defvar kiai--compose-display-function nil
  "When non-nil, the function that shows a new compose buffer.")

(defun kiai--compose (kind title headers body &optional target)
  (let* ((conn (kiai--conn))
         (quick (or kiai--quick (eq kiai--compose-display-function #'kiai--quick-display)))
         (buf (generate-new-buffer (format "*kiai-compose: %s*" title))))
    (with-current-buffer buf
      (kiai-compose-mode)
      (setq kiai--quick quick)
      (setq kiai--root (kiai--conn-root conn) kiai--compose-kind kind kiai--compose-target target)
      (dolist (h headers)
        (insert (propertize (concat (car h) ": ") 'face 'kiai-label 'rear-nonsticky t) (cdr h) "\n"))
      (insert (propertize kiai--separator 'read-only t 'face 'kiai-label 'rear-nonsticky t 'front-sticky t) "\n")
      (insert body)
      (goto-char (point-max))
      (when (string-empty-p body)
        (goto-char (point-max))))
    (if (or kiai--compose-display-function quick)
        (funcall (or kiai--compose-display-function #'kiai--quick-display) buf)
      (pop-to-buffer buf '((display-buffer-reuse-window display-buffer-below-selected) (window-height . 0.4))))
    buf))

(defun kiai--compose-parts ()
  (save-excursion
    (goto-char (point-min))
    (let ((sep (or (search-forward kiai--separator nil t) (user-error "%s" (kiai-t "The separator line is missing"))))
          headers)
      (goto-char (point-min))
      (while (re-search-forward "^\\([A-Za-z-]+\\): *\\(.*\\)$" sep t)
        (push (cons (match-string-no-properties 1) (string-trim (match-string-no-properties 2))) headers))
      (cons headers (string-trim (buffer-substring-no-properties (min (1+ sep) (point-max)) (point-max)))))))

(defun kiai--split-list (s)
  (vconcat (split-string (or s "") "[ ,]+" t)))

(declare-function kiai--quick-display "kiai-flow")
(declare-function kiai-sidebar-show "kiai-flow")
(defvar kiai-sidebar-buffer-name)
(declare-function kiai--quick-show-task "kiai-flow")

(defvar kiai-after-send-functions nil
  "Functions called with CONN, KIND and RESULT after a compose buffer is sent.
KIND is task, plan, compare, send or memory; RESULT is the kernel's reply.")

(defun kiai-compose-send ()
  "Send the compose buffer to kiAI.
The buffer leaves the screen at once and the kernel answers in the
background, so you can go on typing; if the kernel refuses, the buffer
comes back with your text in it."
  (interactive)
  (pcase-let* ((`(,headers . ,body) (kiai--compose-parts))
               (h (lambda (k) (or (cdr (assoc k headers)) "")))
               (conn (kiai--conn))
               (kind kiai--compose-kind)
               (target kiai--compose-target)
               (buf (current-buffer))
               (quick kiai--quick)
               (`(,method ,params ,done)
                (pcase kind
                  ('send
                   (when (string-empty-p body) (user-error "%s" (kiai-t "Nothing to send")))
                   (list "task.send" (list :id target :text body)
                         (lambda (_) (message "%s" (kiai-t "kiAI: sent to %s" target)))))
                  ('task
                   (when (string-empty-p body) (user-error "%s" (kiai-t "Write the request below the separator")))
                   (list "task.create"
                         (list :prompt body :title (funcall h "Title") :agent (funcall h "Agent")
                               :role (funcall h "Role") :depends_on (kiai--split-list (funcall h "After"))
                               :start (if (equal (funcall h "Start") "no") :false t))
                         (lambda (r) (message "%s" (kiai-t "kiAI: gave %s to %s" (plist-get r :id) (plist-get r :agent))))))
                  ('plan
                   (when (string-empty-p body) (user-error "%s" (kiai-t "Write the goal below the separator")))
                   (list "plan.create" (list :goal body :template (funcall h "Template"))
                         (lambda (r) (message "%s" (kiai-t "kiAI: plan %s"
                                                           (mapconcat (lambda (x) (format "%s(%s)" (plist-get x :id) (plist-get x :agent))) r " → "))))))
                  ('compare
                   (when (string-empty-p body) (user-error "%s" (kiai-t "Write the request below the separator")))
                   (list "compare.create"
                         (list :prompt body :title (funcall h "Title") :agents (kiai--split-list (funcall h "Agents"))
                               :test (funcall h "Test"))
                         (lambda (r) (message "%s" (kiai-t "kiAI: comparing %s" (mapconcat #'identity (plist-get r :agents) ", "))))))
                  ('memory
                   (list "memory.add"
                         (list :kind (funcall h "Kind") :title (funcall h "Title") :body body
                               :tags (kiai--split-list (funcall h "Tags")))
                         (lambda (r) (message "%s" (kiai-t "kiAI: recorded %s" (plist-get r :id)))))))))
    (kiai--send conn method params
                (lambda (r e)
                  (if e
                      (progn
                        (when (buffer-live-p buf)
                          (if quick (kiai--quick-display buf) (pop-to-buffer buf)))
                        (message "%s" (kiai-t "kiAI: %s (what you wrote is kept)" (plist-get e :message))))
                    (funcall done r)
                    (when (buffer-live-p buf) (kill-buffer buf))
                    (cond
                     ((and quick (memq kind '(task send)))
                      (kiai--quick-show-task conn (if (eq kind 'task) (plist-get r :id) target)))
                     ((and (memq kind '(task plan compare))
                           (not (seq-some #'get-buffer-window
                                          (append (kiai--buffers conn 'kiai-board-mode)
                                                  (and (boundp 'kiai-sidebar-buffer-name)
                                                       (get-buffer kiai-sidebar-buffer-name)
                                                       (list (get-buffer kiai-sidebar-buffer-name)))))))
                      (if (fboundp 'kiai-sidebar-show) (kiai-sidebar-show) (kiai--board-quietly conn))))
                    (run-hook-with-args 'kiai-after-send-functions conn kind r))))
    ;; Off the screen now; the reply comes when it comes.  (The quick
    ;; window stays: the task takes its place when the reply comes.)
    (unless quick
      (if-let* ((w (get-buffer-window buf)))
          (quit-window nil w)
        (bury-buffer buf)))))

(defun kiai--board-quietly (conn)
  "Show CONN's board in another window without selecting it."
  (save-selected-window
    (let ((buf (get-buffer-create (format "*kiai: %s*" (kiai--conn-name conn)))))
      (with-current-buffer buf
        (unless (derived-mode-p 'kiai-board-mode) (kiai-board-mode))
        (setq kiai--root (kiai--conn-root conn))
        (setq default-directory (file-name-as-directory (kiai--conn-root conn)))
        (kiai--redraw #'kiai--render-board))
      (display-buffer buf '((display-buffer-reuse-window display-buffer-use-some-window)
                            (inhibit-same-window . t))))))


(defun kiai-compose-abort ()
  "Throw the compose buffer away."
  (interactive)
  (when (or (string-empty-p (cdr (kiai--compose-parts))) (y-or-n-p (kiai-t "Discard this text? ")))
    (let ((buf (current-buffer)))
      (quit-window t)
      (when (buffer-live-p buf) (kill-buffer buf)))))

(defun kiai--compose-capf ()
  (let ((sep (save-excursion (goto-char (point-min)) (search-forward kiai--separator nil t))))
    (when (and sep (< (point) sep))
      (save-excursion
        (let ((end (point)))
          (beginning-of-line)
          (when (looking-at "^\\([A-Za-z-]+\\): *")
            (let* ((field (match-string-no-properties 1))
                   (start (save-excursion (goto-char end) (skip-chars-backward "^ ,:") (point)))
                   (conn (kiai--conn t))
                   (cands (pcase field
                            ((or "Agent" "Agents") (mapcar (lambda (a) (plist-get a :name)) (kiai--conn-agents conn)))
                            ("Role" '("general" "architect" "implementer" "researcher" "reviewer" "lead"))
                            ("After" (mapcar (lambda (x) (plist-get x :id)) (kiai--conn-tasks conn)))
                            ("Template" '("design-implement-review" "research" "lead"))
                            ("Kind" '("decision" "issue" "experiment" "research" "note"))
                            ("Start" '("yes" "no")))))
              (when cands (list start end cands :exclusive 'no)))))))))

;;;###autoload
(defun kiai-new-task ()
  "Write a new task for one agent."
  (interactive)
  (let ((conn (kiai--conn)))
    (kiai--compose 'task (kiai-t "New task")
                    `(("Title" . "") ("Agent" . "") ("Role" . "general") ("After" . "") ("Start" . "yes"))
                    "")
    (ignore conn)
    (message "%s" (substitute-command-keys (kiai-t "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task")))))

;;;; Context: where you are, for the agent

(declare-function flymake-diagnostics "flymake")
(declare-function flymake-diagnostic-beg "flymake")
(declare-function flymake-diagnostic-type "flymake")
(declare-function flymake-diagnostic-text "flymake")
(declare-function dired-get-marked-files "dired")

(defcustom kiai-context-diagnostics t
  "Add Flymake's errors and warnings near point when you ask an agent."
  :type 'boolean)

(defcustom kiai-context-defun-lines 80
  "The longest function, in lines, whose text goes with a question about it.
When you ask from a file of code with no region, kiAI adds the text of
the function around point if it is no longer than this, so the agent
need not read the file to see it.  With 0, only its name goes."
  :type 'natnum)

(defun kiai--defun-bounds ()
  "The bounds (BEG . END) of the function around point, if it is short.
Short is at most `kiai-context-defun-lines' lines; nil otherwise, and
outside a buffer of code."
  (when (and (> kiai-context-defun-lines 0) (derived-mode-p 'prog-mode))
    (when-let* ((b (ignore-errors (bounds-of-thing-at-point 'defun)))
                ((<= (count-lines (car b) (cdr b)) kiai-context-defun-lines)))
      b)))

(defcustom kiai-context-output-lines 40
  "Lines of output to add when you ask from a compilation, shell or test buffer."
  :type 'natnum)

(defun kiai--diagnostics (beg end)
  "Flymake diagnostics between BEG and END, as short lines."
  (when (and kiai-context-diagnostics (bound-and-true-p flymake-mode)
             (fboundp 'flymake-diagnostics))
    (seq-take
     (mapcar (lambda (d)
               (format "line %d: %s: %s"
                       (line-number-at-pos (flymake-diagnostic-beg d))
                       (let ((ty (format "%s" (flymake-diagnostic-type d))))
                         (cond ((string-match-p "error" ty) "error")
                               ((string-match-p "warning" ty) "warning")
                               (t "note")))
                       (car (split-string (flymake-diagnostic-text d) "\n"))))
             (flymake-diagnostics beg end))
     10)))

(defun kiai-context (&optional beg end root)
  "Text that tells an agent where you are, for a request about it.
The file and line (relative to ROOT), the function around point, the
region from BEG to END, and Flymake's diagnostics there.  In Dired, the
marked files; in a compilation, shell or test buffer, its last lines."
  (let* ((root (or root (when-let* ((c (kiai--conn t))) (kiai--conn-root c))))
         (rel (lambda (f) (if root (file-relative-name f root) (abbreviate-file-name f))))
         (file (and buffer-file-name (funcall rel buffer-file-name)))
         (l1 (line-number-at-pos (or beg (point))))
         (l2 (and end (line-number-at-pos (max beg (1- end)))))
         (fn (and file (ignore-errors (add-log-current-defun))))
         (diags (and file (kiai--diagnostics (if beg (save-excursion (goto-char beg) (line-beginning-position))
                                               (line-beginning-position))
                                             (or end (line-end-position)))))
         (lines nil) (block nil))
    (cond
     (file
      (push (format "- File: `%s` %s%s" file
                    (if (and l2 (/= l1 l2)) (format "lines %d-%d" l1 l2) (format "line %d" l1))
                    (if fn (format " (in `%s`)" fn) ""))
            lines)
      (if beg
          (setq block (format "```%s\n%s\n```\n" (or (file-name-extension buffer-file-name) "")
                              (buffer-substring-no-properties beg end)))
        (when-let* ((b (kiai--defun-bounds)))
          (push (format "- The function around it, lines %d-%d:"
                        (line-number-at-pos (car b))
                        (line-number-at-pos (max (car b) (1- (cdr b)))))
                lines)
          (setq block (format "```%s\n%s\n```\n" (or (file-name-extension buffer-file-name) "")
                              (string-trim-right (buffer-substring-no-properties (car b) (cdr b))))))))
     ((derived-mode-p 'dired-mode)
      (push (format "- Files: %s"
                    (mapconcat (lambda (f) (format "`%s`" (funcall rel f)))
                               (ignore-errors (dired-get-marked-files)) ", "))
            lines))
     ((derived-mode-p 'compilation-mode 'comint-mode 'eshell-mode 'term-mode)
      (push (format "- Output of `%s`%s" (buffer-name)
                    (if beg "" (format " (last %d lines)" kiai-context-output-lines)))
            lines)
      (setq block (format "```\n%s\n```\n"
                          (string-trim
                           (if beg (buffer-substring-no-properties beg end)
                             (buffer-substring-no-properties
                              (save-excursion (goto-char (point-max))
                                              (forward-line (- kiai-context-output-lines))
                                              (point))
                              (point-max)))))))
     (beg
      (push (format "- From `%s`" (buffer-name)) lines)
      (setq block (format "```\n%s\n```\n" (buffer-substring-no-properties beg end)))))
    (when diags
      (push "- Diagnostics:" lines)
      (dolist (d diags) (push (concat "  - " d) lines)))
    (if (and (null lines) (null block)) ""
      (concat "Context:\n" (string-join (nreverse lines) "\n") "\n" (or block "")))))

;;;###autoload
(defun kiai-ask (beg end)
  "Ask an agent about the region, or about where you are, in a new task.
`kiai-context' adds the file, line, function, region and diagnostics, so
you only write the question."
  (interactive (if (use-region-p) (list (region-beginning) (region-end)) (list nil nil)))
  (let* ((conn (kiai--conn))
         (context (kiai-context beg end (kiai--conn-root conn))))
    (deactivate-mark)
    (with-current-buffer (kiai--compose 'task (kiai-t "Question") `(("Title" . "") ("Agent" . "") ("Role" . "general") ("After" . "") ("Start" . "yes"))
                                        (if (string-empty-p context) "" (concat "\n\n" context)))
      (goto-char (point-min))
      (search-forward kiai--separator)
      (forward-line 1))))

;;;###autoload
(defun kiai-plan ()
  "Write a goal; kiAI turns it into design → implement → review tasks."
  (interactive)
  (let* ((conn (kiai--conn)) (r (kiai--conn-roles conn)))
    (kiai--compose 'plan (kiai-t "Plan") '(("Template" . "design-implement-review")) "")
    (message "%s" (kiai-t "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
                          (plist-get r :architect) (plist-get r :implementer) (plist-get r :reviewer)))))

;;;###autoload
(defun kiai-compare ()
  "Give the same request to several agents and compare the results."
  (interactive)
  (let ((conn (kiai--conn)))
    (kiai--compose 'compare (kiai-t "Compare")
                    `(("Title" . "")
                      ("Agents" . ,(mapconcat (lambda (a) (plist-get a :name))
                                              (seq-take (cl-remove-if-not (lambda (a) (and (plist-get a :available)
                                                                                         (string-empty-p (or (plist-get a :note) ""))))
                                                                         (kiai--conn-agents conn))
                                                        2)
                                              ", "))
                      ("Test" . ,(or (kiai--conn-test conn) "")))
                    "")))

;;;; Comparisons

(defvar-local kiai--compare-id nil)

(defvar-keymap kiai-compare-mode-map
  :parent special-mode-map
  "RET" #'kiai-visit
  "a" #'kiai-adopt
  "=" #'kiai-diff
  "n" #'kiai-next-item
  "p" #'kiai-previous-item
  "^" #'kiai)

(define-derived-mode kiai-compare-mode special-mode "kiAI-Compare"
  "Major mode showing one comparison side by side.

\\{kiai-compare-mode-map}"
  (setq-local revert-buffer-function (lambda (&rest _) (kiai--redraw #'kiai--render-compare)))
  (setq-local word-wrap-by-category t)
  (visual-line-mode 1))

(defun kiai-show-compare (id)
  "Show comparison ID."
  (interactive (list (let* ((cs (kiai--conn-compares (kiai--conn)))
                            (cands (mapcar (lambda (c) (cons (format "%s  %s" (plist-get c :id) (plist-get c :title)) (plist-get c :id))) cs)))
                       (cdr (assoc (completing-read (kiai-t "Comparison: ") cands nil t) cands)))))
  (let ((conn (kiai--conn))
        (buf (get-buffer-create (format "*kiai-compare: %s*" id))))
    (with-current-buffer buf
      (unless (derived-mode-p 'kiai-compare-mode) (kiai-compare-mode))
      (setq kiai--root (kiai--conn-root conn) kiai--compare-id id)
      (kiai--redraw #'kiai--render-compare))
    (pop-to-buffer buf)))

(defun kiai--render-compare ()
  (let* ((conn (kiai--conn t))
         (c (cl-find kiai--compare-id (kiai--conn-compares conn) :key (lambda (x) (plist-get x :id)) :test #'equal))
         (cols (cl-mapcar (lambda (a tid) (list a (kiai--task conn tid)
                                                (cl-find tid (plist-get c :results) :key (lambda (r) (plist-get r :task)) :test #'equal)))
                          (plist-get c :agents) (plist-get c :tasks)))
         (w 24))
    (kiai--field "Compare" (concat (propertize (plist-get c :id) 'face 'kiai-id) "  " (propertize (plist-get c :title) 'face 'bold) "  "
                                    (kiai--status (plist-get c :status))))
    (kiai--field "Test" (if (string-empty-p (or (plist-get c :test) "")) (propertize (kiai-t "(none: set :test in .kiai/config.eld)") 'face 'kiai-label) (plist-get c :test)))
    (unless (string-empty-p (or (plist-get c :memory_id) ""))
      (kiai--field "Memory" (propertize (plist-get c :memory_id) 'face 'kiai-id)))
    (insert "\n")
    (let ((x 10))
      (dolist (col cols) (insert (kiai--at x) (kiai--agent (car col) 0)) (cl-incf x w)))
    (insert "\n")
    (cl-flet ((row (label f)
                (insert (propertize label 'face 'kiai-label))
                (let ((x 10))
                  (dolist (col cols)
                    (insert (kiai--at x) (truncate-string-to-width (funcall f (nth 1 col) (nth 2 col)) (- w 2) nil nil "…"))
                    (cl-incf x w)))
                (insert "\n")))
      (row "Task" (lambda (task _r) (propertize (or (plist-get task :id) "—") 'face 'kiai-id)))
      (row "Status" (lambda (task _r) (kiai--status (plist-get task :status))))
      (row "Test" (lambda (_task r)
                    (let ((tst (plist-get r :test)))
                      (cond ((null r) "—") ((null tst) "—")
                            ((plist-get tst :passed) (propertize (format "pass (%.1fs)" (plist-get tst :seconds)) 'face 'kiai-done))
                            (t (propertize (format "fail (exit %s)" (plist-get tst :code)) 'face 'kiai-failed))))))
      (row "Time" (lambda (task _r) (kiai--duration (plist-get task :elapsed))))
      (row "Diff" (lambda (task _r) (let ((d (plist-get task :diffstat)))
                                      (if d (format "%d files %s" (plist-get d :files) (kiai--diffstat task)) "—"))))
      (row "Turns" (lambda (task _r) (format "%s" (or (plist-get task :turns) "—"))))
      (row "Tokens" (lambda (task _r) (let ((n (or (plist-get task :tokens) 0))) (if (> n 0) (format "%dk" (/ n 1000)) "—")))))
    (insert "\n" (propertize (kiai-t "Prompt") 'face 'kiai-section) "\n" (or (plist-get c :prompt) "") "\n")
    (dolist (col cols)
      (let ((task (nth 1 col)) (r (nth 2 col)) (start (point)))
        (insert "\n" (propertize (format "%s  %s" (car col) (or (plist-get task :id) "")) 'face 'kiai-section) "\n"
                (kiai--fontify-text (string-trim (or (plist-get task :summary) (kiai-t "(no report yet)")))) "\n")
        (when-let* ((tail (plist-get (plist-get r :test) :tail)))
          (insert (propertize (replace-regexp-in-string "^" "  " (string-trim tail)) 'face 'kiai-label) "\n"))
        (when task
          (put-text-property start (point) 'kiai-task (plist-get task :id))
          (put-text-property start (point) 'kiai-item (plist-get task :id)))))))

;;;; Memory

(defvar-local kiai--memory-query nil)
(defvar-local kiai--memory-kind nil)

(defun kiai--kind-label (k)
  (pcase k ("decision" (kiai-t "Decision")) ("issue" (kiai-t "Issue")) ("experiment" (kiai-t "Experiment"))
         ("research" (kiai-t "Research note")) ("note" (kiai-t "Note")) ("lesson" (kiai-t "Lesson")) (_ k)))

(defvar-keymap kiai-memory-mode-map
  :parent tabulated-list-mode-map
  "RET" #'kiai-memory-visit
  "o" #'kiai-memory-visit-other-window
  "/" #'kiai-memory-search
  "f" #'kiai-memory-filter
  "+" #'kiai-memory-record
  "r" #'kiai-memory-record
  "R" #'kiai-memory-set-status
  "^" #'kiai)

(define-derived-mode kiai-memory-mode tabulated-list-mode "kiAI-Memory"
  "List of the project's memory: decisions, issues, experiments, research, notes.

Each record is a Markdown file under .kiai/memory; \\[kiai-memory-visit]
opens it for reading and editing like any other file.

\\{kiai-memory-mode-map}"
  (setq tabulated-list-format
        (vector '("ID" 5 kiai--memory-id<) (list (kiai-t "Kind") 11 t) (list (kiai-t "State") 10 t)
                (list (kiai-t "Title") 52 t) (list (kiai-t "By") 24 t) (list (kiai-t "Date") 11 t)))
  (setq tabulated-list-sort-key nil)
  (setq tabulated-list-padding 1)
  (add-hook 'tabulated-list-revert-hook #'kiai--memory-populate nil t)
  (tabulated-list-init-header))

(defun kiai--memory-id< (a b)
  (let ((x (car a)) (y (car b)))
    (if (equal (substring x 0 1) (substring y 0 1))
        (< (string-to-number (substring x 1)) (string-to-number (substring y 1)))
      (string< x y))))

;;;###autoload
(defun kiai-memory (&optional kind)
  "List the project's memory, optionally only records of KIND."
  (interactive)
  (let* ((conn (kiai--conn))
         (buf (get-buffer-create (format "*kiai-memory: %s*" (kiai--conn-name conn)))))
    (with-current-buffer buf
      (unless (derived-mode-p 'kiai-memory-mode) (kiai-memory-mode))
      (setq kiai--root (kiai--conn-root conn) kiai--memory-kind kind kiai--memory-query nil)
      (setq default-directory (file-name-as-directory (kiai--conn-root conn)))
      (kiai--memory-populate)
      (tabulated-list-print))
    (pop-to-buffer buf)))

(defun kiai--memory-populate ()
  (let* ((conn (kiai--conn))
         (records (if kiai--memory-query
                      (kiai--call conn "memory.search" (list :query kiai--memory-query :kind (or kiai--memory-kind "") :limit 100))
                    (kiai--call conn "memory.list" (list :kind (or kiai--memory-kind ""))))))
    (setq mode-line-process
          (concat (and kiai--memory-kind (format " [%s]" (kiai--kind-label kiai--memory-kind)))
                  (and kiai--memory-query (kiai-t " [search: %s]" kiai--memory-query))))
    (setq tabulated-list-entries
          (mapcar (lambda (r)
                    (list (plist-get r :id)
                          (vector (propertize (plist-get r :id) 'face 'kiai-id)
                                  (kiai--kind-label (plist-get r :kind))
                                  (propertize (plist-get r :status)
                                              'face (pcase (plist-get r :status)
                                                      ("open" 'kiai-running) ((or "resolved" "done") 'kiai-done)
                                                      ((or "superseded" "rejected" "retired") 'kiai-idle) (_ 'default)))
                                  (truncate-string-to-width (plist-get r :title) 56 nil nil "…")
                                  (propertize (truncate-string-to-width (or (plist-get r :author) "") 24 nil nil "…") 'face 'kiai-label)
                                  (propertize (kiai--short-time (plist-get r :created)) 'face 'kiai-label))))
                  records))))

(defun kiai--refresh-memory-buffers (conn)
  (dolist (b (kiai--buffers conn 'kiai-memory-mode))
    (with-current-buffer b
      (let ((pos (point)))
        (kiai--memory-populate)
        (tabulated-list-print t)
        (goto-char (min pos (point-max)))))))

(defun kiai--memory-file (id)
  (let* ((root (kiai-root))
         (dirs (directory-files (expand-file-name ".kiai/memory" root) t "^[a-z]")))
    (or (cl-some (lambda (d) (let ((f (expand-file-name (concat id ".md") d))) (and (file-exists-p f) f))) dirs)
        (user-error "%s" (kiai-t "No file for %s" id)))))

(defun kiai-memory-visit (&optional other-window)
  "Open the record at point — it is a Markdown file in the repository."
  (interactive)
  (let ((f (kiai--memory-file (or (tabulated-list-get-id) (user-error "%s" (kiai-t "No record here"))))))
    (if other-window (find-file-other-window f) (find-file f))))

(defun kiai-memory-visit-other-window ()
  "Open the record at point in another window."
  (interactive)
  (kiai-memory-visit t))

;;;###autoload
(defun kiai-memory-search (query)
  "Search the project's memory for QUERY (English or Japanese)."
  (interactive (list (read-string (kiai-t "Search memory: ") nil 'kiai-memory-search-history)))
  (unless (derived-mode-p 'kiai-memory-mode) (kiai-memory))
  (setq kiai--memory-query (if (string-empty-p query) nil query))
  (kiai--memory-populate)
  (tabulated-list-print))

(defun kiai-memory-filter (kind)
  "Show only records of KIND (empty for all)."
  (interactive (list (completing-read (kiai-t "Kind (empty for all): ") '("decision" "issue" "experiment" "research" "note" "lesson"))))
  (setq kiai--memory-kind (if (string-empty-p kind) nil kind))
  (kiai--memory-populate)
  (tabulated-list-print))

(defun kiai-memory-set-status (id status)
  "Set the status of record ID to STATUS."
  (interactive (let ((id (or (tabulated-list-get-id) (read-string (kiai-t "Record: ")))))
                 (list id (completing-read (format "Status of %s: " id)
                                           '("open" "resolved" "active" "superseded" "rejected" "done" "retired")))))
  (kiai--async (kiai--conn) "memory.update" (list :id id :status status :author "human")
                (lambda (_) (message "kiAI: %s → %s" id status))))

;;;###autoload
(defun kiai-memory-record (kind)
  "Record a decision, issue, experiment, research note or note of KIND."
  (interactive (list (completing-read (kiai-t "Kind: ") '("decision" "issue" "experiment" "research" "note") nil t nil nil "decision")))
  (kiai--compose 'memory (kiai-t "Memory")
                  `(("Kind" . ,kind) ("Title" . "") ("Tags" . ""))
                  (pcase kind
                    ("decision" "## Decision\n\n## Why\n\n## Alternatives\n")
                    ("experiment" "## What was tried\n\n## How it was measured\n\n## Result\n")
                    ("issue" "## Problem\n\n## Where\n")
                    (_ ""))))

(defun kiai-memory-add (kind title body &optional tags)
  "Record a memory of KIND with TITLE and BODY (for use in Lisp)."
  (kiai--async (kiai--conn) "memory.add"
                (list :kind kind :title title :body (or body "") :tags (vconcat tags) :author "emacs")))

(cl-defun kiai-memory-update (id &key status title note)
  "Change record ID: set STATUS or TITLE, or append a dated NOTE (for use in Lisp)."
  (kiai--async (kiai--conn) "memory.update"
                (append (list :id id :author "emacs")
                        (and status (list :status status))
                        (and title (list :title title))
                        (and note (list :append note)))))

(defun kiai--memory-saved ()
  "After saving a memory file, tell the kernel to re-read memory."
  (when (and buffer-file-name (string-match-p "/\\.kiai/memory/" buffer-file-name))
    (when-let* ((conn (kiai--conn t)))
      (kiai--async conn "memory.reload" nil))))

(add-hook 'after-save-hook #'kiai--memory-saved)

;;;; Extensions (Emacs Lisp, loaded by you)

(defvar kiai--asked-projects nil)

(defun kiai--extension-files (root)
  (let ((dir (expand-file-name ".kiai/ext" root)))
    (and (file-directory-p dir) (directory-files dir t "\\.el\\'"))))

(defun kiai--load-project-extensions (conn &optional quiet)
  "Load CONN's project extensions if allowed, asking once per session.
With QUIET, load only from trusted projects and otherwise leave the
question for later (the board asks it)."
  (let* ((root (kiai--conn-root conn))
         (files (kiai--extension-files root))
         (trusted (or (eq kiai-load-project-extensions t)
                      (member root (mapcar #'kiai--normalize kiai-trusted-projects)))))
    (when (and files quiet (not trusted) kiai-load-project-extensions
               (not (member root kiai--asked-projects)))
      (message "%s" (kiai-t "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
                            (kiai--conn-name conn) (length files))))
    (when (and files kiai-load-project-extensions (not (member root kiai--asked-projects))
               (or trusted (not quiet)))
      (push root kiai--asked-projects)
      (let ((answer (if trusted ?y
                      (car (read-multiple-choice
                            (format "Load %d kiAI extension%s from %s? "
                                    (length files) (if (cdr files) "s" "") (abbreviate-file-name root))
                            '((?y "yes" "load them now")
                              (?! "always" "trust this project from now on")
                              (?n "no" "do not load")))))))
        (when (eq answer ?!)
          (customize-save-variable 'kiai-trusted-projects (cons root kiai-trusted-projects)))
        (when (memq answer '(?y ?!))
          (let ((kiai--hook-root root))
            (dolist (f files)
              (with-demoted-errors "kiAI extension error: %S" (load f nil t)))))))))

(defvar-local kiai--proposal nil)

(define-minor-mode kiai-extension-review-mode
  "Review an extension an agent proposed.
\\[kiai-extension-accept] saves and loads it; \\[kiai-extension-reject] deletes it."
  :lighter " kiAI-Review"
  :keymap (define-keymap "C-c C-c" #'kiai-extension-accept "C-c C-k" #'kiai-extension-reject))

(defun kiai--review-extension (conn ev)
  (let ((buf (find-file-noselect (plist-get ev :path))))
    (with-current-buffer buf
      (revert-buffer t t t)
      (setq kiai--root (kiai--conn-root conn) kiai--proposal ev)
      (kiai-extension-review-mode 1)
      (setq-local header-line-format
                  (substitute-command-keys
                   (kiai-t " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
                           (plist-get ev :author) (plist-get ev :name)))))
    (display-buffer buf '(display-buffer-use-some-window (inhibit-same-window . t)))
    (message (kiai-t "kiAI: %s proposed extension %s — review it in %s")
             (plist-get ev :author) (plist-get ev :name) (buffer-name buf))))

(defun kiai-extension-accept ()
  "Save and load the proposed extension in this buffer."
  (interactive)
  (save-buffer)
  (let ((kiai--hook-root kiai--root))
    (load buffer-file-name nil t))
  (kiai-extension-review-mode -1)
  (setq header-line-format nil)
  (kiai--async (kiai--conn) "ext.loaded" (list :name (file-name-base buffer-file-name) :loaded t))
  (message "%s" (kiai-t "kiAI: loaded %s" (file-name-nondirectory buffer-file-name))))

(defun kiai-extension-reject ()
  "Delete the proposed extension file."
  (interactive)
  (when (y-or-n-p (format "Delete %s? " (file-name-nondirectory buffer-file-name)))
    (let ((f buffer-file-name) (name (file-name-base buffer-file-name)))
      (kiai--async (kiai--conn) "ext.loaded" (list :name name :loaded :false))
      (set-buffer-modified-p nil)
      (kill-buffer)
      (delete-file f)
      (message "%s" (kiai-t "kiAI: removed %s" name)))))

(defun kiai-extensions ()
  "Open the project's extension folder (.kiai/ext) in Dired."
  (interactive)
  (let ((dir (expand-file-name ".kiai/ext" (kiai-root))))
    (make-directory dir t)
    (dired dir)))

;;;; Lisp API for extensions

(cl-defun kiai-create-task (prompt &key title agent role after (start t))
  "Create a task asking PROMPT; return its id.
AGENT and ROLE are strings; AFTER is a list of task ids."
  (plist-get (kiai-call "task.create"
                         (list :prompt prompt :title (or title "") :agent (or agent "") :role (or role "")
                               :depends_on (vconcat after) :start (if start t :false)))
             :id))

(defun kiai-pipeline (&rest steps)
  "Create one task for each of STEPS, each starting when the one before ends.
A step is a prompt, or a list (PROMPT :agent A :role R :title T) with
the keywords of `kiai-create-task'.  A later step is given the report
of the one before it.  Return the ids, in order:

  (kiai-pipeline
   \\='(\"Add a --json flag to the report\" :role \"implementer\")
   \\='(\"Review the change\" :agent \"local\" :role \"reviewer\"))"
  (let (ids)
    (dolist (step steps)
      (let ((step (ensure-list step)))
        (push (apply #'kiai-create-task (car step)
                     :after (and ids (list (car ids)))
                     (cdr step))
              ids)))
    (nreverse ids)))

(defun kiai-local-agent ()
  "The name of the agent that is the model on this computer, if it can run."
  (when-let* ((conn (kiai--conn t)))
    (seq-some (lambda (a) (and (eq (plist-get a :local) t) (eq (plist-get a :available) t)
                               (plist-get a :name)))
              (append (kiai--conn-agents conn) nil))))

(cl-defun kiai-request (prompt &key agent role title (context t) (show t))
  "Ask an agent PROMPT about where you are, in a new task; return its id.
`kiai-context' is added to PROMPT unless CONTEXT is nil: the file and
line, the region, or the function around point.  AGENT is an agent's
name, the symbol `local' for the model on this computer when it can
run (its tokens cost nothing), or nil for the project's choice.  ROLE
is \"general\" unless given.  The task is shown in another window
unless SHOW is nil."
  (let* ((conn (kiai--conn))
         (ctx (if context
                  (kiai-context (and (use-region-p) (region-beginning)) (and (use-region-p) (region-end))
                                (kiai--conn-root conn))
                ""))
         (id (kiai-create-task (if (string-empty-p ctx) prompt (concat prompt "\n\n" ctx))
                               :title title
                               :agent (if (eq agent 'local) (kiai-local-agent) agent)
                               :role (or role "general"))))
    (deactivate-mark)
    (when show (kiai-show-task id t))
    id))

(defmacro kiai-define-request (name docstring &rest props)
  "Define the command NAME, which asks an agent about where you are.
DOCSTRING documents it.  PROPS are keywords and values:

  :prompt TEXT   what the agent is asked (needed); `kiai-context'
                 follows it: the region, or the function around point
  :agent AGENT   an agent's name, or `local' for the model on this
                 computer; without it, the project's choice
  :role ROLE     \"general\" unless given; \"implementer\" may change files
  :title TITLE   the title of the task
  :key KEY       offer the command in `kiai-dispatch' on KEY,
  :label LABEL   as LABEL (the first line of DOCSTRING without it),
  :group GROUP   under GROUP (\"Ask\" without it)

One form is one command of your own:

  (kiai-define-request my-rename-ideas
    \"Ask for better names in the code at point.\"
    :prompt \"Suggest better names for what this code defines. Change no file.\"
    :agent local :key \"N\")"
  (declare (doc-string 2) (indent defun))
  (let ((prompt (plist-get props :prompt))
        (agent (plist-get props :agent))
        (key (plist-get props :key)))
    (unless prompt (error "kiai-define-request: %s has no :prompt" name))
    `(progn
       (defun ,name ()
         ,docstring
         (interactive)
         (kiai-request ,prompt
                       :agent ,(if (and agent (symbolp agent)) `',agent agent)
                       :role ,(plist-get props :role)
                       :title ,(plist-get props :title)))
       ,@(when key
           `((kiai-dispatch-add ,(or (plist-get props :group) "Ask") ,key
                                ,(or (plist-get props :label) (car (split-string docstring "\n")))
                                #',name)))
       ',name)))

;;;; Mode line

(defvar kiai--mode-line-string "")
(put 'kiai--mode-line-string 'risky-local-variable t)

(defvar-keymap kiai--mode-line-map
  "<mode-line> <mouse-1>" #'kiai-next-attention
  "<mode-line> <mouse-3>" #'kiai)

(defun kiai--update-mode-line ()
  (let ((summary (kiai-attention-summary)))
    (setq kiai--mode-line-string
          (if (string-empty-p summary) ""
            (concat " "
                    (propertize summary
                                'help-echo (kiai-t "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next")
                                'local-map kiai--mode-line-map
                                'mouse-face 'mode-line-highlight))))
    (force-mode-line-update t)))

;;;; Command map

(defvar kiai-brain-search-history nil "Your searches of your notes.")

;;;###autoload
(defun kiai-stats ()
  "Show what kiAI measured in this project.
Each agent's finished tasks by role, with the medians of their time
and tokens; how the runs of the autopilot went; and how often plan B
was kept.  It is read from kiAI's own record of the tasks: no agent is
asked, and it costs no tokens.  `kiai stats' prints the same."
  (interactive)
  (let ((text (kiai-stats-text (kiai--call (kiai--conn t) "stats"))))
    (with-current-buffer (get-buffer-create "*kiAI stats*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert text "\n")
        (goto-char (point-min)))
      (special-mode)
      (pop-to-buffer (current-buffer)))))

(autoload 'kiai-stats-text "kiai-stats")

;;;###autoload
(defun kiai-brain-search (query)
  "Search your own notes (the brain, :brain in config.eld) for QUERY.
The notes that match are listed best first, as `grep' lists what it
finds: RET opens one at the line that matched, and \[next-error]
goes to the next.  Your notes are only read."
  (interactive (list (read-string (kiai-t "Search your notes: ") nil 'kiai-brain-search-history)))
  (let ((hits (kiai--call (kiai--conn t) "brain.search" (list :query query))))
    (with-current-buffer (get-buffer-create "*kiAI brain*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (setq default-directory (expand-file-name "~/"))
        (insert (kiai-t "Notes that match \"%s\"" query) "\n\n")
        (if (= (length hits) 0)
            (insert (kiai-t "No notes match.") "\n")
          (seq-doseq (h hits)
            (let ((title (plist-get h :title)) (path (plist-get h :path)))
              (insert (format "%s:%d:%s%s\n" (abbreviate-file-name path) (plist-get h :line)
                              (if (equal title (file-name-base path)) "" (concat title " — "))
                              (plist-get h :snippet))))))
        (grep-mode)
        (goto-char (point-min)))
      (display-buffer (current-buffer)))))

(defvar kiai-lesson-history nil "The lessons you taught.")

;;;###autoload
(defun kiai-lesson (text &optional all)
  "Teach kiAI the lesson TEXT, one sentence.
The agents that work on this project are told it.  With a prefix
argument ALL, it is one of your own lessons instead, and the agents on
all your projects are told it.  `kiai-memory' lists the lessons of the
project, as records of the kind lesson."
  (interactive (list (read-string (kiai-t (if current-prefix-arg "Lesson for all your projects: " "Lesson: "))
                                  nil 'kiai-lesson-history)
                     current-prefix-arg))
  (let ((l (kiai--call (kiai--conn t) "lesson.add" (list :text text :all (if all t :false)))))
    (message "%s" (kiai-t "kiAI: recorded %s" (plist-get l :id)))
    l))

;;;; Every command with its key

(defvar kiai-dispatch-groups
  '(("Tasks"
     ("t" "New task..." kiai-new-task)
     ("P" "Plan..." kiai-plan)
     ("C" "Compare agents..." kiai-compare)
     ("A" "Autopilot..." kiai-autopilot)
     ("R" "Review Pull Request..." kiai-review-pull-request)
     ("!" "Agent shell" kiai-shell))
    ("This task"
     ("RET" "Open" kiai-visit)
     ("TAB" "Peek" kiai-toggle-peek)
     ("s" "Send more" kiai-send)
     ("y" "Answer a question" kiai-answer)
     ("=" "Diff" kiai-diff)
     ("S" "Start or resume" kiai-start)
     ("k" "Stop" kiai-cancel)
     ("a" "Adopt into this branch" kiai-adopt)
     ("D" "Delete" kiai-delete))
    ("Look"
     ("j" "What needs you next" kiai-next-attention)
     ("b" "Sidebar" kiai-sidebar-toggle)
     ("G" "Go to a task..." kiai-goto)
     ("$" "Tokens" kiai-stats)
     ("g" "Refresh" kiai-refresh))
    ("Memory"
     ("m" "Memory" kiai-memory)
     ("/" "Search memory..." kiai-memory-search)
     ("r" "Record in memory..." kiai-memory-record)
     ("L" "Lesson" kiai-lesson)
     ("B" "Search my notes..." kiai-brain-search)))
  "What `kiai-dispatch' offers: a list of (GROUP (KEY LABEL COMMAND)...).
GROUP and LABEL are in English and shown in your language where kiAI
has the words.  KEY is as `key-description' writes it.  It is plain
data: add your own commands with `kiai-dispatch-add'.")

(defun kiai-dispatch-add (group key label command)
  "Offer COMMAND in `kiai-dispatch' under GROUP, on KEY, as LABEL.
A KEY already in use anywhere in the list is taken over.  GROUP is
made if there is none of that name.  For your init file and for
extensions:

  (kiai-dispatch-add \"Tasks\" \"x\" \"Explain this\" #\='my-explain)"
  (dolist (g kiai-dispatch-groups)
    (setcdr g (seq-remove (lambda (e) (equal (car e) key)) (cdr g))))
  (let ((g (assoc group kiai-dispatch-groups)))
    (if g (setcdr g (append (cdr g) (list (list key label command))))
      (setq kiai-dispatch-groups
            (append kiai-dispatch-groups (list (list group (list key label command)))))))
  command)

(defun kiai-dispatch--command (key)
  "The command `kiai-dispatch' has on KEY, or nil."
  (seq-some (lambda (g) (nth 2 (assoc key (cdr g)))) kiai-dispatch-groups))

(defun kiai-dispatch--text (&optional width)
  "The groups of `kiai-dispatch' side by side, for a window WIDTH wide."
  (let* ((columns (mapcar (lambda (g)
                            (cons (propertize (kiai-t (car g)) 'face 'kiai-section)
                                  (mapcar (lambda (e)
                                            (concat (propertize (format "%-4s" (car e)) 'face 'help-key-binding)
                                                    " " (kiai-t (nth 1 e))))
                                          (cdr g))))
                          kiai-dispatch-groups))
         (wide (+ 3 (apply #'max 1 (mapcar #'string-width (apply #'append columns)))))
         (per-row (max 1 (/ (or width 80) wide)))
         (out nil))
    (while columns
      (let* ((row (seq-take columns per-row))
             (height (apply #'max (mapcar #'length row))))
        (setq columns (seq-drop columns per-row))
        (dotimes (i height)
          (push (string-trim-right
                 (mapconcat (lambda (col)
                              (let ((cell (or (nth i col) "")))
                                (concat cell (make-string (max 0 (- wide (string-width cell))) ?\s))))
                            row ""))
                out))
        (when columns (push "" out))))
    (string-join (nreverse out) "\n")))

(defun kiai-dispatch ()
  "Show every kiAI command with its key, and run the one you type.
The commands are those of `kiai-dispatch-groups'; on a board, the ones
about a task act on the task at point.  \\[keyboard-quit] leaves."
  (interactive)
  (let* ((buf (get-buffer-create " *kiai-dispatch*"))
         (win (progn
                (with-current-buffer buf
                  (let ((inhibit-read-only t))
                    (erase-buffer)
                    (insert (kiai-dispatch--text (frame-width)) "\n")
                    (setq-local cursor-type nil mode-line-format nil truncate-lines t)))
                (display-buffer buf '(display-buffer-at-bottom
                                      (window-height . fit-window-to-buffer)
                                      (inhibit-same-window . t)))))
         (key (unwind-protect
                  (key-description (read-key-sequence-vector (kiai-t "kiAI command (C-g to leave): ")))
                (when (window-live-p win) (delete-window win))))
         (command (kiai-dispatch--command key)))
    (if command (call-interactively command)
      (user-error "%s" (kiai-t "No kiAI command on %s" key)))))

;;;; Requests about where you are

(kiai-define-request kiai-explain
  "Ask for an explanation of the code at point, from the model on this computer."
  :prompt "Explain what this code does, step by step, and name anything in it that would surprise a reader. Change no file."
  :agent local :title "Explain" :key "E" :label "Explain this")

(kiai-define-request kiai-find-bugs
  "Ask for the bugs in the code at point, from the model on this computer."
  :prompt "Look for bugs in this code: inputs it mishandles, states it forgets, errors it swallows. For each, give the line and an input that shows it. Say so if you find none. Change no file."
  :agent local :title "Find bugs" :key "F" :label "Find bugs here")

(kiai-define-request kiai-write-tests
  "Have an agent write tests for the code at point."
  :prompt "Write tests for this code, in the style of the project's tests, and run them."
  :role "implementer" :title "Write tests" :key "T" :label "Write tests for this")

(defvar-keymap kiai-command-map
  :doc "kiAI commands.  Bind it with (keymap-global-set \"C-c k\" \\='kiai-command-map)."
  :prefix 'kiai-command-map
  "?" #'kiai-dispatch
  "E" #'kiai-explain
  "F" #'kiai-find-bugs
  "T" #'kiai-write-tests
  "k" #'kiai
  "t" #'kiai-new-task
  "a" #'kiai-ask
  "p" #'kiai-plan
  "c" #'kiai-compare
  "s" #'kiai-send
  "y" #'kiai-answer
  "=" #'kiai-diff
  "m" #'kiai-memory
  "/" #'kiai-memory-search
  "r" #'kiai-memory-record
  "e" #'kiai-extensions
  "o" #'kiai-show-task
  "C" #'kiai-show-compare
  "A" #'kiai-autopilot
  "R" #'kiai-review-pull-request
  "B" #'kiai-brain-search
  "S" #'kiai-shell
  "L" #'kiai-lesson
  "M" #'kiai-stats)

;; The agent shell (kiai-shell.el) is loaded when it is first opened.
(autoload 'kiai-shell "kiai-shell"
  "Open the agent shell of the project at DIR: one short line per action." t)
(autoload 'kiai-shell-command-line "kiai-shell"
  "Open the agent shell as `kiai sh' does in a terminal: alone in its frame.")

(provide 'kiai)

;; The sidebar, the jump to what needs you, the quick window and the keys.
(require 'kiai-flow)
;;; kiai.el ends here
