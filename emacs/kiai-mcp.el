;;; kiai-mcp.el --- The MCP server kiAI gives every agent  -*- lexical-binding: t; -*-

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

;; Agents start this as an MCP server (stdio) when the kernel opens a
;; session for them:
;;
;;   emacs -Q --batch -L <kiai> -l kiai-mcp -f kiai-mcp-main
;;
;; with KIAI_SOCKET (the kernel) and KIAI_TASK (the task the agent works on)
;; in its environment.  It is a thin front for the kernel: tools for
;; project memory, the task board (hand-offs and delegation) and project
;; extensions.  The kernel does the work; this only relays.
;;
;; MCP over stdio is one JSON object per line, and requests come one at a
;; time, so a batch Emacs reading standard input line by line is enough.

;;; Code:

(require 'seq)
(require 'kiai-base)

(defun kiai-mcp--tools ()
  (let ((kinds ["decision" "issue" "experiment" "research" "note"])
        ;; Agents read lessons; they do not write them (see kiai-lesson.el).
        (read-kinds ["decision" "issue" "experiment" "research" "note" "lesson"])
        (obj (lambda (props &optional required)
               (append (list :type "object" :properties (or props (make-hash-table)))
                       (and required (list :required (vconcat required)))))))
    (vector
     (list :name "project_brief"
           :description "kiAI project memory brief (lessons from earlier work, active decisions, open issues, recent experiments) and the current task board. Read this first."
           :inputSchema (funcall obj nil))
     (list :name "memory_search"
           :description "Search the project's durable memory (decisions with rationale, open issues, experiment results, research notes, lessons from earlier work). Works with English and Japanese."
           :inputSchema (funcall obj (list :query '(:type "string") :kind (list :type "string" :enum read-kinds)
                                           :limit '(:type "integer"))
                                 '("query")))
     (list :name "memory_get"
           :description "Read one memory record in full by id (e.g. D3, I2, E1, L4)."
           :inputSchema (funcall obj (list :id '(:type "string")) '("id")))
     (list :name "memory_add"
           :description "Record durable project knowledge. kind=decision (what was decided AND why; alternatives), issue (an unresolved problem), experiment (what was tried, how it was measured, the result), research (findings with sources), note. Keep titles short; put detail in body (Markdown)."
           :inputSchema (funcall obj (list :kind (list :type "string" :enum kinds) :title '(:type "string")
                                           :body '(:type "string")
                                           :tags '(:type "array" :items (:type "string"))
                                           :status '(:type "string")
                                           :links '(:type "array" :items (:type "string")))
                                 '("kind" "title" "body")))
     (list :name "memory_update"
           :description "Update a memory record: change status (e.g. issue open→resolved, decision active→superseded) and/or append a dated note."
           :inputSchema (funcall obj (list :id '(:type "string") :status '(:type "string") :append '(:type "string"))
                                 '("id")))
     (list :name "task_list"
           :description "List the tasks on the kiAI board: who (agent/role) is doing what, status and dependencies."
           :inputSchema (funcall obj nil))
     (list :name "task_get"
           :description "Read another task's final report, branch and changed files (use it to pick up upstream work)."
           :inputSchema (funcall obj (list :id '(:type "string")) '("id")))
     (list :name "task_create"
           :description "Delegate work to another agent as a new task. It runs in its own git worktree. role: architect | implementer | researcher | reviewer | general (the role picks the default agent); or set agent explicitly (claude | codex | gemini). depends_on orders tasks: a task starts from its first dependency's branch after it is done."
           :inputSchema (funcall obj (list :title '(:type "string") :prompt '(:type "string") :role '(:type "string")
                                           :agent '(:type "string")
                                           :depends_on '(:type "array" :items (:type "string")))
                                 '("title" "prompt")))
     (list :name "extension_list"
           :description "List this project's kiAI extensions (.kiai/ext/*.el). Extensions are Emacs Lisp that run in the human's Emacs."
           :inputSchema (funcall obj nil))
     (list :name "extension_write"
           :description "Propose an Emacs Lisp extension for this project (.kiai/ext/<name>.el). The human's Emacs shows the code and loads it only if the human accepts (C-c C-c). Write ordinary Emacs Lisp with lexical-binding; define interactive commands named kiai-<name>-..., and/or add functions to hooks that receive one plist argument: kiai-task-created-functions, kiai-task-done-functions, kiai-task-failed-functions, kiai-memory-added-functions, kiai-compare-done-functions, kiai-permission-functions. Helpers: (kiai-root), (kiai-memory-add KIND TITLE BODY), (kiai-create-task PROMPT &key title agent role after), (kiai-tasks) returns task plists."
           :inputSchema (funcall obj (list :name '(:type "string") :source '(:type "string")) '("name" "source")))
     (list :name "claim"
           :description "Say that you take on WHAT (beyond your task, or ahead of it), so that no other agent or person does it too. Claims are listed in project_brief and in .kiai/claims.md; yours end with your task."
           :inputSchema (funcall obj (list :what '(:type "string")) '("what")))
     (list :name "release"
           :description "Withdraw a claim you made (by its id, e.g. c3) when you will not do that work after all."
           :inputSchema (funcall obj (list :id '(:type "string")) '("id")))
     (list :name "notify_human"
           :description "Show a short message to the human in kiAI (use sparingly: decisions only a human can make, or important results)."
           :inputSchema (funcall obj (list :message '(:type "string")) '("message"))))))

(defun kiai-mcp--brain-tools ()
  "The tools that read the human's own notes (see kiai-brain.el)."
  (list
   (list :name "brain_search"
         :description "Search the human's own notes (their second brain: an Obsidian vault, a notes folder), read only. Use it for what the human knows, decided or prefers outside this project. Works with English and Japanese."
         :inputSchema (list :type "object"
                            :properties (list :query '(:type "string") :limit '(:type "integer"))
                            :required ["query"]))
   (list :name "brain_read"
         :description "Read one of the human's notes in full: a name as brain_search gives it (folder/path.md), or the name of an Obsidian [[link]]."
         :inputSchema (list :type "object" :properties (list :note '(:type "string")) :required ["note"]))))

(defun kiai-mcp--brain-p (socket task)
  "Non-nil if the human's notes are open to the agent of TASK."
  (eq t (plist-get (ignore-errors (kiai-rpc socket "brain.allowed" (list :task task))) :allowed)))

(defun kiai-mcp--only (socket task tools)
  "TOOLS, but only those the kernel at SOCKET gives the agent of TASK.
The agents of an autopilot run get the tools that read; see
`kiai-kernel-lean-tools'."
  (let ((only (plist-get (ignore-errors (kiai-rpc socket "mcp.tools" (list :task task))) :only)))
    (if (vectorp only)
        (seq-filter (lambda (tl) (seq-contains-p only (plist-get tl :name))) tools)
      tools)))

(defun kiai-mcp--answer (socket task method params)
  "The result of METHOD, or (:error ERROR)."
  (pcase method
    ("initialize"
     (list :protocolVersion (or (plist-get params :protocolVersion) "2025-06-18")
           :capabilities (list :tools (list :listChanged :false))
           :serverInfo (list :name "kiai" :version kiai-version)
           :instructions "kiAI shares project memory and the task board between the human and all agents. Search memory before deciding; record decisions (with rationale), open issues and experiment results as you work."))
    ("ping" (make-hash-table))
    ("tools/list" (list :tools (vconcat (kiai-mcp--only socket task (kiai-mcp--tools))
                                        (and (kiai-mcp--brain-p socket task) (kiai-mcp--brain-tools)))))
    ("tools/call"
     (condition-case err
         (let ((r (kiai-rpc socket "mcp.call"
                            (list :task task :tool (or (plist-get params :name) "")
                                  :args (or (plist-get params :arguments) (make-hash-table))))))
           (list :content (vector (list :type "text" :text (or (plist-get r :text) "ok")))))
       (error (list :content (vector (list :type "text" :text (format "Error: %s" (error-message-string err))))
                    :isError t))))
    ("resources/list" (list :resources []))
    ("prompts/list" (list :prompts []))
    (_ (list :error (list :code -32601 :message (format "method not found: %s" method))))))

(defun kiai-mcp--write (msg)
  ;; ASCII only, so that the output does not depend on the locale, and
  ;; `send-string-to-terminal' because it is written out at once.
  (send-string-to-terminal (concat (kiai-json-ascii msg) "\n")))

(defun kiai-mcp-main ()
  "Serve MCP on standard input and output until the agent closes it."
  (let ((socket (getenv "KIAI_SOCKET"))
        (task (or (getenv "KIAI_TASK") "")))
    (unless socket
      (message "kiai-mcp: KIAI_SOCKET is not set")
      (kill-emacs 1))
    (condition-case nil
        (while t
          (let* ((line (read-from-minibuffer ""))
                 (msg (ignore-errors (kiai-json-read line))))
            ;; Notifications need no answer, and neither does an id of
            ;; null (read as nil, which would be written back as {}).
            (when (and msg (plist-get msg :id) (plist-get msg :method))
              (let ((r (kiai-mcp--answer socket task (plist-get msg :method) (plist-get msg :params)))
                    (id (plist-get msg :id)))
                (kiai-mcp--write (if (and (consp r) (eq (car r) :error))
                                     (list :jsonrpc "2.0" :id id :error (plist-get r :error))
                                   (list :jsonrpc "2.0" :id id :result r)))))))
      (end-of-file (kill-emacs 0)))))

(provide 'kiai-mcp)
;;; kiai-mcp.el ends here
