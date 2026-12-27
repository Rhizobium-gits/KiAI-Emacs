;;; kiai-cli-tests.el --- Tests of the kiai command  -*- lexical-binding: t; -*-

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

;;; Commentary:

;; The parts of the `kiai' command that make it short to type: ids cut
;; short, the words a slip was meant to be, the help of every day,
;; completion for a shell, `kiai init', `kiai issue' and `kiai board'.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'kiai-kernel)
(require 'kiai-cli)

(defun kiai-cli-test--error (thunk)
  "The message of the error that THUNK ends with, as `kiai' says it."
  (let ((kiai-cli--no-exit t))
    (error-message-string (should-error (funcall thunk)))))

;;;; Ids cut short

(ert-deftest kiai-cli-picks-an-id-cut-short ()
  "An id is named whole, by its start when no other begins so, or by -
for the latest; what does not name one is an error that says what
there is."
  (let ((ids '("tkz3dm" "tmumj2" "tfiae3")))
    (should (equal (kiai-cli-pick "tmumj2" ids "task") "tmumj2"))
    (should (equal (kiai-cli-pick "tk" ids "task") "tkz3dm"))
    (should (equal (kiai-cli-pick "tf" ids "task") "tfiae3"))
    (should (equal (kiai-cli-pick "-" ids "task") "tfiae3"))
    (should (equal (kiai-cli-pick "last" ids "task") "tfiae3"))
    (should (string-search "t begins 3 tasks: tkz3dm tmumj2 tfiae3"
                           (kiai-cli-test--error (lambda () (kiai-cli-pick "t" ids "task")))))
    (should (string-search "no task zz (there are tkz3dm tmumj2 tfiae3)"
                           (kiai-cli-test--error (lambda () (kiai-cli-pick "zz" ids "task")))))
    (should (string-search "which task?" (kiai-cli-test--error (lambda () (kiai-cli-pick "" ids "task")))))
    (should (string-search "there is no run yet" (kiai-cli-test--error (lambda () (kiai-cli-pick "-" nil "run"))))))
  ;; A whole id wins over ids that begin with it: a1 is not a10.
  (should (equal (kiai-cli-pick "a1" '("a1" "a10" "a11") "run") "a1"))
  (should (equal (kiai-cli-pick "a10" '("a1" "a10" "a11") "run") "a10")))

;;;; The word that was meant

(ert-deftest kiai-cli-says-what-was-meant ()
  "A word that is no command is answered with the command a slip away."
  (should (equal (kiai-cli--nearest "isue") '("issue")))
  (should (equal (kiai-cli--nearest "stauts") '("stats" "status")))
  (should (equal (kiai-cli--nearest "bord") '("board")))
  (should (equal (kiai-cli--nearest "compl") '("completion")))
  (should (equal (kiai-cli--nearest "jour") '("journal")))
  ;; Too far, too short, or the start of several: nothing is guessed.
  (should-not (kiai-cli--nearest "zzz"))
  (should-not (kiai-cli--nearest "st"))
  (should-not (kiai-cli--nearest "x"))
  (should (string-search "unknown command `isue'; did you mean `issue'?"
                         (kiai-cli-test--error (lambda () (kiai-cli--unknown "isue")))))
  (should (string-search "did you mean `stats' or `status'?"
                         (kiai-cli-test--error (lambda () (kiai-cli--unknown "stauts")))))
  (let ((said (kiai-cli-test--error (lambda () (kiai-cli--unknown "zzz")))))
    (should (string-search "unknown command `zzz' (`kiai help' lists the commands)" said))
    (should-not (string-search "did you mean" said))))

;;;; The commands and their help

(defun kiai-cli-test--heads ()
  "The commands `kiai-cli--client' dispatches on, read from its code."
  (let (heads)
    (with-temp-buffer
      (insert-file-contents (expand-file-name "kiai-cli.el" kiai-lisp-directory))
      (goto-char (point-min))
      (re-search-forward "^(defun kiai-cli--client ")
      (goto-char (match-beginning 0))
      (let ((form (read (current-buffer))))
        (named-let walk ((x form) (top t))
          (when (consp x)
            (if (eq (car x) 'pcase)
                (dolist (clause (cddr x))
                  (when (and top (stringp (car-safe clause))) (push (car clause) heads))
                  (walk (cdr-safe clause) nil))
              (walk (car x) top)
              (walk (cdr x) top))))))
    heads))

(ert-deftest kiai-cli-knows-its-commands ()
  "The table of commands has every command the client dispatches on,
and each command of the table has its lines in the help."
  (let ((names (mapcar #'car kiai-cli-commands)))
    (dolist (c (kiai-cli-test--heads))
      (should (member c names)))
    (dolist (c names)
      ;; As `kiai NAME', or after a bar on the line of another: | start ID.
      (should (string-match-p (format "\\(?:kiai \\|| \\)%s\\_>" (regexp-quote c)) kiai-cli--help)))
    ;; Second words of the table are words the help shows.
    (dolist (c kiai-cli-commands)
      (dolist (sub (cdr c))
        (should (string-match-p (format "\\b%s\\b" (regexp-quote sub)) kiai-cli--help))))))

(ert-deftest kiai-cli-help-of-every-day-and-of-one-word ()
  "`kiai help' is the short list; `kiai help WORD' the lines of WORD."
  (dolist (line (split-string kiai-cli--help-short "\n" t))
    (should (< (string-width line) 110)))
  (dolist (c '("issue" "auto" "status" "log" "stats" "board" "sh" "edit" "init" "doctor" "completion"))
    (should (string-search (concat "\n  kiai " c) kiai-cli--help-short)))
  (should (< (length (split-string kiai-cli--help-short "\n")) (/ (length (split-string kiai-cli--help "\n")) 2)))
  (let ((auto (kiai-cli--help-for "auto")))
    (should (string-search "kiai auto wait [ID...]" auto))
    (should (string-search "kiai auto list | auto log [ID] | auto stop ID" auto))
    ;; The lines that go on a command's line come with it; other commands do not.
    (should (string-search "how the runs go" auto))
    (should-not (string-search "kiai stats" auto)))
  (should (string-search "kiai board [-g]" (kiai-cli--help-for "board")))
  (should-not (kiai-cli--help-for "zzz"))
  ;; `kiai help all' is the long one, as it was.
  (with-temp-buffer
    (let ((standard-output (current-buffer)) kiai-cli--pos kiai-cli--flags)
      (kiai-cli--parse '("help" "all"))
      (kiai-cli--run "help")
      (should (string-search "kiai call METHOD [JSON]" (buffer-string)))
      (erase-buffer)
      (kiai-cli--parse '("help"))
      (kiai-cli--run "help")
      (should (string-search "EVERY DAY" (buffer-string)))
      (should-not (string-search "kiai call METHOD" (buffer-string)))
      (erase-buffer)
      (kiai-cli--parse '("auto" "--help"))
      (kiai-cli--run "auto")
      (should (string-search "kiai auto wait" (buffer-string)))
      (should-not (string-search "EVERY DAY" (buffer-string))))))

;;;; Completion

(ert-deftest kiai-cli-completion-for-zsh-and-bash ()
  "The completion is a script the shell reads without an error, with
every command in it."
  (dolist (shell '("zsh" "bash"))
    (let ((text (kiai-cli-completion shell)))
      (dolist (c kiai-cli-commands)
        (should (string-match-p (format "\\b%s\\b" (regexp-quote (car c))) text)))
      (should (string-search "list log stop wait" text))
      (should (string-search "claude codex gemini local" text))
      (when (executable-find shell)
        (with-temp-buffer
          (insert text)
          (should (eq 0 (call-process-region (point-min) (point-max) shell nil nil nil "-n")))))))
  (should (string-search "usage: kiai completion zsh|bash"
                         (kiai-cli-test--error (lambda () (kiai-cli-completion "fish"))))))

(ert-deftest kiai-cli-completion-completes-in-bash ()
  "In a real bash, the words after `kiai' and after `kiai auto' complete."
  (unless (executable-find "bash") (ert-skip "no bash"))
  (let ((ask (lambda (words n)
               (with-temp-buffer
                 (insert (kiai-cli-completion "bash")
                         (format "COMP_WORDS=(%s); COMP_CWORD=%d; _kiai; echo \"${COMPREPLY[*]}\"\n" words n))
                 (call-process-region (point-min) (point-max) "bash" t t nil)
                 (string-trim (buffer-string))))))
    (should (equal (funcall ask "kiai iss" 1) "issue issues"))
    (should (equal (funcall ask "kiai auto w" 2) "wait"))
    (should (equal (funcall ask "kiai auto x --agent co" 4) "codex"))
    (should (equal (funcall ask "kiai lesson ''" 2) "list drop"))))

;;;; kiai init

(defun kiai-cli-test--dir (&rest files)
  "A new folder with FILES, each (NAME . TEXT); return it."
  (let ((dir (file-name-as-directory (make-temp-file "kiai-ct-" t)))
        (coding-system-for-write 'utf-8-unix))
    (dolist (f files)
      (make-directory (file-name-directory (expand-file-name (car f) dir)) t)
      (write-region (cdr f) nil (expand-file-name (car f) dir) nil 'silent))
    dir))

(ert-deftest kiai-cli-finds-the-tests-of-a-project ()
  "The test command comes from the files of the project."
  (let ((py (if (eq system-type 'windows-nt) "python" "python3")))
    (should (equal (car (kiai-cli-detect-test (kiai-cli-test--dir '("Makefile" . "all:\n\ncheck:\n\ttrue\ntest:\n\ttrue\n"))))
                   "make check"))
    (should (equal (car (kiai-cli-detect-test (kiai-cli-test--dir '("Makefile" . "all:\n\ntest: all\n\ttrue\n"))))
                   "make test"))
    ;; A Makefile with neither says nothing; the next kind of file does.
    (should (equal (car (kiai-cli-detect-test
                         (kiai-cli-test--dir '("Makefile" . "all:\n\ttrue\n")
                                             '("package.json" . "{\"scripts\": {\"build\": \"tsc\", \"test\": \"node --test\"}}"))))
                   "npm test"))
    (should-not (kiai-cli-detect-test
                 (kiai-cli-test--dir '("package.json"
                                       . "{\"scripts\": {\"test\": \"echo \\\"Error: no test specified\\\" && exit 1\"}}"))))
    (should (equal (car (kiai-cli-detect-test (kiai-cli-test--dir '("Cargo.toml" . "[package]\n")))) "cargo test"))
    (should (equal (car (kiai-cli-detect-test (kiai-cli-test--dir '("go.mod" . "module m\n")))) "go test ./..."))
    (should (equal (car (kiai-cli-detect-test
                         (kiai-cli-test--dir '("pyproject.toml" . "[project]\nname = \"p\"\n\n[tool.pytest.ini_options]\n")
                                             '("tests/test_a.py" . "def test_a(): pass\n"))))
                   (concat py " -m pytest -q")))
    (should (equal (car (kiai-cli-detect-test (kiai-cli-test--dir '("tests/test_a.py" . "import unittest\n"))))
                   (concat py " -m unittest -q")))
    (should (equal (car (kiai-cli-detect-test (kiai-cli-test--dir '("test_a.py" . "import unittest\n"))))
                   (concat py " -m unittest -q")))
    (should-not (kiai-cli-detect-test (kiai-cli-test--dir '("README.md" . "# p\n") '("tests/data.txt" . "x\n"))))))

(defun kiai-cli-test--plist (file)
  "The plist that the settings FILE holds."
  (with-temp-buffer (insert-file-contents file) (read (current-buffer))))

(ert-deftest kiai-cli-writes-the-test-command ()
  "The command goes where the template shows :test, and the file is
still the plist it was; a file without that line gets it too."
  (let* ((dir (kiai-cli-test--dir (cons "config.eld" kiai-kernel--config-template)
                                  '("small.eld" . "(\n )\n")
                                  '("other.eld" . ";; mine\n(:max-parallel 2\n :language ja)\n")))
         (file (lambda (n) (expand-file-name n dir))))
    (kiai-cli--set-test (funcall file "config.eld") "python3 -m pytest -q")
    (should (equal (kiai-cli-test--plist (funcall file "config.eld")) '(:test "python3 -m pytest -q")))
    (with-temp-buffer
      (insert-file-contents (funcall file "config.eld"))
      ;; The other lines of the template are as they were.
      (should (string-search ";; :max-parallel 4" (buffer-string)))
      (should-not (string-search ";; :test" (buffer-string))))
    (kiai-cli--set-test (funcall file "small.eld") "make check")
    (should (equal (kiai-cli-test--plist (funcall file "small.eld")) '(:test "make check")))
    (kiai-cli--set-test (funcall file "other.eld") "go test ./...")
    (should (equal (kiai-cli-test--plist (funcall file "other.eld"))
                   '(:test "go test ./..." :max-parallel 2 :language ja)))))

;;;; With a kernel

(defun kiai-cli-test--repo ()
  "A new git repository with one commit and a Python test; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-ct-repo-" t))))
        (coding-system-for-write 'utf-8-unix))
    (dolist (args '(("init" "-q" "-b" "main") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (make-directory (expand-file-name "tests" dir))
    (write-region "import unittest\n" nil (expand-file-name "tests/test_a.py" dir) nil 'silent)
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(defmacro kiai-cli-test--with-kernel (&rest body)
  "Run BODY with `repo' bound, a kernel running on a new repository.
`run' runs the `kiai' command with its arguments there and gives what it
printed; an error of the command is signaled."
  (declare (indent 0))
  `(let* ((repo (kiai-cli-test--repo))
          (home (make-temp-file "kiai-ct-home-" t))
          (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
          (socket (cdr (kiai-ensure-kernel repo nil 60)))
          (run (lambda (&rest args)
                 (with-temp-buffer
                   (let ((standard-output (current-buffer))
                         (kiai-cli--no-exit t)
                         kiai-cli--pos kiai-cli--flags)
                     (kiai-cli--parse (append args (list "-w" repo)))
                     (catch 'kiai-cli-exit (kiai-cli--run (kiai-cli--arg 0)))
                     (buffer-string))))))
     (ignore run)
     (unwind-protect (progn ,@body)
       (kiai-rpc socket "shutdown")
       (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1))))))

(ert-deftest kiai-cli-files-and-lists-issues ()
  "`kiai issue' files an issue where `kiai auto' reads them, here the
project memory, and `kiai issues' lists the open ones."
  (kiai-cli-test--with-kernel
    (should (string-search "No open issue." (funcall run "issues")))
    (let ((said (funcall run "issue" "Count words" "The body.")))
      (should (string-match-p "\\`I1  Count words\n" said))
      ;; An issue of the memory needs no quotes to be named.
      (should (string-search "`kiai auto I1' this one." said)))
    (funcall run "issue" "Second")
    (should (equal (funcall run "issues") "I1    Count words\nI2    Second\n"))
    (let ((r (seq-find (lambda (m) (equal (plist-get m :id) "I1"))
                       (kiai-rpc socket "memory.list" (list :kind "issue")))))
      (should (equal (plist-get r :title) "Count words"))
      (should (equal (plist-get (kiai-rpc socket "memory.get" (list :id "I1")) :body) "The body.")))
    ;; The autopilot sees them as its open issues.
    (should (equal (mapcar (lambda (i) (plist-get i :ref)) (kiai-rpc socket "issue.list")) '("I1" "I2")))
    (should (string-search "usage: kiai issue" (kiai-cli-test--error (lambda () (funcall run "issue")))))))

(ert-deftest kiai-cli-names-tasks-by-ids-cut-short ()
  "The commands on a task take the start of its id, and - for the latest."
  (kiai-cli-test--with-kernel
    (let* ((ids (lambda () (mapcar (lambda (tk) (plist-get tk :id))
                                   (plist-get (kiai-rpc socket "state") :tasks))))
           (a (progn (funcall run "task" "first" "--agent" "codex" "--draft") (car (funcall ids))))
           (b (progn (funcall run "task" "second" "--agent" "codex" "--draft")
                     (car (remove a (funcall ids))))))
      (should (and a b))
      ;; ls is status.
      (should (equal (funcall run "ls") (funcall run "status")))
      (should (string-search "there are" (kiai-cli-test--error (lambda () (funcall run "diff" "zz")))))
      ;; - is the latest: the second goes, the first stays.
      (funcall run "rm" "-")
      (should (equal (funcall ids) (list a)))
      ;; Now the start of the id names the one task there is.
      (funcall run "rm" (substring a 0 2))
      (should-not (funcall ids))
      (should (string-search "there is no task yet" (kiai-cli-test--error (lambda () (funcall run "log" "-"))))))))

(ert-deftest kiai-cli-runs-of-the-autopilot-without-an-id ()
  "With no run, `auto wait' says so and `auto log' and `auto stop' ask."
  (kiai-cli-test--with-kernel
    (should (string-search "No run is at work." (funcall run "auto" "wait")))
    (should (string-search "there is no run yet" (kiai-cli-test--error (lambda () (funcall run "auto" "log")))))
    (should (string-search "which run?" (kiai-cli-test--error (lambda () (funcall run "auto" "stop")))))))

(ert-deftest kiai-cli-init-finds-and-writes-the-tests ()
  "`kiai init' writes the test command it found, the kernel takes it, and
a second time it changes nothing."
  (kiai-cli-test--with-kernel
    (let* ((py (if (eq system-type 'windows-nt) "python" "python3"))
           (cmd (concat py " -m unittest -q"))
           (file (expand-file-name ".kiai/config.eld" repo))
           (said (funcall run "init")))
      (should (string-search (format "  tests    %s   (there are Python files named test*.py; written to .kiai/config.eld)" cmd)
                             said))
      (should (string-search "\n  agents   " said))
      (should (string-search "Next: kiai issue" said))
      (should (equal (plist-get (kiai-cli-test--plist file) :test) cmd))
      (should (equal (plist-get (kiai-rpc socket "state") :test) cmd))
      (let ((before (with-temp-buffer (insert-file-contents file) (buffer-string))))
        (should (string-search (format "  tests    %s   (in .kiai/config.eld)" cmd) (funcall run "init")))
        (should (equal before (with-temp-buffer (insert-file-contents file) (buffer-string))))))))

(ert-deftest kiai-cli-board-needs-a-terminal-or-a-window ()
  "Without a terminal and without -g, `kiai board' says how to open it."
  (let (kiai-cli--pos kiai-cli--flags)
    (kiai-cli--parse '("board"))
    (should (string-search "kiai board -g" (kiai-cli-test--error (lambda () (kiai-cli--run "board")))))
    ;; -g and --gui are flags, not folders.
    (kiai-cli--parse '("board" "-g" "-w" "/tmp/x"))
    (should (equal kiai-cli--pos '("board")))
    (should (equal (kiai-cli--flag "g") "1"))
    (should (equal (kiai-cli--flag "w") "/tmp/x"))))

(provide 'kiai-cli-tests)
;;; kiai-cli-tests.el ends here
