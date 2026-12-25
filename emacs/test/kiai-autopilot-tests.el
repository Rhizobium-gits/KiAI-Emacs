;;; kiai-autopilot-tests.el --- Tests for kiai-autopilot.el  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-autopilot-tests.el -f ert-run-tests-batch-and-exit
;; The last test runs a whole autopilot run with scripts/fake-llama.py in
;; place of llama-server, scripts/fake-gh.py in place of the GitHub CLI,
;; and a bare repository as the remote.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai-autopilot)

(defun kiai-autopilot-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-at-" t)))))
    (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(ert-deftest kiai-autopilot-names ()
  "Conventional Commit types and subjects, branch names, decisions."
  (should (equal (kiai-autopilot-type "Add a stopword filter") "feat"))
  (should (equal (kiai-autopilot-type "Fix the crash in top()") "fix"))
  (should (equal (kiai-autopilot-type "docs: explain claims") "docs"))
  (should (equal (kiai-autopilot-type "refactor(cli): split the parser") "refactor"))
  (should (equal (kiai-autopilot-type "README の誤りを直す") "docs"))
  (should (equal (kiai-autopilot-type "集計のバグを直す") "fix"))
  ;; Real issues (sqlparse): the title says the type, though the body of
  ;; a bug report names the docs or the tests.
  (should (equal (kiai-autopilot-type "parse/split methods break BEGIN...END blocks\n\nThe docs state that ...")
                 "fix"))
  (should (equal (kiai-autopilot-type "get_real_name can't get name of column\n\nSee the tests in ...") "fix"))
  (should (equal (kiai-autopilot-type "reindent_aligned=True raises ValueError on CASE") "fix"))
  (should (equal (kiai-autopilot-type "Keywords in views\n\n**Describe the bug**\nThe docs say ...") "fix"))
  (should (equal (kiai-autopilot-type "Export to CSV\n\nThe docs should mention it.") "feat"))
  ;; Labels come before the words of the title.
  (should (equal (kiai-autopilot-type "Explain the CSV export" '("documentation")) "docs"))
  (should (equal (kiai-autopilot-type "Explain the CSV export" '("Bug")) "fix"))
  (should (equal (kiai-autopilot-type "docs: explain claims" '("bug")) "docs"))
  (should (equal (kiai-autopilot-subject "feat" "Add a stopword filter.") "feat: add a stopword filter"))
  (should (equal (kiai-autopilot-subject "fix" "fix: API keys leak") "fix: API keys leak"))
  (let ((s (kiai-autopilot-subject "feat" "Add a filter that drops the most common English words before counting them")))
    (should (<= (string-width s) 50))
    (should (string-prefix-p "feat: add a filter" s))
    (should-not (string-suffix-p " " s)))
  (should (<= (string-width (kiai-autopilot-subject "feat" "とても長い日本語の目標を五十桁に収まるように切ることができるかを確かめる")) 50))
  (should (equal (kiai-autopilot-branch-name "feat" "#12" "Add a stopword filter") "feature/12-add-a-stopword-filter"))
  (should (equal (kiai-autopilot-branch-name "fix" "I3" "集計のバグ") "fix/i3"))
  (should (equal (kiai-autopilot-decision "MERGE: YES\nIt does what was asked.") "yes"))
  (should (equal (kiai-autopilot-decision "Read it.\n**MERGE: NO**\nNo test.") "no"))
  (should-not (kiai-autopilot-decision "Looks good.")))

(ert-deftest kiai-autopilot-picks-who-works ()
  "Implementing goes to the agents in the cloud, first the one :roles
names; checking and judging to the model on this computer, which stays
behind them, full or not.  Plan B, the remix, goes to the model on this
computer when it has room, and to the cloud only when :remix names it."
  (let* ((home (make-temp-file "kiai-at-home-" t))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (kiai-language 'en)
         (kiai-kernel--config
          (kiai-kernel--merge (kiai-kernel-default-config)
                              (list :roles '(:implementer "cloud")
                                    :local (list :model (expand-file-name "m.gguf" home) :server "git")
                                    ;; A stand-in for a cloud agent: any program that exists.
                                    :agents '(:cloud (:command "git") :checker (:builtin "local"))
                                    :auto '(:agents ("local" "cloud" "checker")))))
         (kiai-kernel--tasks nil))
    (with-temp-file (expand-file-name "m.gguf" home))
    (should (equal (car (kiai-autopilot-pick "implement")) "cloud"))
    (should (string-search "named in :roles" (cdr (kiai-autopilot-pick "implement"))))
    ;; Checking: the model on this computer that :verify means.
    (should (equal (car (kiai-autopilot-pick "check")) "local"))
    (should (equal (car (kiai-autopilot-pick "check" "cloud")) "local"))
    (should (string-search "runs on this computer" (cdr (kiai-autopilot-pick "check"))))
    ;; :verify may name an agent in the cloud; without a model on this
    ;; computer, an agent in the cloud checks.
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :verify "cloud")))
      (should (equal (car (kiai-autopilot-pick "check")) "cloud"))
      (should (string-search "named in :verify" (cdr (kiai-autopilot-pick "check")))))
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :auto '(:agents ("cloud")))))
      (should (equal (car (kiai-autopilot-pick "check" "cloud")) "cloud")))
    ;; Judging: a model on this computer, and not the one whose work it is.
    (should (equal (car (kiai-autopilot-pick "judge")) "local"))
    (should (string-search "runs on this computer" (cdr (kiai-autopilot-pick "judge"))))
    (should (equal (car (kiai-autopilot-pick "judge" "local")) "checker"))
    ;; Plan B: the model on this computer at once, and never the cloud
    ;; unless :remix names it.
    (should (kiai-autopilot--local-p (kiai-autopilot-rival "cloud" 1)))
    (should-not (kiai-autopilot-rival "local" 1))
    (should-not (kiai-autopilot-rival "local" 2))
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :auto '(:remix "cloud"))))
      (should (equal (kiai-autopilot-rival "local" 2) "cloud")))
    (let ((kiai-kernel--tasks (list (list :id "t0" :agent "local" :status "running"))))
      ;; One slot of the two is kept for answers.
      (should (equal (kiai-autopilot-rival "cloud" 1) "checker"))
      (let ((kiai-kernel--tasks (cons (list :id "t9" :agent "checker" :status "running") kiai-kernel--tasks)))
        (should-not (kiai-autopilot-rival "cloud" 1))))
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :auto '(:remix "off"))))
      (should-not (kiai-autopilot-rival "cloud" 5)))
    ;; A full model on this computer still checks and judges: the work
    ;; waits for its turn there.
    (setq kiai-kernel--tasks (list (list :id "t1" :agent "cloud" :status "running")
                                   (list :id "t2" :agent "local" :status "running")
                                   (list :id "t3" :agent "local" :status "queued")))
    (should (equal (car (kiai-autopilot-pick "implement")) "cloud"))
    (should (equal (car (kiai-autopilot-pick "check")) "local"))
    (should (equal (car (kiai-autopilot-pick "judge" "checker")) "local"))
    (setq kiai-kernel--tasks (append kiai-kernel--tasks (list (list :id "t4" :agent "cloud" :status "running")
                                                              (list :id "t5" :agent "cloud" :status "running"))))
    ;; A busy agent in the cloud still implements before a model on this computer.
    (should (equal (car (kiai-autopilot-pick "implement")) "cloud"))
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :auto '(:agents ("local" "checker")))))
      (should (equal (car (kiai-autopilot-pick "implement")) "checker")))
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :auto '(:agents ("nobody")))))
      (should-not (kiai-autopilot-pick "check")))))

(ert-deftest kiai-autopilot-runs-a-goal-to-a-merge ()
  "One goal: issue, work and tests; a check and a judge side by side, the
judge saying no first and the check failing next, which together become
one issue; a fix; the tests; a check that passes and a judge that says
yes; one commit on feature/1-...; a pull request with both reviews; a
squash merge that deletes the branch."
  (let* ((repo (kiai-autopilot-test--repo))
         (origin (make-temp-file "kiai-at-origin-" t))
         (home (make-temp-file "kiai-at-home-" t))
         (scripts (expand-file-name "../scripts/" (directory-file-name kiai-lisp-directory)))
         (fake (expand-file-name "fake-llama.py" scripts))
         (gh-log (expand-file-name "gh.jsonl" home))
         (port nil)
         (process-environment (append (list (concat "KIAI_HOME=" home)
                                            (concat "KIAI_GH=" (combine-and-quote-strings (list "python3" (expand-file-name "fake-gh.py" scripts))))
                                            (concat "FAKE_GH_LOG=" gh-log))
                                      process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (kiai-kernel--git origin "init" "-q" "--bare")
    (kiai-kernel--git repo "remote" "add" "origin" origin)
    (kiai-kernel--git repo "push" "-q" "-u" "origin" "main")
    (kiai-kernel--git repo "remote" "set-head" "origin" "main")
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:github t :agents (\"local\" \"checker\"))
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                           (kiai-rpc socket "auto.list")))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "auto.start" (list :goal "auto-check: add hello")) :id))
                     run calls)
                (with-timeout (60 (error "run %s stopped at %s" id (plist-get (funcall get id) :step)))
                  (while (member (plist-get (setq run (funcall get id)) :status) '("running"))
                    (sleep-for 0.2)))
                (unless (equal (plist-get run :status) "done")
                  (seq-doseq (e (plist-get run :log)) (message "run log: %s" (plist-get e :text))))
                (should (equal (plist-get run :status) "done"))
                (should (equal (plist-get run :issue) "#1"))
                (should (equal (append (plist-get run :issues) nil) '("#2")))
                (should (= (plist-get run :pr_number) 3))
                (should (equal (plist-get run :branch) "feature/1-auto-check-add-hello"))
                (should (= (length (plist-get run :checks)) 2))
                (should (member "The judge said do not merge; waiting for the check"
                                (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
                ;; Who worked: the implementer, and another agent for the
                ;; checks and the judges, each judge beside a check; then
                ;; the model on this computer words what was learned.
                (let ((tasks (plist-get (kiai-rpc socket "state") :tasks)))
                  (should (equal (mapcar (lambda (x) (list (plist-get x :role) (plist-get x :agent))) tasks)
                                 '(("implementer" "local") ("verifier" "checker") ("judge" "checker")
                                   ("verifier" "checker") ("judge" "checker") ("lesson" "local"))))
                  ;; The judge is given the changes and kiAI's run of the tests.
                  (let ((judge (plist-get (seq-elt tasks 4) :prompt)))
                    (should (string-search "+hello, fixed, judged" judge))
                    (should (string-search "kiAI ran the project's tests (`cat hello.txt`) on it: they pass." judge)))
                  ;; The check is told the tests passed.
                  (should (string-search "they pass. You need not run them again"
                                         (plist-get (seq-elt tasks 3) :prompt)))
                  ;; The implementer is told to keep what the issue does
                  ;; not ask to change; the check is not told so.
                  (should (string-search "Change only what the issue asks for"
                                         (plist-get (seq-elt tasks 0) :prompt)))
                  (should-not (string-search "Change only what the issue asks for"
                                             (plist-get (seq-elt tasks 1) :prompt)))
                  ;; The check after the fix is told what the work was
                  ;; sent back for, and to fail it only for that; the
                  ;; first check is not.
                  (let ((first (plist-get (seq-elt tasks 1) :prompt))
                        (again (plist-get (seq-elt tasks 3) :prompt)))
                    (should-not (string-search "sent back before" first))
                    (should (string-search "This work was sent back before" again))
                    (should (string-search "hello.txt is not fixed yet" again))
                    (should (string-search "hello.txt does not say it was judged" again))))
                ;; GitHub: two issues, a pull request that closes both, the
                ;; reviews of the check and the judge that let it through, a
                ;; squash merge.
                (setq calls (with-temp-buffer
                              (insert-file-contents gh-log)
                              (mapcar #'kiai-json-read (split-string (buffer-string) "\n" t))))
                (should (equal (mapcar (lambda (c) (string-join (seq-take (append (plist-get c :args) nil) 2) " ")) calls)
                               '("issue create" "issue create" "pr create" "pr review" "pr review" "api -X")))
                ;; The second issue holds what the check found and what the judge said.
                (let ((issue (plist-get (nth 1 calls) :body)))
                  (should (string-search "hello.txt is not fixed yet" issue))
                  (should (string-search "also said not to merge it" issue))
                  (should (string-search "hello.txt does not say it was judged" issue)))
                (let ((pr (nth 2 calls)))
                  (should (member "feat: auto-check: add hello" (append (plist-get pr :args) nil)))
                  (dolist (s '("## Summary" "## How to test" "cat hello.txt" "Closes #1" "Closes #2"
                               "posted below, as reviews"))
                    (should (string-search s (plist-get pr :body)))))
                (cl-loop for (i heading) in '((3 "### Check: passed\n") (4 "### Judge: merge\n"))
                         for c = (nth i calls)
                         do (should (equal (seq-take (append (plist-get c :args) nil) 4) '("pr" "review" "3" "--comment")))
                         do (should (string-prefix-p heading (plist-get c :body)))
                         do (should (string-search "By checker in kiAI (task " (plist-get c :body))))
                ;; Nothing posted names this computer's home folder.
                (dolist (c calls)
                  (should-not (string-search (expand-file-name "~") (or (plist-get c :body) ""))))
                (let ((merge (append (plist-get (nth 5 calls) :args) nil)))
                  (should (member "repos/{owner}/{repo}/pulls/3/merge" merge))
                  (should (member "merge_method=squash" merge))
                  (should (member "commit_title=feat: auto-check: add hello (#3)" merge))
                  (should (cl-some (lambda (a) (and (string-prefix-p "commit_message=" a)
                                                    (string-search "Closes #1\nCloses #2" a)))
                                   merge)))
                ;; One commit on the pushed branch, on main; the branch gone afterwards.
                (let ((c (plist-get run :commit)))
                  (let ((first (kiai-kernel--out (kiai-kernel--git origin "log" "-1" "--format=%B" c))))
                    (should (string-prefix-p "feat: auto-check: add hello\n" first))
                    (should (string-search "Closes #1\nCloses #2" first)))
                  (should (equal (kiai-kernel--out (kiai-kernel--git origin "rev-parse" (concat c "^")))
                                 (kiai-kernel--out (kiai-kernel--git repo "rev-parse" "main")))))
                (should (string-empty-p (kiai-kernel--out (kiai-kernel--git origin "branch" "--list" "feature/*"))))
                (should-not (file-exists-p (expand-file-name (concat "auto/" id) (kiai-run-directory repo))))
                (should (string-search "Merged into main" (plist-get (aref (plist-get run :log) (1- (length (plist-get run :log)))) :text))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-autopilot-asks-again-when-the-fix-changes-nothing ()
  "A check fails the work; the implementer answers that nothing needs to
change, and changes nothing; the check is asked again with that answer
and passes; without GitHub, the work is squashed into main.  Only the
autopilot records the problems."
  (let* ((repo (kiai-autopilot-test--repo))
         (home (make-temp-file "kiai-at-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\"))
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                           (kiai-rpc socket "auto.list")))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "auto.start" (list :goal "dispute-check: add hello")) :id))
                     run)
                (with-timeout (60 (error "run %s stopped at %s" id (plist-get (funcall get id) :step)))
                  (while (member (plist-get (setq run (funcall get id)) :status) '("running"))
                    (sleep-for 0.2)))
                (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
                  (unless (equal (plist-get run :status) "done")
                    (dolist (l log) (message "run log: %s" l)))
                  (should (equal (plist-get run :status) "done"))
                  (should (member "The fix changed nothing; asking again, with the implementer's answer" log))
                  (should (string-prefix-p "Merged into main" (car (last log)))))
                (should (eq (plist-get run :disputed) t))
                (should (equal (plist-get run :found_by) "verifier"))
                (should (equal (append (plist-get run :issues) nil) '("I2")))
                ;; The second check saw the implementer's answer.
                (let* ((checks (plist-get run :checks))
                       (second (kiai-rpc socket "task.get" (list :id (aref checks 1)))))
                  (should (= 2 (length checks)))
                  (should (string-search "answered the problems found in I2 without changing anything"
                                         (plist-get second :prompt)))
                  (should (string-search "nothing to change" (plist-get second :prompt))))
                ;; Two issues, both the autopilot's: the goal and what the check found.
                (should (equal (sort (mapcar (lambda (r) (plist-get r :id))
                                             (kiai-rpc socket "memory.list" (list :kind "issue")))
                                     #'string<)
                               '("I1" "I2")))
                ;; The check was answered, not obeyed: there is no lesson in it.
                (should (equal (kiai-rpc socket "memory.list" (list :kind "lesson")) []))
                (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello"))
                (should (string-prefix-p "feat: dispute-check: add hello"
                                         (kiai-kernel--out (kiai-kernel--git repo "log" "-1" "--format=%s" "main")))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-autopilot-remixes-work-that-fails ()
  "A check fails the work; another agent gets a copy of it and fixes the
copy while the implementer fixes its own, which takes longer; the copy
passes its check first, so it is kept, the implementer stops, and the
copy is judged and merged into main."
  (let* ((repo (kiai-autopilot-test--repo))
         (home (make-temp-file "kiai-at-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\" \"rival\") :remix \"rival\" :remix-after 1)
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t :slots 4)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")
          :rival (:label \"Rival\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                           (kiai-rpc socket "auto.list")))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "auto.start" (list :goal "remix-check: add hello")) :id))
                     run)
                (with-timeout (60 (error "run %s stopped at %s" id (plist-get (funcall get id) :step)))
                  (while (member (plist-get (setq run (funcall get id)) :status) '("running"))
                    (sleep-for 0.2)))
                (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
                  (unless (equal (plist-get run :status) "done")
                    (dolist (l log) (message "run log: %s" l)))
                  (should (equal (plist-get run :status) "done"))
                  (should (cl-some (lambda (l) (string-prefix-p "Remix: rival fixes a copy of the work of local" l)) log))
                  (should (cl-some (lambda (l) (and (string-prefix-p "Keeping the work of rival" l)
                                                    (string-suffix-p "it passed the check first" l)))
                                   log))
                  (should-not (cl-some (lambda (l) (string-prefix-p "Both attempts passed" l)) log))
                  ;; The rounds of the work kept are its own; :fixes
                  ;; counts those of both attempts, for the journal.
                  (should (= (plist-get run :round) 0))
                  (should (>= (plist-get run :fixes) 1))
                  (should (string-prefix-p "Merged into main" (car (last log)))))
                (let* ((tasks (append (plist-get (kiai-rpc socket "state") :tasks) nil))
                       (first (seq-find (lambda (x) (equal (plist-get x :agent) "local")) tasks))
                       (remix (kiai-rpc socket "task.get" (list :id (plist-get run :remix)))))
                  ;; The work, its check and judge; the remix, its check; the judge of the
                  ;; remix; what the first check found, worded as a lesson.
                  (should (equal (mapcar (lambda (x) (plist-get x :role)) tasks)
                                 '("implementer" "verifier" "judge" "implementer" "verifier" "judge" "lesson")))
                  (should (equal (plist-get (nth 3 tasks) :agent) "rival"))
                  ;; The implementer that lost the race was stopped.
                  (should (equal (plist-get first :status) "stopped"))
                  ;; No agent checks its own work, and the remixer does not judge it.
                  (dolist (x tasks)
                    (when (equal (plist-get x :role) "verifier")
                      (should-not (equal (plist-get x :agent)
                                         (plist-get (seq-find (lambda (y) (equal (plist-get y :id) (plist-get x :parent))) tasks)
                                                    :agent)))))
                  (should-not (equal (plist-get (nth 5 tasks) :agent) "rival"))
                  ;; The remix began from the work, and is measured from where the work began.
                  (should (equal (plist-get remix :base) (plist-get first :base)))
                  (should (equal (plist-get run :task) (plist-get remix :id)))
                  (should (string-search "This is a remix" (plist-get remix :prompt)))
                  (should (string-search "First see for yourself whether each problem is real" (plist-get remix :prompt)))
                  ;; Its check is given the issue, not what the check before found.
                  (let ((ck (seq-find (lambda (x) (and (equal (plist-get x :role) "verifier")
                                                       (equal (plist-get x :parent) (plist-get remix :id))))
                                      tasks)))
                    (should (string-search "Its request was:\n\nremix-check: add hello" (plist-get ck :prompt)))
                    (should-not (string-search "found problems" (plist-get ck :prompt)))))
                (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello, remixed")))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-autopilot-an-attempt-can-answer-the-check ()
  "In a remix, an implementer that answers the problems without changing
anything is not dropped: the check looks again with its answer, and
passes it; then the two attempts are compared."
  (let* ((repo (kiai-autopilot-test--repo))
         (home (make-temp-file "kiai-at-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\" \"rival\") :remix \"rival\" :remix-after 1)
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t :slots 4)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")
          :rival (:label \"Rival\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                           (kiai-rpc socket "auto.list")))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "auto.start" (list :goal "remix-answer-check: add hello")) :id))
                     run)
                (with-timeout (60 (error "run %s stopped at %s" id (plist-get (funcall get id) :step)))
                  (while (member (plist-get (setq run (funcall get id)) :status) '("running"))
                    (sleep-for 0.2)))
                (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
                  (unless (equal (plist-get run :status) "done")
                    (dolist (l log) (message "run log: %s" l)))
                  (should (equal (plist-get run :status) "done"))
                  (should (member "The fix changed nothing; asking again, with the implementer's answer" log))
                  (should-not (cl-some (lambda (l) (string-search "changed nothing" l))
                                       (cdr (member "The fix changed nothing; asking again, with the implementer's answer" log))))
                  (should (cl-some (lambda (l) (string-prefix-p "Both attempts passed the check; comparing them" l)) log))
                  (should (string-prefix-p "Merged into main" (car (last log))))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-autopilot-catches-up-with-work-merged-meanwhile ()
  "Other work reaches main twice while a run works: during its check, and
during the check of the merge that follows, so that each time its work
conflicts when it is committed.  Each time kiAI merges main into the
work; the model on this computer cannot resolve the conflict, so the
implementer does; the merge is tested and checked, and not judged again.
The person's checkout is never left half merged."
  (let* ((repo (kiai-autopilot-test--repo))
         (home (make-temp-file "kiai-at-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".git/info/exclude" repo) (insert ".kiai/\n"))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\") :remix \"off\" :resolve \"local\")
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                           (kiai-rpc socket "auto.list"))))
               (to-main (lambda (text)
                          (with-temp-file (expand-file-name "hello.txt" repo) (insert text))
                          (kiai-kernel--git repo "add" "hello.txt")
                          (kiai-kernel--git repo "commit" "-qm" "main moves on"))))
          (unwind-protect
              (let* ((id (plist-get (kiai-rpc socket "auto.start" (list :goal "behind-check: add hello")) :id))
                     run moved)
                (with-timeout (90 (error "run %s stopped at %s" id (plist-get (funcall get id) :step)))
                  (while (member (plist-get (setq run (funcall get id)) :status) '("running"))
                    (pcase (list (plist-get run :step) moved (plist-get run :behind))
                      ('("check" nil 0) (funcall to-main "hi from main\n") (setq moved 1))
                      ('("check" 1 1) (funcall to-main "hi from main, changed\n") (setq moved 2)))
                    (sleep-for 0.05)))
                (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
                  (unless (equal (plist-get run :status) "done")
                    (dolist (l log) (message "run log: %s" l)))
                  (should (equal (plist-get run :status) "done"))
                  (should (= 2 (cl-count "The work conflicts with main, which moved on; local resolves it (hello.txt)"
                                         log :test #'equal)))
                  (should (= 2 (cl-count-if (lambda (l) (string-suffix-p "could not resolve the conflicts" l)) log)))
                  (should (string-prefix-p "Merged into main" (car (last log)))))
                (should (= moved 2))
                ;; One judgment: what came after was checked, not judged again.
                (should (= 1 (cl-count "judge" (mapcar (lambda (x) (plist-get x :role))
                                                       (plist-get (kiai-rpc socket "state") :tasks))
                                       :test #'equal)))
                (should (= (plist-get run :behind) 2))
                ;; After each catch-up, the check is of the merge, by the
                ;; agent whose check passed the work.
                (let* ((checks (seq-filter (lambda (x) (equal (plist-get x :role) "verifier"))
                                           (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
                       (merge (lambda (x) (string-search "Check that merge, not the whole work again" (plist-get x :prompt)))))
                  (should (= 3 (length checks)))
                  (should-not (funcall merge (car checks)))
                  (should (cl-every merge (cdr checks)))
                  (should (string-search (format "passed the check of task %s, by checker" (plist-get (car checks) :id))
                                         (plist-get (nth 1 checks) :prompt)))
                  (should (string-search "local resolved the conflicts in hello.txt" (plist-get (nth 1 checks) :prompt)))
                  (should (cl-every (lambda (x) (equal (plist-get x :agent) "checker")) checks)))
                (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt"))
                               "hello\nhi from main\nbye from main"))
                ;; The checkout is clean, and on main.
                (should (string-empty-p (kiai-kernel--out (kiai-kernel--git repo "status" "--porcelain"))))
                (should (equal (kiai-kernel-git-branch repo) "main")))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(defun kiai-autopilot-test--run (goal auto during check &optional test)
  "Run GOAL to its end with :auto AUTO, in a new repository.
GOAL is the goal, or the parameters of auto.start.
DURING is called with the run, and the function that moves main on,
while it runs: it writes TEXT in hello.txt, or in the file FILE, and
commits it.  CHECK is called with the run, the kernel's socket and
the repository, after it ends.  TEST is the project's test command
\(default: cat hello.txt)."
  (let* ((repo (kiai-autopilot-test--repo))
         (home (make-temp-file "kiai-at-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (server nil))
    (unless (and (executable-find "python3") (file-exists-p fake))
      (ert-skip "python3 is needed for scripts/fake-llama.py"))
    (setq server (kiai-test-fake-llama fake))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".git/info/exclude" repo) (insert ".kiai/\n"))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test %S
 :roles (:implementer \"local\")
 :auto %S
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      (or test "cat hello.txt") auto (process-get server :port)
                      (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((socket (cdr (kiai-ensure-kernel repo)))
               (get (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                           (kiai-rpc socket "auto.list"))))
               (to-main (lambda (text &optional file)
                          (with-temp-file (expand-file-name (or file "hello.txt") repo) (insert text))
                          (kiai-kernel--git repo "add" (or file "hello.txt"))
                          (kiai-kernel--git repo "commit" "-qm" "main moves on"))))
          (unwind-protect
              (let ((id (plist-get (kiai-rpc socket "auto.start" (if (stringp goal) (list :goal goal) goal)) :id))
                    run)
                (with-timeout (90 (error "run %s stopped at %s" id (plist-get (funcall get id) :step)))
                  (while (member (plist-get (setq run (funcall get id)) :status) '("running"))
                    (when during (funcall during run to-main))
                    (sleep-for 0.05)))
                (unless (equal (plist-get run :status) "done")
                  (seq-doseq (e (plist-get run :log)) (message "run log: %s" (plist-get e :text))))
                (funcall check run socket repo))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-autopilot-leaves-out-an-attempt-that-fails-after-the-other-passed ()
  "Once one attempt passed its check, kiAI waits for the other's check
only: if that fails, the attempt that passed is kept at once, with no
round of fixes for the other."
  (let ((run (list :id "a1" :task "t1" :remix "t2" :pair t :rounds 3 :round 0 :remix_round 0
                   :pair_verdicts (vector "" "pass") :pair_checks (vector "" "")))
        kept sent)
    (cl-letf (((symbol-function 'kiai-autopilot--log) #'ignore)
              ((symbol-function 'kiai-autopilot--keep) (lambda (_run i why) (setq kept (cons i why))))
              ((symbol-function 'kiai-kernel-send) (lambda (&rest args) (setq sent args))))
      (kiai-autopilot--attempt-failed run 0 (list :role "verifier" :id "c1" :summary "VERDICT: FAIL"))
      (should (equal kept '(1 . "only it passed the check")))
      (should-not sent)
      (should (equal (aref (plist-get run :pair_verdicts) 0) "out"))
      (should (= 0 (plist-get run :round))))))

(ert-deftest kiai-autopilot-starts-no-plan-b-where-none-was-kept ()
  "With :remix \"auto\", the model on this computer remixes from the first
round, unless the record of the project says its plan Bs are not kept
\(`kiai-stats-plan-b-off-p'): then nobody does.  An agent that :remix
names, on this computer or in the cloud, remixes from round
:remix-after and is not held back."
  (let ((remix "auto") (off nil))
    (cl-letf (((symbol-function 'kiai-autopilot-settings) (lambda () (list :remix remix :remix-after 2)))
              ((symbol-function 'kiai-autopilot--ready) (lambda (&optional _any) (list "claude" "codex" "local")))
              ((symbol-function 'kiai-autopilot--local-p) (lambda (a) (equal a "local")))
              ((symbol-function 'kiai-autopilot--room-p) (lambda (_n) t))
              ((symbol-function 'kiai-autopilot--busy) (lambda (_n) 0))
              ((symbol-function 'kiai-stats-plan-b-off-p) (lambda () off)))
      (should (equal (kiai-autopilot-rival "claude" 1) "local"))
      (setq off t)
      (should-not (kiai-autopilot-rival "claude" 1))
      (should-not (kiai-autopilot-rival "claude" 2))
      (setq remix "codex")
      (should-not (kiai-autopilot-rival "claude" 1))
      (should (equal (kiai-autopilot-rival "claude" 2) "codex"))
      (setq remix "local")
      (should-not (kiai-autopilot-rival "claude" 1))
      (should (equal (kiai-autopilot-rival "claude" 2) "local")))))

(ert-deftest kiai-autopilot-leaves-out-a-plan-b-that-changed-nothing ()
  "A remix that left the copy as it got it is left out with no check: a
check would find what the first one found.  One that changed the copy
is tested and checked, and so is the implementer's own work."
  (let* ((head "abc")
         (tasks (list (list :id "t1" :status "done" :worktree temporary-file-directory :from "abc"
                            :diffstat '(:files 2))
                      (list :id "t2" :status "done" :worktree temporary-file-directory :from "abc"
                            :diffstat '(:files 2))))
         (run (list :id "a1" :task "t1" :remix "t2" :pair t :checks []))
         dropped screened)
    (cl-letf (((symbol-function 'kiai-kernel--task)
               (lambda (id) (seq-find (lambda (x) (equal (plist-get x :id) id)) tasks)))
              ((symbol-function 'kiai-kernel-git-rev) (lambda (_wt _ref) head))
              ((symbol-function 'kiai-autopilot--drop) (lambda (_run i why) (push (cons i why) dropped)))
              ((symbol-function 'kiai-autopilot--screen) (lambda (_run tk) (push (plist-get tk :id) screened))))
      (kiai-autopilot--pair-work-ended run "t2")
      (should (equal dropped '((1 . "t2 changed nothing in the copy of the work"))))
      (should-not screened)
      ;; The implementer's own work is not a copy.
      (kiai-autopilot--pair-work-ended run "t1")
      (should (equal screened '("t1")))
      ;; A remix that changed the copy goes on.
      (setq head "def" dropped nil screened nil)
      (kiai-autopilot--pair-work-ended run "t2")
      (should (equal screened '("t2")))
      (should-not dropped))))

(ert-deftest kiai-autopilot-trims-the-lines-around-a-conflict ()
  "Lines a resolver wrote again from around the conflict are written once."
  (let ((b (list :text (concat "<<<<<<< HEAD\n    t = total(dates)\n=======\n"
                               "    r.budget()\n    t = total()\n>>>>>>> main\n")
                 :before "    r = report()\n    r.file()\n"
                 :after "    t.file()\n    m = monthly()\n")))
    (should (equal (kiai-autopilot--trim-context "    r.budget()\n    t = total(dates)\n    t.file()\n" b)
                   "    r.budget()\n    t = total(dates)\n"))
    (should (equal (kiai-autopilot--trim-context "    r.file()\n    r.budget()\n    t = total(dates)\n" b)
                   "    r.budget()\n    t = total(dates)\n"))
    ;; A line one side ends with is the side's own, and stays.
    (setq b (plist-put b :text "<<<<<<< HEAD\n    a()\n    t.file()\n=======\n    b()\n>>>>>>> main\n"))
    (should (equal (kiai-autopilot--trim-context "    a()\n    b()\n    t.file()\n" b)
                   "    a()\n    b()\n    t.file()\n"))))

(ert-deftest kiai-autopilot-the-local-model-resolves-conflicts ()
  "Other work reaches main during the check, and conflicts with the run's
work.  The model on this computer resolves the conflict in one answer;
kiAI writes it into the file, runs the tests, commits the merge and has
it checked; the implementer is not asked, and the work is not judged
again."
  (let (moved)
    (kiai-autopilot-test--run
     "resolve-check: add hello" '(:agents ("local" "checker") :remix "off" :resolve "local")
     (lambda (run to-main)
       (when (and (not moved) (equal (plist-get run :step) "check"))
         (funcall to-main "hi from main\n")
         (setq moved t)))
     (lambda (run socket repo)
       (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log)))
             (tasks (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
         (should (equal (plist-get run :status) "done"))
         (should moved)
         (should (cl-some (lambda (l) (string-match-p "\\`The work conflicts with main, which moved on; [a-z]+, on this computer, resolves it (hello\\.txt)\\'" l)) log))
         (should (cl-some (lambda (l) (string-match-p "\\`[a-z]+ resolved the conflicts in hello\\.txt\\'" l)) log))
         (should-not (member "The work conflicts with main, which moved on; local resolves it (hello.txt)" log))
         (should (string-prefix-p "Merged into main" (car (last log))))
         ;; The implementer worked once; one resolver, one judge, two checks.
         (should (= 1 (plist-get (seq-find (lambda (x) (equal (plist-get x :role) "implementer")) tasks) :turns)))
         (should (equal (mapcar (lambda (x) (plist-get x :role)) tasks)
                        '("implementer" "verifier" "judge" "resolver" "verifier")))
         (let ((resolver (nth 3 tasks)))
           (should (string-search "## Conflict 1, in hello.txt" (plist-get resolver :prompt)))
           (should (string-search (format "%s resolved the conflicts in hello.txt" (plist-get resolver :agent))
                                  (plist-get (nth 4 tasks) :prompt))))
         (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello\nhi from main"))
         (should (string-empty-p (kiai-kernel--out (kiai-kernel--git repo "status" "--porcelain")))))))))

(ert-deftest kiai-autopilot-tells-a-check-which-program-ran-the-tests ()
  "A check is told the program kiAI's own run of the tests found, when it
is in a folder of the PATH the kernel started with: the agent's own
shell may find another one, without what the tests need."
  (let* ((bin (directory-file-name (file-truename (make-temp-file "kiai-at-bin-" t))))
         ;; On MS-Windows a program is a file with a suffix such as .exe.
         (py (expand-file-name (if (eq system-type 'windows-nt) "python3.exe" "python3") bin))
         (kiai-start-path (string-join (list bin "/usr/bin" "/bin") path-separator)))
    (unwind-protect
        (progn
          (with-temp-file py (insert "#!/bin/sh\n"))
          (set-file-modes py #o755)
          (make-directory (expand-file-name "tool" bin))
          (let ((kiai-kernel--config '(:test "python3 -m pytest -q tests")))
            (should (equal (kiai-autopilot--tests-program) py))
            (should (string-search (format "kiAI ran them with `%s`: use that one if the `python3` your shell finds" py)
                                   (kiai-autopilot--tests-note))))
          ;; A program of the system, a folder, a path and an assignment
          ;; name no program to tell.
          (dolist (test '("make check" "tool run" "./run-tests.sh" "PYTHONPATH=. python3 -m pytest" ""))
            (let ((kiai-kernel--config (list :test test)))
              (should-not (kiai-autopilot--tests-program))
              (should (string-suffix-p "run anything else you need." (kiai-autopilot--tests-note))))))
      (delete-directory bin t))))

;; Hand an issue over again (#112)
(ert-deftest kiai-autopilot-takes-on-again-an-issue-named-whose-run-stopped ()
  "An issue a run took on is left out of `kiai auto'.  Named by a person,
it is taken on again when its last run was stopped; when that run waits
for a person, the error says how to stop it; a run at work or done
keeps it out.  A branch an earlier run left is not taken again."
  (let* ((issue '(:ref "#12" :title "Fix it" :body "" :labels nil))
         (kiai-kernel--config (kiai-kernel-default-config))
         (kiai-autopilot--runs (list (list :id "a1" :issue "#12" :status "stopped"))))
    (should (string-match-p "taken on by the run a1 already (stopped)" (kiai-autopilot--left-out issue)))
    (should-not (kiai-autopilot--left-out issue t))
    (should (equal (kiai-autopilot--issues-named '("#12") (list issue)) (list issue)))
    (should-not (kiai-autopilot-issues-to-take (list issue)))
    ;; The last run for the issue is the one that counts.
    (setq kiai-autopilot--runs (list (list :id "a1" :issue "#12" :status "stopped")
                                     (list :id "a2" :issue "#12" :status "needs_you")))
    (should (equal (kiai-autopilot--left-out issue t)
                   "waits for you in the run a2: stop that run (`kiai auto stop a2`), then name the issue again"))
    (should-error (kiai-autopilot--issues-named '("#12") (list issue)))
    (dolist (status '("running" "queued" "done"))
      (setq kiai-autopilot--runs (list (list :id "a3" :issue "#12" :status status)))
      (should (string-match-p "taken on by the run a3 already" (kiai-autopilot--left-out issue t))))
    ;; Stopping a run that is done changes nothing (#117).
    (setq kiai-autopilot--runs (list (list :id "a4" :issue "#12" :status "done")))
    (kiai-autopilot-stop "a4")
    (should (equal (plist-get (car kiai-autopilot--runs) :status) "done")))
  (let* ((repo (directory-file-name (file-truename (make-temp-file "kiai-at-br-" t))))
         (kiai-kernel-root repo))
    (unwind-protect
        (progn
          (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")
                          ("commit" "-q" "--allow-empty" "-m" "init") ("branch" "fix/12-fix-it")))
            (apply #'kiai-kernel--git repo args))
          (should (equal (kiai-autopilot--free-branch "fix/12-fix-it" "a2") "fix/12-fix-it-a2"))
          (should (equal (kiai-autopilot--free-branch "fix/13-other" "a2") "fix/13-other")))
      (delete-directory repo t))))

(ert-deftest kiai-autopilot-runs-the-tests-before-a-check ()
  "The implementer's first work fails the project's tests: kiAI sends it
straight back, with what the tests said, without a check and without an
issue; the fix passes them, is checked and judged, and merged."
  (kiai-autopilot-test--run
   "redtest-check: add hello" '(:agents ("local" "checker"))
   nil
   (lambda (run socket repo)
     (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log)))
           (tasks (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
       (should (equal (plist-get run :status) "done"))
       (should (member "The tests failed; fixing, round 1" log))
       (should (= 1 (plist-get run :round)))
       (should (equal (append (plist-get run :issues) nil) nil))
       (should (equal (mapcar (lambda (x) (plist-get x :role)) tasks) '("implementer" "verifier" "judge")))
       ;; The only issue is the goal's.
       (should (equal (mapcar (lambda (r) (plist-get r :id)) (kiai-rpc socket "memory.list" (list :kind "issue")))
                      '("I1")))
       (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello"))))))

(ert-deftest kiai-autopilot-records-smaller-points-for-later ()
  "The check passes the work and lists a smaller point: the work is
merged at once, with no round of fixes, and the point becomes an issue
of its own, which `kiai auto' takes on later."
  (kiai-autopilot-test--run
   "followup-check: add hello" '(:agents ("local" "checker"))
   nil
   (lambda (run socket repo)
     (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log)))
           (issues (kiai-rpc socket "memory.list" (list :kind "issue"))))
       (should (equal (plist-get run :status) "done"))
       (should (= 0 (plist-get run :round)))
       (should (equal (plist-get run :follow_up) "I2"))
       (should (member "Smaller points, for later: I2" log))
       (should (equal (sort (mapcar (lambda (r) (list (plist-get r :id) (plist-get r :status))) issues)
                            (lambda (a b) (string< (car a) (car b))))
                      '(("I1" "resolved") ("I2" "open"))))
       (let ((body (plist-get (kiai-rpc socket "memory.get" (list :id "I2")) :body)))
         (should (string-search "- say who hello.txt greets" body))
         (should-not (string-search "- none" body)))
       (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello"))))))

(ert-deftest kiai-autopilot-tests-work-joined-with-work-merged-meanwhile ()
  "Other work reaches main while the work is checked, and joins it
without a conflict, but the two fail the tests together: kiAI brings
main in and runs the tests before shipping, sends the work back, and
merges it only once the tests pass with both."
  (let ((moved nil))
    (kiai-autopilot-test--run
     "joined-check: add hello" '(:agents ("local" "checker"))
     (lambda (run to-main)
       (when (and (not moved) (equal (plist-get run :step) "check"))
         (setq moved t)
         (funcall to-main "hello.txt must say joined\n" "rule.txt")))
     (lambda (run _socket repo)
       (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
         (should moved)
         (should (equal (plist-get run :status) "done"))
         (should (seq-some (lambda (l) (string-prefix-p "Brought main into the work" l)) log))
         (should (member "The tests failed; fixing, round 1" log))
         (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello\njoined"))
         (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:rule.txt"))
                        "hello.txt must say joined"))))
     ;; Python, not a shell: the test command runs in cmd.exe on MS-Windows.
     "python3 -c \"import os, sys; t = open('hello.txt').read(); sys.exit(0 if 'joined' in t or not os.path.exists('rule.txt') else 1)\"")))

;; Conflicts where both sides only added lines

(defun kiai-autopilot-test--conflict (ours theirs &optional new)
  "A repository merging THEIRS into OURS, the texts of f.txt, with diff3.
The base has f.txt as \"a\\nb\\n\", or with NEW, no f.txt.  Return its root."
  (let ((dir (kiai-autopilot-test--repo)))
    (unless new
      (with-temp-file (expand-file-name "f.txt" dir) (insert "a\nb\n"))
      (kiai-kernel--git dir "add" "f.txt")
      (kiai-kernel--git dir "commit" "-qm" "base"))
    (kiai-kernel--git dir "checkout" "-q" "-b" "other")
    (with-temp-file (expand-file-name "f.txt" dir) (insert theirs))
    (kiai-kernel--git dir "add" "f.txt")
    (kiai-kernel--git dir "commit" "-qm" "theirs")
    (kiai-kernel--git dir "checkout" "-q" "main")
    (with-temp-file (expand-file-name "f.txt" dir) (insert ours))
    (kiai-kernel--git dir "add" "f.txt")
    (kiai-kernel--git dir "commit" "-qm" "ours")
    (should-not (kiai-kernel--ok (kiai-kernel--git dir "-c" "merge.conflictStyle=diff3" "merge" "--no-edit" "other")))
    dir))

(ert-deftest kiai-autopilot-joins-lines-that-both-sides-added ()
  "Both sides added lines at the same place: both are kept, this side's
first, and a heading both added once.  Where a side changed a line,
or both created the file, nothing is joined and the file is left as
git wrote it."
  (let* ((read (lambda (dir) (with-temp-buffer (insert-file-contents (expand-file-name "f.txt" dir))
                                               (buffer-string))))
         (dir (kiai-autopilot-test--conflict "a\nmine\nb\n" "a\ntheirs\nmore\nb\n")))
    (should (kiai-autopilot-join-additions dir '("f.txt")))
    (should (equal (funcall read dir) "a\nmine\ntheirs\nmore\nb\n"))
    ;; Tests added at the end of the file, which begin alike: each is kept whole.
    (setq dir (kiai-autopilot-test--conflict "a\nb\n@case([\n  1])\ndef f():\n  pass\n"
                                             "a\nb\n@case([\n  2])\ndef g():\n  pass\n"))
    (should (kiai-autopilot-join-additions dir '("f.txt")))
    (should (equal (funcall read dir)
                   "a\nb\n@case([\n  1])\ndef f():\n  pass\n@case([\n  2])\ndef g():\n  pass\n"))
    ;; The same heading, and an entry under it, on each side: one heading.
    (setq dir (kiai-autopilot-test--conflict "News\n----\n\n* mine\n\na\nb\n" "News\n----\n\n* theirs\n\na\nb\n"))
    (should (kiai-autopilot-join-additions dir '("f.txt")))
    (should (equal (funcall read dir) "News\n----\n\n* mine\n\n* theirs\n\na\nb\n"))
    ;; A line changed on both sides.
    (setq dir (kiai-autopilot-test--conflict "a\nmine\n" "a\ntheirs\n"))
    (let ((before (funcall read dir)))
      (should-not (kiai-autopilot-join-additions dir '("f.txt")))
      (should (equal (funcall read dir) before)))
    ;; Both created the file.
    (setq dir (kiai-autopilot-test--conflict "mine\n" "theirs\n" t))
    (let ((before (funcall read dir)))
      (should (string-search "|||||||" before))
      (should-not (kiai-autopilot-join-additions dir '("f.txt")))
      (should (equal (funcall read dir) before)))))

(ert-deftest kiai-autopilot-keeps-what-both-added-without-a-new-check ()
  "Other work reaches main during the check and adds a line where the
run's work added one.  kiAI keeps both lines, as git does with a clean
merge: the tests run, and the work is merged with no resolver, no
second check and no second judgment."
  (let (moved)
    (kiai-autopilot-test--run
     "added-check: add hello" '(:agents ("local" "checker") :remix "off")
     (lambda (run to-main)
       (when (and (not moved) (equal (plist-get run :step) "check"))
         (funcall to-main "one\nfrom main\n" "a.txt")
         (setq moved t)))
     (lambda (run socket repo)
       (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log)))
             (tasks (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
         (unless (equal (plist-get run :status) "done")
           (dolist (l log) (message "run log: %s" l)))
         (should moved)
         (should (equal (plist-get run :status) "done"))
         (should (member "Kept the lines that this work and main both added (a.txt)" log))
         (should-not (seq-some (lambda (l) (string-prefix-p "The work conflicts with" l)) log))
         (should (equal (mapcar (lambda (x) (plist-get x :role)) tasks) '("implementer" "verifier" "judge")))
         (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:a.txt")) "one\nfrom the work\nfrom main"))
         (should (string-prefix-p "Merged into main" (car (last log))))
         (should (string-empty-p (kiai-kernel--out (kiai-kernel--git repo "status" "--porcelain")))))))))

;; Agents that hit the limit of their plan

(ert-deftest kiai-autopilot-reads-when-a-limit-ends ()
  "The time a usage limit ends, from the error of the agent."
  (let* ((now (float-time (encode-time (list 0 30 16 23 12 2026 nil -1 nil))))
         (at (lambda (h m &optional day)
               (float-time (encode-time (list 0 m h (or day 23) 12 2026 nil -1 nil))))))
    (should (equal (kiai-autopilot-limit-until
                    "Codex: You\u2019ve hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/settings/usage to purchase more credits or try again at 7:05 PM." now)
                   (funcall at 19 5)))
    (should (equal (kiai-autopilot-limit-until "You've hit your limit \u00b7 resets 3am (Asia/Tokyo)" now)
                   (funcall at 3 0 24)))
    (should (equal (kiai-autopilot-limit-until "Claude AI usage limit reached|1798000000" (- 1798000000 600.0))
                   1798000000.0))
    (should (equal (kiai-autopilot-limit-until "Rate limit exceeded" now) (+ now 3600)))
    (should-not (kiai-autopilot-limit-until "Local model: Loading model" now))
    (should-not (kiai-autopilot-limit-until nil now))))

(ert-deftest kiai-autopilot-checks-again-when-an-agent-hits-its-limit ()
  "The agent that checks the work hits its usage limit: it rests until
the time it names, another agent checks the work, and the run is
merged with no person."
  (clrhash kiai-autopilot--resting)
  (unwind-protect
      (kiai-autopilot-test--run
       "limit-check: add hello" '(:agents ("checker" "local") :remix "off")
       nil
       (lambda (run socket repo)
         (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log)))
               (tasks (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
           (unless (equal (plist-get run :status) "done")
             (dolist (l log) (message "run log: %s" l)))
           (should (equal (plist-get run :status) "done"))
           (should (seq-some (lambda (l) (string-match-p "\\`checker hit its usage limit and rests until 19:05; checking again\\'" l))
                             log))
           (let ((checks (seq-filter (lambda (x) (equal (plist-get x :role) "verifier")) tasks)))
             (should (equal (mapcar (lambda (x) (list (plist-get x :agent) (plist-get x :status))) checks)
                            '(("checker" "failed") ("local" "done")))))
           (should (string-prefix-p "Merged into main" (car (last log))))
           (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello")))))
    (clrhash kiai-autopilot--resting)))

(ert-deftest kiai-autopilot-leaves-the-merge-to-a-person ()
  "With :merge \"human\" there is no judge: the work that passes its check
is committed on its branch, and the run ends there, for a person."
  (kiai-autopilot-test--run
   '(:goal "redtest-check: add hello" :merge "human") '(:agents ("local" "checker"))
   nil
   (lambda (run socket repo)
     (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
       (should (equal (plist-get run :status) "done"))
       (should (string-prefix-p "Ready for you to merge: feature/" (car (last log))))
       (should-not (member "judge" (mapcar (lambda (x) (plist-get x :role))
                                           (plist-get (kiai-rpc socket "state") :tasks))))
       (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" (concat (plist-get run :branch) ":hello.txt")))
                      "hello"))
       (should-not (kiai-kernel--ok (kiai-kernel--git repo "show" "main:hello.txt")))))))

(provide 'kiai-autopilot-tests)
;;; kiai-autopilot-tests.el ends here
