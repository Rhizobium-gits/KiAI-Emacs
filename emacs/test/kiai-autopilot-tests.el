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
  "Implementing goes to the agent :roles names, checking and judging to
the model on this computer; busy, full and checked agents give way."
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
    ;; Checking: a model on this computer, and not the one whose work it is.
    (should (equal (car (kiai-autopilot-pick "check")) "local"))
    (should (string-search "runs on this computer" (cdr (kiai-autopilot-pick "check"))))
    (should (equal (car (kiai-autopilot-pick "check" "local")) "checker"))
    ;; Busy agents give way; a full model on this computer is passed over.
    (setq kiai-kernel--tasks (list (list :id "t1" :agent "cloud" :status "running")
                                   (list :id "t2" :agent "local" :status "running")
                                   (list :id "t3" :agent "local" :status "queued")))
    (should (equal (car (kiai-autopilot-pick "implement")) "cloud"))
    (should (equal (car (kiai-autopilot-pick "check")) "checker"))
    (should (equal (car (kiai-autopilot-pick "judge" "checker")) "cloud"))
    (setq kiai-kernel--tasks (append kiai-kernel--tasks (list (list :id "t4" :agent "cloud" :status "running")
                                                              (list :id "t5" :agent "cloud" :status "running"))))
    (should (equal (car (kiai-autopilot-pick "implement")) "checker"))
    (should (string-search "cloud is busy" (cdr (kiai-autopilot-pick "implement"))))
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :auto '(:agents ("nobody")))))
      (should-not (kiai-autopilot-pick "check")))))

(ert-deftest kiai-autopilot-runs-a-goal-to-a-merge ()
  "One goal: issue, work, a failed check that becomes an issue, a fix, a
passed check, one commit on feature/1-..., a pull request, a judge who
says no (an issue, a fix, a check, a second commit), a judge who says
yes, and a squash merge that deletes the branch."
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
 :local (:port %d :model %S :server \"python3\" :idle 1)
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
                (should (equal (append (plist-get run :issues) nil) '("#2" "#4")))
                (should (= (plist-get run :pr_number) 3))
                (should (equal (plist-get run :branch) "feature/1-auto-check-add-hello"))
                (should (= (length (plist-get run :checks)) 3))
                ;; Who worked: the implementer, and another agent for checks and the judge.
                (let ((tasks (plist-get (kiai-rpc socket "state") :tasks)))
                  (should (equal (mapcar (lambda (x) (list (plist-get x :role) (plist-get x :agent))) tasks)
                                 '(("implementer" "local") ("verifier" "checker") ("verifier" "checker")
                                   ("judge" "checker") ("verifier" "checker") ("judge" "checker")))))
                ;; GitHub: two issues, a pull request that closes both, a review
                ;; for each check and judgment once it is open, a squash merge.
                (setq calls (with-temp-buffer
                              (insert-file-contents gh-log)
                              (mapcar #'kiai-json-read (split-string (buffer-string) "\n" t))))
                (should (equal (mapcar (lambda (c) (string-join (seq-take (append (plist-get c :args) nil) 2) " ")) calls)
                               '("issue create" "issue create" "pr create" "pr review" "pr review" "issue create"
                                 "pr review" "pr edit" "pr review" "api -X")))
                (let ((pr (nth 2 calls)))
                  (should (member "feat: auto-check: add hello" (append (plist-get pr :args) nil)))
                  (dolist (s '("## Summary" "## How to test" "cat hello.txt" "Closes #1" "Closes #2"
                               "posted below, as reviews"))
                    (should (string-search s (plist-get pr :body)))))
                ;; The reviews: the check that let it ship, the judge's no, the
                ;; check of the fix, the judge's yes; on pull request 3, as comments.
                (cl-loop for (i heading) in '((3 "### Check: passed\n") (4 "### Judge: do not merge\n")
                                              (6 "### Check: passed\n") (8 "### Judge: merge\n"))
                         for c = (nth i calls)
                         do (should (equal (seq-take (append (plist-get c :args) nil) 4) '("pr" "review" "3" "--comment")))
                         do (should (string-prefix-p heading (plist-get c :body)))
                         do (should (string-search "By checker in kiAI (task " (plist-get c :body))))
                ;; Nothing posted names this computer's home folder.
                (dolist (c calls)
                  (should-not (string-search (expand-file-name "~") (or (plist-get c :body) ""))))
                ;; The description gained the issue the judge's no became.
                (should (string-search "Closes #4" (plist-get (nth 7 calls) :body)))
                (let ((merge (append (plist-get (nth 9 calls) :args) nil)))
                  (should (member "repos/{owner}/{repo}/pulls/3/merge" merge))
                  (should (member "merge_method=squash" merge))
                  (should (member "commit_title=feat: auto-check: add hello (#3)" merge))
                  (should (cl-some (lambda (a) (and (string-prefix-p "commit_message=" a)
                                                    (string-search "Closes #1\nCloses #2\nCloses #4" a)))
                                   merge)))
                ;; The commit on the pushed branch, and the branch gone afterwards.
                ;; Two commits on the branch: the work (the check's problems were
                ;; fixed before it was shipped), then the fix for the judge.
                (let ((c (plist-get run :commit)))
                  (should (string-prefix-p "fix: address the problems in #4\n"
                                           (kiai-kernel--out (kiai-kernel--git origin "log" "-1" "--format=%B" c))))
                  (let ((first (kiai-kernel--out (kiai-kernel--git origin "log" "-1" "--format=%B" (concat c "^")))))
                    (should (string-prefix-p "feat: auto-check: add hello\n" first))
                    (should (string-search "Closes #1\nCloses #2" first)))
                  (should (equal (kiai-kernel--out (kiai-kernel--git origin "rev-parse" (concat c "^^")))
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
 :local (:port %d :model %S :server \"python3\" :idle 1)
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
                (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello"))
                (should (string-prefix-p "feat: dispute-check: add hello"
                                         (kiai-kernel--out (kiai-kernel--git repo "log" "-1" "--format=%s" "main")))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-autopilot-remixes-work-that-fails ()
  "A check fails the work; another agent gets a copy of it and fixes the
copy while the implementer fixes its own; both pass; an agent compares
them and picks the remix, which is merged into main."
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
 :local (:port %d :model %S :server \"python3\" :idle 1 :slots 4)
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
                  (should (cl-some (lambda (l) (string-prefix-p "Both attempts passed the check; comparing them" l)) log))
                  (should (cl-some (lambda (l) (string-prefix-p "Keeping the work of rival" l)) log))
                  (should (string-prefix-p "Merged into main" (car (last log)))))
                (let* ((tasks (append (plist-get (kiai-rpc socket "state") :tasks) nil))
                       (first (seq-find (lambda (x) (equal (plist-get x :agent) "local")) tasks))
                       (remix (kiai-rpc socket "task.get" (list :id (plist-get run :remix)))))
                  ;; The work, a check, the remix, a check of each, the pick, the judge.
                  (should (equal (mapcar (lambda (x) (plist-get x :role)) tasks)
                                 '("implementer" "verifier" "implementer" "verifier" "verifier" "picker" "judge")))
                  (should (equal (plist-get (nth 2 tasks) :agent) "rival"))
                  ;; No agent checks its own work, and the remixer does not compare.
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
 :local (:port %d :model %S :server \"python3\" :idle 1 :slots 4)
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
  "Other work reaches main twice while a run works: during its check, so
that its work conflicts when it is committed, and during its judgment,
so that it conflicts when it is merged.  Each time kiAI merges main into
the work, the implementer resolves the conflict, and the work goes round
again; the person's checkout is never left half merged."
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
 :auto (:agents (\"local\" \"checker\") :remix \"off\")
 :local (:port %d :model %S :server \"python3\" :idle 1)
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
                    (pcase (list (plist-get run :step) moved)
                      ('("check" nil) (funcall to-main "hi from main\n") (setq moved 1))
                      ('("judging" 1) (funcall to-main "hi from main\nbye from main, changed\n") (setq moved 2)))
                    (sleep-for 0.05)))
                (let ((log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))))
                  (unless (equal (plist-get run :status) "done")
                    (dolist (l log) (message "run log: %s" l)))
                  (should (equal (plist-get run :status) "done"))
                  (should (= 2 (cl-count "The work conflicts with main, which moved on; local resolves it (hello.txt)"
                                         log :test #'equal)))
                  (should (string-prefix-p "Merged into main" (car (last log)))))
                (should (= moved 2))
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

(provide 'kiai-autopilot-tests)
;;; kiai-autopilot-tests.el ends here
