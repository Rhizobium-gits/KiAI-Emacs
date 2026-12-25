;;; kiai-lesson-tests.el --- Tests for kiai-lesson.el  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -L emacs/lisp -l emacs/test/kiai-lesson-tests.el -f ert-run-tests-batch-and-exit
;; The tests of the autopilot run whole runs with scripts/fake-llama.py
;; in place of llama-server.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai-lesson)
(require 'kiai-cli)
(require 'kiai)

(defmacro kiai-lesson-test--with (config &rest body)
  "Run BODY in a kernel's state of its own, with the settings CONFIG.
`home' is kiAI's home folder and `root' the project, both new and empty."
  (declare (indent 1))
  `(let* ((home (make-temp-file "kiai-lt-home-" t))
          (root (directory-file-name (expand-file-name "project" (make-temp-file "kiai-lt-" t))))
          (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
          (kiai-language 'en)
          (kiai-kernel-root root)
          (kiai-kernel--run-dir (expand-file-name "run" home))
          (kiai-kernel--memory (make-hash-table :test #'equal))
          (kiai-kernel--tasks nil)
          (kiai-kernel--subscribers nil)
          (kiai-autopilot--runs nil)
          (kiai-lesson--writing nil)
          (kiai-kernel--config (kiai-kernel--merge (kiai-kernel-default-config) ,config)))
     (ignore home root)
     (make-directory root t)
     (make-directory kiai-kernel--run-dir t)
     ,@body))

(defun kiai-lesson-test--read (file)
  "The text of FILE."
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8-unix)) (insert-file-contents file))
    (buffer-string)))

(ert-deftest kiai-lesson-teaching-listing-dropping ()
  "Lessons of the project are records; your own are lines of a file."
  (kiai-lesson-test--with nil
    ;; The project's.
    (let ((l1 (kiai-lesson-teach "Run   make check\nbefore you finish.")))
      (should (equal (plist-get l1 :id) "L1"))
      (should (equal (plist-get l1 :kind) "lesson"))
      (should (equal (plist-get l1 :title) "Run make check before you finish."))
      (should (equal (plist-get l1 :status) "active"))
      (should (equal (plist-get l1 :author) "human"))
      ;; The same again is not added.
      (should (equal (plist-get (kiai-lesson-add "run make check before you finish.") :id) "L1"))
      (should (file-exists-p (expand-file-name ".kiai/memory/lesson/L1.md" root))))
    (should (= 200 (length (plist-get (kiai-lesson-add (make-string 400 ?x)) :title))))
    (should-error (kiai-lesson-add "  "))
    ;; Your own.
    (should-not (kiai-lesson-own))
    (should (equal (kiai-lesson-teach "Write tests first." t) '(:id "Y1" :text "Write tests first.")))
    (should (equal (kiai-lesson-add-own "Never push to main.") '("Y2" . "Never push to main.")))
    (should (equal (kiai-lesson-add-own "write tests first.") '("Y1" . "Write tests first.")))
    (let ((text (kiai-lesson-test--read (expand-file-name "lessons.md" home))))
      (should (string-prefix-p "# Lessons for kiAI's agents" text))
      (should (string-suffix-p "\n\n- Write tests first.\n- Never push to main.\n" text)))
    ;; A person edits the file by hand: anything is tolerated.
    ;; Written as it is here, whatever line ends the system would give it.
    (let ((coding-system-for-write 'utf-8-unix))
      (with-temp-file (expand-file-name "lessons.md" home)
        (insert "My rules\r\n\n* Write tests first.\r\nsome prose\n  - Never push to main.\n-\n- \n+ Third")))
    (should (equal (kiai-lesson-own) '(("Y1" . "Write tests first.") ("Y2" . "Never push to main.") ("Y3" . "Third"))))
    (should (equal (kiai-lesson-add-own "Fourth") '("Y4" . "Fourth")))
    (should (string-suffix-p "+ Third\n- Fourth\n" (kiai-lesson-test--read (expand-file-name "lessons.md" home))))
    ;; The list: your own, then the project's, the active first.
    (kiai-lesson-drop "l1")
    (let ((l (kiai-lesson-list)))
      (should (equal (mapcar (lambda (x) (plist-get x :id)) (plist-get l :own)) '("Y1" "Y2" "Y3" "Y4")))
      (should (equal (mapcar (lambda (x) (list (plist-get x :id) (plist-get x :status))) (plist-get l :project))
                     '(("L2" "active") ("L1" "retired")))))
    ;; Dropping one of your own removes its line, and nothing else.
    (should (equal (kiai-lesson-drop "Y2") '(:id "Y2" :text "Never push to main.")))
    (should (equal (kiai-lesson-test--read (expand-file-name "lessons.md" home))
                   "My rules\r\n\n* Write tests first.\r\nsome prose\n-\n- \n+ Third\n- Fourth\n"))
    (should-error (kiai-lesson-drop "Y9"))
    (should-error (kiai-lesson-drop "L9"))
    ;; Not a lesson.
    (kiai-kernel-memory-add (list :kind "decision" :title "Use SQLite" :body "It is enough."))
    (should-error (kiai-lesson-drop "D1"))
    ;; A file that cannot be read gives no lessons.
    (delete-file (expand-file-name "lessons.md" home))
    (make-directory (expand-file-name "lessons.md" home))
    (should-not (kiai-lesson-own))))

(ert-deftest kiai-lesson-which-are-given ()
  "Your own, the taught, then the learned ones that fit the goal."
  (kiai-lesson-test--with nil
    (dotimes (i 7) (kiai-lesson-add-own (format "Own rule %d" (1+ i))))
    (dotimes (i 6) (kiai-lesson-add (format "Taught rule %d" (1+ i))))
    (let ((learn (lambda (title body) (plist-get (kiai-lesson-add title "kiAI (a1)" body) :id)))
          (goal "The parser drops trailing commas\n\nparse_list in parser.py loses the last element."))
      ;; Three terms of the title: 6.  One of the title and two of the body: 4.
      (should (equal (funcall learn "Keep trailing commas in the parser" "") "L7"))
      (should (equal (funcall learn "Never lose an element" "parse_list in parser.py did.") "L8"))
      ;; One term of the title, one of the body: 3, too little.
      (should (equal (funcall learn "Check the parser twice" "It was wrong about commas.") "L9"))
      ;; Five terms of the title: 10, the best.
      (should (equal (funcall learn "The parser keeps trailing commas and the last element" "") "L10"))
      ;; The body counts six at most; short words do not count.
      (should (equal (funcall learn "Be careful"
                              "parser drops trailing commas parse_list loses last element the in py")
                     "L11"))
      (should (equal (mapcar #'car (kiai-lesson-for goal))
                     '("Y3" "Y4" "Y5" "Y6" "Y7" "L6" "L5" "L4" "L3" "L2" "L10" "L11" "L7")))
      (should (equal (cdr (assoc "L10" (kiai-lesson-for goal)))
                     "The parser keeps trailing commas and the last element"))
      ;; A retired lesson is not given.
      (kiai-lesson-drop "L10")
      (kiai-lesson-drop "L6")
      (should (equal (mapcar #'car (kiai-lesson-for goal))
                     '("Y3" "Y4" "Y5" "Y6" "Y7" "L5" "L4" "L3" "L2" "L1" "L11" "L7" "L8")))
      ;; A goal that fits none gets no learned lesson.
      (should (equal (mapcar #'car (kiai-lesson-for "Add a logo"))
                     '("Y3" "Y4" "Y5" "Y6" "Y7" "L5" "L4" "L3" "L2" "L1")))
      (should (string-prefix-p
               "Lessons from earlier work, kept by kiAI. Follow them unless the task says otherwise:\n- [Y3] Own rule 3\n- [Y4] "
               (kiai-lesson-text goal)))
      (should (string-suffix-p "\n- [L7] Keep trailing commas in the parser\n- [L8] Never lose an element"
                               (kiai-lesson-text goal)))
      ;; :give 0: none of the learned.
      (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :lessons '(:give 0))))
        (should (equal (mapcar #'car (kiai-lesson-for goal))
                       '("Y3" "Y4" "Y5" "Y6" "Y7" "L5" "L4" "L3" "L2" "L1"))))
      (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :lessons '(:give 1))))
        (should (equal (car (last (kiai-lesson-for goal))) '("L11" . "Be careful"))))
      ;; The brief of the project memory begins with them, eight at most;
      ;; a check is given the brief without them.
      (let ((brief (kiai-kernel-memory-brief)))
        (should (string-prefix-p "**Lessons** (follow them unless your task says otherwise)\n- [Y3] Own rule 3\n" brief))
        (should (string-search "- [L3] Taught rule 3\n- …and 6 more" brief))
        (should-not (string-search "[L2]" brief)))
      (should (equal (kiai-kernel-memory-brief t)
                     "(No project memory yet. Record decisions, open issues and experiment results as you go.)"))))
  (kiai-lesson-test--with nil
    (should-not (kiai-lesson-for "anything"))
    (should-not (kiai-lesson-text "anything"))))

(ert-deftest kiai-lesson-settings-defaults ()
  (kiai-lesson-test--with nil
    (should (equal (kiai-lesson-settings) '(:learn t :give 3 :writer "local"))))
  (kiai-lesson-test--with '(:lessons (:learn :false :give 0 :writer "off"))
    (should (equal (kiai-lesson-settings) '(:learn nil :give 0 :writer "off")))))

(ert-deftest kiai-lesson-the-line-that-says-a-problem ()
  (should (equal (kiai-lesson--problem "Let me run the tests.\nVERDICT: FAIL\n\n## Problems\n- top() crashes on an empty list.\n- no test")
                 "top() crashes on an empty list."))
  (should (equal (kiai-lesson--problem "MERGE: NO\nhello.txt does not say it was judged.")
                 "hello.txt does not say it was judged."))
  ;; Smaller points are not the problem; the next report may say one.
  (should (equal (kiai-lesson--problem "VERDICT: FAIL\nFOLLOW-UP:\n- rename x\n\nVERDICT: FAIL\n1. The sum is off by one.")
                 "The sum is off by one."))
  (should (equal (kiai-lesson--problem "**VERDICT: FAIL**\n\nThe judge (task t1, local) also said not to merge it:\n\nIt adds a secret.")
                 "It adds a secret."))
  (should (equal (kiai-lesson--problem "VERDICT: FAIL - the cache is never cleared\nFOLLOW-UP:\n- docs")
                 "the cache is never cleared"))
  (should (equal (kiai-lesson--problem "VERDICT: FAIL\n```\nAssertionError: 3 != 4\n```") "AssertionError: 3 != 4"))
  (should (equal (kiai-lesson--problem "The date is parsed as UTC.") "The date is parsed as UTC."))
  (should (= 200 (length (kiai-lesson--problem (concat "VERDICT: FAIL\n" (make-string 500 ?a))))))
  (should-not (kiai-lesson--problem "VERDICT: FAIL\n\n---\n"))
  (should-not (kiai-lesson--problem "")))

(ert-deftest kiai-lesson-learned-from-a-run ()
  "What a check sent back is recorded when the work is merged."
  (kiai-lesson-test--with '(:lessons (:writer "off"))
    (setq kiai-kernel--tasks
          (list (list :id "t1" :role "implementer" :agent "codex"
                      :diffstat (list :files 2 :paths ["src/top.py" "tests/test_top.py"]))))
    (let* ((sent "VERDICT: FAIL\n- top() crashes on an empty list.")
           (run (list :id "a3" :issue "#12" :title "Add top()" :task "t1" :sent_back sent
                      :issues ["#13"] :disputed :false :log []))
           (l (kiai-lesson-from-run run))
           (r (gethash "L1" kiai-kernel--memory)))
      (should (equal (plist-get l :id) "L1"))
      (should (equal (plist-get r :title) "top() crashes on an empty list."))
      (should (equal (plist-get r :author) "kiAI (a3)"))
      (should (equal (plist-get r :status) "active"))
      (should (equal (append (plist-get r :tags) nil) '("src/top.py" "tests/test_top.py")))
      (should (equal (plist-get r :body)
                     (concat "Learned in run a3 (#12): Add top()\n\nA check sent the work back for:\n\n"
                             sent "\n\nFiles: src/top.py, tests/test_top.py\n")))
      (should (equal (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log))
                     '("Learned a lesson from what was sent back: L1")))
      ;; No writer: no task.
      (should (= 1 (length kiai-kernel--tasks)))
      (should-not kiai-lesson--writing)
      ;; It is given for a goal that fits, and the same is not learned twice.
      (should (equal (kiai-lesson-for "top() of an empty list") '(("L1" . "top() crashes on an empty list."))))
      (should (equal (plist-get (kiai-lesson-from-run run) :id) "L1"))
      (should (= 1 (hash-table-count kiai-kernel--memory)))
      ;; Never sent back; answered and not fixed; nothing that says a problem.
      (should-not (kiai-lesson-from-run (list :id "a4" :task "t1" :sent_back "" :issues [] :log [])))
      (should-not (kiai-lesson-from-run (list :id "a5" :task "t1" :sent_back "VERDICT: FAIL\nIt should say more."
                                              :issues ["I2"] :disputed t :log [])))
      (should-not (kiai-lesson-from-run (list :id "a6" :task "t1" :sent_back "VERDICT: FAIL" :issues ["I2"] :log [])))
      ;; Asked again once, but fixed in another round: learned.
      (should (equal (plist-get (kiai-lesson-from-run
                                 (list :id "a7" :task "t1" :sent_back "VERDICT: FAIL\nThe sum is off by one."
                                       :issues ["I2" "I3"] :disputed t :log []))
                                :id)
                     "L2"))))
  ;; :learn :false: nothing.
  (kiai-lesson-test--with '(:lessons (:learn :false))
    (should-not (kiai-lesson-from-run (list :id "a1" :task "" :sent_back "VERDICT: FAIL\nIt crashes."
                                            :issues ["I2"] :log [])))
    (should (= 0 (hash-table-count kiai-kernel--memory)))))

(ert-deftest kiai-lesson-the-writer-s-answer ()
  "One sentence becomes the title; any other answer changes nothing."
  (kiai-lesson-test--with nil
    (should (equal (kiai-lesson--sentence "- \"Always check top() with an empty list.\"\n")
                   "Always check top() with an empty list."))
    (should-not (kiai-lesson--sentence "Too short."))
    (should-not (kiai-lesson--sentence (make-string 301 ?a)))
    (should-not (kiai-lesson--sentence "Here is what happened.\n\nThe check failed the work."))
    (let ((ask (lambda (status answer)
                 (let ((id (plist-get (kiai-lesson-add "top() crashes on an empty list." "kiAI (a1)" "Learned in run a1.")
                                      :id)))
                   (when (gethash id kiai-kernel--memory)
                     (puthash id (plist-put (gethash id kiai-kernel--memory) :title (format "%s crashes" id))
                              kiai-kernel--memory))
                   (setq kiai-kernel--tasks (list (list :id "t9" :agent "local" :role "lesson"
                                                        :status status :summary answer))
                         kiai-lesson--writing (list (cons "t9" id)))
                   (kiai-lesson-task-ended "t9")
                   (should-not kiai-lesson--writing)
                   (gethash id kiai-kernel--memory)))))
      (let ((r (funcall ask "done" "Whoever changes top() must test it with an empty list.\n")))
        (should (equal (plist-get r :title) "Whoever changes top() must test it with an empty list."))
        (should (string-prefix-p "Learned in run a1.\n\n### " (plist-get r :body)))
        (should (string-search "— local (task t9)\nIn the check's words: L1 crashes" (plist-get r :body))))
      (should (equal (plist-get (funcall ask "done" "Paragraph one is long enough.\n\nParagraph two.") :title) "L2 crashes"))
      (should (equal (plist-get (funcall ask "failed" "Whoever changes top() must test it well.") :title) "L3 crashes"))
      (should (equal (plist-get (funcall ask "done" "") :title) "L4 crashes"))
      ;; A task that worded no lesson is nothing to it.
      (kiai-lesson-task-ended "t9"))))

(ert-deftest kiai-lesson-the-brain-grows ()
  "With :grow, kiAI appends to notes inside that folder, and only there."
  (let* ((dir (directory-file-name (make-temp-file "kiai-lt-brain-" t)))
         (grow (expand-file-name "kiAI" dir)))
    (kiai-lesson-test--with (list :brain (list :paths (list dir) :grow grow))
      (should (equal (plist-get (kiai-brain-settings) :grow) grow))
      (should (equal (kiai-brain-project) "project"))
      (kiai-lesson-add "Run make check before you finish.")
      (kiai-lesson-add "Run make check before you finish.")
      (kiai-lesson-add "top() crashes on an empty list." "kiAI (a1)")
      ;; One of your own is no lesson of the project.
      (kiai-lesson-add-own "Write tests first.")
      (let ((file (expand-file-name "project/lessons.md" grow))
            (day (format-time-string "%Y-%m-%d")))
        (should (equal (kiai-lesson-test--read file)
                       (format "# kiAI lessons, project\n\n- %s [L1] Run make check before you finish.\n- %s [L2] top() crashes on an empty list.\n"
                               day day)))
        ;; A person may edit the note: kiAI only appends.
        (let ((coding-system-for-write 'utf-8-unix))
          (with-temp-file file (insert "# Mine\n\n- kept")))
        (kiai-lesson-add "Third.")
        (should (equal (kiai-lesson-test--read file) (format "# Mine\n\n- kept\n- %s [L3] Third.\n" day)))
        ;; `kiai brain' finds it, as the folder is inside :paths.
        (should (equal (plist-get (car (kiai-brain-match "Third")) :path) file)))
      ;; A text that begins with a heading is set apart.
      (kiai-brain-grow "journal.md" "kiAI journal, project" "## 2026-12-24\n\nTwo runs were merged.\n\n")
      (kiai-brain-grow "journal.md" "ignored" "## 2026-12-25\n\nNothing waits.")
      (should (equal (kiai-lesson-test--read (expand-file-name "project/journal.md" grow))
                     "# kiAI journal, project\n\n## 2026-12-24\n\nTwo runs were merged.\n\n## 2026-12-25\n\nNothing waits.\n"))
      ;; A path that would leave the folder is refused, and writes nothing.
      (should-error (kiai-brain-grow "../outside.md" "x" "y"))
      (should-error (kiai-brain-grow "../../outside.md" "x" "y"))
      (should-error (kiai-brain-grow (expand-file-name "abs.md" dir) "x" "y"))
      (should-not (file-exists-p (expand-file-name "outside.md" grow)))
      (should-not (file-exists-p (expand-file-name "outside.md" dir)))
      (should-not (file-exists-p (expand-file-name "abs.md" dir)))
      ;; Nor does a link take it outside.
      (let ((away (make-temp-file "kiai-lt-away-" t)))
        (make-symbolic-link away (expand-file-name "linked" grow))
        (let ((kiai-kernel-root "/tmp/linked"))
          (should-error (kiai-brain-grow "lessons.md" "x" "y")))
        (should-not (directory-files away nil "\\.md\\'")))
      ;; The name of a project cannot leave the folder.
      (dolist (c '(("/tmp/x/.." . "-.") ("/tmp/x/." . "-") ("/" . "project") ("/tmp/.hidden" . "-hidden")
                   ("/tmp/my project (2)" . "my-project--2-") ("/tmp/研究" . "--") ("/tmp/a.b_c-d/" . "a.b_c-d")))
        (let ((kiai-kernel-root (car c)))
          (should (equal (kiai-brain-project) (cdr c)))
          (should (string-prefix-p (concat grow "/" (cdr c) "/") (kiai-brain-grow "n.md" "h" "t")))))
      ;; A recorded journal entry: its date and its sentences, or the
      ;; first lines of its facts.
      (should (equal (kiai-journal--first-lines "a\n\nb\nc\n\nd" 3) "a\n\nb\nc")))
    ;; Without :grow nothing is written.
    (kiai-lesson-test--with (list :brain (list :paths (list dir)))
      (should-not (plist-get (kiai-brain-settings) :grow))
      (should-not (kiai-brain-grow "lessons.md" "x" "y"))
      (kiai-lesson-add "Fourth.")
      (should-not (file-exists-p (expand-file-name "project" dir)))
      (should-not (string-search "Fourth" (kiai-lesson-test--read (expand-file-name "project/lessons.md" grow)))))))

(ert-deftest kiai-lesson-agents-do-not-write-lessons ()
  (kiai-lesson-test--with nil
    (kiai-lesson-add "Run make check before you finish.")
    (should (equal (plist-get (kiai-kernel--call-tool "" "memory_add" (list :kind "Lesson" :title "x" :body "y")) :text)
                   kiai-lesson-refusal))
    (should (equal (plist-get (kiai-kernel--call-tool "" "memory_update" (list :id "L1" :status "retired")) :text)
                   kiai-lesson-refusal))
    (should (equal (plist-get (gethash "L1" kiai-kernel--memory) :status) "active"))
    (should (= 1 (hash-table-count kiai-kernel--memory)))
    (should (string-prefix-p "Recorded N1" (plist-get (kiai-kernel--call-tool "" "memory_add" (list :kind "note" :title "x" :body "y")) :text)))
    ;; They read them.
    (should (string-search "[L1] (lesson, active)" (plist-get (kiai-kernel--call-tool "" "memory_search" (list :query "make check" :kind "lesson")) :text)))))

(ert-deftest kiai-lesson-in-emacs ()
  "The command, its key, the name of the kind, and the flag of the CLI."
  (should (commandp 'kiai-lesson))
  (should (eq (keymap-lookup kiai-command-map "L") 'kiai-lesson))
  (let ((kiai-language 'en))
    (should (equal (kiai--kind-label "lesson") "Lesson")))
  (let ((kiai-language 'ja))
    (should (equal (kiai--kind-label "lesson") "教訓")))
  (kiai-cli--parse '("lesson" "--all" "Write tests first."))
  (should (equal kiai-cli--pos '("lesson" "Write tests first.")))
  (should (kiai-cli--flag "all"))
  (should (string-search "\n  kiai lesson \"TEXT\" [--all]          teach kiAI a lesson" kiai-cli--help))
  (should (string-search "\n  kiai lesson list | lesson drop ID\n" kiai-cli--help))
  ;; With a kernel answering, the command teaches the lesson.
  (let (asked)
    (cl-letf (((symbol-function 'kiai--conn) (lambda (&rest _) 'conn))
              ((symbol-function 'kiai--call) (lambda (_conn method params &rest _)
                                               (setq asked (list method params))
                                               (list :id "L4"))))
      (should (equal (kiai-lesson "Write tests first.") '(:id "L4")))
      (should (equal asked '("lesson.add" (:text "Write tests first." :all :false))))
      (kiai-lesson "Write tests first." '(4))
      (should (equal asked '("lesson.add" (:text "Write tests first." :all t)))))))

;;;; Whole runs

(defmacro kiai-lesson-test--with-kernel (config &rest body)
  "Run BODY with `socket', `repo' and `home' bound, a kernel on a new repo.
CONFIG is the text of its config.eld, with %d for the port of a fake
llama-server and %S for its model."
  (declare (indent 1))
  `(let* ((repo (directory-file-name (file-truename (make-temp-file "kiai-lt-repo-" t))))
          (home (make-temp-file "kiai-lt-home-" t))
          (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
          (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
          (server nil))
     (unless (and (executable-find "python3") (file-exists-p fake))
       (ert-skip "python3 is needed for scripts/fake-llama.py"))
     (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")))
       (apply #'kiai-kernel--git repo args))
     (with-temp-file (expand-file-name "a.txt" repo) (insert "one\n"))
     (kiai-kernel--git repo "add" ".")
     (kiai-kernel--git repo "commit" "-qm" "init")
     (setq server (kiai-test-fake-llama fake))
     (with-temp-file (expand-file-name "m.gguf" home))
     (make-directory (expand-file-name ".kiai" repo))
     (with-temp-file (expand-file-name ".git/info/exclude" repo) (insert ".kiai/\n"))
     (with-temp-file (expand-file-name ".kiai/config.eld" repo)
       (insert (format ,config (process-get server :port) (expand-file-name "m.gguf" home))))
     (unwind-protect
         (let ((socket (cdr (kiai-ensure-kernel repo))))
           (unwind-protect (progn ,@body)
             ;; A kernel that is gone says why in its log.
             (condition-case nil (kiai-rpc socket "shutdown")
               (error
                (dolist (f (directory-files (expand-file-name "logs" home) t "\\.log\\'"))
                  (message "kernel log %s:\n%s" (file-name-nondirectory f)
                           (with-temp-buffer
                             (insert-file-contents f)
                             (buffer-substring (max (point-min) (- (point-max) 4000)) (point-max)))))))
             (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
       (delete-process server))))

(defun kiai-lesson-test--wait (what pred secs)
  "Wait up to SECS seconds until PRED gives non-nil; return it.
WHAT says what was waited for, if it never comes."
  (let (v)
    (with-timeout (secs (error "Waited %d s for %s" secs what))
      (while (not (setq v (funcall pred))) (sleep-for 0.2)))
    v))

(defun kiai-lesson-test--run (socket goal)
  "Run GOAL to its end with the autopilot of the kernel at SOCKET; return the run."
  (let ((id (plist-get (kiai-rpc socket "auto.start" (list :goal goal)) :id))
        run)
    (kiai-lesson-test--wait
     (format "the run of %s" goal)
     (lambda () (not (member (plist-get (setq run (seq-find (lambda (r) (equal (plist-get r :id) id))
                                                             (kiai-rpc socket "auto.list")))
                                        :status)
                             '("running" "queued"))))
     240)
    (unless (equal (plist-get run :status) "done")
      (seq-doseq (e (plist-get run :log)) (message "run log: %s" (plist-get e :text))))
    (should (equal (plist-get run :status) "done"))
    run))

(ert-deftest kiai-lesson-a-run-keeps-the-check-s-words ()
  "With no writer, the lesson of a run that was sent back and merged is
what the check said.  A run that was never sent back records none.  The
implementer is told the lesson a person taught; the check and the judge
are not.  Where the brain grows, the lesson and the journal are appended."
  (let ((brain (directory-file-name (make-temp-file "kiai-lt-brain-" t))))
    (kiai-lesson-test--with-kernel
        (concat "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\"))
 :lessons (:writer \"off\")
 :journal (:writer \"off\" :after-auto :false)
 :brain (:paths (" (prin1-to-string brain) ") :grow " (prin1-to-string (expand-file-name "kiAI" brain)) ")
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))")
      (let* ((project (file-name-nondirectory repo))
             (notes (expand-file-name (concat "kiAI/" project) brain))
             (taught (kiai-rpc socket "lesson.add" (list :text "Keep every text file short.")))
             (mine (kiai-rpc socket "lesson.add" (list :text "Read the README first." :all t))))
        (should (equal (plist-get taught :id) "L1"))
        (should (equal mine '(:id "Y1" :text "Read the README first.")))
        ;; A lesson recorded as a record is taught like any other.
        (should (equal (plist-get (kiai-rpc socket "memory.add" (list :kind "lesson" :title "keep every text file short."))
                                  :id)
                       "L1"))
        ;; An agent cannot record one.
        (should (equal (plist-get (kiai-rpc socket "mcp.call" (list :task "" :tool "memory_add"
                                                                    :args (list :kind "lesson" :title "x" :body "y")))
                                  :text)
                       kiai-lesson-refusal))
        ;; Sent back by the check, with what the judge said; fixed; merged.
        (let* ((run (kiai-lesson-test--run socket "auto-check: add hello"))
               (log (mapcar (lambda (e) (plist-get e :text)) (plist-get run :log)))
               (tasks (seq-filter (lambda (x) (equal (plist-get x :group) (plist-get run :id)))
                                  (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
               (l (kiai-rpc socket "memory.get" (list :id "L2"))))
          (should (equal (seq-take (reverse log) 2)
                         '("Merged into main" "Learned a lesson from what was sent back: L2")))
          (should (equal (plist-get l :title) "hello.txt is not fixed yet."))
          (should (equal (plist-get l :author) (format "kiAI (%s)" (plist-get run :id))))
          (should (equal (plist-get l :status) "active"))
          (should (equal (append (plist-get l :tags) nil) '("hello.txt")))
          (should (string-prefix-p (format "Learned in run %s (%s): auto-check: add hello\n\nA check sent the work back for:\n\nVERDICT: FAIL\nhello.txt is not fixed yet."
                                           (plist-get run :id) (plist-get run :issue))
                                   (plist-get l :body)))
          (should (string-search "hello.txt does not say it was judged." (plist-get l :body)))
          (should (string-suffix-p "\n\nFiles: hello.txt" (string-trim-right (plist-get l :body))))
          ;; No task worded it.
          (should-not (seq-find (lambda (x) (equal (plist-get x :role) "lesson"))
                                (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
          ;; Who was told the lessons.
          (dolist (tk tasks)
            (let ((prompt (plist-get (kiai-rpc socket "task.prompt" (list :id (plist-get tk :id))) :prompt)))
              (if (equal (plist-get tk :role) "implementer")
                  (should (string-search "auto-check: add hello\n\nLessons from earlier work, kept by kiAI. Follow them unless the task says otherwise:\n- [Y1] Read the README first.\n- [L1] Keep every text file short.\n\nThis is issue "
                                         prompt))
                (should (member (plist-get tk :role) '("verifier" "judge")))
                (should-not (string-search "Keep every text file short" prompt))
                (should-not (string-search "Read the README first" prompt)))))
          (should (= 5 (length tasks))))
        ;; Never sent back: nothing is learned.
        (let ((run (kiai-lesson-test--run socket "issue-check: add bye")))
          (should (equal (plist-get run :sent_back) ""))
          (should (= 2 (length (kiai-rpc socket "memory.list" (list :kind "lesson"))))))
        ;; Outside the autopilot: a task sees the lessons in the brief of
        ;; the project memory, a check does not.
        (let ((prompt (lambda (role)
                        (plist-get (kiai-rpc socket "task.prompt"
                                             (list :id (plist-get (kiai-rpc socket "task.create"
                                                                            (list :prompt "Look around." :role role
                                                                                  :agent "local" :start :false))
                                                                  :id)))
                                   :prompt))))
          (should (string-search "## Project memory (kiAI)\n**Lessons** (follow them unless your task says otherwise)\n- [Y1] Read the README first.\n- [L1] Keep every text file short.\n- [L2] hello.txt is not fixed yet.\n"
                                 (funcall prompt "general")))
          (let ((check (funcall prompt "verifier")))
            (should (string-search "## Project memory (kiAI)" check))
            (should-not (string-search "Lessons" check))
            (should-not (string-search "Keep every text file short" check))))
        ;; The `kiai lesson' commands.
        (should (equal (kiai-cli--lesson socket "Name the units of every number.")
                       "L3 Name the units of every number."))
        (should (equal (kiai-cli--lesson socket "Commit in small steps." nil "1")
                       "Y2 Commit in small steps.  (for all your projects)"))
        (should (equal (kiai-cli--lesson socket "list")
                       (format "%s\n%s\n%s\n%s\n%s"
                               "Y1   you, all   Read the README first."
                               "Y2   you, all   Commit in small steps."
                               "L3   human      Name the units of every number."
                               "L2   a1         hello.txt is not fixed yet."
                               "L1   human      Keep every text file short.")))
        (should (equal (kiai-cli--lesson socket "drop" "L3") "dropped L3: Name the units of every number."))
        (should (equal (kiai-cli--lesson socket "drop" "y2") "dropped Y2: Commit in small steps."))
        (should (string-suffix-p "L3   human      Name the units of every number.  (retired)"
                                 (kiai-cli--lesson socket "list")))
        (should-error (kiai-cli--lesson socket "drop" "L9"))
        ;; The list, and dropping.
        (let ((l (kiai-rpc socket "lesson.list")))
          (should (equal (plist-get l :own) [(:id "Y1" :text "Read the README first.")]))
          (should (equal (mapcar (lambda (x) (plist-get x :id)) (plist-get l :project)) '("L2" "L1" "L3"))))
        (should (equal (plist-get (kiai-rpc socket "lesson.drop" (list :id "L1")) :status) "retired"))
        (should (equal (kiai-rpc socket "lesson.drop" (list :id "Y1")) '(:id "Y1" :text "Read the README first.")))
        (let ((l (kiai-rpc socket "lesson.list")))
          (should (equal (plist-get l :own) []))
          (should (equal (mapcar (lambda (x) (list (plist-get x :id) (plist-get x :status))) (plist-get l :project))
                         '(("L2" "active") ("L3" "retired") ("L1" "retired")))))
        ;; The brain grew: the lessons of the project, as they came.
        (let ((day (format-time-string "%Y-%m-%d")))
          (should (equal (kiai-lesson-test--read (expand-file-name "lessons.md" notes))
                         (format "# kiAI lessons, %s\n\n- %s [L1] Keep every text file short.\n- %s [L2] hello.txt is not fixed yet.\n- %s [L3] Name the units of every number.\n"
                                 project day day day))))
        ;; The journal: a dry run is not appended, a recorded entry is.
        (should (equal (plist-get (kiai-rpc socket "journal.write" (list :dry t)) :status) "dry"))
        (should-not (file-exists-p (expand-file-name "journal.md" notes)))
        (let ((e (kiai-rpc socket "journal.write" nil))
              (text nil))
          (should (equal (plist-get e :status) "posted"))
          (setq text (kiai-lesson-test--read (expand-file-name "journal.md" notes)))
          (should (string-prefix-p (format "# kiAI journal, %s\n\n## %s\n\nUntil %s"
                                           project (substring (plist-get e :until) 0 10)
                                           (substring (plist-get e :until) 0 10))
                                   text))
          (should (string-search "**Merged (2)**" text)))
        ;; Only these two notes, inside the folder that grows.
        (should (equal (directory-files-recursively brain "") 
                       (list (expand-file-name "journal.md" notes) (expand-file-name "lessons.md" notes))))))))

(ert-deftest kiai-lesson-the-local-model-words-the-lesson ()
  "With a model on this computer, its sentence becomes the lesson's
title, and the implementer of a later run whose goal fits is given it."
  (kiai-lesson-test--with-kernel
      "(:test \"cat hello.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\"))
 :journal (:after-auto :false)
 :local (:port %d :model %S :server \"python3\" :idle 1 :check-reads t)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
    (let* ((run (kiai-lesson-test--run socket "auto-check: add hello"))
           (sentence "Whoever changes hello.txt must keep the line that says it was fixed.")
           (l (kiai-lesson-test--wait
               "the lesson to be worded"
               (lambda () (let ((r (kiai-rpc socket "memory.get" (list :id "L1"))))
                            (and (not (equal (plist-get r :title) "hello.txt is not fixed yet.")) r)))
               120))
           (task (seq-find (lambda (x) (equal (plist-get x :role) "lesson"))
                           (append (plist-get (kiai-rpc socket "state") :tasks) nil))))
      (should (equal (plist-get l :title) sentence))
      (should (equal (plist-get l :author) (format "kiAI (%s)" (plist-get run :id))))
      (should (string-search "In the check's words: hello.txt is not fixed yet." (plist-get l :body)))
      ;; The task: by the model on this computer, of no run, given what the check found.
      (should (equal (plist-get task :agent) "local"))
      (should (equal (plist-get task :group) ""))
      (should (equal (plist-get task :title) "Lesson"))
      (let ((prompt (plist-get (kiai-rpc socket "task.prompt" (list :id (plist-get task :id))) :prompt)))
        (should (string-search "Role: **lesson**. You keep the lessons of a software project." prompt))
        (should (string-search "in English, write the rule" prompt))
        (should (string-search "A check sent the work back for:\n\nVERDICT: FAIL\nhello.txt is not fixed yet." prompt))
        (should-not (string-search "## Project memory" prompt)))
      ;; A later run whose goal fits: its implementer is given the lesson.
      (let* ((later (plist-get (kiai-rpc socket "auto.start" (list :goal "auto-check: say hello again")) :id))
             (tid (kiai-lesson-test--wait
                   "the implementer of the later run"
                   (lambda () (let ((id (plist-get (seq-find (lambda (r) (equal (plist-get r :id) later))
                                                             (kiai-rpc socket "auto.list"))
                                                   :task)))
                                (and (stringp id) (not (string-empty-p id)) id)))
                   60))
             (prompt (plist-get (kiai-rpc socket "task.prompt" (list :id tid)) :prompt)))
        (should (string-search (concat "auto-check: say hello again\n\nLessons from earlier work, kept by kiAI. Follow them unless the task says otherwise:\n- [L1] "
                                       sentence "\n\nThis is issue ")
                               prompt))
        (kiai-rpc socket "auto.stop" (list :id later)))
      ;; One whose goal does not fit is not.
      (let* ((other (plist-get (kiai-rpc socket "auto.start" (list :goal "issue-check: add bye")) :id))
             (tid (kiai-lesson-test--wait
                   "the implementer of the other run"
                   (lambda () (let ((id (plist-get (seq-find (lambda (r) (equal (plist-get r :id) other))
                                                             (kiai-rpc socket "auto.list"))
                                                   :task)))
                                (and (stringp id) (not (string-empty-p id)) id)))
                   60)))
        (should-not (string-search "Lessons from earlier work"
                                   (plist-get (kiai-rpc socket "task.prompt" (list :id tid)) :prompt)))
        (kiai-rpc socket "auto.stop" (list :id other))))))

(provide 'kiai-lesson-tests)
;;; kiai-lesson-tests.el ends here
