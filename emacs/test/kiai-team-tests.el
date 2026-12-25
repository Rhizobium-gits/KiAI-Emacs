;;; kiai-team-tests.el --- Tests for kiai-team.el  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-team-tests.el -f ert-run-tests-batch-and-exit
;; The last test runs a kernel with scripts/fake-llama.py in place of llama-server.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai-team)

(defun kiai-team-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-tt-" t)))))
    (dolist (args '(("init" "-q") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(defun kiai-team-test--read (file)
  (with-temp-buffer (insert-file-contents file) (buffer-string)))

(defmacro kiai-team-test--with-kernel (tasks &rest body)
  "Run BODY as a kernel of a new repository that has TASKS, in this Emacs."
  (declare (indent 1))
  `(let* ((kiai-kernel-root (kiai-team-test--repo))
          (kiai-kernel--run-dir (make-temp-file "kiai-tt-run-" t))
          (kiai-kernel--tasks (mapcar #'kiai-kernel--task-normalize ,tasks))
          (kiai-kernel--subscribers nil)
          (kiai-kernel--memory (make-hash-table :test #'equal))
          (kiai-team--claims nil)
          (kiai-team--last-file nil))
     (make-directory (expand-file-name ".kiai" kiai-kernel-root))
     ,@body))

(ert-deftest kiai-team-claims ()
  "Claims are listed for agents and for readers of the project's files,
and a claim made by a task ends with it."
  (kiai-team-test--with-kernel
      (list (list :id "t1" :title "Add login" :role "implementer" :agent "codex" :status "running")
            (list :id "t2" :title "Old work" :role "general" :agent "claude" :status "done"))
    (let ((md (expand-file-name ".kiai/claims.md" kiai-kernel-root))
          (ignore (expand-file-name ".kiai/.gitignore" kiai-kernel-root)))
      ;; Busy tasks are claims of their agents; finished ones are not.
      (should (equal (mapcar (lambda (c) (plist-get c :id)) (kiai-team-claims)) '("t1")))
      (should (equal (plist-get (kiai-team-claim "" "write the docs") :id) "c1"))
      (should (equal (plist-get (kiai-team-claim "codex" "fix the login test" "t1") :who) "codex"))
      (should-error (kiai-team-claim "human" "  "))
      (let ((text (kiai-team-test--read md)))
        (should (string-search "- c1 · human: write the docs" text))
        (should (string-search "- c2 · codex (task t1): fix the login test" text))
        (should (string-search "- t1 · codex: Add login (implementer)" text))
        (should (string-search "kiai claim" text)))
      (kiai-team-sync)
      (should (equal (kiai-team-test--read ignore) "claims.md\n"))
      ;; Agents see them first in project_brief; MCP claims are tied to the task.
      (should (string-prefix-p "# Claimed now" (plist-get (kiai-kernel--call-tool "t1" "project_brief" nil) :text)))
      (should (string-search "Claimed as c3"
                             (plist-get (kiai-kernel--call-tool "t1" "claim" '(:what "rename the module")) :text)))
      ;; The next kernel reads them back.
      (let ((saved (kiai-kernel--read-json-file (kiai-kernel--run-file "claims.json"))))
        (should (= (length saved) 3)))
      ;; When t1 ends, so do its claims.
      (kiai-kernel--update "t1" :status "done")
      (should (equal (mapcar (lambda (c) (plist-get c :id)) (kiai-team-claims)) '("c1")))
      (should-not (string-search "fix the login test" (kiai-team-test--read md)))
      (kiai-kernel--call-tool "" "release" '(:id "c1"))
      (should-not (kiai-team-claims))
      (should (string-search "(Nothing is claimed.)" (kiai-team-test--read md)))
      (should-error (kiai-team-release "c9"))
      (kiai-team-load)
      (should-not (kiai-team-claims)))))

(ert-deftest kiai-team-verdicts-and-verifiers ()
  (should (equal (kiai-team-verdict "VERDICT: PASS\nAll tests pass.") "pass"))
  (should (equal (kiai-team-verdict "Checked.\n\n**VERDICT: FAIL**\nNo test.") "fail"))
  (should (equal (kiai-team-verdict "VERDICT: **PASS**") "pass"))
  (should-not (kiai-team-verdict "Looks fine to me."))
  (should-not (kiai-team-verdict nil))
  (let* ((home (make-temp-file "kiai-tt-home-" t))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (cfg (lambda (over) (if over (kiai-kernel--merge (kiai-kernel-default-config) over) (kiai-kernel-default-config)))))
    (let ((kiai-kernel--config (funcall cfg nil)))
      ;; auto: the model on this computer, and there is none here.
      (should (equal (plist-get kiai-kernel--config :verify) "auto"))
      (should-not (kiai-team-verifier)))
    (let ((kiai-kernel--config (funcall cfg '(:verify "codex"))))
      (should (equal (kiai-team-verifier) "codex")))
    (dolist (off '("off" "none" "" :false nil))
      (let ((kiai-kernel--config (funcall cfg (list :verify off))))
        (should-not (kiai-team-verifier))))
    (let ((kiai-kernel--config (funcall cfg '(:verify "nobody"))))
      (should-not (kiai-team-verifier)))))

(ert-deftest kiai-team-checks-stop-only-what-blocks ()
  "A check fails work only for what should stop its merge, and lists
smaller points after FOLLOW-UP:, which kiAI records for later; with
:follow-ups :false, any problem fails the work, as before."
  (let ((kiai-kernel--config '(:test "make check")))
    (should (string-search "FAIL only for a problem that should stop the merge" (kiai-team-role-text "abc")))
    (should (string-search "`FOLLOW-UP:`" (kiai-team-role-text "abc"))))
  (let ((kiai-kernel--config '(:follow-ups :false)))
    (should-not (string-search "FOLLOW-UP" (kiai-team-role-text "abc")))
    (should (string-search "with FAIL, give each problem" (kiai-team-role-text "abc"))))
  (should (equal (kiai-team-follow-ups "VERDICT: PASS\nGood.\n\nFOLLOW-UP:\n- name the constant\n2. test empty input\n\nThat is all.")
                 '("name the constant" "test empty input")))
  (should (equal (kiai-team-follow-ups "VERDICT: PASS\n**FOLLOW-UPS:** split the long function") '("split the long function")))
  (should-not (kiai-team-follow-ups "VERDICT: PASS\nFOLLOW-UP: none"))
  (should-not (kiai-team-follow-ups "VERDICT: FAIL\n- a bug"))
  (should-not (kiai-team-follow-ups nil))
  (kiai-team-test--with-kernel
      (list (list :id "t1" :title "Add hello" :role "implementer" :agent "codex" :status "done")
            (list :id "t2" :title "Verify: Add hello" :role "verifier" :agent "claude" :status "done"
                  :parent "t1" :base "abc123"
                  :summary "VERDICT: PASS\nhello.txt is there.\n\nFOLLOW-UP:\n- say who it greets"))
    (progn
      (kiai-team-check-ended "t2")
      (should (equal (plist-get (kiai-kernel--task "t1") :check) "pass"))
      (let ((issues (kiai-kernel-memory-list "issue")))
        (should (= 1 (length issues)))
        (should (equal (plist-get (car issues) :title) "Follow-ups from t1"))
        (should (string-search "- say who it greets" (plist-get (car issues) :body)))
        (should (string-search kiai-team-follow-up-mark (plist-get (car issues) :body)))))))

(ert-deftest kiai-team-checks-record-nothing ()
  "A check cannot record, whatever agent runs it; `task_get' on a check
says whose work it checks; a failed check is recorded once by kiAI,
unless something else records it."
  (kiai-team-test--with-kernel
      (list (list :id "t1" :title "Add hello" :role "implementer" :agent "codex" :status "done"
                  :diffstat (list :files 1 :insertions 1 :deletions 0 :paths ["hello.txt"]))
            (list :id "t2" :title "Verify: Add hello" :role "verifier" :agent "claude" :status "done"
                  :parent "t1" :base "abc123" :summary "VERDICT: FAIL\nhello.txt has no test.")
            (list :id "t3" :title "Write docs" :role "general" :agent "claude" :status "running"))
    (progn
      (dolist (tool '("memory_add" "memory_update" "task_create" "claim"))
        (should (string-prefix-p "Not run: a check records nothing"
                                 (plist-get (kiai-kernel--call-tool "t2" tool (list :kind "issue" :title "x")) :text))))
      (should (string-prefix-p "Recorded "
                               (plist-get (kiai-kernel--call-tool "t3" "memory_add" (list :kind "note" :title "x")) :text)))
      (let ((own (plist-get (kiai-kernel--call-tool "t3" "task_get" (list :id "t2")) :text))
            (work (plist-get (kiai-kernel--call-tool "t3" "task_get" (list :id "t1")) :text)))
        (should (string-search "checks the work of task t1, and changes nothing itself" own))
        (should-not (string-search "changed files" own))
        (should (string-search "changed files (1, +1 −0): hello.txt" work)))
      (kiai-team-check-ended "t2")
      (should (equal (plist-get (kiai-kernel--task "t1") :check) "fail"))
      (let ((issues (kiai-kernel-memory-list "issue")))
        (should (= 1 (length issues)))
        (should (equal (plist-get (car issues) :title) "Problems in t1: Add hello"))
        (should (string-search "hello.txt has no test." (plist-get (car issues) :body))))
      ;; When the work's owner records what checks find, kiAI does not.
      (let ((kiai-team-own-check-functions (list (lambda (id) (equal id "t1")))))
        (kiai-team-check-ended "t2"))
      (should (= 1 (length (kiai-kernel-memory-list "issue")))))))

(ert-deftest kiai-team-checks-work-end-to-end ()
  "A task that changes files is checked by another agent on this computer,
whose verdict lands on the task; a claim made by a task ends with it."
  (let* ((repo (kiai-team-test--repo))
         (home (make-temp-file "kiai-tt-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (log (expand-file-name "request.json" home))
         (process-environment (append (list (concat "KIAI_HOME=" home) (concat "FAKE_LLAMA_LOG=" log))
                                      process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"echo tests-ok\" :verify \"checker\"
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (kiai-rpc socket "task.get" (list :id id))))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)"
                                                id want (plist-get (funcall get id) :status)))
                         (while (not (equal (plist-get (funcall get id) :status) want)) (sleep-for 0.1)))))
               (tools (lambda (id)
                        (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                    (kiai-rpc socket "task.transcript" (list :id id))))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "task.create"
                                              (list :prompt "claim-check" :agent "local" :role "implementer"))
                                    :id))
                     check)
                (funcall wait id "done")
                (should (string-search "Claimed as c1" (plist-get (car (funcall tools id)) :detail)))
                (should-not (seq-find (lambda (c) (equal (plist-get c :id) "c1")) (kiai-rpc socket "claims.list")))
                ;; The check: another agent, after the task, on top of its work.
                (setq check (seq-find (lambda (x) (equal (plist-get x :role) "verifier"))
                                      (plist-get (kiai-rpc socket "state") :tasks)))
                (should check)
                (should (equal (plist-get check :agent) "checker"))
                (should (equal (plist-get check :parent) id))
                (should (equal (append (plist-get check :depends_on) nil) (list id)))
                (should (string-prefix-p "Verify: " (plist-get check :title)))
                ;; It runs the project's test without asking, and judges.
                (funcall wait (plist-get check :id) "done")
                (let ((tk (funcall get id)))
                  (should (equal (plist-get tk :check) "fail"))
                  (should (equal (plist-get tk :checked_by) (plist-get check :id))))
                ;; Anything else is refused at once: a check never waits for a person.
                (let ((ran (funcall tools (plist-get check :id))))
                  (should (equal (plist-get (nth 0 ran) :text) "ls -la"))
                  (should (string-prefix-p "Not run: a check runs only the project's test command, `echo tests-ok`"
                                           (plist-get (nth 0 ran) :detail)))
                  (should (equal (plist-get (nth 1 ran) :text) "echo tests-ok"))
                  (should (equal (plist-get (nth 1 ran) :status) "completed")))
                (should (cl-some (lambda (n) (string-search "found problems" (plist-get n :text)))
                                 (plist-get (kiai-rpc socket "state") :notices)))
                ;; kiAI recorded what the check found, once.
                (let ((issues (kiai-rpc socket "memory.list" (list :kind "issue"))))
                  (should (= 1 (length issues)))
                  (should (string-prefix-p (format "Problems in %s: " id) (plist-get (aref issues 0) :title))))
                ;; What the verifier was given: its role, the claims, no tools that write.
                (let* ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string))))
                       (names (mapcar (lambda (tl) (plist-get (plist-get tl :function) :name)) (plist-get req :tools)))
                       (prompt (plist-get (aref (plist-get req :messages) 1) :content)))
                  (should (member "run" names))
                  (dolist (tool '("claim" "memory_add" "memory_update" "task_create"))
                    (should-not (member tool names)))
                  (should-not (member "write_file" names))
                  (should-not (member "edit_file" names))
                  (should-not (member "memory_update" names))
                  (should (string-search "Role: **verifier**" prompt))
                  (should (string-search "## Claimed now" prompt))
                  (should (string-search "VERDICT: PASS" prompt)))
                ;; Nothing changed since: no second check.
                (should (= 1 (cl-count-if (lambda (x) (equal (plist-get x :role) "verifier"))
                                          (plist-get (kiai-rpc socket "state") :tasks))))
                ;; People and AIs outside kiAI claim through the kernel too.
                (let ((c (kiai-rpc socket "claim.add" (list :what "update the README" :who "claude-code"))))
                  (should (equal (plist-get c :who) "claude-code"))
                  (should (string-search "claude-code: update the README"
                                         (kiai-team-test--read (expand-file-name ".kiai/claims.md" repo))))
                  (kiai-rpc socket "claim.release" (list :id (plist-get c :id))))
                (should (equal (kiai-team-test--read (expand-file-name ".kiai/.gitignore" repo)) "claims.md\n"))
                (should (= 0 (length (kiai-rpc socket "claims.list")))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-team-a-check-that-wanders-still-answers ()
  "A check that looks things up without end is asked for its verdict,
with no tools, when its steps run out; it cannot change the records;
and what a test run leaves behind is not in the work it checks."
  (let* ((repo (kiai-team-test--repo))
         (home (make-temp-file "kiai-tt-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (log (expand-file-name "request.json" home))
         (process-environment (append (list (concat "KIAI_HOME=" home) (concat "FAKE_LLAMA_LOG=" log))
                                      process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"echo tests-ok\" :verify \"checker\"
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-steps 5 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (kiai-rpc socket "task.get" (list :id id))))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)"
                                                id want (plist-get (funcall get id) :status)))
                         (while (not (equal (plist-get (funcall get id) :status) want)) (sleep-for 0.1)))))
               (tools (lambda (id)
                        (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                    (kiai-rpc socket "task.transcript" (list :id id))))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "task.create"
                                              (list :prompt "wander-check" :agent "local" :role "implementer"))
                                    :id))
                     check)
                (funcall wait id "done")
                ;; The test run's leftovers stay out of the commit and the diff.
                (let* ((tk (funcall get id))
                       (wt (plist-get tk :worktree)))
                  (should (file-exists-p (expand-file-name "__pycache__/hello.pyc" wt)))
                  (should (equal (kiai-kernel--out (kiai-kernel--git wt "ls-files")) "a.txt\nhello.txt"))
                  (should (equal (append (plist-get (plist-get tk :diffstat) :paths) nil) '("hello.txt"))))
                (setq check (seq-find (lambda (x) (equal (plist-get x :role) "verifier"))
                                      (plist-get (kiai-rpc socket "state") :tasks)))
                (should check)
                (funcall wait (plist-get check :id) "done")
                (should (equal (plist-get (funcall get id) :check) "pass"))
                ;; A check on this computer has the diff in its request.
                (let ((asked (plist-get (funcall get (plist-get check :id)) :prompt)))
                  (should (string-search "The changes are below (`git diff " asked))
                  (should (string-search "+++ b/hello.txt" asked))
                  (should (string-search "echo tests-ok" asked)))
                (let ((ran (funcall tools (plist-get check :id))))
                  ;; Five steps of tools (the first refused), then the answer.
                  (should (= 5 (length ran)))
                  (should (equal (plist-get (nth 0 ran) :detail)
                                 "Not run: memory_update is not among your tools for this task.")))
                (let* ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string))))
                       (msgs (append (plist-get req :messages) nil))
                       (names (mapcar (lambda (tl) (plist-get (plist-get tl :function) :name)) (plist-get req :tools))))
                  (should (equal (plist-get req :tool_choice) "none"))
                  (should (member "run" names))
                  (should-not (member "memory_update" names))
                  (should (string-prefix-p "You have used the 5 steps of this turn"
                                           (plist-get (car (last msgs)) :content)))
                  (should (string-search "VERDICT: PASS" (plist-get (car (last msgs)) :content)))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-team-a-check-on-this-computer-answers-from-the-diff ()
  "A check by the model on this computer has the whole diff in its
request, each change with the lines around it, and answers at once:
it is sent no tools, and makes no step of its own."
  (let* ((repo (kiai-team-test--repo))
         (home (make-temp-file "kiai-tt-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (log (expand-file-name "request.json" home))
         (process-environment (append (list (concat "KIAI_HOME=" home) (concat "FAKE_LLAMA_LOG=" log))
                                      process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"echo tests-ok\" :verify \"checker\"
 :local (:port %d :model %S :server \"python3\" :idle 1)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (kiai-rpc socket "task.get" (list :id id))))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)"
                                                id want (plist-get (funcall get id) :status)))
                         (while (not (equal (plist-get (funcall get id) :status) want)) (sleep-for 0.1))))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "task.create"
                                              (list :prompt "given-check" :agent "local" :role "implementer"))
                                    :id))
                     check)
                (funcall wait id "done")
                (setq check (seq-find (lambda (x) (equal (plist-get x :role) "verifier"))
                                      (plist-get (kiai-rpc socket "state") :tasks)))
                (should check)
                (funcall wait (plist-get check :id) "done")
                (should (equal (plist-get (funcall get id) :check) "pass"))
                (let ((asked (plist-get (funcall get (plist-get check :id)) :prompt)))
                  (should (string-search "The changes are below (`git diff " asked))
                  (should (string-search "each change with the 15 lines around it" asked))
                  (should (string-search "you cannot read files or run commands" asked))
                  (should (string-search "+++ b/hello.txt" asked))
                  (should (kiai-team-answers-at-once-p asked))
                  ;; Nothing tells it to run what it cannot run.
                  (should-not (string-search "Run the project's tests" asked)))
                ;; No step of its own, and no tools in what the model was sent.
                (should-not (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                        (kiai-rpc socket "task.transcript" (list :id (plist-get check :id)))))
                (let* ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string))))
                       (msgs (append (plist-get req :messages) nil)))
                  (should-not (plist-get req :tools))
                  (should (string-prefix-p "You answer one request about code" (plist-get (car msgs) :content)))
                  (should (string-search "the diff of `git diff " (plist-get (cadr msgs) :content)))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-team-the-last-verdict-counts ()
  "A check that writes what it found before it decides is read to its end."
  (should (equal (kiai-team-verdict "VERDICT: PASS\nAll good.") "pass"))
  (should (equal (kiai-team-verdict "I thought VERDICT: FAIL, but the guard covers it.\n\nVERDICT: PASS") "pass"))
  (should (equal (kiai-team-verdict "Looks fine.\n**VERDICT: FAIL**\n- `f(0)` raises.") "fail"))
  (should-not (kiai-team-verdict "No verdict here."))
  ;; Handed the diff, it is told to write what it checked first.
  (should (string-search "First write what you checked" (kiai-team-role-text "abc" t)))
  (should (string-search "Start your final answer with" (kiai-team-role-text "abc"))))

(ert-deftest kiai-team-a-diff-too-long-leaves-the-check-its-tools ()
  "A check answers at once only when the whole diff is in its request."
  (let ((kiai-kernel--config '(:local (:check-reads :false))))
    (should (kiai-team-answers-at-once-p "The changes are below (`git diff abc`), each change…\n```diff\nx\n```"))
    (should-not (kiai-team-answers-at-once-p
                 "The changes are below (`git diff abc`)…\n\nLeft out, as the diff is too long: a.py."))
    (should-not (kiai-team-answers-at-once-p "Run the project's tests.")))
  (let ((kiai-kernel--config '(:local (:check-reads t))))
    (should-not (kiai-team-answers-at-once-p "The changes are below (`git diff abc`)…"))))

(provide 'kiai-team-tests)
;;; kiai-team-tests.el ends here
