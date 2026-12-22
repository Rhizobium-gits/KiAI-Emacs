;;; kiai-review-tests.el --- Tests for kiAI's reviews of pull requests  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Auralune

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-review-tests.el -f ert-run-tests-batch-and-exit
;; The last test reviews a pull request with scripts/fake-llama.py in
;; place of llama-server, scripts/fake-gh.py in place of the GitHub CLI,
;; and a bare repository as the remote.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-review)

(defun kiai-review-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-rt-" t)))))
    (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(ert-deftest kiai-review-verdicts-and-choices ()
  "Verdicts, what is posted, and which pull request is reviewed next."
  (should (equal (kiai-review-verdict "REVIEW: LOOKS GOOD\nFine.") "good"))
  (should (equal (kiai-review-verdict "**REVIEW: CHANGES SUGGESTED**\n- a.py:3") "changes"))
  (should-not (kiai-review-verdict "I looked at it."))
  (should (equal (kiai-autopilot-scrub (concat "In " (expand-file-name "~/.kiai/x") ".")) "In ~/.kiai/x."))
  (let ((text (kiai-autopilot-review-text "Review: looks good" '(:id "t9" :agent "local" :summary " Fine. "))))
    (should (equal text "### Review: looks good\n\nFine.\n\nBy local in kiAI (task t9).\n")))
  ;; What it said before its verdict is not part of its answer.
  (should (string-prefix-p "### Review: looks good\n\n**REVIEW: LOOKS GOOD**\nFine."
                           (kiai-autopilot-review-text "Review: looks good"
                                                       '(:id "t9" :agent "local"
                                                         :summary "Let me look.\n\n**REVIEW: LOOKS GOOD**\nFine."))))
  (let ((kiai-autopilot--runs '((:id "a1" :branch "feature/3-x")))
        (kiai-review--reviews '((:number 4 :head "bbb")))
        (prs '((:number 2 :headRefOid "aaa" :headRefName "draft" :isDraft t)
               (:number 3 :headRefOid "ccc" :headRefName "feature/3-x" :isDraft :false)
               (:number 4 :headRefOid "bbb" :headRefName "docs" :isDraft :false)
               (:number 5 :headRefOid "ddd" :headRefName "fix/y" :isDraft :false))))
    ;; Not a draft, not the autopilot's, not a head already reviewed.
    (should (equal (plist-get (kiai-review-next prs) :number) 5))
    ;; A new push to #4 is a new head: reviewed again.
    (should (equal (plist-get (kiai-review-next (list (list :number 4 :headRefOid "eee" :headRefName "docs"
                                                            :isDraft :false)))
                              :number)
                   4))
    (should-not (kiai-review-next (seq-take prs 3)))))

(ert-deftest kiai-review-shows-whole-files-of-the-diff ()
  "The diff a reviewer is shown holds whole files, up to a limit; the
files past it are named."
  (let* ((repo (kiai-review-test--repo))
         (since (kiai-kernel-git-head repo)))
    (with-temp-file (expand-file-name "a.txt" repo) (insert "one\nmore\n"))
    (with-temp-file (expand-file-name "b.txt" repo) (insert "two\n"))
    (kiai-kernel--git repo "add" ".")
    (kiai-kernel--git repo "commit" "-qm" "Two files")
    ;; Whatever the person's git prints by default.
    (kiai-kernel--git repo "config" "diff.noprefix" "true")
    (let ((head (kiai-kernel-git-head repo)))
      (pcase-let ((`(,text . ,left) (kiai-review--diff repo since head 100000)))
        (should (string-prefix-p "diff --git a/a.txt b/a.txt\n" text))
        (should (string-search "\ndiff --git a/b.txt b/b.txt\n" text))
        (should (string-suffix-p "+two" text))
        (should-not left))
      (pcase-let ((`(,text . ,left) (kiai-review--diff repo since head 150)))
        (should (string-prefix-p "diff --git a/a.txt b/a.txt\n" text))
        (should-not (string-search "b.txt" text))
        (should (equal left '("b.txt"))))
      (pcase-let ((`(,text . ,left) (kiai-review--diff repo since head 10)))
        (should (equal text ""))
        (should (equal left '("a.txt" "b.txt"))))
      ;; git quotes a path with a space in it; the name is still found.
      (with-temp-file (expand-file-name "x y.txt" repo) (insert "three\n"))
      (kiai-kernel--git repo "add" ".")
      (kiai-kernel--git repo "commit" "-qm" "A space")
      (should (equal (cdr (kiai-review--diff repo head (kiai-kernel-git-head repo) 10)) '("x y.txt"))))))

(ert-deftest kiai-review-runs-the-tests-itself ()
  "kiAI runs the project's tests for a review, and says how they went:
passed, failed with the end of what they printed, or none set."
  (let* ((dir (make-temp-file "kiai-rt-tests-" t))
         (pass "git --version")
         (fail (if (eq system-type 'windows-nt) "echo broke& exit 3" "echo broke; exit 3"))
         (got nil)
         (run (lambda (test)
                (setq got nil)
                (let ((kiai-kernel--config (and test (list :test test))))
                  (kiai-review--run-tests dir (lambda (text) (setq got text))))
                (with-timeout (10 (error "the tests did not end"))
                  (while (null got) (accept-process-output nil 0.05)))
                got)))
    (should (string-match-p (format "\\`Tests run by kiAI (`%s`): passed in [0-9.]+ s\\.\\'" (regexp-quote pass))
                            (funcall run pass)))
    (let ((text (funcall run fail)))
      (should (string-prefix-p (format "Tests run by kiAI (`%s`): failed (exit 3) in " fail) text))
      (should (string-suffix-p "\n\n```\nbroke\n```" text)))
    (should (equal (funcall run nil)
                   "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."))))

(ert-deftest kiai-review-reviews-a-pull-request-end-to-end ()
  "Pull request #5 is fetched, reviewed in a worktree of its own by the
model on this computer, and the review is posted on it; where GitHub refuses
a review, as a comment."
  (let* ((repo (kiai-review-test--repo))
         (origin (make-temp-file "kiai-rt-origin-" t))
         (home (make-temp-file "kiai-rt-home-" t))
         (scripts (expand-file-name "../scripts/" (directory-file-name kiai-lisp-directory)))
         (fake (expand-file-name "fake-llama.py" scripts))
         (gh-log (expand-file-name "gh.jsonl" home))
         (prs (expand-file-name "prs.json" home))
         (refuse (expand-file-name "no-review" home))
         (log (expand-file-name "request.json" home))
         (port (+ 47300 (random 600)))
         (process-environment (append (list (concat "KIAI_HOME=" home)
                                            (concat "KIAI_GH=" (combine-and-quote-strings (list "python3" (expand-file-name "fake-gh.py" scripts))))
                                            (concat "FAKE_GH_LOG=" gh-log)
                                            (concat "FAKE_GH_PRS=" prs)
                                            (concat "FAKE_GH_NO_REVIEW=" refuse)
                                            (concat "FAKE_LLAMA_LOG=" log))
                                      process-environment))
         (base (kiai-kernel-git-head repo))
         (server nil) head)
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (kiai-kernel--git origin "init" "-q" "--bare")
    (kiai-kernel--git repo "remote" "add" "origin" origin)
    (kiai-kernel--git repo "push" "-q" "-u" "origin" "main")
    ;; Someone else's pull request: a branch on the remote, and GitHub's
    ;; refs/pull/5/head.  This checkout has never seen it.
    (kiai-kernel--git repo "switch" "-q" "-c" "feature/hello")
    (with-temp-file (expand-file-name "hello.txt" repo) (insert "hello\n"))
    (kiai-kernel--git repo "add" "hello.txt")
    (kiai-kernel--git repo "commit" "-qm" "Add hello")
    (setq head (kiai-kernel-git-head repo))
    (kiai-kernel--git repo "push" "-q" "origin" "feature/hello" "HEAD:refs/pull/5/head" "HEAD:refs/pull/6/head"
                        "HEAD:refs/pull/7/head" "HEAD:refs/pull/8/head")
    (kiai-kernel--git repo "switch" "-q" "main")
    (kiai-kernel--git repo "branch" "-q" "-D" "feature/hello")
    (kiai-kernel--git repo "update-ref" "-d" "refs/remotes/origin/feature/hello")
    (with-temp-file prs
      (insert (kiai-json-write
               (vector (list :number 5 :title "Add hello" :body "Says hello."
                             :url "https://github.com/example/project/pull/5" :headRefOid head
                             :baseRefName "main" :headRefName "feature/hello" :isDraft :false)
                       (list :number 6 :title "silent-review: add hello" :body "The same."
                             :url "https://github.com/example/project/pull/6" :headRefOid head
                             :baseRefName "main" :headRefName "feature/hello" :isDraft :false)
                       (list :number 7 :title "plan-review: add hello" :body "The same."
                             :url "https://github.com/example/project/pull/7" :headRefOid head
                             :baseRefName "main" :headRefName "feature/hello" :isDraft :false)
                       (list :number 8 :title "long-review: add hello" :body "The same."
                             :url "https://github.com/example/project/pull/8" :headRefOid head
                             :baseRefName "main" :headRefName "feature/hello" :isDraft :false)))))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:test \"cat hello.txt\"
 :auto (:github t :agents (\"checker\"))
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-steps 8)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
                      port (expand-file-name "m.gguf" home))))
    (setq server (make-process :name "fake-llama" :command (list "python3" "-u" fake (number-to-string port))
                               :noquery t :connection-type 'pipe))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (review (lambda (id) (seq-find (lambda (r) (equal (plist-get r :id) id))
                                              (kiai-rpc socket "review.list"))))
               (wait (lambda (id)
                       (with-timeout (30 (error "review %s is still %s" id (plist-get (funcall review id) :status)))
                         (while (equal (plist-get (funcall review id) :status) "reviewing") (sleep-for 0.1)))
                       (funcall review id)))
               (calls (lambda () (with-temp-buffer
                                   (insert-file-contents gh-log)
                                   (mapcar #'kiai-json-read (split-string (buffer-string) "\n" t))))))
          (unwind-protect
              (let* ((r (kiai-rpc socket "review.start" (list :number 5)))
                     (tk (kiai-rpc socket "task.get" (list :id (plist-get r :task))))
                     done)
                (should (equal (plist-get r :agent) "checker"))
                (should (equal (plist-get r :head) head))
                (should (equal (plist-get r :since) base))
                ;; The worktree is the pull request's head; the diff, from where it left main.
                (should (equal (plist-get tk :role) "pr-reviewer"))
                (should (equal (plist-get tk :title) "Review #5: Add hello"))
                (should (string-search (format "compare them with commit `%s`" base) (plist-get tk :prompt)))
                (should (string-search "Says hello." (plist-get tk :prompt)))
                ;; It starts from the list of changed files, and the changes.
                (should (string-search "hello.txt | 1 +" (plist-get tk :prompt)))
                (should (string-search "```diff\ndiff --git a/hello.txt b/hello.txt\n" (plist-get tk :prompt)))
                (should (string-search "\n+hello\n```" (plist-get tk :prompt)))
                (should-not (string-search "are not shown above" (plist-get tk :prompt)))
                (setq done (funcall wait (plist-get r :id)))
                (setq tk (kiai-rpc socket "task.get" (list :id (plist-get r :task))))
                (should (equal (plist-get tk :base) head))
                (should (file-exists-p (expand-file-name "hello.txt" (plist-get tk :worktree))))
                (should (equal (plist-get done :status) "posted"))
                (should (equal (plist-get done :verdict) "changes"))
                ;; Posted as a review comment, without the home folder.
                (let* ((post (car (last (funcall calls))))
                       (body (plist-get post :body)))
                  (should (equal (seq-take (append (plist-get post :args) nil) 4) '("pr" "review" "5" "--comment")))
                  (should (string-prefix-p "### Review: changes suggested\n" body))
                  (should (string-search "hello.txt:1 says only \"hello\"" body))
                  (should (string-search "Checked in ~/.kiai/workspaces/x/worktrees/t1." body))
                  (should-not (string-search (expand-file-name "~") body))
                  (should (string-search (format "By checker in kiAI (task %s)." (plist-get r :task)) body))
                  ;; How the tests went, as kiAI ran them, comes first.
                  (should (string-match-p "\\`### Review: changes suggested\n\nTests run by kiAI (`cat hello.txt`): passed in [0-9.]+ s\\.\n\nREVIEW: CHANGES SUGGESTED\n"
                                          body)))
                ;; The reviewer is told that kiAI runs the tests.
                (should (string-search "kiAI runs the project's tests (`cat hello.txt`) when you finish"
                                       (plist-get (kiai-rpc socket "task.get" (list :id (plist-get r :task))) :prompt)))
                ;; The reviewer could read and run, not write or record.
                (let* ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string))))
                       (names (mapcar (lambda (tl) (plist-get (plist-get tl :function) :name)) (plist-get req :tools))))
                  (should (member "run" names))
                  (dolist (n '("write_file" "edit_file" "memory_update" "memory_add"))
                    (should-not (member n names))))
                ;; GitHub refuses the review: it goes on as a comment.
                (with-temp-file refuse)
                (let ((again (funcall wait (plist-get (kiai-rpc socket "review.start" (list :number 5)) :id))))
                  (should (equal (plist-get again :status) "posted"))
                  (should (equal (mapcar (lambda (c) (string-join (seq-take (append (plist-get c :args) nil) 2) " "))
                                         (last (funcall calls) 2))
                                 '("pr review" "pr comment"))))
                ;; No verdict (a tool call written as text, when asked for the
                ;; answer): nothing is posted, and the review failed.
                (let* ((n (length (funcall calls)))
                       (silent (funcall wait (plist-get (kiai-rpc socket "review.start" (list :number 6)) :id)))
                       (tk (kiai-rpc socket "task.get" (list :id (plist-get silent :task)))))
                  (should (equal (plist-get silent :status) "failed"))
                  (should (string-search "gave no verdict, so nothing was posted" (plist-get silent :note)))
                  (should-not (string-search "tool_call" (plist-get tk :summary)))
                  (should (equal (mapcar (lambda (c) (string-join (seq-take (append (plist-get c :args) nil) 2) " "))
                                         (nthcdr n (funcall calls)))
                                 '("pr view"))))
                ;; Its commands are refused, and its answer is a plan: it can
                ;; still run the test, it is asked again, and its verdict is
                ;; posted without the plan.
                (delete-file refuse)
                (let* ((plan (funcall wait (plist-get (kiai-rpc socket "review.start" (list :number 7)) :id)))
                       (tk (kiai-rpc socket "task.get" (list :id (plist-get plan :task))))
                       (ran (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                        (kiai-rpc socket "task.transcript" (list :id (plist-get plan :task)))))
                       (post (car (last (funcall calls)))))
                  (should (equal (plist-get plan :status) "posted"))
                  (should (equal (plist-get plan :verdict) "good"))
                  (should (= 8 (length ran)))
                  (should (string-search "use list_files, read_file and search" (plist-get (nth 0 ran) :detail)))
                  (should-not (string-search "commands refused" (plist-get (nth 1 ran) :detail)))
                  (should (string-search "that is 6 commands refused" (plist-get (nth 5 ran) :detail)))
                  (should (string-search "hello" (plist-get (nth 6 ran) :detail)))
                  (should-not (string-prefix-p "Not run" (plist-get (nth 7 ran) :detail)))
                  (should (string-search "Let me run the tests first." (plist-get tk :summary)))
                  (should (equal (seq-take (append (plist-get post :args) nil) 3) '("pr" "review" "7")))
                  (should (string-match-p "\\`### Review: looks good\n\nTests run by kiAI (`cat hello.txt`): passed in [0-9.]+ s\\.\n\nREVIEW: LOOKS GOOD\n"
                                          (plist-get post :body))))
                ;; A review longer than a task keeps: its verdict at the start
                ;; and its end are kept, and posted; its middle is left out.
                (let* ((long (funcall wait (plist-get (kiai-rpc socket "review.start" (list :number 8)) :id)))
                       (body (plist-get (car (last (funcall calls))) :body)))
                  (should (equal (plist-get long :status) "posted"))
                  (should (equal (plist-get long :verdict) "changes"))
                  (should (string-search "\n\nREVIEW: CHANGES SUGGESTED\n- Point 1: " body))
                  (should (string-match-p "why\\.\n\n…\n\n- Point [0-9]+: hello" body))
                  (should (string-search "- Point 450: hello.txt could say who it greets, and why.\nThat is all." body))
                  (should-not (string-search "- Point 100: " body)))
                (should (string-search "number of a pull request"
                                       (condition-case e (progn (kiai-rpc socket "review.start" (list :number 0)) "")
                                         (error (error-message-string e)))))
                (should (= 5 (length (kiai-rpc socket "review.list")))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(provide 'kiai-review-tests)
;;; kiai-review-tests.el ends here
