;;; kiai-shell-tests.el --- Tests of the agent shell, `kiai sh'  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -L emacs/lisp -l emacs/test/kiai-shell-tests.el -f ert-run-tests-batch-and-exit
;; The tasks and runs use scripts/fake-llama.py in place of llama-server.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai)
(require 'kiai-shell)

;;;; What a line means

(defun kiai-shell-test--error (line)
  "The message of the error that LINE of the agent shell is."
  (let ((err (should-error (kiai-shell-parse line) :type 'user-error)))
    (cadr err)))

(defun kiai-shell-test--result (line dir)
  "What `kiai-shell-execute' returns for LINE in DIR, its output left out."
  (let (r)
    (with-output-to-string (setq r (kiai-shell-execute line dir)))
    r))

(ert-deftest kiai-shell-a-task-for-an-agent ()
  "@agent TEXT is a task for that agent, @ TEXT one for the default
agent; the text is taken whole, to the end of the line."
  (should (equal (kiai-shell-parse "@codex fix the parser")
                 '("task" "fix the parser" "--agent" "codex")))
  (should (equal (kiai-shell-parse "@ fix the parser") '("task" "fix the parser")))
  ;; No quoting: quotes, #, ! and two spaces are part of the text.
  (should (equal (kiai-shell-parse "@codex say \"hi\"  to #12, don't stop! ")
                 '("task" "say \"hi\"  to #12, don't stop!" "--agent" "codex")))
  (should (equal (kiai-shell-parse "   @local    add a test   ")
                 '("task" "add a test" "--agent" "local")))
  (should (equal (kiai-shell-parse "@claude パーサーを直して、テストも足す")
                 '("task" "パーサーを直して、テストも足す" "--agent" "claude")))
  ;; As a Japanese input method gives them: a full-width @ and space.
  (should (equal (kiai-shell-parse "＠codex　パーサーを直して")
                 '("task" "パーサーを直して" "--agent" "codex")))
  ;; More than one line, as `kiai sh -c' can give it.
  (should (equal (kiai-shell-parse "@codex fix the parser\nand add a test")
                 '("task" "fix the parser\nand add a test" "--agent" "codex")))
  ;; A text that begins with a hyphen is not an option.
  (should (equal (kiai-shell-parse "@codex --help is not printed")
                 '("task" "--agent" "codex" "--" "--help is not printed")))
  (should (equal (kiai-shell-parse "@ -v does nothing") '("task" "--" "-v does nothing"))))

(ert-deftest kiai-shell-a-task-needs-its-text ()
  "A line that is only @, or @agent with nothing to do, is an error."
  (should (equal (kiai-shell-test--error "@") "say what to do after @"))
  (should (equal (kiai-shell-test--error "@   ") "say what to do after @"))
  (should (equal (kiai-shell-test--error "@codex") "say what to do after @codex"))
  (should (equal (kiai-shell-test--error "@claude,codex ") "say what to do after @claude,codex")))

(ert-deftest kiai-shell-the-same-task-for-several-agents ()
  "@a,b TEXT gives the same task to each of them, compared."
  (should (equal (kiai-shell-parse "@claude,codex fix the parser")
                 '("compare" "fix the parser" "--agents" "claude,codex")))
  (should (equal (kiai-shell-parse "@claude,codex,local  直して")
                 '("compare" "直して" "--agents" "claude,codex,local")))
  (should (equal (kiai-shell-parse "＠claude、codex 直して")
                 '("compare" "直して" "--agents" "claude,codex")))
  (should (equal (kiai-shell-parse "@a,b -x") '("compare" "--agents" "a,b" "--" "-x")))
  (should (string-search "comma" (kiai-shell-test--error "@claude,,codex fix it")))
  (should (string-search "comma" (kiai-shell-test--error "@,codex fix it")))
  (should (string-search "comma" (kiai-shell-test--error "@claude, fix it"))))

(ert-deftest kiai-shell-more-for-a-task ()
  ">ID TEXT adds to a task; with no text, or no task, it is an error."
  (should (equal (kiai-shell-parse ">t12 also handle tabs") '("send" "t12" "also handle tabs")))
  (should (equal (kiai-shell-parse "> t3k9x2   タブも \"扱う\"") '("send" "t3k9x2" "タブも \"扱う\"")))
  (should (equal (kiai-shell-parse "＞t12　タブも") '("send" "t12" "タブも")))
  (should (equal (kiai-shell-parse ">t12 --and this") '("send" "t12" "--" "--and this")))
  (should (equal (kiai-shell-test--error ">t12") "say what to add to t12 after its id"))
  (should (equal (kiai-shell-test--error ">t12   ") "say what to add to t12 after its id"))
  (should (string-search "which task" (kiai-shell-test--error ">")))
  (should (string-search "is no task" (kiai-shell-test--error ">-x do it"))))

(ert-deftest kiai-shell-issues-for-the-autopilot ()
  "A line of issue references hands those issues to the autopilot."
  (should (equal (kiai-shell-parse "#12") '("auto" "#12")))
  (should (equal (kiai-shell-parse "#12,#15") '("auto" "#12,#15")))
  (should (equal (kiai-shell-parse "#12, #15 #7") '("auto" "#12,#15,#7")))
  (should (equal (kiai-shell-parse "I3") '("auto" "I3")))
  (should (equal (kiai-shell-parse "i3,I4") '("auto" "I3,I4")))
  (should (equal (kiai-shell-parse "#12,I3") '("auto" "#12,I3")))
  (should (equal (kiai-shell-parse "#12,#12") '("auto" "#12")))
  (should (equal (kiai-shell-parse "＃12、＃15") '("auto" "#12,#15")))
  ;; The options of `kiai auto' may follow.
  (should (equal (kiai-shell-parse "#12,#15 --agent codex --wait")
                 '("auto" "#12,#15" "--agent" "codex" "--wait")))
  (should (equal (kiai-shell-parse "auto '#12,#15'") '("auto" "#12,#15")))
  ;; Not a reference: an error, never a goal for the autopilot.
  (should (string-search "names no issue" (kiai-shell-test--error "#12 fix it")))
  (should (string-search "names no issue" (kiai-shell-test--error "#")))
  (should (string-search "names no issue" (kiai-shell-test--error "#abc")))
  (should (string-search "unknown command" (kiai-shell-test--error "I3x")))
  (should (string-search "unknown command" (kiai-shell-test--error "12"))))

(ert-deftest kiai-shell-searches ()
  "?TEXT searches your notes, ??TEXT the project memory."
  (should (equal (kiai-shell-parse "?fermentation temperature") '("brain" "fermentation temperature")))
  (should (equal (kiai-shell-parse "? 発酵 温度 ") '("brain" "発酵 温度")))
  (should (equal (kiai-shell-parse "？発酵温度") '("brain" "発酵温度")))
  (should (equal (kiai-shell-parse "??parser") '("mem" "search" "parser")))
  (should (equal (kiai-shell-parse "?? the parser's \"bug\"") '("mem" "search" "the parser's \"bug\"")))
  (should (equal (kiai-shell-parse "？？パーサー") '("mem" "search" "パーサー")))
  (should (equal (kiai-shell-parse "?-n flag") '("brain" "--" "-n flag")))
  (should (equal (kiai-shell-parse "??--limit") '("mem" "search" "--" "--limit")))
  (should (string-search "your notes" (kiai-shell-test--error "?")))
  (should (string-search "project memory" (kiai-shell-test--error "??  "))))

(ert-deftest kiai-shell-a-shell-command ()
  "!COMMAND is a shell command, taken whole."
  (should (equal (kiai-shell-parse "!make test") '(:shell "make test")))
  (should (equal (kiai-shell-parse "! echo \"a  b\" | wc -c  ") '(:shell "echo \"a  b\" | wc -c")))
  (should (equal (kiai-shell-parse "！ls") '(:shell "ls")))
  (should (string-search "what to run" (kiai-shell-test--error "!"))))

(ert-deftest kiai-shell-the-words-of-the-shell ()
  "ls, help, exit and quit; an empty line and a comment do nothing."
  (should (equal (kiai-shell-parse "ls") '("status")))
  (should (string-search "!ls" (kiai-shell-test--error "ls -la")))
  (should (equal (kiai-shell-parse "help") '(:help)))
  (should (equal (kiai-shell-parse "kiai help") '("help")))
  (should (equal (kiai-shell-parse "exit") '(:exit)))
  (should (equal (kiai-shell-parse " quit ") '(:exit)))
  (should (string-search "no argument" (kiai-shell-test--error "exit now")))
  (should-not (kiai-shell-parse ""))
  (should-not (kiai-shell-parse "   \t　"))
  (should-not (kiai-shell-parse "; a comment"))
  (should-not (kiai-shell-parse "  ;@codex not a task"))
  (should-not (kiai-shell-parse "；コメント")))

(ert-deftest kiai-shell-any-other-kiai-command ()
  "Any other line is that `kiai' command, its words split as a shell
splits them."
  (should (equal (kiai-shell-parse "diff t12") '("diff" "t12")))
  (should (equal (kiai-shell-parse "adopt   t12") '("adopt" "t12")))
  (should (equal (kiai-shell-parse "wait t12 --until done --timeout 60")
                 '("wait" "t12" "--until" "done" "--timeout" "60")))
  (should (equal (kiai-shell-parse "auto list") '("auto" "list")))
  (should (equal (kiai-shell-parse "mem brief") '("mem" "brief")))
  (should (equal (kiai-shell-parse "journal --dry-run") '("journal" "--dry-run")))
  (should (equal (kiai-shell-parse "kiai diff t12") '("diff" "t12")))
  ;; `kiai' alone writes the journal in a terminal; here it starts nothing.
  (should (equal (kiai-shell-parse "kiai") '(:help)))
  (should (equal (kiai-shell-parse "kiai journal") '("journal")))
  ;; Quotes, as in a shell: double, single, and next to other text.
  (should (equal (kiai-shell-parse "mem add note \"Tabs in the parser\" \"It reads a tab as 8 spaces.\"")
                 '("mem" "add" "note" "Tabs in the parser" "It reads a tab as 8 spaces.")))
  (should (equal (kiai-shell-parse "claim 'the parser, all of it' --who me")
                 '("claim" "the parser, all of it" "--who" "me")))
  (should (equal (kiai-shell-parse "task \"say \\\"hi\\\" twice\" --agent=x")
                 '("task" "say \"hi\" twice" "--agent=x")))
  (should (equal (kiai-shell-parse "call task.get '{\"id\":\"t1\"}'") '("call" "task.get" "{\"id\":\"t1\"}")))
  (should (equal (kiai-shell-parse "mem add note \"\" ''") '("mem" "add" "note" "" "")))
  (should (equal (kiai-shell-parse "mem add note 日本語の\"題 名\"です") '("mem" "add" "note" "日本語の題 名です")))
  ;; A backslash outside quotes is itself, as in a path of MS-Windows.
  (should (equal (kiai-shell-parse "edit C:\\src\\a.el") '("edit" "C:\\src\\a.el")))
  (should (string-search "not closed" (kiai-shell-test--error "claim \"the parser")))
  (should (string-search "not closed" (kiai-shell-test--error "claim the parser's bug")))
  ;; `stop' stops the kernel: with a task after it, it was meant for `cancel'.
  (should (equal (kiai-shell-parse "stop") '("stop")))
  (should (equal (kiai-shell-parse "stop -w ../other") '("stop" "-w" "../other")))
  (should (string-search "cancel ID" (kiai-shell-test--error "stop t12")))
  (should (string-search "cancel ID" (kiai-shell-test--error "stop -w ../other t12"))))

(ert-deftest kiai-shell-an-unknown-word-is-never-a-task ()
  "A first word that is no command is an error on one line: a slip of
the fingers starts no agent."
  (should (equal (kiai-shell-test--error "fix the parser")
                 "unknown command `fix' (help lists the lines kiai sh takes)"))
  (should (equal (kiai-shell-test--error "dif t12")
                 "unknown command `dif' (help lists the lines kiai sh takes)"))
  (should (string-search "unknown command" (kiai-shell-test--error "codex fix the parser")))
  (should (string-search "unknown command" (kiai-shell-test--error "パーサーを直して")))
  (should (string-search "unknown command" (kiai-shell-test--error "--agent codex")))
  ;; Not for the shell: the kernel in the foreground, and the shell itself.
  (should (string-search "unknown command" (kiai-shell-test--error "serve")))
  (should (string-search "unknown command" (kiai-shell-test--error "sh -c ls")))
  (should (string-search "unknown command" (kiai-shell-test--error "\"\""))))

(ert-deftest kiai-shell-a-text-without-quotes-loses-no-word ()
  "A command that takes a text reads one argument: `kiai' would go on
with the first word of a text with no quotes around it.  In the shell
that is an error, before an agent starts on half a sentence."
  (should (equal (kiai-shell-test--error "task fix the parser")
                 "too many words for `task': put the text in quotes"))
  (should (equal (kiai-shell-parse "task \"fix the parser\" --agent codex --draft")
                 '("task" "fix the parser" "--agent" "codex" "--draft")))
  (should (string-search "too many words for `plan'" (kiai-shell-test--error "plan add a parser")))
  (should (string-search "too many words for `compare'"
                         (kiai-shell-test--error "compare fix it --agents claude,codex")))
  (should (equal (kiai-shell-parse "compare 'fix it' --agents claude,codex --test \"make test\"")
                 '("compare" "fix it" "--agents" "claude,codex" "--test" "make test")))
  (should (string-search "too many words for `send'" (kiai-shell-test--error "send t12 also handle tabs")))
  (should (equal (kiai-shell-parse "send t12 \"also handle tabs\"") '("send" "t12" "also handle tabs")))
  (should (string-search "too many words for `claim'" (kiai-shell-test--error "claim the parser")))
  (should (string-search "too many words for `brain'" (kiai-shell-test--error "brain fermentation temperature")))
  (should (equal (kiai-shell-parse "brain \"fermentation temperature\" --limit 3")
                 '("brain" "fermentation temperature" "--limit" "3")))
  (should (string-search "too many words for `mem'" (kiai-shell-test--error "mem search tabs in the parser")))
  (should (string-search "too many words for `mem'" (kiai-shell-test--error "mem add note Tabs in the parser now")))
  (should (equal (kiai-shell-parse "mem list issue") '("mem" "list" "issue")))
  ;; The autopilot: one goal, or issues, or one of its own words.
  (should (equal (kiai-shell-test--error "auto fix the parser")
                 "too many words for `auto': one goal in quotes, or issues such as #12,#15"))
  (should (equal (kiai-shell-parse "auto \"fix the parser\" --merge human --wait")
                 '("auto" "fix the parser" "--merge" "human" "--wait")))
  (should (equal (kiai-shell-parse "auto") '("auto")))
  (should (equal (kiai-shell-parse "auto I1 I2 --wait") '("auto" "I1" "I2" "--wait")))
  (should (equal (kiai-shell-parse "auto '#12' '#15'") '("auto" "#12" "#15")))
  (should (equal (kiai-shell-parse "auto log a1") '("auto" "log" "a1")))
  (should (equal (kiai-shell-parse "auto stop a1") '("auto" "stop" "a1")))
  (should (string-search "too many words for `auto'" (kiai-shell-test--error "#12 --agent codex fix")))
  (should (string-search "too many words for `auto'" (kiai-shell-test--error "auto '#12' fix it"))))

(ert-deftest kiai-shell-knows-the-commands-of-kiai ()
  "The shell takes every command of the `kiai' client: those the code of
kiai-cli.el dispatches on, read from that code."
  (let (heads)
    (with-temp-buffer
      (insert-file-contents (expand-file-name "kiai-cli.el" kiai-lisp-directory))
      (goto-char (point-min))
      (re-search-forward "^(defun kiai-cli--client ")
      (goto-char (match-beginning 0))
      (let ((form (read (current-buffer))))
        (named-let walk ((x form))
          (when (consp x)
            (if (eq (car x) 'pcase)
                (dolist (clause (cddr x))
                  (when (stringp (car-safe clause)) (push (car clause) heads))
                  (walk (cdr-safe clause)))
              (walk (car x))
              (walk (cdr x)))))))
    ;; The first `pcase' of the function is the one on the command; those
    ;; inside it are on a second word (mem add, auto list...).
    (dolist (c '("status" "task" "plan" "compare" "send" "start" "cancel" "rm" "adopt" "log" "diff"
                 "mem" "lesson" "auto" "stats" "journal" "review" "brain" "claims" "claim" "release" "ext" "call"
                 "watch" "wait"))
      (should (member c heads))
      (should (member c kiai-shell-commands)))
    (dolist (c kiai-shell-commands)
      (should (or (member c heads) (member c '("up" "stop" "edit" "doctor" "version")))))
    (dolist (c '("serve" "sh" "help" "ls" "exit" "quit" ""))
      (should-not (member c kiai-shell-commands)))))

(ert-deftest kiai-shell-teaches-a-lesson ()
  "A line that begins with + is a lesson for the agents of the project,
its text whole; the mark may be full width, and the words of
`kiai lesson' that are no lesson are not taken for one."
  (should (equal (kiai-shell-parse "+keep the output of inputs no issue names")
                 '("lesson" "keep the output of inputs no issue names")))
  (should (equal (kiai-shell-parse "＋ 出力を変えない") '("lesson" "出力を変えない")))
  (should (equal (kiai-shell-parse "+-x is kept") '("lesson" "--" "-x is kept")))
  (should (equal (kiai-shell-parse "lesson list") '("lesson" "list")))
  (should (equal (kiai-shell-parse "lesson drop L2") '("lesson" "drop" "L2")))
  (should-error (kiai-shell-parse "+") :type 'user-error)
  (should-error (kiai-shell-parse "+list") :type 'user-error)
  (should-error (kiai-shell-parse "lesson keep the output") :type 'user-error))

(ert-deftest kiai-shell-issue-references-of-kiai-auto ()
  "`kiai auto' takes a goal that is only issue references as those issues."
  (should (equal (kiai-cli--issue-refs "#12") '("#12")))
  (should (equal (kiai-cli--issue-refs "#12,#15") '("#12" "#15")))
  (should (equal (kiai-cli--issue-refs " #12 , #15,,I3 ") '("#12" "#15" "I3")))
  (should (equal (kiai-cli--issue-refs "i3,I3,i10") '("I3" "I10")))
  (should-not (kiai-cli--issue-refs ""))
  (should-not (kiai-cli--issue-refs "fix #12"))
  (should-not (kiai-cli--issue-refs "#12 and #15"))
  (should-not (kiai-cli--issue-refs "12"))
  (should-not (kiai-cli--issue-refs "#12a"))
  (should-not (kiai-cli--issue-refs "N3"))
  (should-not (kiai-cli--issue-refs "Improve the parser")))

(ert-deftest kiai-shell-arguments-after-two-hyphens ()
  "After an argument --, `kiai' reads no more options."
  (let (kiai-cli--pos kiai-cli--flags)
    (kiai-cli--parse '("task" "--agent" "codex" "--" "--help is not printed" "-x"))
    (should (equal kiai-cli--pos '("task" "--help is not printed" "-x")))
    (should (equal kiai-cli--flags '(("agent" . "codex"))))
    (kiai-cli--parse '("task" "fix it" "--draft" "--title" "T"))
    (should (equal kiai-cli--pos '("task" "fix it")))
    (should (equal (kiai-cli--flag "draft") "1"))
    (should (equal (kiai-cli--flag "title") "T"))))

;;;; Running a line

(defun kiai-shell-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-st-" t)))))
    (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(defmacro kiai-shell-test--with-kernel (config &rest body)
  "Run BODY with `socket' and `repo' bound, a kernel running on a new repo.
CONFIG is the text of its config.eld, with %d for the port of a fake
llama-server and %S for its model."
  (declare (indent 1))
  `(let* ((repo (kiai-shell-test--repo))
          (home (make-temp-file "kiai-st-home-" t))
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
       (insert (format ,config (process-get server :port) (expand-file-name "m.gguf" home))))
     (unwind-protect
         ;; A minute to start, not ten seconds: the computer may be busy,
         ;; and a kernel that comes up late would be left running.
         (let ((socket (cdr (kiai-ensure-kernel repo nil 60))))
           (ignore socket)
           (unwind-protect (progn ,@body)
             (kiai-rpc socket "shutdown")
             (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
       (delete-process server))))

(defun kiai-shell-test--wait (what pred secs)
  "Wait up to SECS seconds until PRED gives non-nil; return it.
WHAT says what was waited for, if it never comes."
  (let (v)
    (with-timeout (secs (error "Waited %d s for %s" secs what))
      (while (not (setq v (funcall pred))) (sleep-for 0.2)))
    v))

(defun kiai-shell-test--plain ()
  "A new folder that is in no git repository; return it, with a slash.
Skip the test where the temporary folder is itself inside a repository:
the lines run there would be for that repository and its kernel."
  (let ((dir (file-name-as-directory (file-truename (make-temp-file "kiai-st-plain-" t)))))
    (when (kiai-git-toplevel dir)
      (ert-skip "the temporary folder is inside a git repository"))
    dir))

(defun kiai-shell-test--kiai (dir input &rest args)
  "Run the `kiai' command with ARGS in DIR, as bin/kiai runs it.
INPUT, a string, is its standard input.  Return (STATUS . OUTPUT), the
output being what it wrote to the standard output and standard error."
  (let ((default-directory (file-name-as-directory dir))
        (in (make-temp-file "kiai-st-in-")))
    (unwind-protect
        (with-temp-buffer
          (let ((coding-system-for-write 'utf-8-unix)) (write-region (or input "") nil in nil 'silent))
          (let* ((coding-system-for-read 'utf-8)
                 (status (apply #'call-process (kiai-emacs-program) in t nil
                                "-Q" "--batch" "-L" (directory-file-name kiai-lisp-directory)
                                "-l" "kiai-cli" "-f" "kiai-cli-main" "--" args)))
            (cons status (buffer-string))))
      (delete-file in))))

(ert-deftest kiai-shell-runs-shell-commands ()
  "!COMMAND runs in the folder, its output is what the line says, and a
status that is not 0 is said too.  Nothing here needs a kernel."
  (skip-unless (not (eq system-type 'windows-nt)))
  (let ((dir (kiai-shell-test--plain)))
    (with-temp-file (expand-file-name "here.txt" dir) (insert "x\n"))
    (should (equal (kiai-shell-run "!echo hi" dir) "hi\n"))
    (should (equal (kiai-shell-run "!false" dir) "[exit 1]\n"))
    (should (equal (kiai-shell-run "!printf 'no newline'; exit 3" dir) "no newline\n[exit 3]\n"))
    (should (equal (kiai-shell-run "!echo out; echo err >&2" dir) "out\nerr\n"))
    (should (equal (kiai-shell-run "!ls" dir) "here.txt\n"))
    (should (equal (kiai-shell-run "!echo 日本語" dir) "日本語\n"))
    ;; The command gets no input: it cannot wait for the person.
    (should (equal (kiai-shell-run "!cat" dir) ""))
    (should (equal (kiai-shell-test--result "!exit 7" dir) 7))
    (should (equal (kiai-shell-test--result "!true" dir) 0))
    (let ((default-directory dir))
      (should (equal (kiai-shell-run "!ls") "here.txt\n")))))

(ert-deftest kiai-shell-says-what-is-wrong-on-one-line ()
  "An error is one line that begins with \"kiai: \"; it is never a signal
to the caller, and the words of the shell need no kernel."
  (let ((dir (kiai-shell-test--plain)))
    (should (equal (kiai-shell-run "fix the parser" dir)
                   "kiai: unknown command `fix' (help lists the lines kiai sh takes)\n"))
    (should (equal (kiai-shell-run "@codex" dir) "kiai: say what to do after @codex\n"))
    (should (equal (kiai-shell-run "" dir) ""))
    (should (equal (kiai-shell-run "; nothing" dir) ""))
    (should (equal (kiai-shell-run "exit" dir) ""))
    (should (eq (kiai-shell-test--result "quit" dir) 'exit))
    (should (equal (kiai-shell-test--result "nope" dir)
                   "unknown command `nope' (help lists the lines kiai sh takes)"))
    (should (equal (kiai-shell-run "version" dir) (format "kiai %s\n" kiai-version)))
    (let ((help (kiai-shell-run "help" dir)))
      (should (string-prefix-p "One line, one action:\n" help))
      (should (string-suffix-p "kiai help lists every command.\n" help))
      (dolist (mark '("@codex " "@claude,codex " ">t12 " "#12,#15" "?fermentation" "??parser" "!make test" "  ls "))
        (should (string-search mark help))))
    (should (string-prefix-p "kiai — hand your issues to AI agents" (kiai-shell-run "kiai help" dir)))
    ;; A folder that is no repository: the commands say so, each on a line.
    (let ((out (kiai-shell-run "ls" dir)))
      (should (string-match-p "\\`kiai: .* is not a git repository.*\n\\'" out)))
    (should (string-match-p "\\`kiai: .* is not a git repository\n\\'" (kiai-shell-run "stop" dir)))))

(ert-deftest kiai-shell-drives-tasks ()
  "On a repository with the model of this computer: @local TEXT makes a
task that ls shows, >ID TEXT adds to it, ??WORD finds what mem add
recorded, and an unknown word starts nothing."
  (kiai-shell-test--with-kernel
      "(:roles (:implementer \"local\")
 :local (:port %d :model %S :server \"python3\" :idle 1))"
    (let* ((tasks (lambda () (append (plist-get (kiai-rpc socket "state") :tasks) nil)))
           (out (kiai-shell-run "@local write hello.txt, please" repo))
           (id (and (string-match "\\`\\(t[[:alnum:]]+\\) " out) (match-string 1 out))))
      ;; As `kiai task' prints it: the id, the title, the agent, the status.
      (should (string-match-p "\\`t[[:alnum:]]+ write hello.txt, please (local, [a-z_]+)\n\\'" out))
      (should (equal (mapcar (lambda (tk) (plist-get tk :id)) (funcall tasks)) (list id)))
      (should (equal (plist-get (car (funcall tasks)) :agent) "local"))
      ;; ls is `kiai status'.
      (let ((ls (kiai-shell-run "ls" repo)))
        (should (string-search (format "  %s " id) ls))
        (should (string-search "write hello.txt, please" ls))
        (should (string-search "agent local" ls)))
      ;; wait ID is `kiai wait ID': it ends when the task has, and Emacs goes on.
      (should (equal (kiai-shell-run (format "wait %s --timeout 120" id) repo) (format "%s done\n" id)))
      (should (file-exists-p (expand-file-name
                              "hello.txt" (plist-get (kiai-rpc socket "task.get" (list :id id)) :worktree))))
      ;; >ID TEXT is `kiai send': it says nothing, and the task takes a turn.
      (should (equal (kiai-shell-run (format ">%s also say \"bye\", with no quoting" id) repo) ""))
      (should (equal (kiai-shell-run (format "wait %s --timeout 120" id) repo) (format "%s done\n" id)))
      (let ((log (kiai-shell-run (format "log %s" id) repo)))
        (should (string-search "write hello.txt, please" log))
        (should (string-search "also say \"bye\", with no quoting" log)))
      (should (string-search "hello from the local model" (kiai-shell-run (format "diff %s" id) repo)))
      ;; A status the command ends with is returned, not the end of Emacs.
      (should (equal (kiai-shell-test--result (format "wait %s --until blocked --timeout 120" id) repo) 1))
      ;; The project memory: mem add records, ??WORD searches.
      (should (string-search "\"N1\"" (kiai-shell-run
                                         "mem add note \"Tabs in the parser\" \"A tab counts as 8 spaces.\"" repo)))
      (let ((found (kiai-shell-run "??parser" repo)))
        (should (string-search "[N1] (note, active) Tabs in the parser" found)))
      (should (equal (kiai-shell-run "??nothingmatchesthis" repo) ""))
      ;; An unknown word, and the kernel's own errors: one line, no new task.
      (should (equal (kiai-shell-run "wrte hello.txt" repo)
                     "kiai: unknown command `wrte' (help lists the lines kiai sh takes)\n"))
      (should (string-match-p "\\`kiai: .*nosuchagent.*\n\\'" (kiai-shell-run "@nosuchagent do it" repo)))
      (should (string-match-p "\\`kiai: .*\n\\'" (kiai-shell-run ">t0nope0 more" repo)))
      (should (= (length (funcall tasks)) 1))
      ;; From a folder inside the repository, and with `default-directory'.
      (make-directory (expand-file-name "sub" repo))
      (let ((default-directory (file-name-as-directory (expand-file-name "sub" repo))))
        (should (string-search (format "  %s " id) (kiai-shell-run "ls")))
        (unless (eq system-type 'windows-nt)
          ;; A shell command runs at the root of the repository.
          (should (string-search "a.txt" (kiai-shell-run "!ls")))))
      ;; The same lines through the command: `kiai sh -c', and the standard input.
      (let ((r (kiai-shell-test--kiai repo nil "sh" "-c" "ls")))
        (should (equal (car r) 0))
        (should (string-search (format "  %s " id) (cdr r))))
      (let ((r (kiai-shell-test--kiai repo nil "sh" "-c" "wrte hello.txt")))
        (should (equal (car r) 1))
        (should (equal (cdr r) "kiai: unknown command `wrte' (help lists the lines kiai sh takes)\n")))
      (let ((r (kiai-shell-test--kiai repo (format "; the tasks\nls\n\n??parser\nlog %s\n" id) "sh")))
        (should (equal (car r) 0))
        (should (string-prefix-p "kiai> ; the tasks\nkiai> ls\n" (cdr r)))
        (should (string-search "\nkiai> \nkiai> ??parser\n[N1] (note, active) Tabs in the parser\nkiai> log " (cdr r))))
      (should (= (length (funcall tasks)) 1)))))

(ert-deftest kiai-shell-the-command-reads-lines ()
  "`kiai sh -c LINE' runs one line; `kiai sh' runs the lines of its
standard input, each shown after the prompt.  The status is 0 when all
ran, 1 after an error or a shell command that failed."
  (skip-unless (not (eq system-type 'windows-nt)))
  (let ((dir (kiai-shell-test--plain)))
    (should (equal (kiai-shell-test--kiai dir nil "sh" "-c" "!echo hi") '(0 . "hi\n")))
    (should (equal (kiai-shell-test--kiai dir nil "sh" "-c" "!false") '(1 . "[exit 1]\n")))
    (should (equal (kiai-shell-test--kiai dir nil "sh" "-c" "!echo 日本語; exit 4") '(1 . "日本語\n[exit 4]\n")))
    (should (equal (kiai-shell-test--kiai dir nil "sh" "-c" "") '(0 . "")))
    (should (equal (kiai-shell-test--kiai dir nil "sh" "-c" "nope")
                   '(1 . "kiai: unknown command `nope' (help lists the lines kiai sh takes)\n")))
    ;; -w DIR, as for every command.
    (should (equal (kiai-shell-test--kiai temporary-file-directory nil "sh" "-w" dir "-c" "!pwd")
                   (cons 0 (concat (directory-file-name dir) "\n"))))
    ;; The standard input: every line is run, the last one with no newline too.
    (should (equal (kiai-shell-test--kiai dir "!echo one\n; a comment\n\n!echo 二\nversion" "sh")
                   (cons 0 (format "kiai> !echo one\none\nkiai> ; a comment\nkiai> \nkiai> !echo 二\n二\nkiai> version\nkiai %s\n"
                                   kiai-version))))
    ;; An error does not stop the lines after it; the status says there was one.
    (should (equal (kiai-shell-test--kiai dir "nope\n!echo after\n" "sh")
                   '(1 . "kiai> nope\nkiai: unknown command `nope' (help lists the lines kiai sh takes)\nkiai> !echo after\nafter\n")))
    (should (equal (car (kiai-shell-test--kiai dir "!echo a\n!exit 2\n!echo b\n" "sh")) 1))
    ;; exit leaves: the lines after it are not run.
    (should (equal (kiai-shell-test--kiai dir "!echo a\nexit\n!echo b\n" "sh")
                   '(0 . "kiai> !echo a\na\nkiai> exit\n")))
    (should (equal (kiai-shell-test--kiai dir "" "sh") '(0 . "")))
    ;; -t is the shell in the terminal, which the launcher opens.
    (let ((r (kiai-shell-test--kiai dir "" "sh" "-t" "-c" "!echo hi")))
      (should (equal (car r) 1))
      (should (string-search "not both" (cdr r))))
    (should (string-search "needs the launcher" (cdr (kiai-shell-test--kiai dir "" "sh" "-t"))))
    ;; Words after sh are a mistake, not lines.
    (let ((r (kiai-shell-test--kiai dir "" "sh" "ls")))
      (should (equal (car r) 1))
      (should (string-prefix-p "kiai: usage: kiai sh" (cdr r))))))

(ert-deftest kiai-shell-auto-takes-on-the-issues-named ()
  "`kiai auto I1', and the line I1 of the shell, take on that open issue
and no other; an issue that is not open, or that a run has taken on,
is an error that names it and starts nothing."
  (kiai-shell-test--with-kernel
      "(:test \"cat a.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\") :parallel 1)
 :local (:port %d :model %S :server \"python3\" :idle 1)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
    (let* ((add (lambda (title body &optional tags)
                  (plist-get (kiai-rpc socket "memory.add" (list :kind "issue" :title title :body body
                                                                 :tags (vconcat tags)))
                             :id)))
           (i1 (funcall add "issue-check: add hello" "hello.txt should say hello."))
           (i2 (funcall add "issue-check: add bye" "bye.txt should say bye."))
           (i3 (funcall add "What should the logo be?" "Ideas welcome." '("question")))
           (runs (lambda () (append (kiai-rpc socket "auto.list") nil))))
      (should (equal (list i1 i2 i3) '("I1" "I2" "I3")))
      ;; Not an open issue: named, and nothing starts.  The good one next
      ;; to it does not start either.
      (should (equal (kiai-shell-run "I1,I9" repo) "kiai: I9 is not an open issue\n"))
      (should (string-match-p "\\`kiai: I3 has the label question, which the autopilot leaves out"
                              (kiai-shell-run "auto I3" repo)))
      ;; Through the command: a word after an issue is no goal.
      (should (equal (kiai-shell-test--kiai repo nil "auto" "I1" "now")
                     '(1 . "kiai: after I1, `now' names no issue (kiai auto '#12,#15', or one goal in quotes)\n")))
      (should-not (funcall runs))
      ;; The line I1 is `kiai auto I1': one run, for that issue.
      (let ((out (kiai-shell-run "i1" repo)))
        (should (string-match-p "\\`a1  running  I1 issue-check: add hello\n" out))
        (should (string-search "`kiai auto list'" out)))
      (should (equal (mapcar (lambda (r) (plist-get r :issue)) (funcall runs)) '("I1")))
      (should (equal (plist-get (car (funcall runs)) :batch) "b1"))
      ;; Taken on already, whatever becomes of it.
      (should (string-match-p "\\`kiai: I1 was taken on by the run a1 already (.*)\n\\'"
                              (kiai-shell-run "I1" repo)))
      (should (string-match-p "\\`kiai: I1 was taken on by the run a1 already"
                              (kiai-shell-run "I2,I1" repo)))
      (should (= (length (funcall runs)) 1))
      ;; The other one, through the command and with an option of `kiai auto'.
      (let ((r (kiai-shell-test--kiai repo nil "auto" "I2" "--merge" "human")))
        (should (equal (car r) 0))
        (should (string-match-p "\\`a2  \\(running\\|queued\\) +I2 issue-check: add bye\n" (cdr r))))
      (should (equal (mapcar (lambda (r) (list (plist-get r :issue) (plist-get r :merge) (plist-get r :batch)))
                             (funcall runs))
                     '(("I1" "ai" "b1") ("I2" "human" "b2"))))
      ;; auto list is `kiai auto list'.
      (should (string-match-p "\\`a1  .*I1  issue-check: add hello" (kiai-shell-run "auto list" repo)))
      (dolist (r (funcall runs))
        (kiai-shell-run (format "auto stop %s" (plist-get r :id)) repo))
      (kiai-shell-test--wait
       "the runs to stop"
       (lambda () (not (cl-some (lambda (r) (member (plist-get r :status) '("running" "queued"))) (funcall runs))))
       60)
      ;; Its run stopped: named again, the issue is taken on again, in a
      ;; new run.  `kiai auto' with nothing named still leaves it out.
      (when (equal (plist-get (car (funcall runs)) :status) "stopped")
        (should (equal (kiai-rpc socket "auto.issues") []))
        (should (string-match-p "\\`a3  running  I1 issue-check: add hello\n" (kiai-shell-run "I1" repo)))
        (kiai-shell-run "auto stop a3" repo)))))

(ert-deftest kiai-shell-auto-with-only-takes-those-in-that-order ()
  "The kernel's auto.issues with :only starts a run for each issue named,
in the order given and each once, as one batch."
  (kiai-shell-test--with-kernel
      "(:test \"cat a.txt\"
 :roles (:implementer \"local\")
 :auto (:agents (\"local\" \"checker\") :parallel 1)
 :local (:port %d :model %S :server \"python3\" :idle 1)
 :agents (:checker (:label \"Checker\" :builtin \"local\" :permissions \"ask\")))"
    (dolist (title '("issue-check: add hello" "issue-check: add bye" "issue-check: add more"))
      (kiai-rpc socket "memory.add" (list :kind "issue" :title title :body "As the title says.")))
    ;; No issue named: none, not all of them.
    (should (equal (kiai-rpc socket "auto.issues" (list :only [])) []))
    (let ((runs (append (kiai-rpc socket "auto.issues" (list :only ["I3" "I1" "I3"])) nil)))
      (should (equal (mapcar (lambda (r) (plist-get r :issue)) runs) '("I3" "I1")))
      (should (equal (mapcar (lambda (r) (plist-get r :status)) runs) '("running" "queued")))
      (should (equal (mapcar (lambda (r) (plist-get r :batch)) runs) '("b1" "b1")))
      (should (string-prefix-p "issue-check: add more" (plist-get (car runs) :goal)))
      ;; Without :only, as before: what is left to take on.
      (let ((rest (append (kiai-rpc socket "auto.issues" nil) nil)))
        (should (equal (mapcar (lambda (r) (plist-get r :issue)) rest) '("I2"))))
      (dolist (r (append (kiai-rpc socket "auto.list") nil))
        (kiai-rpc socket "auto.stop" (list :id (plist-get r :id)))))))

;;;; The buffer

(defmacro kiai-shell-test--with-buffer (dir &rest body)
  "Run BODY in a new agent shell for the folder DIR, then kill it.
No history file is read or written."
  (declare (indent 1))
  `(let* ((kiai-shell-history-file nil)
          (buffer (kiai-shell--buffer ,dir)))
     (unwind-protect
         (with-current-buffer buffer ,@body)
       (kill-buffer buffer))))

(defun kiai-shell-test--type (line)
  "Type LINE at the prompt of the agent shell and send it."
  (goto-char (point-max))
  (insert line)
  (comint-send-input))

(ert-deftest kiai-shell-the-buffer-runs-what-is-typed ()
  "M-x kiai-shell is a comint buffer: a line typed after the prompt is
run, what it says comes after it, then the prompt again."
  (skip-unless (not (eq system-type 'windows-nt)))
  (let ((dir (kiai-shell-test--plain)))
    (kiai-shell-test--with-buffer dir
      (should (derived-mode-p 'kiai-shell-mode 'comint-mode))
      (should (equal (buffer-name) (format "*kiai sh: %s*" (file-name-nondirectory (directory-file-name dir)))))
      (should (equal default-directory dir))
      (should (get-buffer-process (current-buffer)))
      (should (string-match-p "\\`The agent shell of .*help lists the lines\\.\nkiai> \\'" (buffer-string)))
      (kiai-shell-test--type "!echo hi")
      (should (string-suffix-p "kiai> !echo hi\nhi\nkiai> " (buffer-string)))
      (kiai-shell-test--type "nope")
      (should (string-suffix-p
               "kiai> nope\nkiai: unknown command `nope' (help lists the lines kiai sh takes)\nkiai> "
               (buffer-string)))
      (kiai-shell-test--type "")
      (kiai-shell-test--type "!false")
      (should (string-suffix-p "kiai> \nkiai> !false\n[exit 1]\nkiai> " (buffer-string)))
      ;; The prompt cannot be edited; what was typed comes back with M-p.
      (should (get-text-property (- (point-max) 2) 'read-only))
      (should (equal (ring-elements comint-input-ring) '("!false" "nope" "!echo hi")))
      (let ((inhibit-message t)) (comint-previous-input 1))
      (should (string-suffix-p "kiai> !false" (buffer-string)))
      (comint-kill-input)
      ;; The same buffer again for the same folder.
      (should (eq (kiai-shell--buffer dir) (current-buffer)))
      (should (string-suffix-p "[exit 1]\nkiai> " (buffer-string)))
      ;; Another folder of the same name has a shell of its own.
      (let* ((name (file-name-nondirectory (directory-file-name dir)))
             (twin (file-name-as-directory
                    (expand-file-name name (file-truename (make-temp-file "kiai-st-plain-" t)))))
             (other (progn (make-directory twin) (kiai-shell--buffer twin))))
        (unwind-protect
            (progn
              (should-not (eq other (current-buffer)))
              (should (equal (buffer-name other) (format "*kiai sh: %s*<2>" name)))
              (should (equal (buffer-local-value 'default-directory other) twin))
              (should (eq (kiai-shell--buffer twin) other)))
          (kill-buffer other))))))

(ert-deftest kiai-shell-the-buffer-leaves-on-exit ()
  "The line exit closes the buffer of the shell."
  (let* ((dir (kiai-shell-test--plain))
         (kiai-shell-history-file nil)
         (buffer (kiai-shell--buffer dir)))
    (unwind-protect
        (progn
          (with-current-buffer buffer (kiai-shell-test--type "exit"))
          ;; It leaves once `comint-send-input' is done.
          (with-timeout (10 nil) (while (buffer-live-p buffer) (sleep-for 0.05)))
          (should-not (buffer-live-p buffer)))
      (when (buffer-live-p buffer) (kill-buffer buffer)))))

(ert-deftest kiai-shell-the-buffer-keeps-its-history ()
  "The lines typed are written to `kiai-shell-history-file' when the
shell is closed, and come back in the next one."
  (skip-unless (not (eq system-type 'windows-nt)))
  (let* ((dir (kiai-shell-test--plain))
         (kiai-shell-history-file (expand-file-name "history" dir)))
    (with-current-buffer (kiai-shell--buffer dir)
      (kiai-shell-test--type "!echo one")
      (kiai-shell-test--type "; two")
      (kill-buffer))
    (should (equal (with-temp-buffer (insert-file-contents kiai-shell-history-file) (buffer-string))
                   "!echo one\n; two\n"))
    (with-current-buffer (kiai-shell--buffer dir)
      (unwind-protect
          (should (equal (ring-elements comint-input-ring) '("; two" "!echo one")))
        (kill-buffer)))))

(defmacro kiai-shell-test--with-project (&rest body)
  "Run BODY in a new agent shell tied to a made-up connected project.
`conn' is its connection; `event' gives it an event, as the kernel's
reach the editor.  Nothing is announced outside Emacs."
  (declare (indent 0))
  `(let* ((dir (kiai-shell-test--plain))
          (kiai-seen-file (make-temp-file "kiai-st-seen" nil ".eld"))
          (kiai--seen nil)
          (kiai--seen-timer nil)
          (kiai-notify nil)
          (conn (kiai--conn-create :root "/nowhere/project" :name "project" :branch "main"))
          (kiai--conns (list (cons "/nowhere/project" conn)))
          (event (lambda (&rest ev) (kiai--on-event conn ev))))
     (ignore event)
     (delete-file kiai-seen-file)
     (unwind-protect
         (kiai-shell-test--with-buffer dir
           (setq kiai--root "/nowhere/project")
           ,@body)
       (when (timerp kiai--seen-timer) (cancel-timer kiai--seen-timer))
       (when (timerp (kiai--conn-timer conn)) (cancel-timer (kiai--conn-timer conn))))))

(ert-deftest kiai-shell-says-what-the-tasks-become ()
  "A task of the project that is done, fails, stops or waits for the
person says so on a line above the prompt; what is being typed stays."
  (let ((task (lambda (status &rest more)
                (append (list :id "t12" :agent "codex" :title "Fix the parser" :status status) more))))
    (should (equal (kiai-shell--status-line
                    (funcall task "done" :diffstat '(:files 3 :insertions 20 :deletions 4)))
                   "t12 codex done: 3 files +20 -4"))
    (should (equal (kiai-shell--status-line
                    (funcall task "done" :diffstat '(:files 1 :insertions 2 :deletions 0)))
                   "t12 codex done: 1 file +2 -0"))
    (should (equal (kiai-shell--status-line (funcall task "done" :diffstat '(:files 0 :insertions 0 :deletions 0)))
                   "t12 codex done"))
    (should (equal (kiai-shell--status-line (funcall task "failed" :error "stop reason: refusal\nsecond line"))
                   "t12 codex failed: stop reason: refusal second line"))
    (should (equal (kiai-shell--status-line (funcall task "needs_you")) "t12 codex needs_you"))
    (kiai-shell-test--with-project
      (goto-char (point-max))
      (insert "@codex half a li")
      (let ((typed (point))
            (input (lambda ()
                     (buffer-substring-no-properties
                      (marker-position (process-mark (get-buffer-process (current-buffer)))) (point-max)))))
        ;; Queued, then working: nothing to say yet.
        (funcall event :type "task" :task (funcall task "queued"))
        (funcall event :type "task" :task (funcall task "running"))
        (should (string-suffix-p "lists the lines.\nkiai> @codex half a li" (buffer-string)))
        (funcall event :type "task"
                 :task (funcall task "done" :diffstat '(:files 3 :insertions 20 :deletions 4)))
        (should (string-suffix-p "lists the lines.\nt12 codex done: 3 files +20 -4\nkiai> @codex half a li"
                                 (buffer-string)))
        ;; Point is still where the person types, and the prompt is whole.
        (should (= (point) (point-max)))
        (should (> (point) typed))
        (should (equal (funcall input) "@codex half a li"))
        ;; The same state again is not a change.
        (funcall event :type "task"
                 :task (funcall task "done" :diffstat '(:files 3 :insertions 20 :deletions 4)))
        (funcall event :type "task" :task (funcall task "running"))
        (funcall event :type "task" :task (funcall task "failed" :error "stop reason: refusal"))
        (should (string-suffix-p
                 "lists the lines.\nt12 codex done: 3 files +20 -4\nt12 codex failed: stop reason: refusal\nkiai> @codex half a li"
                 (buffer-string)))
        (should (equal (funcall input) "@codex half a li")))
      ;; The line typed is still sent as it was typed, and the prompt is
      ;; still not to be edited.
      (comint-kill-input)
      (kiai-shell-test--type "; nothing")
      (should (string-suffix-p "refusal\nkiai> ; nothing\nkiai> " (buffer-string)))
      (should (get-text-property (- (point-max) 2) 'read-only))
      ;; A task of another project says nothing here.
      (let ((before (buffer-string)))
        (kiai--on-event (kiai--conn-create :root "/nowhere/other" :name "other")
                        (list :type "task" :task (funcall task "done")))
        (should (equal (buffer-string) before))))))

(ert-deftest kiai-shell-says-what-a-run-of-the-autopilot-becomes ()
  "A run of the autopilot that ends says so above the prompt: merged,
stopped, or left for a person, with the last line of its log."
  (let ((run (lambda (status &rest log)
               (list :id "a3" :issue "#12" :title "Fix the parser" :status status
                     :log (vconcat (mapcar (lambda (text) (list :ts "2026-12-24T10:00:00+09:00" :text text))
                                           log))))))
    (should (equal (kiai-shell--run-line (funcall run "done" "Started: Fix the parser" "Merged into main (#14)"))
                   "a3 #12 done: Merged into main (#14)"))
    (should (equal (kiai-shell--run-line (funcall run "stopped")) "a3 #12 stopped"))
    (should (equal (kiai-shell--run-line (list :id "a4" :issue "" :status "needs_you" :log []))
                   "a4 needs_you"))
    (kiai-shell-test--with-project
      ;; Taken on, waiting for its turn, working: nothing to say yet.
      (funcall event :type "auto" :run (funcall run "queued" "Waiting for its turn: Fix the parser"))
      (funcall event :type "auto" :run (funcall run "running" "Started: Fix the parser"))
      (funcall event :type "auto" :run (funcall run "running" "Started: Fix the parser" "The tests pass"))
      (should (string-suffix-p "lists the lines.\nkiai> " (buffer-string)))
      (funcall event :type "auto" :run (funcall run "done" "Started: Fix the parser" "Merged into main (#14)"))
      (should (string-suffix-p "lists the lines.\na3 #12 done: Merged into main (#14)\nkiai> " (buffer-string)))
      ;; The run changes again without changing state: nothing more.
      (funcall event :type "auto" :run (funcall run "done" "Started: Fix the parser" "Merged into main (#14)" "x"))
      (should (string-suffix-p "lists the lines.\na3 #12 done: Merged into main (#14)\nkiai> " (buffer-string)))
      (should (equal (mapcar (lambda (r) (plist-get r :id)) (kiai--conn-autos conn)) '("a3"))))))

(ert-deftest kiai-shell-completes-the-first-word-agents-and-tasks ()
  "TAB completes a command, an agent after @, a task after > and after
the commands that take one."
  (let* ((dir (kiai-shell-test--plain))
         (conn (kiai--conn-create :root "/nowhere/project" :name "project"
                                  :agents (vector (list :name "claude") (list :name "codex") (list :name "local"))
                                  :tasks (list (list :id "t3k9x2" :agent "codex" :status "done" :title "Fix it")
                                               (list :id "t7abc1" :agent "local" :status "running" :title "Docs"))))
         (kiai--conns (list (cons "/nowhere/project" conn)))
         (candidates (lambda (typed)
                       (goto-char (point-max))
                       (comint-kill-input)
                       (insert typed)
                       (let ((data (kiai-shell-completion-at-point)))
                         (and data (list (buffer-substring-no-properties (nth 0 data) (nth 1 data))
                                         (all-completions
                                          (buffer-substring-no-properties (nth 0 data) (nth 1 data))
                                          (nth 2 data))))))))
    (kiai-shell-test--with-buffer dir
      (setq kiai--root "/nowhere/project")
      (should (equal (funcall candidates "di") '("di" ("diff"))))
      (should (equal (funcall candidates "@c") '("c" ("claude" "codex"))))
      (should (equal (funcall candidates "@claude,co") '("co" ("codex"))))
      (should (equal (funcall candidates ">t3") '("t3" ("t3k9x2"))))
      (should (equal (funcall candidates "diff t") '("t" ("t3k9x2" "t7abc1"))))
      (should (equal (funcall candidates "wait t7") '("t7" ("t7abc1"))))
      ;; In the text of a task there is nothing of the shell's to complete.
      (should-not (funcall candidates "@codex fix the par"))
      (should-not (funcall candidates "mem add no")))))

(ert-deftest kiai-shell-is-on-a-key-and-in-the-commands ()
  "C-c k S opens the agent shell."
  (should (eq (keymap-lookup kiai-command-map "S") #'kiai-shell))
  (should (eq (keymap-lookup kiai-command-map "s") #'kiai-send))
  (should (commandp 'kiai-shell))
  (should (fboundp 'kiai-shell-command-line)))

(provide 'kiai-shell-tests)
;;; kiai-shell-tests.el ends here
