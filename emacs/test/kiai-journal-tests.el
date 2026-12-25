;;; kiai-journal-tests.el --- Tests of `kiai auto' on the open issues, and the journal  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-journal-tests.el -f ert-run-tests-batch-and-exit
;; The runs use scripts/fake-llama.py in place of llama-server, and
;; scripts/fake-gh.py in place of the GitHub CLI.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai-journal)

(defun kiai-journal-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-jt-" t)))))
    (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(defmacro kiai-journal-test--with-kernel (config env &rest body)
  "Run BODY with `socket' and `repo' bound, a kernel running on a new repo.
CONFIG is the text of its config.eld, with %d for the port of a fake
llama-server and %S for its model; ENV is added to the environment."
  (declare (indent 2))
  `(let* ((repo (kiai-journal-test--repo))
          (home (make-temp-file "kiai-jt-home-" t))
          (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
          (process-environment (append (list (concat "KIAI_HOME=" home)) ,env process-environment))
          (server nil))
     (unless (and (executable-find "python3") (file-exists-p fake))
       (ert-skip "python3 is needed for scripts/fake-llama.py"))
     (setq server (kiai-test-fake-llama fake))
     (with-temp-file (expand-file-name "m.gguf" home))
     (make-directory (expand-file-name ".kiai" repo))
     (with-temp-file (expand-file-name ".git/info/exclude" repo) (insert ".kiai/\n"))
     (with-temp-file (expand-file-name ".kiai/config.eld" repo)
       (insert (format ,config (process-get server :port) (expand-file-name "m.gguf" home))))
     (unwind-protect
         (let ((socket (cdr (kiai-ensure-kernel repo))))
           (ignore socket)
           (unwind-protect (progn ,@body)
             (kiai-rpc socket "shutdown")
             (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
       (delete-process server))))

(defun kiai-journal-test--wait (what pred secs)
  "Wait up to SECS seconds until PRED gives non-nil; return it.
WHAT says what was waited for, if it never comes."
  (let (v)
    (with-timeout (secs (error "Waited %d s for %s" secs what))
      (while (not (setq v (funcall pred))) (sleep-for 0.2)))
    v))

(ert-deftest kiai-journal-the-facts-as-text ()
  "The facts read as a person would want them; nothing new is nothing."
  (let ((text (kiai-journal-facts-text
               (list :since "2026-12-22T10:00:00+09:00" :until "2026-12-23T11:30:00+09:00"
                     :runs (list (list :id "a1" :status "done" :title "Add --json" :issue "#4" :pr "#7"
                                       :round 1 :minutes 12.4 :step "done" :last "Merged into main (#7)")
                                 (list :id "a2" :status "needs_you" :title "Fix the crash" :issue "#5" :pr ""
                                       :round 3 :minutes 40.0 :step "work"
                                       :last "The check found problems, and 3 rounds of fixes are used up")
                                 (list :id "a3" :status "queued" :title "Add docs" :issue "#6" :pr ""
                                       :round 0 :minutes 0.0 :step "implement" :last ""))
                     :commits '("abc1234 feat: add --json (#7)")
                     :issues (list (list :ref "#5" :title "Fix the crash" :follow_up nil)
                                   (list :ref "#8" :title "Follow-ups from #4" :follow_up t))
                     :to_take 1
                     :tokens '(("claude" . 1234567) ("local" . 45000))))))
    (should (string-prefix-p "From 2026-12-22T10:00 to 2026-12-23T11:30." text))
    (should (string-search "**Merged (1)**\n- #4 Add --json → #7 (a1, 1 rounds of fixes, 12 min)" text))
    (should (string-search "**Waiting for a person (1)**\n- #5 Fix the crash (a2, 3 rounds of fixes, 40 min)\n  The check found problems" text))
    (should (string-search "**Under way (1)**\n- #6 Add docs (a3, implement)" text))
    (should (string-search "**Commits (1)**\n- abc1234 feat: add --json (#7)" text))
    (should (string-search "**Open issues (2)**\n1 for `kiai auto` to take on; 1 of them smaller points from checks." text))
    (should (string-search "- claude: 1.2 M\n- local: 45 k" text)))
  (should (kiai-journal-nothing-p (list :since "2026-12-22T10:00:00+09:00" :runs nil :commits nil :tokens nil)))
  (should-not (kiai-journal-nothing-p (list :since "" :runs nil :commits nil :tokens nil)))
  (should-not (kiai-journal-nothing-p (list :since "2026-12-22T10:00:00+09:00" :runs nil
                                            :commits '("abc feat: x") :tokens nil))))

(ert-deftest kiai-journal-auto-takes-on-the-open-issues ()
  "`kiai auto' with no goal takes on the open issues of the project
memory, one at a time with :parallel 1, oldest first; it leaves out
questions and what checks of runs recorded; it merges each, and marks
its issue resolved.  The agents of a run get a short working agreement
and only the tools that read.  When the batch has ended, the model on
this computer writes the journal, recorded in the project memory."
  (kiai-journal-test--with-kernel
      "(:test \"cat a.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\") :parallel 1)
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
      nil
    (let* ((add (lambda (title body &optional tags)
                  (plist-get (kiai-rpc socket "memory.add" (list :kind "issue" :title title :body body
                                                                 :tags (vconcat tags)))
                             :id)))
           (i1 (funcall add "issue-check: add hello" "hello.txt should say hello."))
           (i2 (funcall add "issue-check: add bye" "bye.txt should say bye."))
           (i3 (funcall add "What should the logo be?" "Ideas welcome." '("question")))
           (i4 (funcall add "Problems in I9, round 1" (concat "It fails.\n\n" kiai-autopilot-check-mark)))
           (runs (append (kiai-rpc socket "auto.issues" nil) nil))
           (get (lambda () (append (kiai-rpc socket "auto.list") nil))))
      (should (equal (mapcar (lambda (r) (plist-get r :issue)) runs) (list i1 i2)))
      (should (equal (mapcar (lambda (r) (plist-get r :status)) runs) '("running" "queued")))
      (should (string-prefix-p "issue-check: add hello\n\nhello.txt should say hello." (plist-get (car runs) :goal)))
      ;; The implementer of the first run: a short agreement, the tools that read.
      (let* ((first-task (kiai-journal-test--wait
                          "the first implementer"
                          (lambda () (let ((tid (plist-get (car (funcall get)) :task)))
                                       (and (stringp tid) (not (string-empty-p tid)) tid)))
                          30))
             (prompt (plist-get (kiai-rpc socket "task.prompt" (list :id first-task)) :prompt))
             (tools (append (plist-get (kiai-rpc socket "mcp.tools" (list :task first-task)) :only) nil)))
        (should (string-search "do not record issues or decisions" prompt))
        (should-not (string-search "extension_write" prompt))
        (should-not (string-search "## Project memory" prompt))
        (should (equal tools kiai-kernel-lean-tools)))
      (kiai-journal-test--wait
       "the runs to end"
       (lambda () (not (cl-some (lambda (r) (member (plist-get r :status) '("running" "queued"))) (funcall get))))
       120)
      (let ((runs (funcall get)))
        (unless (cl-every (lambda (r) (equal (plist-get r :status) "done")) runs)
          (dolist (r runs) (seq-doseq (e (plist-get r :log)) (message "run %s: %s" (plist-get r :id) (plist-get e :text)))))
        (should (equal (mapcar (lambda (r) (plist-get r :status)) runs) '("done" "done")))
        ;; The second waited for the first to end.
        (let ((log2 (mapcar (lambda (e) (plist-get e :text)) (plist-get (nth 1 runs) :log))))
          (should (equal (seq-take log2 2) '("Waiting for its turn: issue-check: add bye"
                                             "Started: issue-check: add bye")))))
      (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:hello.txt")) "hello"))
      (should (equal (kiai-kernel--out (kiai-kernel--git repo "show" "main:bye.txt")) "bye"))
      (let ((status (lambda (id) (plist-get (kiai-rpc socket "memory.get" (list :id id)) :status))))
        (should (equal (mapcar status (list i1 i2 i3 i4)) '("resolved" "resolved" "open" "open"))))
      ;; Nothing is left to take on.
      (should (equal (kiai-rpc socket "auto.issues" nil) []))
      ;; The journal of the batch, by the model on this computer.
      (let* ((entry (kiai-journal-test--wait
                     "the journal"
                     (lambda () (seq-find (lambda (e) (equal (plist-get e :status) "posted"))
                                          (kiai-rpc socket "journal.list")))
                     30))
             (note (kiai-rpc socket "memory.get" (list :id (plist-get entry :where))))
             (body (plist-get note :body)))
        (should (equal (plist-get note :kind) "note"))
        (should (string-search "The autopilot merged 2 pieces of work" body))
        (should (string-search "_Written by local on this computer" body))
        (should (string-search "**Merged (2)**" body))
        (should (string-search "**Open issues (2)**\n0 for `kiai auto` to take on" body))
        (should (string-search "(on this computer: no cloud tokens)" body))
        ;; Written again at once, there is nothing new.
        (should (equal (plist-get (kiai-rpc socket "journal.write" nil) :status) "nothing"))))))

(ert-deftest kiai-journal-on-github-without-a-model ()
  "Without a model on this computer, the journal is the facts.  On
GitHub it goes on the issue \"kiAI journal\", which kiAI opens the
first time; with --dry-run, it is written and not recorded."
  (let* ((log (make-temp-file "kiai-jt-gh-" nil ".jsonl"))
         (scripts (expand-file-name "../scripts/" (directory-file-name kiai-lisp-directory))))
    (delete-file log)
    (kiai-journal-test--with-kernel
        "(:auto (:github t) :journal (:writer \"off\") :local (:port %d :model %S :server \"python3\" :idle 1))"
        (list (concat "KIAI_GH=" (combine-and-quote-strings (list "python3" (expand-file-name "fake-gh.py" scripts))))
              (concat "FAKE_GH_LOG=" log))
      (let ((dry (kiai-rpc socket "journal.write" (list :dry t)))
            (calls (lambda () (with-temp-buffer
                                (insert-file-contents log)
                                (mapcar #'kiai-json-read (split-string (buffer-string) "\n" t))))))
        (should (equal (plist-get dry :status) "dry"))
        ;; It read the open issues, and wrote nothing.
        (should (equal (mapcar (lambda (c) (seq-take (append (plist-get c :args) nil) 2)) (funcall calls))
                       '(("issue" "list"))))
        (delete-file log))
      (let* ((e (kiai-rpc socket "journal.write" nil))
             (calls (with-temp-buffer
                      (insert-file-contents log)
                      (mapcar #'kiai-json-read (split-string (buffer-string) "\n" t)))))
        (should (equal (plist-get e :status) "posted"))
        (should (equal (plist-get e :where) "#1"))
        (should (equal (plist-get e :url) "https://github.com/example/project/issues/1#issuecomment-1"))
        (should (equal (mapcar (lambda (c) (seq-take (append (plist-get c :args) nil) 2)) calls)
                       '(("issue" "list") ("issue" "list") ("issue" "create") ("issue" "comment"))))
        (should (string-search kiai-journal-mark (plist-get (nth 2 calls) :body)))
        (let ((body (plist-get (nth 3 calls) :body)))
          (should (string-prefix-p "### kiAI journal, " body))
          (should-not (string-search "_Written by" body))
          (should (string-search "**Commits (1)**\n- " body))
          (should (string-search "**Open issues (0)**" body)))))))

(provide 'kiai-journal-tests)
;;; kiai-journal-tests.el ends here
