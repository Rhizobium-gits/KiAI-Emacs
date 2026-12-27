;;; kiai-kernel.el --- The kiAI kernel: tasks, agents, worktrees and memory  -*- lexical-binding: t; -*-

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

;; One kernel runs per project, in a batch Emacs that kiai.el (or `kiai up')
;; starts in the background:
;;
;;   emacs -Q --batch -L <kiai> -l kiai-kernel --eval '(kiai-kernel-serve "ROOT")'
;;
;; It owns the project's tasks and the agents working on them.  Each task
;; gets its own git worktree and branch, so agents never step on each other
;; or on your checkout.  Agents are separate programs that speak ACP (the
;; Agent Client Protocol, JSON-RPC over stdio); each is given kiai-mcp.el as
;; an MCP server for project memory and the task board.  Codex is driven
;; through its own `codex exec --json' instead.
;;
;; Front ends talk to the kernel over ~/.kiai/run/<hash>.sock: JSON-RPC 2.0,
;; one object per line.  `subscribe' answers with a snapshot and then
;; streams events (task, entry, permission, compare, memory, notice, hook).
;;
;; The kernel keeps its state in ~/.kiai/workspaces/<name>-<hash>/
;; (tasks.json, compares.json, transcripts/, worktrees/).  Project memory
;; lives in the repository, .kiai/memory/<kind>/<ID>.md, so it travels
;; with the code.  Settings: ~/.kiai/config.eld, then <project>/.kiai/config.eld.
;;
;; Loading this file does nothing by itself; `kiai-kernel-serve' starts it.

;;; Code:

(require 'kiai-base)
(require 'kiai-local)
(require 'kiai-team)
(require 'kiai-autopilot)
(require 'kiai-review)
(require 'kiai-brain)
(require 'kiai-journal)
(require 'kiai-lesson)
(require 'kiai-stats)

;;;; State

(defvar kiai-kernel-root nil "The project this kernel serves.")
(defvar kiai-kernel--socket nil)
(defvar kiai-kernel--run-dir nil)
(defvar kiai-kernel--server nil "The listening socket process.")
(defvar kiai-kernel--secret nil
  "When the kernel listens on TCP, what a connection must say first.")
(defvar kiai-kernel--subscribers nil "Connections that receive events.")
(defvar kiai-kernel--config nil)
(defvar kiai-kernel--config-errors nil)
(defvar kiai-kernel--tasks nil "Task plists, oldest first.")
(defvar kiai-kernel--transcripts (make-hash-table :test #'equal) "Task id -> transcript.")
(defvar kiai-kernel--live (make-hash-table :test #'equal) "Task id -> open agent session.")
(defvar kiai-kernel--perms nil "Permission requests waiting for the human, oldest first.")
(defvar kiai-kernel--compares nil "Comparisons, oldest first.")
(defvar kiai-kernel--notices nil "Notices, newest first.")
(defvar kiai-kernel--memory (make-hash-table :test #'equal) "Record id -> record plist.")

(defconst kiai-kernel--done-states '("done"))
(defconst kiai-kernel--finished-states '("done" "failed" "stopped"))
(defconst kiai-kernel--active-states '("running" "needs_you"))

(cl-defstruct (kiai-kernel--live (:constructor kiai-kernel--live-make) (:copier nil))
  conn session (tools (make-hash-table :test #'equal)) (turn-start 0) (last-used (float-time)))

(cl-defstruct (kiai-kernel--perm (:constructor kiai-kernel--perm-make) (:copier nil))
  id task title detail options reply created)

;;;; Small helpers

(defun kiai-kernel--now ()
  (format-time-string "%Y-%m-%dT%H:%M:%S%:z"))

(defvar kiai-kernel--counter 0)

(defun kiai-kernel--short-id (prefix)
  "A short readable id such as t3k9x2."
  (let* ((alphabet "0123456789abcdefghijkmnpqrstuvwxyz")
         (mask (1- (ash 1 64)))
         (x (logand (logxor (+ (* (truncate (* (float-time) 1000)) 6364136223846793005)
                               (* (cl-incf kiai-kernel--counter) 1442695040888963407))
                            (ash (emacs-pid) 20))
                    mask))
         (s prefix))
    (dotimes (_ 5)
      (setq s (concat s (string (aref alphabet (% x (length alphabet)))))
            x (/ x (length alphabet))))
    s))

(defun kiai-kernel--str (plist key)
  "KEY of PLIST as a string (\"\" when absent)."
  (let ((v (plist-get plist key)))
    (cond ((stringp v) v) ((null v) "") (t (format "%s" v)))))

(defun kiai-kernel--num (plist key)
  (let ((v (plist-get plist key))) (if (numberp v) v 0)))

(defun kiai-kernel--head (s n)
  (if (<= (length s) n) s (concat (substring s 0 n) "…")))

(defun kiai-kernel--tail (s n)
  (if (<= (length s) n) s (concat "…" (substring s (- (length s) n)))))

(defun kiai-kernel--first-line (s)
  (car (split-string (or s "") "\n")))

(defun kiai-kernel--round1 (x)
  (/ (fround (* x 10)) 10.0))

(defun kiai-kernel--expand (s)
  "S with a leading ~/ expanded."
  (if (string-prefix-p "~/" s) (expand-file-name s) s))

(defun kiai-kernel--strings (v)
  "V (a vector or list) as a list of non-empty strings."
  (cl-remove-if-not (lambda (x) (and (stringp x) (not (string-empty-p x)))) (append v nil)))

(defun kiai-kernel--write-file (file string)
  "Write STRING to FILE, by way of a temporary file."
  (let ((tmp (concat file ".tmp"))
        (coding-system-for-write 'utf-8-unix))
    (make-directory (file-name-directory file) t)
    (write-region string nil tmp nil 'silent)
    (rename-file tmp file t)))

(defun kiai-kernel--read-file (file)
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8-unix)) (insert-file-contents file))
    (buffer-string)))

(defun kiai-kernel--read-json-file (file)
  (and (file-readable-p file)
       (condition-case err (kiai-json-read (kiai-kernel--read-file file))
         (error (message "kiai: cannot read %s: %s" file (error-message-string err)) nil))))

(defun kiai-kernel--augment-path ()
  "Make sure programs started from a GUI still find node, git, claude, gemini..."
  (let ((parts (split-string (or (getenv "PATH") "") path-separator t)))
    (dolist (extra (if (eq system-type 'windows-nt)
                       ;; npm puts claude, codex and gemini here.
                       (list (and (getenv "APPDATA") (expand-file-name "npm" (getenv "APPDATA")))
                             (expand-file-name "~/.local/bin") (expand-file-name "~/.cargo/bin"))
                     (list "/opt/homebrew/bin" "/usr/local/bin" (expand-file-name "~/.local/bin")
                           (expand-file-name "~/.cargo/bin") "/usr/bin" "/bin")))
      (when (and extra (not (member extra parts)))
        (setq parts (append parts (list extra)))))
    (setenv "PATH" (string-join parts path-separator))
    (setq exec-path (append parts (list exec-directory)))))

(defun kiai-kernel--which (cmd)
  (if (string-search "/" cmd)
      (let ((p (expand-file-name cmd))) (and (file-exists-p p) p))
    (executable-find cmd)))

;;;; Running programs

(defun kiai-kernel--run (dir program &rest args)
  "Run PROGRAM with ARGS in DIR and return (CODE STDOUT STDERR)."
  (let ((default-directory (file-name-as-directory dir))
        (errf (make-temp-file "kiai-err")))
    (unwind-protect
        (with-temp-buffer
          (let* ((coding-system-for-read 'utf-8-unix)
                 (code (condition-case e
                           (apply #'call-process program nil (list t errf) nil args)
                         (error (with-temp-file errf (insert (error-message-string e))) -1))))
            (list (if (integerp code) code -1)
                  (buffer-string)
                  (kiai-kernel--read-file errf))))
      (delete-file errf))))

(defun kiai-kernel--git (dir &rest args)
  (apply #'kiai-kernel--run dir "git" args))

(defun kiai-kernel--ok (result) (eq 0 (car result)))
(defun kiai-kernel--out (result) (string-trim (nth 1 result)))
(defun kiai-kernel--err (result) (string-trim (nth 2 result)))

;;;; Git: one worktree and one branch per task

(defconst kiai-kernel--bot '("-c" "user.name=kiAI" "-c" "user.email=kiai@localhost"))

(defun kiai-kernel-git-head (repo)
  (let ((r (kiai-kernel--git repo "rev-parse" "HEAD")))
    (and (kiai-kernel--ok r) (kiai-kernel--out r))))

(defun kiai-kernel-git-branch (repo)
  (let ((r (kiai-kernel--git repo "symbolic-ref" "--short" "-q" "HEAD")))
    (if (kiai-kernel--ok r) (kiai-kernel--out r) "HEAD")))

(defun kiai-kernel-git-rev (repo ref)
  (let ((r (kiai-kernel--git repo "rev-parse" "--verify" "-q" (concat ref "^{commit}"))))
    (and (kiai-kernel--ok r) (kiai-kernel--out r))))

(defun kiai-kernel--git-ensure-initial-commit (repo)
  "Make an empty first commit when REPO has none, so worktrees can branch."
  (unless (kiai-kernel-git-head repo)
    (let ((r (apply #'kiai-kernel--git repo
                    (append kiai-kernel--bot '("commit" "--allow-empty" "-q" "-m" "Initial commit")))))
      (unless (kiai-kernel--ok r) (error "git commit failed: %s" (kiai-kernel--err r))))))

(defun kiai-kernel--git-add-worktree (repo path branch base)
  (make-directory (file-name-directory (directory-file-name path)) t)
  (let ((r (kiai-kernel--git repo "worktree" "add" "-q" "-b" branch path base)))
    (unless (kiai-kernel--ok r) (error "git worktree add failed: %s" (kiai-kernel--err r)))))

(defun kiai-kernel--git-remove-worktree (repo path branch)
  (kiai-kernel--git repo "worktree" "remove" "--force" path)
  (kiai-kernel--git repo "branch" "-D" branch)
  (kiai-kernel--git repo "worktree" "prune"))

(defun kiai-kernel--git-merge-into (wt branch)
  "Merge BRANCH into the worktree WT; return nil, or the reason it failed."
  (let ((r (apply #'kiai-kernel--git wt (append kiai-kernel--bot (list "merge" "--no-edit" "-q" branch)))))
    (unless (kiai-kernel--ok r)
      (kiai-kernel--git wt "merge" "--abort")
      (concat (kiai-kernel--err r) (kiai-kernel--out r)))))

(defconst kiai-kernel-artifacts
  '("__pycache__/" "*.pyc" "*.pyo" ".pytest_cache/" ".mypy_cache/" ".ruff_cache/"
    ".venv/" "node_modules/" ".DS_Store" "*.elc")
  "What tests and builds leave behind; the default of the `:artifacts' setting.
A name ending in / is a directory, at any depth.")

(defun kiai-kernel--artifact-pathspecs ()
  "Pathspecs that leave out the new files named in `:artifacts'."
  (cons "."
        (mapcar (lambda (name)
                  (if (string-suffix-p "/" name)
                      (format ":(exclude,glob)**/%s**" name)
                    (format ":(exclude,glob)**/%s" name)))
                (seq-filter #'stringp (plist-get kiai-kernel--config :artifacts)))))

(defun kiai-kernel--git-stage (wt &optional intent)
  "Stage what changed in WT, leaving out new build artifacts.
A file the project already tracks is staged even if it is named like
one.  With INTENT, new files are only noted (git add -N), so that a
diff shows them."
  (unless intent (kiai-kernel--git wt "add" "-u"))
  (apply #'kiai-kernel--git wt "add" "-A" (append (and intent '("-N")) '("--")
                                                 (kiai-kernel--artifact-pathspecs))))

(defun kiai-kernel--git-auto-commit (wt agent message)
  "Commit everything the agent changed in WT.  The author names the agent.
New build artifacts are left out (`:artifacts')."
  (unless (string-empty-p (kiai-kernel--out (kiai-kernel--git wt "status" "--porcelain")))
    (kiai-kernel--git-stage wt)
    (kiai-kernel--ok (kiai-kernel--git wt "-c" (format "user.name=%s via kiAI" agent)
                                       "-c" "user.email=kiai@localhost"
                                       "commit" "-q" "--no-verify" "-m" message))))

(defun kiai-kernel--git-diff (wt base)
  "Diff from BASE to WT, with uncommitted and untracked files."
  (kiai-kernel--git-stage wt t)
  (nth 1 (kiai-kernel--git wt "diff" "--no-color" "--no-ext-diff" base)))

(defun kiai-kernel--empty-diffstat ()
  (list :files 0 :insertions 0 :deletions 0 :paths []))

(defun kiai-kernel--git-diffstat (wt base)
  (kiai-kernel--git-stage wt t)
  (let ((files 0) (ins 0) (del 0) paths)
    (dolist (line (split-string (nth 1 (kiai-kernel--git wt "diff" "--numstat" base)) "\n" t))
      (let ((f (split-string line "\t")))
        (cl-incf files)
        (cl-incf ins (string-to-number (or (nth 0 f) "0")))
        (cl-incf del (string-to-number (or (nth 1 f) "0")))
        (when (< (length paths) 40) (push (or (nth 2 f) "") paths))))
    (list :files files :insertions ins :deletions del :paths (vconcat (nreverse paths)))))

(defun kiai-kernel--git-adopt (repo branch message)
  "Bring BRANCH into REPO's current branch as one squashed commit."
  (let ((r (kiai-kernel--git repo "merge" "--squash" branch)))
    (unless (kiai-kernel--ok r)
      (kiai-kernel--git repo "merge" "--abort")
      (kiai-kernel--git repo "reset" "--merge")
      (error "merge --squash failed: %s%s" (kiai-kernel--err r) (kiai-kernel--out r))))
  (when (kiai-kernel--ok (kiai-kernel--git repo "diff" "--cached" "--quiet"))
    (error "nothing to adopt: the branch has no changes against %s" (kiai-kernel-git-branch repo)))
  (let ((c (kiai-kernel--git repo "commit" "-q" "-m" message)))
    (unless (kiai-kernel--ok c) (error "commit failed: %s" (kiai-kernel--err c))))
  (or (kiai-kernel-git-head repo) ""))

;;;; Configuration

(defun kiai-kernel--adapter (path)
  (expand-file-name path (expand-file-name "adapters/node_modules" (kiai-home))))

(defun kiai-kernel-default-config ()
  "The built-in settings; config.eld files are merged over them."
  (list
   :max-parallel 4
   :test ""
   ;; Who checks the work of the other agents when it ends with changes:
   ;; "auto" is the model on this computer when it can run (see kiai-team.el).
   :verify "auto"
   :artifacts kiai-kernel-artifacts
   ;; `kiai auto': a goal to a merged pull request (see kiai-autopilot.el).
   :auto (list :github "auto" :merge "ai" :rounds 3)
   :review (list :watch nil :every 10)
   ;; Your own notes (see kiai-brain.el): off until :paths is set.  The
   ;; agents only read them; with :grow, kiAI appends what it learned to
   ;; the folder it names, and nowhere else.
   :brain (list :paths nil :agents (list "local"))
   :agents
   (list :claude (list :label "Claude" :command "node"
                       :args (list (kiai-kernel--adapter "@agentclientprotocol/claude-agent-acp/dist/index.js"))
                       :color "#d97757" :permissions "ask"
                       :setup "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`")
         :codex (list :label "Codex" :builtin "codex" :color "#e8e8e8" :permissions "ask"
                      :setup "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)")
         :gemini (list :label "Gemini" :command "gemini" :args (list "--acp")
                       :color "#6f9cf7" :permissions "ask"
                       :setup "Run `gemini` once in a terminal to log in")
         ;; A model on this computer, through llama.cpp: see kiai-local.el.
         :local (list :label "Local" :builtin "local" :color "#8fb573" :permissions "ask"))
   :roles (list :lead "claude" :architect "claude" :implementer "codex"
                :researcher "gemini" :reviewer "claude" :general "claude")))

(defun kiai-kernel--plist-p (x)
  (and (consp x) (keywordp (car x)) (proper-list-p x) (cl-evenp (length x))))

(defun kiai-kernel--merge (base over)
  "OVER merged into BASE: plists key by key, anything else replaced."
  (if (and (kiai-kernel--plist-p base) (kiai-kernel--plist-p over))
      (let ((out (copy-sequence base)))
        (cl-loop for (k v) on over by #'cddr
                 do (setq out (plist-put out k (kiai-kernel--merge (plist-get out k) v))))
        out)
    over))

(defun kiai-kernel-load-config (root)
  "Settings for ROOT: the defaults, ~/.kiai/config.eld, ROOT/.kiai/config.eld.
Return (CONFIG . ERRORS)."
  (let ((cfg (kiai-kernel-default-config)) errors)
    (dolist (f (list (expand-file-name "config.eld" (kiai-home))
                     (and root (expand-file-name ".kiai/config.eld" root))))
      (when (and f (file-readable-p f))
        (condition-case e
            (let ((data (with-temp-buffer
                          (insert (kiai-kernel--read-file f))
                          (goto-char (point-min))
                          (condition-case nil (read (current-buffer)) (end-of-file nil)))))
              (when data
                (unless (kiai-kernel--plist-p data)
                  (error "%s" (kiai-t "Write a plist such as (:test \"make check\" ...)")))
                (setq cfg (kiai-kernel--merge cfg data))))
          (error (push (format "%s: %s" (abbreviate-file-name f) (error-message-string e)) errors)))))
    (dolist (f (list (expand-file-name "config.toml" (kiai-home))
                     (and root (expand-file-name ".kiai/config.toml" root))))
      (when (and f (file-exists-p f))
        (push (kiai-t "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
                      (abbreviate-file-name f))
              errors)))
    (cons cfg (nreverse errors))))

(defun kiai-kernel--key (name) (intern (concat ":" name)))

(defun kiai-kernel-agent-names (cfg)
  (sort (cl-loop for (k _) on (plist-get cfg :agents) by #'cddr
                 collect (substring (symbol-name k) 1))
        #'string<))

(defun kiai-kernel--agent-spec (name &optional cfg)
  (plist-get (plist-get (or cfg kiai-kernel--config) :agents) (kiai-kernel--key name)))

(defun kiai-kernel--agent-label (name)
  (let ((l (kiai-kernel--str (kiai-kernel--agent-spec name) :label)))
    (if (string-empty-p l) name l)))

(defun kiai-kernel--agent-for-role (role)
  (let ((a (plist-get (plist-get kiai-kernel--config :roles) (kiai-kernel--key role))))
    (if (and (stringp a) (not (string-empty-p a))) a "claude")))

(defun kiai-kernel--codex-cli ()
  "The Codex CLI: $KIAI_CODEX, `codex' on the PATH, or the one in ChatGPT.app."
  (or (getenv "KIAI_CODEX")
      (executable-find "codex")
      (cl-find-if #'file-exists-p
                  '("/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
                    "/Applications/Codex.app/Contents/Resources/codex"))))

(defun kiai-kernel-agents-view (cfg)
  "Which agents of CFG can run on this machine, and how to set up the rest."
  (vconcat
   (mapcar
    (lambda (name)
      (let* ((a (kiai-kernel--agent-spec name cfg))
             (setup (kiai-kernel--str a :setup))
             (local (equal (kiai-kernel--str a :builtin) "local"))
             (setup (if local (or (kiai-local-unavailable cfg) "") setup))
             (ok (if (member (kiai-kernel--str a :builtin) '("codex" "local"))
                     (if local (null (kiai-local-unavailable cfg)) (and (kiai-kernel--codex-cli) t))
                   (let ((prog (kiai-kernel--which (kiai-kernel--expand (kiai-kernel--str a :command))))
                         (args (plist-get a :args)))
                     (and prog
                          ;; For node adapters, the script must exist too.
                          (or (not (string-suffix-p "node" prog))
                              (and (stringp (car args))
                                   (file-exists-p (kiai-kernel--expand (car args)))))))))
             (note (if ok "" setup)))
        (when (and ok (equal name "gemini")
                   (not (file-exists-p (expand-file-name "~/.gemini/oauth_creds.json")))
                   (not (getenv "GEMINI_API_KEY")))
          (setq note setup))
        (list :name name
              :label (let ((l (kiai-kernel--str a :label))) (if (string-empty-p l) name l))
              :color (kiai-kernel--str a :color)
              :available (if ok t :false)
              ;; Its tokens are this computer's, and cost nothing.
              :local (if local t :false)
              :note note)))
    (kiai-kernel-agent-names cfg))))

(defun kiai-kernel-reload-config ()
  (let ((c (kiai-kernel-load-config kiai-kernel-root)))
    (setq kiai-kernel--config (car c)
          kiai-kernel--config-errors (cdr c))
    ;; The language: :language in the settings, else the editor's (KIAI_LANG).
    (setq kiai-language (or (kiai-i18n--from-name (format "%s" (or (plist-get (car c) :language) "")))
                            (kiai-i18n--from-name (getenv "KIAI_LANG"))
                            'en))))

;;;; Project memory

;; A record is a small Markdown file with a front-matter header:
;;
;;   ---
;;   id: D3
;;   kind: decision
;;   title: Store memory as Markdown files in the repo
;;   status: active
;;   tags: memory, storage
;;   author: claude (task tk3x9a)
;;   created: 2026-12-21T23:40:00+09:00
;;   links: I2
;;   ---
;;   ## Decision ...

(defconst kiai-kernel--kinds
  '(("decision" "D" "active") ("issue" "I" "open") ("experiment" "E" "done")
    ("research" "R" "active") ("note" "N" "active")
    ;; What the project learned, for the next agent: see kiai-lesson.el.
    ("lesson" "L" "active"))
  "Kind, id prefix, default status.")

(defun kiai-kernel--memory-dir ()
  (expand-file-name ".kiai/memory" kiai-kernel-root))

(defun kiai-kernel--one-line (s)
  (string-trim (replace-regexp-in-string "\n" " " (or s ""))))

(defun kiai-kernel--first-text-line (body)
  (or (cl-find-if (lambda (l) (and (not (string-empty-p l)) (not (string-prefix-p "#" l))))
                  (mapcar #'string-trim (split-string (or body "") "\n")))
      ""))

(defun kiai-kernel--split-list (v)
  (vconcat (split-string v "," t "[ \t]+")))

(defun kiai-kernel--record-parse (text path)
  (when (string-prefix-p "---\n" text)
    (let* ((rest (substring text 4))
           (end (string-search "\n---" rest)))
      (when end
        (let ((head (substring rest 0 end))
              (body (substring rest end))
              (r (list :id "" :kind "" :title "" :status "" :tags [] :author "" :created ""
                       :updated "" :links [] :body "" :path path)))
          (while (string-prefix-p "\n---" body) (setq body (substring body 4)))
          (plist-put r :body (string-trim-left body "\n+"))
          (dolist (line (split-string head "\n"))
            (when-let* ((i (string-search ":" line)))
              (let ((k (string-trim (substring line 0 i)))
                    (v (string-trim (substring line (1+ i)))))
                (pcase k
                  ((or "id" "kind" "title" "status" "author" "created" "updated")
                   (plist-put r (kiai-kernel--key k) v))
                  ((or "tags" "links") (plist-put r (kiai-kernel--key k) (kiai-kernel--split-list v)))))))
          (unless (string-empty-p (plist-get r :id)) r))))))

(defun kiai-kernel--record-markdown (r)
  (concat "---\n"
          (format "id: %s\nkind: %s\ntitle: %s\nstatus: %s\n"
                  (plist-get r :id) (plist-get r :kind)
                  (kiai-kernel--one-line (plist-get r :title)) (plist-get r :status))
          (format "tags: %s\nauthor: %s\ncreated: %s\n"
                  (string-join (append (plist-get r :tags) nil) ", ")
                  (kiai-kernel--one-line (plist-get r :author)) (plist-get r :created))
          (if (string-empty-p (kiai-kernel--str r :updated)) ""
            (format "updated: %s\n" (plist-get r :updated)))
          (format "links: %s\n---\n\n" (string-join (append (plist-get r :links) nil) ", "))
          (string-trim-right (plist-get r :body))
          "\n"))

(defun kiai-kernel--record-summary (r)
  "The compact form of record R for lists."
  (list :id (plist-get r :id) :kind (plist-get r :kind) :title (plist-get r :title)
        :status (plist-get r :status) :tags (plist-get r :tags) :author (plist-get r :author)
        :created (plist-get r :created) :updated (plist-get r :updated) :links (plist-get r :links)
        :excerpt (kiai-kernel--head (kiai-kernel--first-text-line (plist-get r :body)) 140)))

(defun kiai-kernel--memory-reload ()
  (clrhash kiai-kernel--memory)
  (dolist (k kiai-kernel--kinds)
    (let ((dir (expand-file-name (car k) (kiai-kernel--memory-dir))))
      (when (file-directory-p dir)
        (dolist (f (directory-files dir t "\\.md\\'"))
          (when-let* ((r (ignore-errors (kiai-kernel--record-parse (kiai-kernel--read-file f) f))))
            (puthash (plist-get r :id) r kiai-kernel--memory)))))))

(defun kiai-kernel--memory-records ()
  "All records, by id."
  (let (out)
    (maphash (lambda (_ r) (push r out)) kiai-kernel--memory)
    (sort out (lambda (a b) (string< (plist-get a :id) (plist-get b :id))))))

(defun kiai-kernel--memory-next-id (prefix)
  (let ((n 0))
    (maphash (lambda (id _)
               (when (string-match (concat "\\`" (regexp-quote prefix) "\\([0-9]+\\)\\'") id)
                 (setq n (max n (string-to-number (match-string 1 id))))))
             kiai-kernel--memory)
    (format "%s%d" prefix (1+ n))))

(defun kiai-kernel--memory-write (r)
  (kiai-kernel--write-file (plist-get r :path) (kiai-kernel--record-markdown r)))

(defun kiai-kernel-memory-add-record (new)
  "Add the record NEW (a plist: :kind :title :body :status :tags :links :author)."
  (let* ((kind (downcase (string-trim (kiai-kernel--str new :kind))))
         (k (or (assoc kind kiai-kernel--kinds)
                (error "unknown kind `%s' (use one of: %s)" (kiai-kernel--str new :kind)
                       (mapconcat #'car kiai-kernel--kinds ", "))))
         (title (kiai-kernel--str new :title)))
    (when (string-blank-p title) (error "title is required"))
    (let* ((id (kiai-kernel--memory-next-id (nth 1 k)))
           (author (kiai-kernel--str new :author))
           (status (kiai-kernel--str new :status))
           (r (list :id id :kind kind :title (kiai-kernel--one-line title)
                    :status (if (string-empty-p status) (nth 2 k) status)
                    :tags (vconcat (kiai-kernel--strings (plist-get new :tags)))
                    :author (if (string-empty-p author) "human" author)
                    :created (kiai-kernel--now) :updated ""
                    :links (vconcat (kiai-kernel--strings (plist-get new :links)))
                    :body (kiai-kernel--str new :body)
                    :path (expand-file-name (format "%s/%s.md" kind id) (kiai-kernel--memory-dir)))))
      (kiai-kernel--memory-write r)
      (puthash id r kiai-kernel--memory)
      r)))

(defun kiai-kernel-memory-update-record (id status title append author)
  "Change STATUS or TITLE of record ID, or APPEND a dated note by AUTHOR."
  (let ((r (copy-sequence (or (gethash id kiai-kernel--memory) (error "no record %s" id)))))
    (unless (string-empty-p (or status "")) (setq r (plist-put r :status status)))
    (unless (string-empty-p (or title "")) (setq r (plist-put r :title (kiai-kernel--one-line title))))
    (unless (string-blank-p (or append ""))
      (setq r (plist-put r :body (format "%s\n\n### %s — %s\n%s\n"
                                         (string-trim-right (plist-get r :body))
                                         (kiai-kernel--now) author (string-trim append)))))
    (setq r (plist-put r :updated (kiai-kernel--now)))
    (kiai-kernel--memory-write r)
    (puthash id r kiai-kernel--memory)
    r))

(defun kiai-kernel-memory-list (&optional kind)
  "Records of KIND (all when nil or empty), newest first."
  (sort (cl-remove-if-not (lambda (r) (or (null kind) (string-empty-p kind)
                                          (equal (plist-get r :kind) kind)))
                          (kiai-kernel--memory-records))
        (lambda (a b) (string> (plist-get a :created) (plist-get b :created)))))

(defun kiai-kernel--issue-open-p (status)
  "Issues that still need work (agents use their own words: open, todo...)."
  (not (member (downcase status) '("resolved" "closed" "fixed" "done" "wontfix" "won't fix" "invalid" "duplicate"))))

(defun kiai-kernel--decision-live-p (status)
  (not (member (downcase status) '("superseded" "rejected" "reverted" "deprecated" "withdrawn"))))

(defun kiai-kernel--cjk-p (c)
  (or (<= #x3040 c #x30ff) (<= #x3400 c #x9fff) (<= #xf900 c #xfaff) (<= #xff66 c #xff9f)))

(defun kiai-kernel-memory-tokens (query)
  "Search terms of QUERY: words, and character bigrams for Japanese."
  (let (out (word "") cjk)
    (cl-flet ((flush-cjk ()
                (let ((cs (nreverse cjk)))
                  (when (= (length cs) 1) (push (string (car cs)) out))
                  (while (cdr cs)
                    (push (string (car cs) (cadr cs)) out)
                    (setq cs (cdr cs))))
                (setq cjk nil))
              (flush-word ()
                (unless (string-empty-p word) (push word out) (setq word ""))))
      (dolist (c (string-to-list (downcase query)))
        (cond ((kiai-kernel--cjk-p c) (flush-word) (push c cjk))
              ((or (eq c ?_) (string-match-p "[[:alnum:]]" (string c)))
               (flush-cjk) (setq word (concat word (string c))))
              (t (flush-cjk) (flush-word))))
      (flush-cjk)
      (flush-word))
    (delete-dups
     (sort (cl-remove-if-not (lambda (tk) (or (> (length tk) 1) (string-match-p "[^[:ascii:]]" tk))) out)
           #'string<))))

(defun kiai-kernel--count (needle hay)
  (let ((n 0) (i 0))
    (while (setq i (string-search needle hay i))
      (cl-incf n)
      (setq i (+ i (length needle))))
    n))

(defun kiai-kernel-memory-search (query &optional kind limit)
  "Records matching QUERY, best first, as (SCORE . RECORD)."
  (let* ((terms (kiai-kernel-memory-tokens query))
         (scored
          (delq nil
                (mapcar
                 (lambda (r)
                   (when (or (null kind) (string-empty-p kind) (equal (plist-get r :kind) kind))
                     (cond
                      ((null terms) (cons 0.0 r))
                      ((string-equal-ignore-case (plist-get r :id) (string-trim query)) (cons 100.0 r))
                      (t
                       (let ((title (downcase (plist-get r :title)))
                             (tags (downcase (string-join (append (plist-get r :tags) nil) " ")))
                             (body (downcase (plist-get r :body)))
                             (s 0.0) (hit 0))
                         (dolist (tk terms)
                           (let ((a (+ (* 3.0 (kiai-kernel--count tk title))
                                       (* 2.0 (kiai-kernel--count tk tags))
                                       (min 5.0 (kiai-kernel--count tk body)))))
                             (when (> a 0) (cl-incf hit))
                             (setq s (+ s a))))
                         (when (> hit 0)
                           ;; Prefer records that match more of the query, and open ones.
                           (setq s (* s (/ (float hit) (length terms))))
                           (when (or (and (equal (plist-get r :kind) "issue")
                                          (kiai-kernel--issue-open-p (plist-get r :status)))
                                     (and (equal (plist-get r :kind) "decision")
                                          (kiai-kernel--decision-live-p (plist-get r :status))))
                             (setq s (* s 1.15)))
                           (cons s r)))))))
                 (kiai-kernel--memory-records)))))
    (setq scored (sort scored (lambda (a b)
                                (if (= (car a) (car b))
                                    (string> (plist-get (cdr a) :created) (plist-get (cdr b) :created))
                                  (> (car a) (car b))))))
    (seq-take scored (or limit 20))))

(defun kiai-kernel-memory-brief (&optional no-lessons)
  "A short Markdown brief handed to every agent at the start of a task.
It begins with the lessons (see kiai-lesson.el), eight at most, unless
NO-LESSONS: a check or a judge is not given them."
  (let ((lessons (and (not no-lessons)
                      (condition-case err (kiai-lesson-brief)
                        (error (message "kiai: lesson: %s" (error-message-string err)) nil))))
        (open (cl-remove-if-not (lambda (r) (kiai-kernel--issue-open-p (plist-get r :status)))
                                (kiai-kernel-memory-list "issue")))
        (decisions (cl-remove-if-not (lambda (r) (kiai-kernel--decision-live-p (plist-get r :status)))
                                     (kiai-kernel-memory-list "decision")))
        (experiments (kiai-kernel-memory-list "experiment"))
        (research (kiai-kernel-memory-list "research"))
        (s ""))
    (when lessons
      (setq s (concat "**Lessons** (follow them unless your task says otherwise)\n"
                      (mapconcat (lambda (l) (format "- [%s] %s\n" (car l) (cdr l))) (seq-take lessons 8) "")
                      (if (> (length lessons) 8)
                          (format "- …and %d more (use memory_search, kind lesson)\n" (- (length lessons) 8))
                        "")
                      "\n")))
    (if (and (null lessons) (null open) (null decisions) (null experiments) (null research))
        "(No project memory yet. Record decisions, open issues and experiment results as you go.)"
      (cl-flet ((section (title items n)
                  (when items
                    (setq s (concat s (format "**%s**\n" title)))
                    (dolist (r (seq-take items n))
                      (let ((ex (kiai-kernel--first-text-line (plist-get r :body))))
                        (setq s (concat s (if (string-empty-p ex)
                                              (format "- [%s] %s\n" (plist-get r :id) (plist-get r :title))
                                            (format "- [%s] %s — %s\n" (plist-get r :id) (plist-get r :title)
                                                    (kiai-kernel--head ex 110)))))))
                    (when (> (length items) n)
                      (setq s (concat s (format "- …and %d more (use memory_search)\n" (- (length items) n)))))
                    (setq s (concat s "\n")))))
        (section "Active decisions" decisions 8)
        (section "Open issues" open 8)
        (section "Recent experiments" experiments 5)
        (section "Research" research 5))
      (string-trim-right s))))

(defun kiai-kernel--memory-counts ()
  (let (counts)
    (maphash (lambda (_ r)
               (let ((k (kiai-kernel--key (plist-get r :kind))))
                 (setq counts (plist-put counts k (1+ (or (plist-get counts k) 0))))))
             kiai-kernel--memory)
    counts))

;;;; Project extensions (Emacs Lisp; the kernel only keeps the files)

(defun kiai-kernel--ext-dir () (expand-file-name ".kiai/ext" kiai-kernel-root))

(defun kiai-kernel--ext-list ()
  (let ((dir (kiai-kernel--ext-dir)))
    (vconcat
     (mapcar (lambda (p)
               (list :name (file-name-base p) :path p
                     :summary (kiai-kernel--first-line (ignore-errors (kiai-kernel--read-file p)))))
             (and (file-directory-p dir) (directory-files dir t "\\.el\\'"))))))

(defun kiai-kernel--ext-write (name source author)
  "Write the extension NAME and show it to the human's Emacs.
Emacs loads it only when the human says so."
  (let* ((name (kiai-slug (string-remove-suffix ".el" name)))
         (path (expand-file-name (concat name ".el") (kiai-kernel--ext-dir))))
    (when (string-blank-p source) (error "source is empty"))
    (kiai-kernel--write-file path source)
    (kiai-kernel--emit (list :type "extension.proposed" :name name :path path :author author :source source))
    (list :name name :path path)))

(defconst kiai-kernel--ext-sample ";;; sample.el --- A sample kiAI project extension  -*- lexical-binding: t; -*-

;; The .el files in this folder (.kiai/ext/) are loaded when Emacs opens
;; this project (the first time, you are asked).  They are ordinary Emacs
;; Lisp.  Agents can propose extensions too, with the MCP tool
;; extension_write: a proposal is shown in Emacs, and does nothing until
;; you load it with C-c C-c.
;;
;; Hooks (each function gets one argument, the event's plist):
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; Record every failed task as an issue in the project memory.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"Task failed: \" (plist-get task :title))
                                (or (plist-get task :error) \"\")))))

;; M-x kiai-git-status-summary
(defun kiai-git-status-summary ()
  \"Show `git status --short' of the current kiAI project in the echo area.\"
  (interactive)
  (let ((default-directory (kiai-root)))
    (message \"%s\" (string-trim (shell-command-to-string \"git status --short\")))))
")

(defconst kiai-kernel--config-template ";; kiAI settings for this project, merged over ~/.kiai/config.eld.
;; An Emacs Lisp plist: remove the ;; in front of what you use.
(
 ;; :test \"make check\"     ; the project's tests: run by comparisons, checks, reviews and kiai auto
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; who checks finished work: auto (the model on this computer), an agent, or off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: who decides to merge (ai or human), rounds of fixes, who remixes work that keeps failing (an agent, auto or off)
 ;; :review (:watch nil :every 10)  ; t: review new pull requests on GitHub every 10 minutes
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; your notes, read only, for these agents
 ;;   with :grow \"~/Notes/kiAI\" in :brain, kiAI appends what it learned to that folder, and only there
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; lessons from what checks sent back: learn them, how many an implementer gets, who words them (off: the check's words)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: you decide / allow: always
 ;;                   :mode \"acceptEdits\"))   ; ACP session mode
 )
")

(defun kiai-kernel--scaffold (root)
  "Create ROOT/.kiai with memory, extensions and settings, once."
  (let ((k (expand-file-name ".kiai" root)))
    (unless (file-exists-p k)
      (make-directory (expand-file-name "memory" k) t)
      (make-directory (expand-file-name "ext" k) t)
      (kiai-kernel--write-file (expand-file-name "ext/sample.el" k) (kiai-t kiai-kernel--ext-sample))
      (kiai-kernel--write-file (expand-file-name "config.eld" k) (kiai-t kiai-kernel--config-template))
      (kiai-kernel--write-file
       (expand-file-name "memory/README.md" k)
       (kiai-t "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n")))))

;;;; Events and persistence

(defun kiai-kernel--emit (event)
  "Send EVENT to every subscribed front end."
  (when kiai-kernel--subscribers
    (let ((line (concat (kiai-json-write (list :jsonrpc "2.0" :method "event" :params event)) "\n")))
      (dolist (p (copy-sequence kiai-kernel--subscribers))
        (unless (and (process-live-p p)
                     (condition-case nil (progn (process-send-string p line) t) (error nil)))
          (setq kiai-kernel--subscribers (delq p kiai-kernel--subscribers)))))))

(defun kiai-kernel--notice (level text)
  (let ((n (list :type "notice" :level level :text text :ts (kiai-kernel--now))))
    (push n kiai-kernel--notices)
    (when (> (length kiai-kernel--notices) 200)
      (setq kiai-kernel--notices (seq-take kiai-kernel--notices 200)))
    (kiai-kernel--emit n)))

(defun kiai-kernel--fire-hook (event payload)
  "Tell the front ends that EVENT happened; Emacs runs the matching hooks."
  (kiai-kernel--emit (list :type "hook" :event event :payload payload)))

(defconst kiai-kernel--task-defaults
  '(:id "" :title "" :prompt "" :role "" :agent "" :depends_on [] :status "draft" :group ""
    :parent "" :branch "" :worktree "" :base "" :base_label "" :created "" :started ""
    :finished "" :turns 0 :summary "" :error "" :note "" :diffstat nil :usage nil
    :tokens 0 :elapsed 0.0 :session_id "" :check "" :checked_by "" :from "")
  "Every field of a task, with its default.")

(defun kiai-kernel--task-normalize (task)
  "TASK with every field present, in a fixed order."
  (cl-loop for (k d) on kiai-kernel--task-defaults by #'cddr
           for v = (plist-get task k)
           append (list k (cond ((eq k :diffstat) (or v (kiai-kernel--empty-diffstat)))
                                ((eq k :usage) v)
                                ((null v) d)
                                (t v)))))

(defun kiai-kernel--run-file (name) (expand-file-name name kiai-kernel--run-dir))

(defun kiai-kernel--load-state ()
  (setq kiai-kernel--tasks
        (mapcar #'kiai-kernel--task-normalize
                (append (kiai-kernel--read-json-file (kiai-kernel--run-file "tasks.json")) nil))
        kiai-kernel--compares
        (append (kiai-kernel--read-json-file (kiai-kernel--run-file "compares.json")) nil))
  (dolist (tk kiai-kernel--tasks)
    (when (member (plist-get tk :status) kiai-kernel--active-states)
      (plist-put tk :status "stopped")
      (plist-put tk :note (kiai-t "Stopped because kiAI restarted.  Send more to go on.")))
    (let* ((id (plist-get tk :id))
           (v (kiai-kernel--read-json-file (kiai-kernel--run-file (format "transcripts/%s.json" id)))))
      (when (vectorp v)
        (puthash id (kiai-kernel--tr-make :v (vconcat v (make-vector 16 nil)) :n (length v))
                 kiai-kernel--transcripts)))))

(defun kiai-kernel--save-tasks ()
  (kiai-kernel--write-file (kiai-kernel--run-file "tasks.json") (kiai-json-write (vconcat kiai-kernel--tasks)))
  (kiai-kernel--write-file (kiai-kernel--run-file "compares.json") (kiai-json-write (vconcat kiai-kernel--compares))))

(defun kiai-kernel--save-transcript (id)
  (when-let* ((tr (gethash id kiai-kernel--transcripts)))
    (kiai-kernel--write-file (kiai-kernel--run-file (format "transcripts/%s.json" id))
                             (kiai-json-write (kiai-kernel--tr-vector tr)))))

(defun kiai-kernel--task (id)
  (cl-find id kiai-kernel--tasks :key (lambda (x) (plist-get x :id)) :test #'equal))

(defun kiai-kernel--task-changed (id)
  (when-let* ((tk (kiai-kernel--task id)))
    (kiai-kernel--emit (list :type "task" :task tk)))
  (kiai-kernel--save-tasks)
  (kiai-team-sync))

(defun kiai-kernel--update (id &rest props)
  "Set PROPS (keys and values) on task ID and tell the front ends."
  (when-let* ((tk (kiai-kernel--task id)))
    (cl-loop for (k v) on props by #'cddr do (plist-put tk k v)))
  (kiai-kernel--task-changed id))

;;;; Transcripts

;; A transcript is a growing vector of entries:
;;   (:i N :kind "user|agent|thought|tool|plan|system|error" :text T :ts TIME
;;    [:tool_id :tool_kind :status :detail])

(cl-defstruct (kiai-kernel--tr (:constructor kiai-kernel--tr-make) (:copier nil))
  (v (make-vector 16 nil)) (n 0))

(defun kiai-kernel--tr (id)
  (or (gethash id kiai-kernel--transcripts)
      (puthash id (kiai-kernel--tr-make) kiai-kernel--transcripts)))

(defun kiai-kernel--tr-push (tr e)
  (let ((v (kiai-kernel--tr-v tr)) (n (kiai-kernel--tr-n tr)))
    (when (= n (length v))
      (setq v (vconcat v (make-vector (max 16 n) nil)))
      (setf (kiai-kernel--tr-v tr) v))
    (aset v n e)
    (setf (kiai-kernel--tr-n tr) (1+ n))))

(defun kiai-kernel--tr-ref (tr i) (aref (kiai-kernel--tr-v tr) i))

(defun kiai-kernel--tr-last (tr)
  (let ((n (kiai-kernel--tr-n tr))) (and (> n 0) (kiai-kernel--tr-ref tr (1- n)))))

(defun kiai-kernel--tr-vector (tr)
  (cl-subseq (kiai-kernel--tr-v tr) 0 (kiai-kernel--tr-n tr)))

(defun kiai-kernel--push-entry (id kind text)
  "Add an entry to the transcript of task ID; return its index."
  (let* ((tr (kiai-kernel--tr id))
         (e (list :i (kiai-kernel--tr-n tr) :kind kind :text text :ts (kiai-kernel--now))))
    (kiai-kernel--tr-push tr e)
    (kiai-kernel--emit (list :type "entry" :task id :entry e))
    (plist-get e :i)))

;;;; Snapshot

(defun kiai-kernel--perm-view (p)
  (list :id (kiai-kernel--perm-id p) :task (kiai-kernel--perm-task p)
        :title (kiai-kernel--perm-title p) :detail (kiai-kernel--perm-detail p)
        :options (kiai-kernel--perm-options p) :created (kiai-kernel--perm-created p)))

(defun kiai-kernel--perms-view ()
  (vconcat (mapcar #'kiai-kernel--perm-view kiai-kernel--perms)))

(defun kiai-kernel--snapshot ()
  (list :workspace kiai-kernel-root
        :name (file-name-nondirectory kiai-kernel-root)
        :branch (kiai-kernel-git-branch kiai-kernel-root)
        :tasks (vconcat kiai-kernel--tasks)
        :permissions (kiai-kernel--perms-view)
        :compares (vconcat kiai-kernel--compares)
        :claims (vconcat (kiai-team-claims))
        :autos (kiai-autopilot-runs)
        :agents (kiai-kernel-agents-view kiai-kernel--config)
        :roles (plist-get kiai-kernel--config :roles)
        :test (kiai-kernel--str kiai-kernel--config :test)
        :memory (list :counts (kiai-kernel--memory-counts) :total (hash-table-count kiai-kernel--memory))
        :extensions (kiai-kernel--ext-list)
        :config_errors (vconcat kiai-kernel--config-errors)
        :notices (vconcat (seq-take kiai-kernel--notices 30))
        :version kiai-version))

;;;; Tasks

(defun kiai-kernel-create-task (&rest new)
  "Create a task from NEW.
NEW has :title :prompt :role :agent :depends_on :group :parent :start,
:from, a commit for the worktree to start from when it depends on no
task, and :base, the commit its work is measured against (by default
where its worktree starts)."
  (let* ((role (let ((r (kiai-kernel--str new :role))) (if (string-empty-p r) "general" r)))
         (agent (let ((a (kiai-kernel--str new :agent)))
                  (if (string-empty-p a) (kiai-kernel--agent-for-role role) a)))
         (prompt (kiai-kernel--str new :prompt))
         (title (string-trim (kiai-kernel--str new :title)))
         (deps (vconcat (kiai-kernel--strings (plist-get new :depends_on))))
         (start (if (plist-member new :start) (plist-get new :start) t)))
    (unless (kiai-kernel--agent-spec agent)
      (error "unknown agent `%s' (configured: %s)" agent
             (string-join (kiai-kernel-agent-names kiai-kernel--config) ", ")))
    (when (and (string-blank-p prompt) (string-blank-p title)) (error "prompt is required"))
    (seq-doseq (d deps)
      (unless (kiai-kernel--task d) (error "unknown dependency `%s'" d)))
    (let ((tk (kiai-kernel--task-normalize
               (list :id (let (id) (while (or (null id) (kiai-kernel--task id))
                                     (setq id (kiai-kernel--short-id "t")))
                           id)
                     :title (if (string-empty-p title)
                                (kiai-kernel--head (kiai-kernel--first-line prompt) 60)
                              title)
                     :prompt (if (string-blank-p prompt) title prompt)
                     :role role :agent agent :depends_on deps
                     :status (if start "queued" "draft")
                     :group (kiai-kernel--str new :group) :parent (kiai-kernel--str new :parent)
                     :from (kiai-kernel--str new :from) :base (kiai-kernel--str new :base)
                     :created (kiai-kernel--now)))))
      (setq kiai-kernel--tasks (append kiai-kernel--tasks (list tk)))
      (kiai-kernel--task-changed (plist-get tk :id))
      (kiai-kernel--fire-hook "task.created" (list :task tk))
      (kiai-kernel--tick)
      tk)))

(defun kiai-kernel-start-task (id)
  (let ((tk (or (kiai-kernel--task id) (error "no task %s" id))))
    (unless (member (plist-get tk :status) '("draft" "stopped" "failed"))
      (error "task is %s" (plist-get tk :status)))
    (if (= (plist-get tk :turns) 0)
        (progn (kiai-kernel--update id :status "queued" :error "")
               (kiai-kernel--tick))
      (kiai-kernel-send id "Please go on from where you stopped, and give a final report when you are done."))))

(defun kiai-kernel--tick ()
  "Start every queued task whose dependencies are done, up to :max-parallel."
  (let* ((max (max 1 (kiai-kernel--num kiai-kernel--config :max-parallel)))
         (running (cl-count-if (lambda (tk) (member (plist-get tk :status) kiai-kernel--active-states))
                               kiai-kernel--tasks))
         (slots (- max running))
         (done (mapcar (lambda (tk) (plist-get tk :id))
                       (cl-remove-if-not (lambda (tk) (member (plist-get tk :status) kiai-kernel--done-states))
                                         kiai-kernel--tasks)))
         starts)
    (dolist (tk kiai-kernel--tasks)
      (when (and (> slots 0)
                 (equal (plist-get tk :status) "queued")
                 (seq-every-p (lambda (d) (member d done)) (plist-get tk :depends_on)))
        (plist-put tk :status "running")
        (plist-put tk :started (kiai-kernel--now))
        (push (plist-get tk :id) starts)
        (cl-decf slots)))
    (dolist (id (nreverse starts))
      (kiai-kernel--task-changed id)
      (run-at-time 0 nil #'kiai-kernel--begin id))))

(defun kiai-kernel--prepare (id)
  "Make the worktree of task ID; on failure fail the task and return nil."
  (condition-case err
      (progn (kiai-kernel--prepare-worktree id) t)
    (error (kiai-kernel--fail id (kiai-t "Could not prepare the task: %s" (error-message-string err)))
           nil)))

(defun kiai-kernel--begin (id)
  (when (and (kiai-kernel--task id) (kiai-kernel--prepare id))
    (kiai-kernel--run-turn id (kiai-kernel--compose-prompt id) (plist-get (kiai-kernel--task id) :prompt))))

(defun kiai-kernel--prepare-worktree (id)
  "Create the worktree of task ID, on top of the work of the tasks it depends on."
  (let* ((tk (or (kiai-kernel--task id) (error "gone")))
         (root kiai-kernel-root)
         (deps (delq nil (mapcar #'kiai-kernel--task (append (plist-get tk :depends_on) nil)))))
    (unless (and (not (string-empty-p (plist-get tk :worktree)))
                 (file-exists-p (plist-get tk :worktree)))
      (kiai-kernel--git-ensure-initial-commit root)
      (let* ((upstream (cl-remove-if-not (lambda (d) (and (not (string-empty-p (plist-get d :branch)))
                                                          (kiai-kernel-git-rev root (plist-get d :branch))))
                                         deps))
             (first (car upstream))
             (from (plist-get tk :from))
             (base-ref (cond (first (plist-get first :branch))
                             ((not (string-empty-p from)) from)
                             (t (or (kiai-kernel-git-head root) ""))))
             (base-label (cond (first (format "%s (%s)" (plist-get first :branch) (plist-get first :title)))
                               ((not (string-empty-p from)) (substring from 0 (min 12 (length from))))
                               (t (kiai-kernel-git-branch root))))
             (path (expand-file-name (concat "worktrees/" id) kiai-kernel--run-dir))
             (branch (format "kiai/%s-%s" id (kiai-slug (plist-get tk :title))))
             notes)
        (kiai-kernel--git-add-worktree root path branch base-ref)
        (dolist (d (cdr upstream))
          (when-let* ((e (kiai-kernel--git-merge-into path (plist-get d :branch))))
            (push (kiai-t "The changes of %s conflicted and were not merged: %s"
                          (plist-get d :branch) (kiai-kernel--head e 200))
                  notes)))
        (apply #'kiai-kernel--update id
               :worktree path :branch branch
               :base (if (string-empty-p (plist-get tk :base)) (or (kiai-kernel-git-rev path "HEAD") "")
                       (plist-get tk :base))
               :base_label base-label
               (and notes (list :note (string-join (nreverse notes) "\n"))))))))

(defconst kiai-kernel-answer-roles '("judge" "picker" "resolver" "journal" "lesson")
  "Roles whose task holds everything they need: the changes are in it.
They get a short prompt, with no project memory or working agreement,
and the model on this computer answers them at once, with no tools.")

(defun kiai-kernel-answer-task-p (tk)
  "Non-nil if task TK holds everything it needs, and is answered at once.
Its role is one of `kiai-kernel-answer-roles', or it is a check on this
computer that was handed the whole diff."
  (or (member (plist-get tk :role) kiai-kernel-answer-roles)
      (and (equal (plist-get tk :role) "verifier")
           (kiai-team-answers-at-once-p (plist-get tk :prompt)))))

(defun kiai-kernel--compose-prompt (id)
  "The first prompt of task ID.
Role, task, upstream work, project memory and the working agreement."
  (let ((tk (kiai-kernel--task id)))
    (if (null tk) ""
      (let* ((deps (delq nil (mapcar #'kiai-kernel--task (append (plist-get tk :depends_on) nil))))
             (review-base (let ((b (and deps (plist-get (car deps) :base))))
                            (if (and b (not (string-empty-p b))) b (plist-get tk :base))))
             (slug (kiai-slug (plist-get tk :title)))
             (role-text
              (pcase (plist-get tk :role)
                ("lead" "You are the lead. Break the goal into tasks for the other agents with the `task_create` tool (use `depends_on` to order them and choose a role for each: architect, implementer, researcher, reviewer). Do not implement anything yourself. Finish by summarising the plan.")
                ("architect" (format "You are the architect. Design the solution and write it to `docs/design/%s.md` (problem, constraints, approach, interfaces, alternatives considered, test plan). Record each key decision with `memory_add` (kind=decision, include the rationale). Do not implement." slug))
                ("implementer" "You are the implementer. Build what the task (and any upstream design) asks for. Add or update tests and run them before you finish.")
                ("researcher" (format "You are the researcher. Investigate and report facts with sources. Write findings to `docs/research/%s.md` and record them with `memory_add` (kind=research). Do not change application code." slug))
                ("verifier" (kiai-team-role-text review-base
                                                 (kiai-team-diff-given-p (plist-get tk :prompt))))
                ("judge" (kiai-autopilot-judge-role-text review-base))
                ("picker" (kiai-autopilot-picker-role-text review-base))
                ("resolver" (kiai-autopilot-resolver-role-text))
                ("journal" (kiai-journal-role-text))
                ("lesson" (kiai-lesson-role-text))
                ("pr-reviewer" (kiai-review-role-text))
                ("reviewer" (format "You are the reviewer. Review the changes in this worktree against commit `%s` (run `git diff %s`). Look for bugs, missing tests and divergence from the design. Write the review to `REVIEW.md` and record each real problem with `memory_add` (kind=issue). Do not rewrite the implementation." review-base review-base))
                (_ "You are a developer on this project.")))
             (s (format "# kiAI task %s: %s\n\nYou are working inside kiAI, a development environment where a human and several AI agents (Claude, Codex, Gemini) share one project. Role: **%s**. %s\n\n## Your task\n%s\n"
                        id (plist-get tk :title) (plist-get tk :role) role-text (plist-get tk :prompt))))
        (when (and deps (not (kiai-kernel-answer-task-p tk)))
          (setq s (concat s "\n## Inputs from upstream tasks\n"))
          (dolist (d deps)
            (setq s (concat s (format "\n### %s — %s (%s), branch `%s`\n%s\n"
                                      (plist-get d :title) (plist-get d :agent) (plist-get d :role)
                                      (plist-get d :branch)
                                      (if (string-empty-p (plist-get d :summary)) "(no report)"
                                        (kiai-kernel--head (plist-get d :summary) 3500)))))
            (let ((paths (append (plist-get (plist-get d :diffstat) :paths) nil)))
              (when paths (setq s (concat s (format "Changed files: %s\n" (string-join paths ", ")))))))
          (setq s (concat s "\nTheir committed changes are already in your worktree.\n"))
          (unless (string-empty-p (plist-get tk :note))
            (setq s (concat s (format "Note: %s\n" (plist-get tk :note))))))
        (cond
         ((kiai-kernel-answer-task-p tk)
            ;; What it needs is in the task: the rest would only cost tokens.
            (concat s (format "\n## Working agreement\n- Your working directory is a git worktree with the work in it: `%s`. Change no file there, and record nothing: kiAI acts on your answer.\n- Answer from what is above; read files or run commands only if something you need is missing.\n"
                              (plist-get tk :worktree))))
         ((kiai-kernel--lean-p tk)
          ;; kiAI does the rest of the run itself: every word here is
          ;; read again with each step the agent takes.
          (concat s (format "\n## Working agreement\n- Your working directory is an isolated git worktree: `%s`. Stay inside it.\n- kiAI commits your changes when your turn ends, runs the tests, has the work checked by another agent, and opens the pull request: do not commit or push, and do not record issues or decisions; kiAI records them from the reports.\n- The project's earlier decisions are in its memory: `memory_search` if you need one.\n- End with a short final report: what you changed, how you checked it, what is left.\n"
                            (plist-get tk :worktree))))
         (t
        (concat s
                ;; A check looks at the work as it is: it is not told the lessons.
                (format "\n## Project memory (kiAI)\n%s\n" (kiai-kernel-memory-brief (kiai-kernel-checker-p id)))
                (format "\n## Claimed now\n%s\n" (kiai-team-claims-text))
                (format "\n## Working agreement\n- Your working directory is an isolated git worktree: `%s`. Stay inside it. kiAI commits your changes when your turn ends; do not commit or push yourself.\n- The `kiai` MCP server is connected. Check `memory_search` before deciding something that may already be decided. Record design decisions with rationale (kind=decision), unresolved problems (kind=issue), experiment or benchmark results (kind=experiment) and investigation findings (kind=research) with `memory_add`.\n- If part of the work belongs to another specialist, create a follow-up task with `task_create`.\n- Do not start work that is claimed (above, and in `project_brief`): it is someone else's. Before taking on more than your task, `claim` it; `release` it if you drop it. Your claims end with your task.\n- The human works in Emacs. If a reusable command or hook would help this project, you may propose an Emacs Lisp extension with `extension_write`; the human reviews it in Emacs before it loads.\n- End with a short final report: what you did, how to verify it, and what remains.\n"
                        (plist-get tk :worktree)))))))))

(defconst kiai-kernel-lean-tools '("project_brief" "memory_search" "memory_get" "task_get")
  "The tools of kiAI's MCP server that the agents of an autopilot run get.
See `kiai-kernel--lean-p'.")

(defun kiai-kernel--lean-p (tk)
  "Non-nil if the task TK is part of an autopilot run, and :auto (:lean) is on.
kiAI records, commits and hands work on in such a run itself, so the
agent gets a short working agreement and only the tools that read
\(`kiai-kernel-lean-tools'): what it is told is read again with each
step it takes, and costs tokens each time."
  (and tk (not (eq (plist-get (plist-get kiai-kernel--config :auto) :lean) :false))
       (not (string-empty-p (kiai-kernel--str tk :group)))
       (kiai-autopilot--run (plist-get tk :group))
       t))

(defun kiai-kernel-send (id text)
  "Send TEXT to the agent of task ID (reopening its session if needed)."
  (let ((tk (or (kiai-kernel--task id) (error "no task %s" id))))
    (when (member (plist-get tk :status) kiai-kernel--active-states)
      (error "task is busy (%s)" (plist-get tk :status)))
    (when (equal (plist-get tk :status) "queued") (error "task has not started yet"))
    (if (= (plist-get tk :turns) 0)
        ;; Not started yet (a draft, or failed before the agent ran): add the
        ;; message to the task and start it from the beginning.
        (progn (kiai-kernel--update id :prompt (concat (plist-get tk :prompt) "\n\n" text)
                                    :status "queued" :error "")
               (kiai-kernel--tick))
      (let ((prompt (if (gethash id kiai-kernel--live) text
                      (format "(This continues kiAI task %s \"%s\" in worktree `%s`. The previous session ended; here is your last report:)\n\n%s\n\n---\n\n%s"
                              id (plist-get tk :title) (plist-get tk :worktree)
                              (kiai-kernel--head (plist-get tk :summary) 3000) text))))
        (kiai-kernel--update id :status "running" :error "" :started (kiai-kernel--now))
        (run-at-time 0 nil (lambda ()
                             (when (kiai-kernel--prepare id)
                               (kiai-kernel--run-turn id prompt text))))))))

(defun kiai-kernel--fail (id msg)
  (kiai-kernel--push-entry id "error" msg)
  (when-let* ((tk (kiai-kernel--task id)))
    (plist-put tk :status "failed")
    (plist-put tk :error msg)
    (plist-put tk :finished (kiai-kernel--now)))
  (kiai-kernel--task-changed id)
  (kiai-kernel--save-transcript id)
  (when-let* ((tk (kiai-kernel--task id)))
    (kiai-kernel--fire-hook "task.failed" (list :task tk)))
  (kiai-team-check-ended id)
  (kiai-autopilot-task-ended id)
  (kiai-review-task-ended id)
  (kiai-journal-task-ended id)
  (kiai-lesson-task-ended id)
  (kiai-kernel--after-finish id))

(defconst kiai-kernel-start-retry-delay 20
  "Seconds to wait before starting an agent again, once, when it did not
start in time: on a computer that is very busy, an agent's program may
take minutes to answer.")

(defun kiai-kernel--run-turn (id prompt display &optional again)
  "Send PROMPT to the agent of task ID; DISPLAY is what the transcript shows.
AGAIN: the agent did not start the first time, and this is the second."
  (unless again
    (let ((i (kiai-kernel--push-entry id "user" display)))
      (when-let* ((l (gethash id kiai-kernel--live))) (setf (kiai-kernel--live-turn-start l) i))))
  (kiai-kernel--connect
   id
   (lambda (err)
     (if err
         (if (and (not again) (string-match-p "timed out after\\|agent is not running" err)
                  (equal (plist-get (kiai-kernel--task id) :status) "running"))
             (progn
               (kiai-kernel--push-entry id "system" (kiai-t "The agent did not start in time; starting it again"))
               (run-at-time kiai-kernel-start-retry-delay nil
                            (lambda ()
                              (when (equal (plist-get (kiai-kernel--task id) :status) "running")
                                (kiai-kernel--run-turn id prompt display t)))))
           (kiai-kernel--fail id (kiai-t "Could not start the agent: %s" err)))
       (let ((l (gethash id kiai-kernel--live))
             (t0 (float-time)))
         (setf (kiai-kernel--live-turn-start l) (max 0 (1- (kiai-kernel--tr-n (kiai-kernel--tr id)))))
         ;; Tool call ids only mean something within a turn (Codex numbers
         ;; them again on every run).
         (clrhash (kiai-kernel--live-tools l))
         (kiai-kernel--request
          (kiai-kernel--live-conn l) "session/prompt"
          (list :sessionId (kiai-kernel--live-session l)
                :prompt (vector (list :type "text" :text prompt)))
          (lambda (r err)
            (let ((dt (- (float-time) t0)))
              (cond
               ((not err)
                (let ((tokens (plist-get (plist-get r :usage) :totalTokens)))
                  (kiai-kernel--end-turn id (or (plist-get r :stopReason) "end_turn") dt
                                         (if (numberp tokens) tokens 0))))
               (t
                (when-let* ((tk (kiai-kernel--task id)))
                  (kiai-kernel--update id :elapsed (+ (kiai-kernel--num tk :elapsed) dt)))
                (if (equal (plist-get (kiai-kernel--task id) :status) "stopped")
                    (kiai-kernel--after-finish id)
                  (kiai-kernel--fail id err))))))))))))

(defconst kiai-kernel-report-limit 20000
  "The most characters of a final report that a task keeps.
A longer report keeps its start, where a check, a review or a judge
gives its verdict, and its end, where it says how the work went.")

(defun kiai-kernel--turn-report (id)
  "The final report of the current turn of task ID: its last agent message.
Agents narrate between tool calls; the one before is added when the last
is a one-liner.  A report longer than `kiai-kernel-report-limit' loses
its middle."
  (let* ((l (gethash id kiai-kernel--live))
         (start (if l (kiai-kernel--live-turn-start l) 0))
         (tr (kiai-kernel--tr id))
         parts)
    (cl-loop for i from start below (kiai-kernel--tr-n tr)
             for e = (kiai-kernel--tr-ref tr i)
             when (equal (plist-get e :kind) "agent")
             do (let ((s (string-trim (plist-get e :text)))) (unless (string-empty-p s) (push s parts))))
    (setq parts (nreverse parts))
    (let ((report (or (car (last parts)) "")))
      (when (and (< (length report) 160) (>= (length parts) 2))
        (setq report (concat (nth (- (length parts) 2) parts) "\n\n" report)))
      (if (<= (length report) kiai-kernel-report-limit) report
        ;; Cut at the ends of lines, so that no line is left in halves.
        (let* ((head (/ kiai-kernel-report-limit 5))
               (from (- (length report) (- kiai-kernel-report-limit head)))
               (h (or (string-match-p "\n[^\n]*\\'" (substring report 0 head)) head))
               (f (let ((i (string-search "\n" report from))) (if i (1+ i) from))))
          (concat (string-trim-right (substring report 0 h)) "\n\n…\n\n" (substring report f)))))))

(defun kiai-kernel--end-turn (id stop dt tokens)
  (when-let* ((tk (kiai-kernel--task id)))
    (let* ((wt (plist-get tk :worktree))
           (turns (1+ (plist-get tk :turns)))
           (stat (if (file-directory-p wt)
                     (progn (kiai-kernel--git-auto-commit
                             wt (kiai-kernel--agent-label (plist-get tk :agent))
                             (format "%s (turn %d)" (plist-get tk :title) turns))
                            (kiai-kernel--git-diffstat wt (plist-get tk :base)))
                   (kiai-kernel--empty-diffstat)))
           (summary (kiai-kernel--turn-report id))
           (status (pcase stop
                     ((or "end_turn" "max_tokens" "max_turn_requests") "done")
                     ("cancelled" "stopped")
                     (_ "failed"))))
      (when-let* ((l (gethash id kiai-kernel--live)))
        (setf (kiai-kernel--live-last-used l) (float-time)))
      (when (equal status "failed")
        (kiai-kernel--push-entry id "error" (kiai-t "The agent stopped (%s)" stop)))
      (plist-put tk :status status)
      (plist-put tk :turns turns)
      (plist-put tk :elapsed (+ (kiai-kernel--num tk :elapsed) dt))
      (plist-put tk :tokens (+ (kiai-kernel--num tk :tokens) tokens))
      (plist-put tk :finished (kiai-kernel--now))
      (plist-put tk :diffstat stat)
      (unless (string-empty-p summary) (plist-put tk :summary summary))
      (when (equal status "failed") (plist-put tk :error (format "stop reason: %s" stop)))
      (kiai-kernel--task-changed id)
      (kiai-kernel--save-transcript id)
      (kiai-kernel--fire-hook (pcase status ("done" "task.done") ("failed" "task.failed") (_ "task.stopped"))
                              (list :task tk))
      (kiai-team-check-ended id)
      (kiai-autopilot-task-ended id)
      (kiai-review-task-ended id)
      (kiai-journal-task-ended id)
      (kiai-lesson-task-ended id)
      (kiai-team-maybe-verify id)
      (kiai-kernel--after-finish id))))

(defun kiai-kernel--after-finish (id)
  (kiai-kernel--trim-live)
  (kiai-kernel--check-compares id)
  (kiai-kernel--tick))

(defun kiai-kernel--trim-live ()
  "Keep at most 6 idle agent processes; older ones resume later from their report."
  (let (idle)
    (maphash (lambda (id l)
               (unless (member (plist-get (kiai-kernel--task id) :status) kiai-kernel--active-states)
                 (push (cons id l) idle)))
             kiai-kernel--live)
    (setq idle (sort idle (lambda (a b) (> (kiai-kernel--live-last-used (cdr a))
                                           (kiai-kernel--live-last-used (cdr b))))))
    (dolist (x (nthcdr 6 idle))
      (remhash (car x) kiai-kernel--live)
      (kiai-kernel--conn-kill (kiai-kernel--live-conn (cdr x))))))

(defun kiai-kernel-cancel (id)
  (let (keep)
    (dolist (p kiai-kernel--perms)
      (if (equal (kiai-kernel--perm-task p) id)
          (funcall (kiai-kernel--perm-reply p) (list :outcome (list :outcome "cancelled")))
        (push p keep)))
    (setq kiai-kernel--perms (nreverse keep)))
  (when-let* ((tk (kiai-kernel--task id)))
    (cond ((member (plist-get tk :status) '("queued" "draft"))
           (plist-put tk :status "stopped"))
          ((member (plist-get tk :status) kiai-kernel--active-states)
           (plist-put tk :status "stopped")
           (plist-put tk :finished (kiai-kernel--now)))))
  (kiai-kernel--task-changed id)
  (kiai-kernel--emit (list :type "permissions" :permissions (kiai-kernel--perms-view)))
  (when-let* ((l (gethash id kiai-kernel--live)))
    (let ((conn (kiai-kernel--live-conn l)))
      (kiai-kernel--notify conn "session/cancel" (list :sessionId (kiai-kernel--live-session l)))
      ;; If the agent ignores the cancel, close it.
      (run-at-time 12 nil
                   (lambda ()
                     (let ((l (gethash id kiai-kernel--live)))
                       (when (and l (eq (kiai-kernel--live-conn l) conn)
                                  (equal (plist-get (kiai-kernel--task id) :status) "stopped")
                                  (> (- (float-time) (kiai-kernel--live-last-used l)) 10))
                         (remhash id kiai-kernel--live)
                         (kiai-kernel--conn-kill conn))))))))

(defun kiai-kernel-delete-task (id)
  (ignore-errors (kiai-kernel-cancel id))
  (let ((tk (or (kiai-kernel--task id) (error "no task %s" id))))
    (when (cl-some (lambda (x) (and (seq-contains-p (plist-get x :depends_on) id)
                                    (not (member (plist-get x :status) kiai-kernel--finished-states))))
                   kiai-kernel--tasks)
      (error "%s" (kiai-t "Other tasks wait for this task")))
    (when-let* ((l (gethash id kiai-kernel--live)))
      (remhash id kiai-kernel--live)
      (kiai-kernel--conn-kill (kiai-kernel--live-conn l)))
    (setq kiai-kernel--tasks (delq tk kiai-kernel--tasks))
    (remhash id kiai-kernel--transcripts)
    (kiai-kernel--save-tasks)
    (ignore-errors (delete-file (kiai-kernel--run-file (format "transcripts/%s.json" id))))
    (unless (string-empty-p (plist-get tk :worktree))
      (kiai-kernel--git-remove-worktree kiai-kernel-root (plist-get tk :worktree) (plist-get tk :branch)))
    (kiai-kernel--emit (list :type "task.deleted" :id id))))

;;;; Agents: ACP over stdio

(cl-defstruct (kiai-kernel--conn (:constructor kiai-kernel--conn-make) (:copier nil))
  process stderr-process (stderr "") (partial "") (pending (make-hash-table :test #'equal))
  (next 0) handler
  ;; Codex, driven through `codex exec --json' in the kernel itself.
  builtin (sessions (make-hash-table :test #'equal))
  ;; The reasoning effort of the task's role (`kiai-kernel--effort'), or nil.
  effort)

(defun kiai-kernel--content-text (v)
  "Plain text of an ACP content block, for transcripts."
  (pcase (plist-get v :type)
    ("text" (kiai-kernel--str v :text))
    ("content" (let ((c (plist-get v :content))) (if c (kiai-kernel--content-text c) "")))
    ("diff" (format "edit %s" (kiai-kernel--str v :path)))
    ("resource_link" (kiai-kernel--str v :uri))
    ("resource" (kiai-kernel--str (plist-get v :resource) :text))
    ("image" "[image]")
    (_ "")))

(defun kiai-kernel--spawn (name program args env dir handler)
  "Start the agent PROGRAM with ARGS and ENV (alist) in DIR.
HANDLER is called with (KIND ARGS...): notification METHOD PARAMS,
request METHOD PARAMS REPLY, or closed STDERR."
  (let* ((conn (kiai-kernel--conn-make :handler handler))
         (default-directory (file-name-as-directory dir))
         (process-environment (append (mapcar (lambda (kv) (concat (car kv) "=" (cdr kv))) env)
                                      process-environment))
         (err (make-pipe-process
               :name (format "kiai-stderr<%s>" name) :noquery t :coding 'utf-8-unix
               :filter (lambda (_p s)
                         (let ((tail (concat (kiai-kernel--conn-stderr conn) s)))
                           (setf (kiai-kernel--conn-stderr conn)
                                 (if (> (length tail) 4000) (substring tail -2000) tail))))
               :sentinel #'ignore))
         (proc (condition-case e
                   (make-process
                    :name (format "kiai-agent<%s>" name)
                    :command (cons program args)
                    :connection-type 'pipe :coding 'utf-8-unix :noquery t :stderr err
                    :filter (lambda (_p s) (kiai-kernel--conn-input conn s))
                    :sentinel (lambda (p _e)
                                (unless (process-live-p p)
                                  (run-at-time 0.2 nil #'kiai-kernel--conn-closed conn))))
                 (error (delete-process err) (signal (car e) (cdr e))))))
    (setf (kiai-kernel--conn-process conn) proc
          (kiai-kernel--conn-stderr-process conn) err)
    conn))

(defun kiai-kernel--conn-input (conn s)
  (let ((buf (concat (kiai-kernel--conn-partial conn) s)) (start 0) nl)
    (while (setq nl (string-search "\n" buf start))
      (let ((line (substring buf start nl)))
        (setq start (1+ nl))
        (unless (string-blank-p line)
          (when-let* ((m (ignore-errors (kiai-json-read line))))
            (kiai-kernel--conn-message conn m)))))
    (setf (kiai-kernel--conn-partial conn) (substring buf start))))

(defun kiai-kernel--conn-message (conn m)
  (let ((id (plist-get m :id))
        (method (plist-get m :method))
        (handler (kiai-kernel--conn-handler conn)))
    (cond
     ((and method id)
      (funcall handler 'request method (plist-get m :params)
               (lambda (result &optional err)
                 (kiai-kernel--conn-send conn (if err (list :jsonrpc "2.0" :id id :error err)
                                                (list :jsonrpc "2.0" :id id :result result))))))
     (method (funcall handler 'notification method (plist-get m :params)))
     (id (when-let* ((cb (gethash id (kiai-kernel--conn-pending conn))))
           (remhash id (kiai-kernel--conn-pending conn))
           (funcall cb (plist-get m :result)
                    (when (plist-member m :error)
                      (let ((e (plist-get m :error)))
                        (or (and (stringp (plist-get e :message)) (plist-get e :message))
                            (format "%S" e))))))))))

(defun kiai-kernel--conn-send (conn msg)
  "Write MSG to the agent; return nil if it is gone."
  (let ((p (kiai-kernel--conn-process conn)))
    (and p (process-live-p p)
         (condition-case nil
             (progn (process-send-string p (concat (kiai-json-write msg) "\n")) t)
           (error nil)))))

(defun kiai-kernel--stderr-tail (conn n)
  (kiai-kernel--tail (string-trim (kiai-kernel--conn-stderr conn)) n))

(defun kiai-kernel--request (conn method params callback &optional timeout)
  "Send the request METHOD to CONN; call CALLBACK with (RESULT ERROR-STRING)."
  (if (kiai-kernel--conn-builtin conn)
      (if (equal (kiai-kernel--conn-builtin conn) "local")
          (kiai-local-request conn method params callback)
        (kiai-kernel--codex-request conn method params callback))
    (let* ((id (cl-incf (kiai-kernel--conn-next conn)))
           (pending (kiai-kernel--conn-pending conn))
           (timer (and timeout
                       (run-at-time timeout nil
                                    (lambda ()
                                      (when (gethash id pending)
                                        (remhash id pending)
                                        (funcall callback nil
                                                 (format "`%s` timed out after %ds. %s" method timeout
                                                         (kiai-kernel--stderr-tail conn 600)))))))))
      (puthash id (lambda (r e) (when timer (cancel-timer timer)) (funcall callback r e)) pending)
      (unless (kiai-kernel--conn-send conn (list :jsonrpc "2.0" :id id :method method :params params))
        (remhash id pending)
        (when timer (cancel-timer timer))
        (funcall callback nil (format "agent is not running. %s" (kiai-kernel--stderr-tail conn 800)))))))

(defun kiai-kernel--notify (conn method params)
  (if (kiai-kernel--conn-builtin conn)
      (if (equal (kiai-kernel--conn-builtin conn) "local")
          (kiai-local-notify conn method params)
        (kiai-kernel--codex-notify conn method params))
    (kiai-kernel--conn-send conn (list :jsonrpc "2.0" :method method :params params))))

(defun kiai-kernel--conn-kill (conn)
  "Stop the agent of CONN, with every process it started."
  (if (kiai-kernel--conn-builtin conn)
      (maphash (lambda (_ s) (when-let* ((p (plist-get s :process))) (delete-process p)))
               (kiai-kernel--conn-sessions conn))
    (when-let* ((p (kiai-kernel--conn-process conn)))
      (delete-process p))))

(defun kiai-kernel--conn-closed (conn)
  (let ((pending (kiai-kernel--conn-pending conn))
        (msg (format "agent exited. %s" (kiai-kernel--stderr-tail conn 800)))
        cbs)
    (maphash (lambda (_ cb) (push cb cbs)) pending)
    (clrhash pending)
    (dolist (cb cbs) (funcall cb nil msg))
    (when-let* ((e (kiai-kernel--conn-stderr-process conn))) (delete-process e))
    (funcall (kiai-kernel--conn-handler conn) 'closed (kiai-kernel--conn-stderr conn))))

(defun kiai-kernel--mcp-servers (id)
  "The MCP server every agent gets: kiai-mcp.el in a batch Emacs."
  (vector (list :name "kiai"
                :command (kiai-emacs-program)
                :args (vector "-Q" "--batch" "-L" (directory-file-name kiai-lisp-directory)
                              "-l" "kiai-mcp" "-f" "kiai-mcp-main")
                :env (vector (list :name "KIAI_SOCKET" :value kiai-kernel--socket)
                             (list :name "KIAI_TASK" :value id)))))

(defun kiai-kernel--open-agent (id spec dir)
  (let ((handler (lambda (kind &rest args) (kiai-kernel--on-agent id kind args))))
    (pcase (kiai-kernel--str spec :builtin)
      ("codex" (kiai-kernel--conn-make :builtin "codex" :handler handler :effort (kiai-kernel--effort id)))
      ("local" (kiai-local-attach (kiai-kernel--conn-make :builtin "local" :handler handler) id))
      (_
       (let* ((command (kiai-kernel--expand (kiai-kernel--str spec :command)))
              (program (or (kiai-kernel--which command) command))
              (env (append (cl-loop for (k v) on (plist-get spec :env) by #'cddr
                                    collect (cons (string-remove-prefix ":" (format "%s" k))
                                                  (kiai-kernel--expand (format "%s" v))))
                           (list (cons "KIAI_SOCKET" kiai-kernel--socket) (cons "KIAI_TASK" id)))))
         (kiai-kernel--spawn id program (mapcar #'kiai-kernel--expand (append (plist-get spec :args) nil))
                             env dir handler))))))

(defun kiai-kernel--connect (id callback)
  "Open an agent session for task ID unless one is open.
Call CALLBACK with nil, or with the error."
  (let* ((tk (kiai-kernel--task id))
         (spec (and tk (kiai-kernel--agent-spec (plist-get tk :agent)))))
    (cond
     ((gethash id kiai-kernel--live) (funcall callback nil))
     ((null tk) (funcall callback "task gone"))
     ((null spec) (funcall callback (format "unknown agent %s" (plist-get tk :agent))))
     (t
      (let* ((wt (plist-get tk :worktree))
             (conn (condition-case e (kiai-kernel--open-agent id spec wt)
                     (error (funcall callback (error-message-string e)) nil)))
             (fail (lambda (err) (kiai-kernel--conn-kill conn) (funcall callback err))))
        (when conn
          (kiai-kernel--request
           conn "initialize"
           (list :protocolVersion 1
                 :clientCapabilities (list :fs (list :readTextFile :false :writeTextFile :false)
                                           :terminal :false)
                 :clientInfo (list :name "kiai" :title "kiAI" :version kiai-version))
           (lambda (_r err)
             (if err (funcall fail err)
               (kiai-kernel--request
                conn "session/new" (list :cwd wt :mcpServers (kiai-kernel--mcp-servers id))
                (lambda (r err)
                  (let ((session (plist-get r :sessionId)))
                    (cond
                     (err (funcall fail err))
                     ((not (stringp session)) (funcall fail "agent returned no sessionId"))
                     (t
                      (let ((ready (lambda (&rest _)
                                     (puthash id (kiai-kernel--live-make :conn conn :session session)
                                              kiai-kernel--live)
                                     (when-let* ((x (kiai-kernel--task id))) (plist-put x :session_id session))
                                     (funcall callback nil)))
                            (mode (kiai-kernel--str spec :mode)))
                        (if (string-empty-p mode) (funcall ready)
                          (kiai-kernel--request conn "session/set_mode"
                                                (list :sessionId session :modeId mode) ready 30)))))))
                180)))
           90)))))))

(defun kiai-kernel--on-agent (id kind args)
  (pcase kind
    ('notification
     (when (equal (car args) "session/update")
       (when-let* ((u (plist-get (cadr args) :update))) (kiai-kernel--on-update id u))))
    ('request
     (pcase-let ((`(,method ,params ,reply) args))
       (if (equal method "session/request_permission")
           (kiai-kernel--on-permission id params reply)
         (funcall reply nil (list :code -32601 :message (format "kiAI does not implement %s" method))))))
    ('closed
     (let ((l (gethash id kiai-kernel--live)))
       ;; The session is gone unless a newer one replaced it already.
       (when (and l (let ((c (kiai-kernel--live-conn l)))
                      (not (and (kiai-kernel--conn-process c) (process-live-p (kiai-kernel--conn-process c))))))
         (remhash id kiai-kernel--live)))
     (when (member (plist-get (kiai-kernel--task id) :status) kiai-kernel--active-states)
       (kiai-kernel--push-entry id "error" (kiai-t "The agent's process ended.  %s"
                                                   (kiai-kernel--tail (string-trim (car args)) 600)))))))

(defun kiai-kernel--emit-entry (id e)
  (kiai-kernel--emit (list :type "entry" :task id :entry e)))

(defun kiai-kernel--on-update (id u)
  (let ((kind (plist-get u :sessionUpdate))
        (tr (kiai-kernel--tr id)))
    (pcase kind
      ((or "agent_message_chunk" "agent_thought_chunk")
       (let ((text (kiai-kernel--content-text (plist-get u :content)))
             (k (if (equal kind "agent_message_chunk") "agent" "thought")))
         (unless (string-empty-p text)
           (let ((last (kiai-kernel--tr-last tr)))
             (if (and last (equal (plist-get last :kind) k))
                 (progn (plist-put last :text (concat (plist-get last :text) text))
                        (kiai-kernel--emit-entry id last))
               (let ((text (string-trim-left text "\n+")))
                 (unless (string-empty-p text) (kiai-kernel--push-entry id k text))))))))
      ("kiai_rethink"
       ;; kiAI's local agent: TEXT, which it sent last as its answer, was
       ;; thinking (a </think> came late).  Show it as THOUGHT instead.
       (let* ((sent (kiai-kernel--str u :text))
              (thought (kiai-kernel--str u :thought))
              (last (kiai-kernel--tr-last tr))
              (text (and last (equal (plist-get last :kind) "agent") (plist-get last :text)))
              (cut (and text (cl-find-if (lambda (x) (and (not (string-empty-p x)) (string-suffix-p x text)))
                                         (list sent (string-trim-left sent "\n+"))))))
         (when cut
           (let ((keep (string-trim-right (substring text 0 (- (length text) (length cut))))))
             (if (string-empty-p keep)
                 (progn (plist-put last :kind "thought") (plist-put last :text thought)
                        (kiai-kernel--emit-entry id last))
               (plist-put last :text keep)
               (kiai-kernel--emit-entry id last)
               (unless (string-empty-p thought) (kiai-kernel--push-entry id "thought" thought)))))))
      ((or "tool_call" "tool_call_update")
       (let* ((tool-id (kiai-kernel--str u :toolCallId))
              (title (kiai-kernel--str u :title))
              (status (kiai-kernel--str u :status))
              (tkind (kiai-kernel--str u :kind))
              (detail (mapconcat #'identity
                                 (cl-remove-if #'string-empty-p
                                               (mapcar #'kiai-kernel--content-text (append (plist-get u :content) nil)))
                                 "\n"))
              (l (gethash id kiai-kernel--live))
              (known (and l (gethash tool-id (kiai-kernel--live-tools l))))
              (idx (if (and known (< known (kiai-kernel--tr-n tr))) known
                     (let ((i (kiai-kernel--tr-n tr)))
                       (kiai-kernel--tr-push tr (list :i i :kind "tool" :text "" :ts (kiai-kernel--now)
                                                      :tool_id tool-id))
                       (when l (puthash tool-id i (kiai-kernel--live-tools l)))
                       i)))
              (e (kiai-kernel--tr-ref tr idx)))
         (unless (or (string-empty-p title)
                     (and (string-prefix-p "Preparing" title) (not (string-empty-p (plist-get e :text)))))
           (plist-put e :text title))
         (unless (string-empty-p status) (plist-put e :status status))
         (unless (string-empty-p tkind) (plist-put e :tool_kind tkind))
         (unless (string-empty-p detail) (plist-put e :detail (kiai-kernel--tail detail 1500)))
         (kiai-kernel--emit-entry id e)))
      ("plan"
       (let* ((text (mapconcat (lambda (e)
                                 (format "%s %s"
                                         (pcase (plist-get e :status)
                                           ("completed" "[x]") ("in_progress" "[~]") (_ "[ ]"))
                                         (kiai-kernel--str e :content)))
                               (append (plist-get u :entries) nil) "\n"))
              (l (gethash id kiai-kernel--live))
              (start (if l (kiai-kernel--live-turn-start l) 0))
              (found (cl-loop for i downfrom (1- (kiai-kernel--tr-n tr)) to start
                              for e = (kiai-kernel--tr-ref tr i)
                              when (equal (plist-get e :kind) "plan") return e)))
         (if found
             (progn (plist-put found :text text) (kiai-kernel--emit-entry id found))
           (kiai-kernel--push-entry id "plan" text))))
      ("usage_update"
       (let ((usage (list :used (plist-get u :used) :size (plist-get u :size))))
         (when (plist-get u :cost) (setq usage (plist-put usage :cost (plist-get u :cost))))
         (when-let* ((tk (kiai-kernel--task id))) (plist-put tk :usage usage))
         (kiai-kernel--emit (list :type "usage" :task id :usage usage)))))))

(defun kiai-kernel--on-permission (id params reply)
  (let* ((tk (kiai-kernel--task id))
         (policy (kiai-kernel--str (and tk (kiai-kernel--agent-spec (plist-get tk :agent))) :permissions))
         (options (or (plist-get params :options) []))
         (title (let ((s (plist-get (plist-get params :toolCall) :title))) (if (stringp s) s (kiai-t "Permission"))))
         (raw (plist-get (plist-get params :toolCall) :rawInput))
         (detail (if raw (kiai-kernel--head (or (ignore-errors (kiai-json-write raw)) (format "%S" raw)) 600) ""))
         (auto (and (equal policy "allow")
                    (or (seq-find (lambda (o) (equal (plist-get o :kind) "allow_once")) options)
                        (and (> (length options) 0) (aref options 0))))))
    (if auto
        (progn (funcall reply (list :outcome (list :outcome "selected" :optionId (plist-get auto :optionId))))
               (kiai-kernel--push-entry id "system" (kiai-t "Allowed automatically: %s" title)))
      (let ((p (kiai-kernel--perm-make :id (kiai-kernel--short-id "p") :task id :title title :detail detail
                                       :options options :reply reply :created (kiai-kernel--now))))
        (setq kiai-kernel--perms (append kiai-kernel--perms (list p)))
        (when tk (plist-put tk :status "needs_you"))
        (kiai-kernel--task-changed id)
        (kiai-kernel--emit (list :type "permission" :permission (kiai-kernel--perm-view p)))
        (kiai-kernel--emit (list :type "permissions" :permissions (kiai-kernel--perms-view)))
        (kiai-kernel--fire-hook "permission.requested" (list :permission (kiai-kernel--perm-view p)))))))

(defun kiai-kernel-respond-permission (pid option-id)
  (let ((p (or (cl-find pid kiai-kernel--perms :key #'kiai-kernel--perm-id :test #'equal)
               (error "no permission request %s" pid))))
    (setq kiai-kernel--perms (delq p kiai-kernel--perms))
    (funcall (kiai-kernel--perm-reply p)
             (if (equal option-id "cancel")
                 (list :outcome (list :outcome "cancelled"))
               (list :outcome (list :outcome "selected" :optionId option-id))))
    (let* ((task (kiai-kernel--perm-task p))
           (o (seq-find (lambda (o) (equal (plist-get o :optionId) option-id)) (kiai-kernel--perm-options p)))
           (name (or (and o (stringp (plist-get o :name)) (plist-get o :name)) option-id)))
      (kiai-kernel--push-entry task "system" (format "%s → %s" (kiai-kernel--perm-title p) name))
      (unless (cl-some (lambda (x) (equal (kiai-kernel--perm-task x) task)) kiai-kernel--perms)
        (when-let* ((tk (kiai-kernel--task task)))
          (when (equal (plist-get tk :status) "needs_you") (plist-put tk :status "running"))))
      (kiai-kernel--task-changed task)
      (kiai-kernel--emit (list :type "permissions" :permissions (kiai-kernel--perms-view))))))

;;;; Codex, through `codex exec --json'

;; Codex joins like any other agent: the kernel answers the ACP requests
;; itself and turns the events of `codex exec --json' (then `codex exec
;; resume') into session updates.  It uses the Codex the user is logged in
;; to, with their own config and model.

(defun kiai-kernel--codex-request (conn method params callback)
  (let ((answer (lambda (r &optional e) (run-at-time 0 nil callback r e))))
    (pcase method
      ("initialize" (funcall answer (list :protocolVersion 1 :agentInfo (list :name "kiai-codex"))))
      ("session/new"
       (let ((sid (kiai-kernel--short-id "cx-")))
         (puthash sid (list :cwd (kiai-kernel--str params :cwd) :mcp (plist-get params :mcpServers)
                            :thread nil :process nil :cancelled nil)
                  (kiai-kernel--conn-sessions conn))
         (funcall answer (list :sessionId sid))))
      ("session/prompt" (kiai-kernel--codex-prompt conn params callback))
      (_ (funcall answer (list :ok t))))))

(defun kiai-kernel--codex-notify (conn method params)
  (when (equal method "session/cancel")
    (when-let* ((s (gethash (plist-get params :sessionId) (kiai-kernel--conn-sessions conn))))
      (plist-put s :cancelled t)
      (when-let* ((p (plist-get s :process)))
        (when (process-live-p p) (signal-process p 'SIGTERM))))))

(defun kiai-kernel--codex-overrides (mcp)
  "`-c' settings that hand the session's MCP servers to Codex."
  (let (out)
    (seq-doseq (s mcp)
      (let ((key (replace-regexp-in-string "-" "_" (kiai-slug (kiai-kernel--str s :name)))))
        (push (format "mcp_servers.%s.command=%s" key (kiai-json-string (kiai-kernel--str s :command))) out)
        (push (format "mcp_servers.%s.args=[%s]" key
                      (mapconcat #'kiai-json-string (append (plist-get s :args) nil) ", "))
              out)
        (push (format "mcp_servers.%s.env={ %s }" key
                      (mapconcat (lambda (e) (format "%s = %s" (plist-get e :name) (kiai-json-string (plist-get e :value))))
                                 (append (plist-get s :env) nil) ", "))
              out)
        ;; kiAI's own tools only touch project memory and the task board.
        (push (format "mcp_servers.%s.default_tools_approval_mode=\"approve\"" key) out)))
    (nreverse out)))

(defconst kiai-kernel-effort-defaults '(:verifier "medium")
  "The reasoning effort of a role when :effort in the config names none.
A check runs at medium, whatever the agent's own setting is.  Measured
on 7 real issues, three runs each way (scripts/bench-real): with checks
at Codex's highest effort the last merge came after 34 to 77 minutes
and the checks took 2.3 to 3.1 M tokens; at medium, after 13 to 30
minutes and 0.8 to 1.2 M; the hidden tests passed 21 of 21 either way.")

(defun kiai-kernel--effort (id)
  "The reasoning effort for task ID, by its role: :effort (ROLE LEVEL ...).
A role the config does not name has that of
`kiai-kernel-effort-defaults', if any.  Nil when there is none, or the
config gives the role an empty level: then the agent's own setting
stands.  Codex takes it as `model_reasoning_effort'."
  (let* ((tk (kiai-kernel--task id))
         (key (and tk (kiai-kernel--key (or (plist-get tk :role) ""))))
         (set (plist-get kiai-kernel--config :effort))
         (e (cond ((null key) nil)
                  ((plist-member set key) (plist-get set key))
                  (t (plist-get kiai-kernel-effort-defaults key)))))
    (and (stringp e) (not (string-empty-p e)) e)))

(defun kiai-kernel--codex-args (s cwd effort)
  "The arguments of `codex exec' for session S in CWD, at EFFORT if non-nil."
  (append (list "exec" "--json" "--skip-git-repo-check" "-s" "workspace-write" "-C" cwd)
          (mapcan (lambda (o) (list "-c" o))
                  (append (kiai-kernel--codex-overrides (plist-get s :mcp))
                          (and effort (list (format "model_reasoning_effort=%s" (kiai-json-string effort))))))
          (and (plist-get s :thread) (list "resume" (plist-get s :thread)))
          (list "-")))

(defun kiai-kernel--codex-prompt (conn params callback)
  (let* ((sid (kiai-kernel--str params :sessionId))
         (s (gethash sid (kiai-kernel--conn-sessions conn)))
         (cli (kiai-kernel--codex-cli))
         (update (lambda (u) (funcall (kiai-kernel--conn-handler conn) 'notification "session/update"
                                      (list :sessionId sid :update u)))))
    (cond
     ((null s) (run-at-time 0 nil callback nil (format "unknown session %s" sid)))
     ((null cli) (run-at-time 0 nil callback nil "Codex CLI not found (install it or set KIAI_CODEX)"))
     (t
      (let* ((cwd (plist-get s :cwd))
             (text (mapconcat #'kiai-kernel--content-text (append (plist-get params :prompt) nil) "\n\n"))
             (args (kiai-kernel--codex-args s cwd (kiai-kernel--conn-effort conn)))
             (default-directory (file-name-as-directory cwd))
             (partial "") (stderr "") (usage nil) (failure nil) (said nil)
             (tool (lambda (ty iid fields)
                     (funcall update (append (list :sessionUpdate (if (equal ty "item.started") "tool_call" "tool_call_update")
                                                   :toolCallId iid)
                                             fields))))
             (on-event
              (lambda (ev)
                (let ((ty (plist-get ev :type)))
                  (pcase ty
                    ("thread.started" (when (stringp (plist-get ev :thread_id)) (plist-put s :thread (plist-get ev :thread_id))))
                    ((or "item.started" "item.updated" "item.completed")
                     (let* ((item (plist-get ev :item))
                            (iid (kiai-kernel--str item :id))
                            (done (equal ty "item.completed")))
                       (pcase (plist-get item :type)
                         ("agent_message"
                          (when done
                            (let ((tx (kiai-kernel--str item :text)))
                              (funcall update (list :sessionUpdate "agent_message_chunk"
                                                    :content (list :type "text" :text (if said (concat "\n\n" tx) tx))))
                              (setq said t))))
                         ("reasoning"
                          (when done
                            (funcall update (list :sessionUpdate "agent_thought_chunk"
                                                  :content (list :type "text" :text (concat (kiai-kernel--str item :text) "\n"))))))
                         ("command_execution"
                          (let* ((cmd (kiai-kernel--str item :command))
                                 (cmd (or (cl-some (lambda (p) (and (string-prefix-p p cmd) (substring cmd (length p))))
                                                   '("/bin/zsh -lc " "/bin/bash -lc "))
                                          cmd))
                                 (cmd (if (and (> (length cmd) 1)
                                               (memq (aref cmd 0) '(?\" ?'))
                                               (eq (aref cmd (1- (length cmd))) (aref cmd 0)))
                                          (substring cmd 1 -1) cmd))
                                 (status (cond ((not done) "in_progress")
                                               ((eql (plist-get item :exit_code) 0) "completed")
                                               (t "failed")))
                                 (out (kiai-kernel--str item :aggregated_output)))
                            (funcall tool ty iid
                                     (append (list :title cmd :kind "execute" :status status)
                                             (and done (not (string-empty-p out))
                                                  (list :content (vector (list :type "content"
                                                                               :content (list :type "text" :text (kiai-kernel--tail out 1500))))))))))
                         ("file_change"
                          (funcall tool ty iid
                                   (list :title (mapconcat (lambda (c)
                                                             (format "%s %s"
                                                                     (let ((k (kiai-kernel--str c :kind))) (if (string-empty-p k) "edit" k))
                                                                     (string-remove-prefix (concat cwd "/") (kiai-kernel--str c :path))))
                                                           (append (plist-get item :changes) nil) ", ")
                                         :kind "edit" :status (if done "completed" "in_progress"))))
                         ("mcp_tool_call"
                          (funcall tool ty iid
                                   (list :title (format "%s.%s"
                                                        (or (plist-get item :server) "mcp") (or (plist-get item :tool) "tool"))
                                         :kind "other"
                                         :status (cond ((not done) "in_progress")
                                                       ((equal (plist-get item :status) "failed") "failed")
                                                       (t "completed")))))
                         ("web_search"
                          (funcall tool ty iid (list :title (format "search: %s" (kiai-kernel--str item :query))
                                                     :kind "fetch" :status (if done "completed" "in_progress"))))
                         ("todo_list"
                          (funcall update
                                   (list :sessionUpdate "plan"
                                         :entries (vconcat (mapcar (lambda (x) (list :content (kiai-kernel--str x :text)
                                                                                     :priority "medium"
                                                                                     :status (if (plist-get x :completed) "completed" "pending")))
                                                                   (append (plist-get item :items) nil))))))
                         ("error"
                          (funcall update (list :sessionUpdate "agent_message_chunk"
                                                :content (list :type "text"
                                                               :text (format "\n\n(error: %s)" (or (plist-get item :message) "error")))))))))
                    ("turn.completed" (setq usage (plist-get ev :usage)))
                    ("turn.failed" (setq failure (or (plist-get (plist-get ev :error) :message) "turn failed")))
                    ("error" (setq failure (or (plist-get ev :message) "error")))))))
             (err (make-pipe-process :name "kiai-codex-stderr" :noquery t :coding 'utf-8-unix
                                     :filter (lambda (_p x)
                                               (setq stderr (concat stderr x))
                                               (when (> (length stderr) 4000) (setq stderr (substring stderr -2000))))
                                     :sentinel #'ignore))
             (proc
              (condition-case e
                  (make-process
                   :name "kiai-codex" :command (cons cli args) :connection-type 'pipe
                   :coding 'utf-8-unix :noquery t :stderr err
                   :filter (lambda (_p x)
                             (setq partial (concat partial x))
                             (let ((start 0) nl)
                               (while (setq nl (string-search "\n" partial start))
                                 (let ((line (substring partial start nl)))
                                   (setq start (1+ nl))
                                   (when-let* ((ev (ignore-errors (kiai-json-read line))))
                                     (funcall on-event ev))))
                               (setq partial (substring partial start))))
                   :sentinel
                   (lambda (p _e)
                     (unless (process-live-p p)
                       (run-at-time
                        0.2 nil
                        (lambda ()
                          (delete-process err)
                          (let ((cancelled (plist-get s :cancelled)))
                            (plist-put s :process nil)
                            (cond
                             (cancelled (funcall callback (list :stopReason "cancelled") nil))
                             (failure (funcall callback nil (format "Codex: %s" failure)))
                             ((not (eq 0 (process-exit-status p)))
                              (funcall callback nil (format "Codex exited with %s: %s" (process-exit-status p)
                                                            (kiai-kernel--tail (string-trim stderr) 800))))
                             (t
                              (let ((in (kiai-kernel--num usage :input_tokens))
                                    (out (kiai-kernel--num usage :output_tokens)))
                                (funcall callback (list :stopReason "end_turn"
                                                        :usage (list :totalTokens (+ in out)
                                                                     :inputTokens in :outputTokens out))
                                         nil))))))))))
                (error (delete-process err)
                       (run-at-time 0 nil callback nil (error-message-string e))
                       nil))))
        (when proc
          (plist-put s :process proc)
          (plist-put s :cancelled nil)
          (kiai-kernel--send-all proc text)))))))

;;;; Plans and comparisons

(defun kiai-kernel-create-plan (goal template)
  (when (string-blank-p goal) (error "goal is required"))
  (let* ((gid (kiai-kernel--short-id "p"))
         (short (kiai-kernel--head (kiai-kernel--first-line goal) 40))
         (steps (pcase template
                  ("lead" `(("lead" "Lead" ,(format "Goal: %s\n\nPlan the work and delegate it to the other agents with task_create." goal))))
                  ((or "research" "research-design-implement-review")
                   `(("researcher" "Research" ,(format "Research what we need to know to achieve this goal: %s" goal))
                     ("architect" "Design" ,(format "Design how to achieve this goal: %s" goal))
                     ("implementer" "Implement" ,(format "Implement this goal following the design: %s" goal))
                     ("reviewer" "Review" ,(format "Review the implementation of: %s" goal))))
                  (_ `(("architect" "Design" ,(format "Design how to achieve this goal: %s" goal))
                       ("implementer" "Implement" ,(format "Implement this goal following the design: %s" goal))
                       ("reviewer" "Review" ,(format "Review the implementation of: %s" goal))))))
         out)
    (pcase-dolist (`(,role ,label ,prompt) steps)
      (push (kiai-kernel-create-task :title (format "%s: %s" (kiai-t label) short) :prompt prompt :role role
                                     :depends_on (if out (vector (plist-get (car out) :id)) [])
                                     :group gid :start t)
            out))
    (vconcat (nreverse out))))

(defun kiai-kernel-create-compare (prompt title agents test)
  (when (< (length agents) 2) (error "%s" (kiai-t "Comparing needs at least two agents")))
  (let* ((cid (kiai-kernel--short-id "c"))
         (title (if (string-blank-p title) (kiai-kernel--head (kiai-kernel--first-line prompt) 50) title))
         (ids (mapcar (lambda (a)
                        (plist-get (kiai-kernel-create-task :title (kiai-t "Compare %s: %s" a title) :prompt prompt
                                                            :role "implementer" :agent a :group cid :start t)
                                   :id))
                      agents))
         (c (list :id cid :title title :prompt prompt :agents (vconcat agents) :tasks (vconcat ids)
                  :test (or test (kiai-kernel--str kiai-kernel--config :test))
                  :status "running" :results [] :created (kiai-kernel--now) :memory_id "")))
    (setq kiai-kernel--compares (append kiai-kernel--compares (list c)))
    (kiai-kernel--save-tasks)
    (kiai-kernel--emit (list :type "compare" :compare c))
    c))

(defun kiai-kernel--check-compares (task-id)
  (dolist (c kiai-kernel--compares)
    (when (and (equal (plist-get c :status) "running")
               (seq-contains-p (plist-get c :tasks) task-id)
               (seq-every-p (lambda (id) (let ((tk (kiai-kernel--task id)))
                                           (or (null tk) (member (plist-get tk :status) kiai-kernel--finished-states))))
                            (plist-get c :tasks)))
      (plist-put c :status "testing")
      (kiai-kernel--emit (list :type "compare" :compare c))
      (kiai-kernel--evaluate-compare c (lambda (results) (kiai-kernel--finish-compare (plist-get c :id) results))))))

(defun kiai-kernel--evaluate-compare (c done)
  "Collect each task's numbers and run the test command in its worktree."
  (let* ((tasks (delq nil (mapcar #'kiai-kernel--task (append (plist-get c :tasks) nil))))
         (results (make-vector (length tasks) nil))
         (left (length tasks))
         (test (kiai-kernel--str c :test))
         (one-done (lambda () (when (= (cl-decf left) 0) (funcall done results)))))
    (if (null tasks) (funcall done [])
      (cl-loop
       for tk in tasks for i from 0
       do (let* ((ds (plist-get tk :diffstat))
                 (r (list :agent (plist-get tk :agent) :task (plist-get tk :id) :status (plist-get tk :status)
                          :elapsed (kiai-kernel--round1 (kiai-kernel--num tk :elapsed))
                          :turns (plist-get tk :turns) :tokens (plist-get tk :tokens)
                          :files (kiai-kernel--num ds :files) :insertions (kiai-kernel--num ds :insertions)
                          :deletions (kiai-kernel--num ds :deletions) :branch (plist-get tk :branch)
                          :summary (kiai-kernel--head (plist-get tk :summary) 600)))
                 (wt (plist-get tk :worktree)))
            (if (or (string-blank-p test) (not (file-directory-p wt)))
                (progn (aset results i r) (funcall one-done))
              (let ((t0 (float-time))
                    (buf (generate-new-buffer " *kiai-test*"))
                    (default-directory (file-name-as-directory wt))
                    (i i) (r r))
                (make-process
                 :name "kiai-test" :buffer buf :command (kiai-shell-args test t)
                 :connection-type 'pipe :noquery t
                 :sentinel (lambda (p _e)
                             (unless (process-live-p p)
                               (let ((code (process-exit-status p))
                                     (out (with-current-buffer buf (buffer-string))))
                                 (kill-buffer buf)
                                 (aset results i
                                       (append r (list :test (list :passed (if (eq code 0) t :false) :code code
                                                                   :seconds (kiai-kernel--round1 (- (float-time) t0))
                                                                   :tail (kiai-kernel--tail out 1500)))))
                                 (funcall one-done))))))))))))

(defun kiai-kernel--finish-compare (cid results)
  (when-let* ((c (cl-find cid kiai-kernel--compares :key (lambda (x) (plist-get x :id)) :test #'equal)))
    (plist-put c :results results)
    (plist-put c :status "done")
    ;; Recorded as an experiment, so the comparison becomes project knowledge.
    (let ((body (format "## Prompt\n%s\n\n## Results\n\n| agent | status | time (s) | files | +/- | test |\n|---|---|---|---|---|---|\n"
                        (plist-get c :prompt))))
      (seq-doseq (r results)
        (let ((test (plist-get r :test)))
          (setq body (concat body (format "| %s | %s | %s | %s | +%s −%s | %s |\n"
                                          (plist-get r :agent) (plist-get r :status) (plist-get r :elapsed)
                                          (plist-get r :files) (plist-get r :insertions) (plist-get r :deletions)
                                          (if test (format "%s (%ss)" (if (eq (plist-get test :passed) t) "pass" "fail")
                                                           (plist-get test :seconds))
                                            "—"))))))
      (unless (string-empty-p (plist-get c :test))
        (setq body (concat body (format "\nTest command: `%s`\n" (plist-get c :test)))))
      (setq body (concat body "\nBranches: "
                         (mapconcat (lambda (r) (format "`%s`" (plist-get r :branch))) results ", ")))
      (condition-case nil
          (let ((rec (kiai-kernel-memory-add-record
                      (list :kind "experiment" :title (kiai-t "Compare: %s" (plist-get c :title))
                            :body body :tags ["compare"] :author "kiai"))))
            (plist-put c :memory_id (plist-get rec :id))
            (kiai-kernel--emit (list :type "memory" :record (kiai-kernel--record-summary rec))))
        (error nil)))
    (kiai-kernel--save-tasks)
    (kiai-kernel--emit (list :type "compare" :compare c))
    (kiai-kernel--fire-hook "compare.done" (list :compare c))))

(defun kiai-kernel-adopt (id)
  (let ((tk (or (kiai-kernel--task id) (error "no task %s" id))))
    (when (string-empty-p (plist-get tk :branch)) (error "%s" (kiai-t "This task has no branch yet")))
    (when (member (plist-get tk :status) kiai-kernel--active-states) (error "%s" (kiai-t "A task that is still working cannot be adopted")))
    (let* ((msg (format "%s\n\nkiAI task %s by %s (%s), branch %s" (plist-get tk :title) id
                        (kiai-kernel--agent-label (plist-get tk :agent)) (plist-get tk :role) (plist-get tk :branch)))
           (h (kiai-kernel--git-adopt kiai-kernel-root (plist-get tk :branch) msg))
           (branch (kiai-kernel-git-branch kiai-kernel-root)))
      (kiai-kernel--update id :note (kiai-t "Adopted into %s (%s)" branch (substring h 0 (min 8 (length h)))))
      (kiai-kernel--notice "info" (kiai-t "Adopted “%s” into %s" (plist-get tk :title) branch))
      h)))

(defun kiai-kernel-memory-add (new)
  (let ((s (kiai-kernel--record-summary (kiai-kernel-memory-add-record new))))
    (kiai-kernel--emit (list :type "memory" :record s))
    (kiai-kernel--fire-hook "memory.added" (list :record s))
    s))

(defun kiai-kernel-memory-update (id status title append author)
  (let ((s (kiai-kernel--record-summary (kiai-kernel-memory-update-record id status title append author))))
    (kiai-kernel--emit (list :type "memory" :record s))
    s))

(defun kiai-kernel--author-for (task)
  (let ((tk (kiai-kernel--task task)))
    (cond (tk (format "%s (task %s)" (plist-get tk :agent) task))
          ((string-empty-p task) "human")
          (t task))))

;;;; The tools agents get through MCP

(defun kiai-kernel--task-line (tk)
  (let ((deps (append (plist-get tk :depends_on) nil)))
    (format "- %s [%s] %s — %s / %s%s" (plist-get tk :id) (plist-get tk :status) (plist-get tk :title)
            (plist-get tk :agent) (plist-get tk :role)
            (if deps (concat " after " (string-join deps ",")) ""))))

(defconst kiai-kernel-checker-roles '("verifier" "judge" "picker" "pr-reviewer" "resolver")
  "Roles that look at work and change nothing: no files and no records.")

(defconst kiai-kernel-recording-tools '("memory_add" "memory_update" "task_create" "claim" "notify_human")
  "The tools that record or start something, which a check does not use.")

(defun kiai-kernel-checker-p (task)
  "Non-nil if TASK (an id) is a check or a judgment of other work."
  (member (plist-get (kiai-kernel--task task) :role) kiai-kernel-checker-roles))

(defun kiai-kernel--call-tool (task tool a)
  "Run the MCP TOOL for TASK with arguments A; return (:text TEXT)."
  (let ((author (kiai-kernel--author-for task))
        (arg (lambda (k) (kiai-kernel--str a k))))
    (list
     :text
     (pcase tool
       ((guard (and (member tool kiai-kernel-recording-tools) (kiai-kernel-checker-p task)))
        ;; Whatever agent runs a check: what it found is in its answer, and
        ;; kiAI records it from there.
        "Not run: a check records nothing; kiAI records the problems from your answer. Finish the check and give your verdict.")
       ("project_brief"
        (format "# Claimed now (do not duplicate)\n%s\n\n# Project memory\n%s\n\n# Task board (newest first)\n%s\n\nYou are task %s.%s"
                (kiai-team-claims-text)
                (kiai-kernel-memory-brief (kiai-kernel-checker-p task))
                (mapconcat #'kiai-kernel--task-line (seq-take (reverse kiai-kernel--tasks) 30) "\n")
                (if (string-empty-p task) "(none)" task)
                (if (kiai-brain-allowed-p task)
                    "\n\n# The human's notes\nThe human's own notes are open to you, read only: search them with brain_search, then read one with brain_read."
                  "")))
       ("brain_search"
        (if (kiai-brain-allowed-p task)
            (kiai-brain-search-text (funcall arg :query)
                                    (let ((l (plist-get a :limit))) (and (natnump l) (> l 0) (min l 20))))
          kiai-brain-refusal))
       ("brain_read"
        (if (kiai-brain-allowed-p task) (kiai-brain-read-text (funcall arg :note)) kiai-brain-refusal))
       ("memory_search"
        (let ((hits (kiai-kernel-memory-search (funcall arg :query) (funcall arg :kind)
                                               (let ((l (plist-get a :limit))) (if (natnump l) l 8)))))
          (cond
           ((null hits)
            (if (= (hash-table-count kiai-kernel--memory) 0)
                "The project memory is empty: there is nothing to search yet. Do not search it again in this task; record what you decide with memory_add."
              (format "No matching records (the memory has %d; project_brief lists the open ones)."
                      (hash-table-count kiai-kernel--memory))))
           (t
            (mapconcat (lambda (h)
                         (let ((r (cdr h)))
                           (format "[%s] (%s, %s) %s\n  %s" (plist-get r :id) (plist-get r :kind) (plist-get r :status)
                                   (plist-get r :title)
                                   (replace-regexp-in-string "\n" "\n  " (kiai-kernel--head (string-trim (plist-get r :body)) 400)))))
                       hits "\n\n")))))
       ("memory_get"
        (let* ((id (funcall arg :id))
               (r (or (gethash id kiai-kernel--memory) (error "no record %s" id))))
          (format "[%s] %s (%s, %s)\ntags: %s\nauthor: %s · %s\n\n%s" id (plist-get r :title) (plist-get r :kind)
                  (plist-get r :status) (string-join (append (plist-get r :tags) nil) ", ")
                  (plist-get r :author) (plist-get r :created) (plist-get r :body))))
       ;; Lessons are handed to the next agents as rules: an agent does
       ;; not write them, or change them.
       ((guard (or (and (equal tool "memory_add")
                        (equal (downcase (string-trim (funcall arg :kind))) "lesson"))
                   (and (equal tool "memory_update")
                        (equal (plist-get (gethash (funcall arg :id) kiai-kernel--memory) :kind) "lesson"))))
        kiai-lesson-refusal)
       ("memory_add"
        (let ((r (kiai-kernel-memory-add (plist-put (copy-sequence a) :author author))))
          (format "Recorded %s (%s): %s" (plist-get r :id) (plist-get r :kind) (plist-get r :title))))
       ("memory_update"
        (let ((r (kiai-kernel-memory-update (funcall arg :id) (funcall arg :status) nil (funcall arg :append) author)))
          (format "Updated %s → %s" (plist-get r :id) (plist-get r :status))))
       ("task_list"
        (if (null kiai-kernel--tasks) "No tasks."
          (mapconcat #'kiai-kernel--task-line kiai-kernel--tasks "\n")))
       ("task_get"
        (let* ((id (funcall arg :id))
               (tk (or (kiai-kernel--task id) (error "no task %s" id)))
               (ds (plist-get tk :diffstat)))
          (format "%s [%s] %s\nagent: %s / role: %s\nbranch: %s (base %s)\n%s\n\nFinal report:\n%s"
                  id (plist-get tk :status) (plist-get tk :title) (plist-get tk :agent) (plist-get tk :role)
                  (plist-get tk :branch) (plist-get tk :base)
                  (if (and (kiai-kernel-checker-p id) (not (string-empty-p (plist-get tk :parent))))
                      ;; Its own diffstat is empty, which says nothing of the work.
                      (format "checks the work of task %s, and changes nothing itself: the work is the diff from base %s"
                              (plist-get tk :parent) (plist-get tk :base))
                    (format "changed files (%s, +%s −%s): %s"
                            (kiai-kernel--num ds :files) (kiai-kernel--num ds :insertions) (kiai-kernel--num ds :deletions)
                            (string-join (append (plist-get ds :paths) nil) ", ")))
                  (if (string-empty-p (plist-get tk :summary)) "(none yet)" (plist-get tk :summary)))))
       ("task_create"
        (let ((made (cl-count-if (lambda (x) (and (not (string-empty-p task)) (equal (plist-get x :parent) task)))
                                 kiai-kernel--tasks))
              (parent (kiai-kernel--task task)))
          (when (>= made 12)
            (error "this task already created %d tasks; ask the human before creating more" made))
          (let ((tk (kiai-kernel-create-task
                     :title (funcall arg :title) :prompt (funcall arg :prompt) :role (funcall arg :role)
                     :agent (funcall arg :agent) :depends_on (plist-get a :depends_on) :parent task
                     :group (cond ((not (string-empty-p (funcall arg :group))) (funcall arg :group))
                                  ((null parent) "")
                                  ((string-empty-p (plist-get parent :group)) (plist-get parent :id))
                                  (t (plist-get parent :group)))
                     :start t)))
            (format "Created %s \"%s\" for %s (%s). It starts when its dependencies are done."
                    (plist-get tk :id) (plist-get tk :title) (plist-get tk :agent) (plist-get tk :role)))))
       ("extension_list"
        (let ((l (kiai-kernel--ext-list)))
          (if (= (length l) 0) "No extensions yet (.kiai/ext/*.el)." (kiai-json-write l))))
       ("extension_write"
        (let ((r (kiai-kernel--ext-write (funcall arg :name) (funcall arg :source) author)))
          (format "Wrote %s. The human's Emacs is showing it for review; it is not loaded until they accept."
                  (plist-get r :path))))
       ("notify_human"
        (kiai-kernel--notice "agent" (format "%s: %s" author (funcall arg :message)))
        "Shown to the human.")
       ("claim"
        (let ((c (kiai-team-claim (or (plist-get (kiai-kernel--task task) :agent) author)
                                  (funcall arg :what) task)))
          (format "Claimed as %s: %s. It ends with your task; `release` it sooner if you drop it."
                  (plist-get c :id) (plist-get c :what))))
       ("release"
        (kiai-team-release (funcall arg :id))
        (format "Released %s." (funcall arg :id)))
       (_ (error "unknown tool %s" tool))))))

;;;; The socket

(defun kiai-kernel--need (p key)
  (let ((v (kiai-kernel--str p key)))
    (if (string-empty-p v) (error "`%s' is required" (substring (symbol-name key) 1)) v)))

(defun kiai-kernel--opt (p key)
  (let ((v (plist-get p key))) (and (stringp v) v)))

(defun kiai-kernel--dispatch (method p)
  "Answer the request METHOD with params P (a plist)."
  (pcase method
    ((or "hello" "state") (kiai-kernel--snapshot))
    ("shutdown"
     (ignore-errors (kiai-local-kernel-ending kiai-kernel--socket))
     (run-at-time 0.2 nil #'kill-emacs 0)
     (list :ok t))
    ("task.create"
     (apply #'kiai-kernel-create-task
            (append (list :title (kiai-kernel--str p :title) :prompt (kiai-kernel--str p :prompt)
                          :role (kiai-kernel--str p :role) :agent (kiai-kernel--str p :agent)
                          :depends_on (plist-get p :depends_on) :group (kiai-kernel--str p :group)
                          :parent (kiai-kernel--str p :parent))
                    (when (plist-member p :start) (list :start (plist-get p :start))))))
    ("task.start" (kiai-kernel-start-task (kiai-kernel--need p :id)) (list :ok t))
    ("task.send" (kiai-kernel-send (kiai-kernel--need p :id) (kiai-kernel--need p :text)) (list :ok t))
    ("task.cancel" (kiai-kernel-cancel (kiai-kernel--need p :id)) (list :ok t))
    ("task.delete" (kiai-kernel-delete-task (kiai-kernel--need p :id)) (list :ok t))
    ("task.get"
     (let ((id (kiai-kernel--need p :id)))
       (or (kiai-kernel--task id) (error "no task %s" id))))
    ("task.transcript"
     (let ((tr (gethash (kiai-kernel--need p :id) kiai-kernel--transcripts)))
       (if tr (kiai-kernel--tr-vector tr) [])))
    ("task.diff"
     (let* ((id (kiai-kernel--need p :id))
            (tk (or (kiai-kernel--task id) (error "no task %s" id)))
            (wt (plist-get tk :worktree)))
       (if (or (string-empty-p wt) (not (file-directory-p wt)))
           (list :diff "" :stat (plist-get tk :diffstat))
         (list :diff (kiai-kernel--head (kiai-kernel--git-diff wt (plist-get tk :base)) 400000)
               :stat (kiai-kernel--git-diffstat wt (plist-get tk :base))))))
    ("task.adopt" (list :commit (kiai-kernel-adopt (kiai-kernel--need p :id))))
    ;; The exact prompt the agent receives, for transparency.
    ("task.prompt" (list :prompt (kiai-kernel--compose-prompt (kiai-kernel--need p :id))))
    ("permission.respond"
     (kiai-kernel-respond-permission (kiai-kernel--need p :id) (kiai-kernel--need p :option))
     (list :ok t))
    ("plan.create" (kiai-kernel-create-plan (kiai-kernel--need p :goal) (kiai-kernel--str p :template)))
    ("compare.create"
     (kiai-kernel-create-compare (kiai-kernel--need p :prompt) (kiai-kernel--str p :title)
                                 (kiai-kernel--strings (plist-get p :agents)) (kiai-kernel--opt p :test)))
    ("auto.start"
     (kiai-autopilot-start (kiai-kernel--need p :goal) :agent (kiai-kernel--str p :agent)
                           :merge (kiai-kernel--str p :merge) :rounds (plist-get p :rounds)))
    ("auto.issues"
     ;; With :only, those issues and no other (`kiai auto '#12,#15'').
     (apply #'kiai-autopilot-start-issues
            :agent (kiai-kernel--str p :agent) :merge (kiai-kernel--str p :merge)
            :rounds (plist-get p :rounds)
            (and (plist-get p :only) (list :only (kiai-kernel--strings (plist-get p :only))))))
    ("auto.list" (kiai-autopilot-runs))
    ;; The issues `kiai auto' reads: GitHub's, or the project memory's.
    ("issue.add" (kiai-autopilot-file-issue (kiai-kernel--need p :title) (kiai-kernel--str p :body)))
    ("issue.list" (kiai-autopilot-issue-list))
    ("stats" (kiai-stats-all))
    ("journal.write" (kiai-journal-write (eq (plist-get p :dry) t)))
    ("journal.list" (kiai-journal-list))
    ;; Lessons: `all' makes it one of the person's own, for every project.
    ("lesson.add" (kiai-lesson-teach (kiai-kernel--need p :text) (eq (plist-get p :all) t)))
    ("lesson.list" (kiai-lesson-list))
    ("lesson.drop" (kiai-lesson-drop (kiai-kernel--need p :id)))
    ("auto.stop" (kiai-autopilot-stop (kiai-kernel--need p :id)) (list :ok t))
    ("review.start" (kiai-review-start (kiai-kernel--num p :number) (kiai-kernel--str p :agent)))
    ("review.list" (kiai-review-list))
    ("brain.allowed" (list :allowed (if (kiai-brain-allowed-p (kiai-kernel--str p :task)) t :false)))
    ("brain.search" (kiai-brain-list (kiai-kernel--str p :query)
                                     (let ((l (plist-get p :limit))) (and (natnump l) (> l 0) l))))
    ("claims.list" (vconcat (kiai-team-claims)))
    ("claim.add" (kiai-team-claim (kiai-kernel--str p :who) (kiai-kernel--need p :what)))
    ("claim.release" (kiai-team-release (kiai-kernel--need p :id)) (list :ok t))
    ("memory.add"
     (if (equal (downcase (string-trim (kiai-kernel--str p :kind))) "lesson")
         ;; A lesson recorded as a record is taught like any other.
         (kiai-lesson-add (kiai-kernel--str p :title) (kiai-kernel--str p :author) (kiai-kernel--str p :body)
                          (plist-get p :tags))
       (kiai-kernel-memory-add (if (string-empty-p (kiai-kernel--str p :author)) (plist-put (copy-sequence p) :author "human") p))))
    ("memory.update"
     (kiai-kernel-memory-update (kiai-kernel--need p :id) (kiai-kernel--opt p :status) (kiai-kernel--opt p :title)
                                (kiai-kernel--opt p :append) (or (kiai-kernel--opt p :author) "human")))
    ("memory.list" (vconcat (mapcar #'kiai-kernel--record-summary (kiai-kernel-memory-list (kiai-kernel--opt p :kind)))))
    ("memory.search"
     (vconcat (mapcar (lambda (h) (append (kiai-kernel--record-summary (cdr h))
                                          (list :score (/ (fround (* (car h) 100)) 100.0))))
                      (kiai-kernel-memory-search (kiai-kernel--str p :query) (kiai-kernel--opt p :kind)
                                                 (let ((l (plist-get p :limit))) (if (natnump l) l 20))))))
    ("memory.get"
     (let* ((id (kiai-kernel--need p :id))
            (r (or (gethash id kiai-kernel--memory) (error "no record %s" id))))
       (append (kiai-kernel--record-summary r) (list :body (plist-get r :body) :path (plist-get r :path)))))
    ("memory.brief" (list :brief (kiai-kernel-memory-brief)))
    ("memory.reload"
     (kiai-kernel--memory-reload)
     (kiai-kernel--emit (list :type "memory.reloaded"))
     (list :ok t))
    ("ext.list" (list :extensions (kiai-kernel--ext-list) :dir (kiai-kernel--ext-dir)))
    ("ext.write" (kiai-kernel--ext-write (kiai-kernel--need p :name) (kiai-kernel--need p :source)
                                         (or (kiai-kernel--opt p :author) "human")))
    ;; Emacs reports what the human did with a proposal, so agents can see it.
    ("ext.loaded"
     (kiai-kernel--notice "info" (kiai-t (if (eq (plist-get p :loaded) t) "Extension %s was loaded" "Extension %s was not loaded")
                                         (kiai-kernel--str p :name)))
     (list :ok t))
    ("config.reload"
     (kiai-kernel-reload-config)
     (kiai-review-watch)
     (kiai-kernel--emit (list :type "resync"))
     (list :errors (vconcat kiai-kernel--config-errors)))
    ("mcp.tools"
     (let ((tk (kiai-kernel--task (kiai-kernel--str p :task))))
       (if (kiai-kernel--lean-p tk) (list :only (vconcat kiai-kernel-lean-tools)) (list :only :null))))
    ("mcp.call" (kiai-kernel--call-tool (kiai-kernel--str p :task) (kiai-kernel--need p :tool) (plist-get p :args)))
    (_ (error "unknown method `%s'" method))))

(defun kiai-kernel--reply (proc msg)
  (condition-case nil
      (process-send-string proc (concat (kiai-json-write msg) "\n"))
    (error nil)))

(defun kiai-kernel--client-line (proc line)
  (let ((msg (condition-case nil (kiai-json-read line) (error 'bad))))
    (if (eq msg 'bad)
        (kiai-kernel--reply proc (list :jsonrpc "2.0" :id :null :error (list :code -32700 :message "parse error")))
      (let ((id (plist-get msg :id))
            (method (kiai-kernel--str msg :method))
            (params (plist-get msg :params)))
        (if (equal method "subscribe")
            (progn (cl-pushnew proc kiai-kernel--subscribers)
                   (when id (kiai-kernel--reply proc (list :jsonrpc "2.0" :id id :result (kiai-kernel--snapshot)))))
          (let ((res (condition-case err (cons 'ok (kiai-kernel--dispatch method params))
                       (error (cons 'error (error-message-string err))))))
            (when id
              (kiai-kernel--reply proc (if (eq (car res) 'ok)
                                           (list :jsonrpc "2.0" :id id :result (or (cdr res) (list :ok t)))
                                         (list :jsonrpc "2.0" :id id
                                               :error (list :code -32000 :message (cdr res))))))))))))

(defun kiai-kernel--client-filter (proc s)
  (let ((buf (concat (or (process-get proc 'kiai-partial) "") s)) (start 0) nl)
    (while (setq nl (string-search "\n" buf start))
      (let ((line (substring buf start nl)))
        (setq start (1+ nl))
        (cond ((string-blank-p line))
              ((or (null kiai-kernel--secret) (process-get proc 'kiai-ok))
               (kiai-kernel--client-line proc line))
              (t (kiai-kernel--hello proc line)))))
    (when (process-live-p proc)
      (process-put proc 'kiai-partial (substring buf start)))))

(defun kiai-kernel--hello (proc line)
  "Let PROC in if LINE gives the secret; hang up on it otherwise.
On TCP, any program on this computer can connect: only one that could
read the socket file knows the secret."
  (let ((msg (ignore-errors (kiai-json-read line))))
    (if (and (equal (kiai-kernel--str msg :method) "hello")
             (equal (kiai-kernel--str (plist-get msg :params) :secret) kiai-kernel--secret))
        (process-put proc 'kiai-ok t)
      (delete-process proc))))

(defun kiai-kernel--client-sentinel (proc _event)
  (unless (process-live-p proc)
    (setq kiai-kernel--subscribers (delq proc kiai-kernel--subscribers))))

(defun kiai-kernel--listen ()
  (make-directory (file-name-directory kiai-kernel--socket) t)
  (when (kiai-socket-live-p kiai-kernel--socket)
    (error "a kernel is already running for %s" kiai-kernel-root))
  (when (file-exists-p kiai-kernel--socket) (delete-file kiai-kernel--socket))
  (let ((common (list :name "kiai-kernel" :server t :coding 'utf-8-unix :noquery t
                      :filter #'kiai-kernel--client-filter
                      :sentinel #'kiai-kernel--client-sentinel)))
    (if (kiai-unix-socket-fits-p kiai-kernel--socket)
        (setq kiai-kernel--server
              (apply #'make-network-process :family 'local :service kiai-kernel--socket common))
      ;; No Unix-domain sockets here, or a path too long for one: a port
      ;; that the system picks, on this computer only.  The socket file
      ;; says where, and the secret.
      (setq kiai-kernel--server
            (apply #'make-network-process :family 'ipv4 :host "127.0.0.1" :service t common)
            kiai-kernel--secret (kiai-tcp-secret))
      (kiai-write-private-file
       kiai-kernel--socket
       (format "kiai-tcp %d %s\n" (process-contact kiai-kernel--server :service) kiai-kernel--secret)))))

(defun kiai-kernel--cleanup ()
  "On exit: remove the socket and take the agents down too."
  (when (and kiai-kernel--server kiai-kernel--socket)
    (ignore-errors (delete-file kiai-kernel--socket)))
  (dolist (p (process-list))
    (ignore-errors (delete-process p))))

;;;; Going on after an error

(defun kiai-kernel--send-all (process text)
  "Send TEXT to PROCESS and close its input; non-nil when all of it went.
A long TEXT is sent in parts, and between them Emacs acts on what
arrives: a request to stop the task can delete PROCESS then, and the
rest of the sending signals an error.  That error is caught here.
PROCESS is deleted when it still runs, so its sentinel ends the turn."
  (condition-case nil
      (progn (process-send-string process text)
             (process-send-eof process)
             t)
    (error (when (process-live-p process) (delete-process process))
           nil)))

(defun kiai-kernel--command-error (data context _caller)
  "Write the error DATA, met in CONTEXT, to the log, and go on.
The kernel's value of `command-error-function'.  An Emacs that runs
with --batch ends at an error in a sentinel or in a filter of a
process, with nothing but that error's line in its log; the kernel
serves every task of the project and has to go on."
  (message "kiai: %s%s" (or context "") (error-message-string data)))

(defun kiai-kernel-serve (root)
  "Run the kernel of the project at ROOT until it is told to stop."
  (setq root (directory-file-name (file-truename (expand-file-name root))))
  (kiai-prefer-utf-8)
  (setq kiai-start-path (getenv "PATH"))
  (kiai-kernel--augment-path)
  (setq kiai-kernel-root root
        kiai-kernel--socket (kiai-socket-for root)
        kiai-kernel--run-dir (kiai-run-directory root))
  (make-directory (kiai-kernel--run-file "transcripts") t)
  (kiai-kernel--write-file (kiai-kernel--run-file "workspace") root)
  (kiai-kernel--scaffold root)
  (kiai-kernel-reload-config)
  (kiai-kernel--memory-reload)
  (kiai-kernel--load-state)
  (kiai-team-load)
  (kiai-autopilot-load)
  (kiai-journal-load)
  (kiai-review-load)
  (kiai-review-watch)
  (kiai-kernel--listen)
  (kiai-kernel--write-file (kiai-kernel--run-file "pid") (number-to-string (emacs-pid)))
  ;; Stopped by `shutdown' or a signal (logout, kill): kill-emacs-hook runs.
  (add-hook 'kill-emacs-hook #'kiai-kernel--cleanup)
  (setq command-error-function #'kiai-kernel--command-error)
  (message "kiai: serving %s on %s (Emacs %s, pid %d)" root kiai-kernel--socket emacs-version (emacs-pid))
  (kiai-kernel--tick)
  (run-at-time 60 60 #'kiai-local-stop-idle-server)
  (while t
    (condition-case err
        (accept-process-output nil 60)
      (error (message "kiai: %s" (error-message-string err))))))

(provide 'kiai-kernel)
;;; kiai-kernel.el ends here
