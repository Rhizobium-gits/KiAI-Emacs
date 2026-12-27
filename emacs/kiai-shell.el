;;; kiai-shell.el --- The agent shell: one short line per action  -*- lexical-binding: t; -*-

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

;; The agent shell drives agents with one short line per action, the same
;; in a terminal (`kiai sh') and in Emacs (M-x kiai-shell, C-c k S):
;;
;;   @codex fix the parser      a task for that agent
;;   @ fix the parser           a task for the default agent
;;   @claude,codex fix it       the same task for each of them, compared
;;   >t12 also handle tabs      more for the task t12
;;   #12   #12,#15   I3         those issues, for the autopilot
;;   ?fermentation              search your own notes (the brain)
;;   ??parser                   search the project memory
;;   +keep the old output       a lesson for the agents of this project
;;   !make test                 a shell command, in the repository
;;   ls                         the tasks and their state
;;   diff t12, adopt t12 ...    any other `kiai' command, as it is
;;   help, exit
;;
;; Every line is another way to write a `kiai' command.  `kiai-shell-parse'
;; turns a line into the arguments of that command, and `kiai-shell-run'
;; runs them with the code of kiai-cli.el, in this Emacs.  A first word
;; that is no command is an error, never a task: a slip of the fingers
;; starts no agent.
;;
;; In Emacs the shell is a comint buffer, as that of ielm is: its process
;; runs no program, and what you type goes to `kiai-shell-run'.  A task
;; that finishes, fails, stops or waits for you says so on a line above
;; the prompt, and so does a run of the autopilot that ends.
;;
;; This is a client: nothing here runs in the kernel.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'comint)
(require 'kiai-base)
(require 'kiai-cli)

(declare-function kiai-connect "kiai")
(declare-function kiai--conn "kiai")
(declare-function kiai--conn-root "kiai")
(declare-function kiai--conn-agents "kiai")
(declare-function kiai--conn-tasks "kiai")
(declare-function kiai--normalize "kiai")
(declare-function kiai--buffers "kiai")
(declare-function kiai--status-face "kiai")
(defvar kiai--root)
(defvar kiai--conns)
(defvar kiai-task-status-functions)
(defvar kiai-run-status-functions)

(defcustom kiai-shell-history-file (locate-user-emacs-file "kiai-sh-history")
  "The file that keeps the lines typed in the agent shell, or nil for none.
They come back with \\<comint-mode-map>\\[comint-previous-input] in the next shell."
  :type '(choice (const :tag "Keep no history" nil) file)
  :group 'kiai)

(defconst kiai-shell-prompt "kiai> "
  "The prompt of the agent shell.")

(defconst kiai-shell-commands
  '("status" "task" "plan" "compare" "send" "start" "cancel" "rm" "adopt" "log" "diff"
    "mem" "lesson" "auto" "issue" "issues" "init" "stats" "journal" "review" "brain" "claims" "claim"
    "release" "ext" "call" "watch" "wait" "up" "stop" "edit" "doctor" "version")
  "The `kiai' commands a line of the agent shell may begin with.
All of them but `serve', which runs the kernel in the foreground, and
`sh' itself.  The shell has words of its own besides: help, ls, exit
and quit.")

(defconst kiai-shell-help "One line, one action:
  @codex fix the parser     a task for that agent
  @ fix the parser          a task for the default agent
  @claude,codex fix it      the same task for each of them, compared
  >t12 also handle tabs     more for the task t12
  #12   #12,#15   I3        those issues, for the autopilot
  ?fermentation             search your own notes
  ??parser                  search the project memory
  +keep the old output      a lesson for the agents of this project
  !make test                a shell command, in the repository
  ls                        the tasks and their state
  diff t12, adopt t12, wait t12, log t12, auto list, lesson list ...
                            any other kiai command, as it is
  help                      this table
  exit, quit                leave
  ; like this               a comment: nothing
The text after @agent, >ID, ?, ??, + and ! runs to the end of the line: no quotes.
Any other line is split into words as a shell splits it: task \"fix the parser\".
kiai help lists every command.
"
  "What the line help of the agent shell prints.")

;;;; Reading a line

(defconst kiai-shell--marks
  '((#xFF20 . ?@) (#xFF1E . ?>) (#xFF03 . ?#) (#xFF1F . ??) (#xFF01 . ?!) (#xFF1B . ?\;) (#xFF0B . ?+))
  "The full-width forms of the marks a line begins with, and the marks.
A Japanese input method gives the full-width ones.")

(defconst kiai-shell--space "[ \t\n\r\u3000]"
  "A regexp for one character of white space, the full-width one too.")

(defun kiai-shell--error (fmt &rest args)
  "Signal that a line means nothing: FMT formatted with ARGS, as it is."
  (signal 'user-error (list (apply #'format fmt args))))

(defun kiai-shell--mark (char)
  "CHAR, or the mark that CHAR is the full-width form of."
  (or (cdr (assq char kiai-shell--marks)) char))

(defun kiai-shell--trim (text)
  "TEXT without the white space at its ends."
  (let ((space (concat kiai-shell--space "+")))
    (string-trim text space space)))

(defun kiai-shell--one-line (text)
  "TEXT on one line: a line break becomes a space."
  (string-trim (replace-regexp-in-string "[ \t]*[\n\r]+[ \t]*" " " text)))

(defun kiai-shell--split (text)
  "TEXT split at its first white space: (WORD . REST), REST trimmed."
  (let ((i (string-match kiai-shell--space text)))
    (if i
        (cons (substring text 0 i) (kiai-shell--trim (substring text i)))
      (cons text ""))))

(defun kiai-shell--commas (text)
  "TEXT with its full-width commas as plain ones."
  (replace-regexp-in-string "[\uFF0C\u3001]" "," text))

(defun kiai-shell--argv (command text &rest more)
  "The arguments COMMAND (a list), then TEXT, then MORE.
A TEXT that begins with a hyphen goes last instead, after --, so that
it is not read as an option."
  (if (string-prefix-p "-" text)
      (append command more (list "--" text))
    (append command (list text) more)))

(defun kiai-shell--words (text)
  "Split TEXT into words, as a shell splits a command line.
White space separates words.  Double quotes and single quotes keep
what is between them together, white space included; between double
quotes, a backslash before a double quote or a backslash gives that
character.  Anywhere else a backslash is itself, as in a path of
MS-Windows.  A quote that is not closed is an error."
  (let ((i 0) (n (length text))
        chars word quote words)
    (while (< i n)
      (let ((c (aref text i)))
        (cond
         (quote
          (cond ((eq c quote) (setq quote nil))
                ((and (eq quote ?\") (eq c ?\\) (< (1+ i) n)
                      (memq (aref text (1+ i)) '(?\" ?\\)))
                 (setq i (1+ i))
                 (push (aref text i) chars))
                (t (push c chars))))
         ((memq c '(?\" ?\')) (setq quote c word t))
         ((memq c '(?\s ?\t ?\n ?\r #x3000))
          (when word
            (push (concat (nreverse chars)) words)
            (setq chars nil word nil)))
         (t (setq word t) (push c chars))))
      (setq i (1+ i)))
    (when quote
      (kiai-shell--error "a quote (%c) is not closed" quote))
    (when word (push (concat (nreverse chars)) words))
    (nreverse words)))

(defun kiai-shell--issues (words)
  "The issues WORDS name, as one argument such as \"#12,#15\", or nil.
Nil unless WORDS are issue references and nothing else.  A full-width
# or comma is read as the plain one."
  (when-let* ((refs (kiai-cli--issue-refs
                     (mapconcat (lambda (w) (kiai-shell--commas (string-replace "\uFF03" "#" w)))
                                words ","))))
    (string-join refs ",")))

(defun kiai-shell--most (args)
  "The most arguments the command of ARGS reads after its name, or nil.
ARGS are positional arguments, the command first.  Nil for a command
that takes no text."
  (pcase args
    (`(,(or "task" "plan" "compare" "claim" "brain") . ,_) 1)
    (`(,(or "send" "issue") . ,_) 2)
    (`("mem" "search" . ,_) 2)
    (`("mem" "add" . ,_) 4)
    (`("lesson" . ,_) 2)
    (`("auto" ,(or "list" "log" "stop" "wait") . ,_) nil)
    (`("auto" . ,goal) (if (kiai-cli--issue-refs (string-join goal ",")) nil 1))))

(defun kiai-shell--checked (argv)
  "ARGV, the arguments of a `kiai' command, when none of its words is lost.
A text with no quotes around it is several words, and `kiai' goes on
with the first of them.  For the commands that take a text that is an
error here: an agent must not start on the first word of a sentence.
Nor must stop, which stops the kernel, be given a task to stop."
  (let (kiai-cli--pos kiai-cli--flags)
    (kiai-cli--parse argv)
    (let ((most (kiai-shell--most kiai-cli--pos))
          (command (car kiai-cli--pos)))
      (cond
       ;; `stop t12' was meant for a task, and would stop every agent.
       ((and (equal command "stop") (cdr kiai-cli--pos))
        (kiai-shell--error "stop takes no argument: it stops the kernel (cancel ID stops a task)"))
       ((not (and most (> (length (cdr kiai-cli--pos)) most))) nil)
       ((equal command "auto")
        (kiai-shell--error "too many words for `auto': one goal in quotes, or issues such as #12,#15"))
       (t (kiai-shell--error "too many words for `%s': put the text in quotes" command)))))
  argv)

(defun kiai-shell--parse-task (rest)
  "What a line means that is @ followed by REST; see `kiai-shell-parse'."
  (let* ((split (kiai-shell--split rest))
         (names (kiai-shell--commas (car split)))
         (text (cdr split)))
    (cond
     ((string-empty-p text)
      (kiai-shell--error "say what to do after @%s" names))
     ((string-empty-p names) (kiai-shell--argv '("task") text))
     ((member "" (split-string names ","))
      (kiai-shell--error "`@%s' has a comma with no agent next to it" names))
     ((string-search "," names) (kiai-shell--argv '("compare") text "--agents" names))
     (t (kiai-shell--argv '("task") text "--agent" names)))))

(defun kiai-shell--parse-send (rest)
  "What a line means that is > followed by REST; see `kiai-shell-parse'."
  (let* ((split (kiai-shell--split (kiai-shell--trim rest)))
         (id (car split))
         (text (cdr split)))
    (cond
     ((string-empty-p id)
      (kiai-shell--error "say which task after > (>t12 also handle tabs)"))
     ((string-prefix-p "-" id) (kiai-shell--error "`%s' is no task" id))
     ((string-empty-p text)
      (kiai-shell--error "say what to add to %s after its id" id))
     (t (kiai-shell--argv (list "send" id) text)))))

(defun kiai-shell--parse-search (command rest hint)
  "The arguments of the search COMMAND for the text REST.
HINT says what is missing when REST is empty."
  (let ((text (kiai-shell--trim rest)))
    (when (string-empty-p text) (kiai-shell--error "%s" hint))
    (kiai-shell--argv command text)))

(defun kiai-shell--parse-words (line)
  "What LINE means that begins with no mark but #; see `kiai-shell-parse'."
  (let* ((words (kiai-shell--words line))
         (option-p (lambda (w) (string-prefix-p "-" w)))
         (issues (kiai-shell--issues (seq-take-while (lambda (w) (not (funcall option-p w))) words)))
         ;; `kiai diff t12', typed from habit, is `diff t12'.
         (explicit (equal (car words) "kiai"))
         (words (if explicit (cdr words) words))
         (word (car words)))
    (cond
     ;; `#12,#15 --wait': the options of `kiai auto' may follow.
     (issues (kiai-shell--checked
              (append (list "auto" issues)
                      (seq-drop-while (lambda (w) (not (funcall option-p w))) words))))
     ((memq (aref line 0) '(?# #xFF03))
      (kiai-shell--error "`%s' names no issue (#12, or #12,#15, or I3)" (kiai-shell--one-line line)))
     ;; In a terminal `kiai' alone writes the journal.  Here it starts
     ;; nothing: the line journal does that.
     ((null words) (list :help))
     ((equal word "help") (if explicit (list "help") (list :help)))
     ((member word '("exit" "quit"))
      (when (cdr words) (kiai-shell--error "%s takes no argument" word))
      (list :exit))
     ((equal word "ls")
      (when (cdr words)
        (kiai-shell--error "ls lists the tasks and takes no argument (!ls runs the ls of the system)"))
      (list "status"))
     ((member word kiai-shell-commands) (kiai-shell--checked words))
     (t (kiai-shell--error "unknown command `%s' (help lists the lines kiai sh takes)" word)))))

(defun kiai-shell-parse (line)
  "What LINE of the agent shell means.
The arguments of the `kiai' command it stands for, a list of strings;
or (:shell COMMAND), (:help), (:exit); or nil for a line that does
nothing, an empty one or a comment.

  @codex TEXT          (\"task\" TEXT \"--agent\" \"codex\")
  @ TEXT               (\"task\" TEXT)
  @claude,codex TEXT   (\"compare\" TEXT \"--agents\" \"claude,codex\")
  >ID TEXT             (\"send\" ID TEXT)
  #12,#15   I3         (\"auto\" \"#12,#15\")   (\"auto\" \"I3\")
  ?TEXT                (\"brain\" TEXT)
  ??TEXT               (\"mem\" \"search\" TEXT)
  +TEXT                (\"lesson\" TEXT)
  !COMMAND             (:shell COMMAND)
  ls                   (\"status\")
  WORD ...             the words, WORD being in `kiai-shell-commands'
  ; TEXT               nil

The text after @agent, >ID, ?, ??, + and ! is taken whole, to the end of
the line; one that begins with a hyphen comes last, after \"--\".  The
other lines are split into words as `kiai-shell--words' does it.  A
mark may be typed full width.  The word kiai before a command is left
out: kiai diff t12 is diff t12.  Alone it is help, and starts nothing.

A line that means nothing is a `user-error': above all one whose first
word is no command, since a mistyped word must not start an agent.  So
is a command with more words than it reads, as task fix the parser is:
its text needs quotes."
  (let* ((line (kiai-shell--trim line))
         (mark (and (not (string-empty-p line)) (kiai-shell--mark (aref line 0))))
         (rest (and mark (substring line 1))))
    (pcase mark
      ('nil nil)
      (?\; nil)
      (?@ (kiai-shell--parse-task rest))
      (?> (kiai-shell--parse-send rest))
      (?+ (let ((text (kiai-shell--trim rest)))
            ;; `kiai lesson list' and `lesson drop ID' are lines of their own.
            (when (member text '("list" "drop"))
              (kiai-shell--error "+ teaches a lesson: write it after + (lesson list shows them)"))
            (kiai-shell--parse-search '("lesson") rest "say the lesson after +")))
      (?! (let ((command (kiai-shell--trim rest)))
            (when (string-empty-p command)
              (kiai-shell--error "say what to run after !"))
            (list :shell command)))
      (?? (if (and (not (string-empty-p rest)) (eq (kiai-shell--mark (aref rest 0)) ??))
              (kiai-shell--parse-search '("mem" "search") (substring rest 1)
                                        "say what to search the project memory for after ??")
            (kiai-shell--parse-search '("brain") rest "say what to search your notes for after ?")))
      (_ (kiai-shell--parse-words line)))))

;;;; Running a line

(defun kiai-shell--kiai (argv dir)
  "Run the `kiai' command with the arguments ARGV for the project of DIR.
Return its exit status.  What it prints goes where `kiai-cli--print'
sends it."
  (let ((default-directory dir)
        (kiai-cli--no-exit t)
        kiai-cli--pos kiai-cli--flags)
    (kiai-cli--parse argv)
    (when (member (kiai-cli--arg 0) '("" "serve" "sh"))
      (error "`%s' is not for the agent shell" (kiai-cli--arg 0)))
    (unless (or (kiai-cli--flag "w") (kiai-cli--flag "workspace"))
      (push (cons "w" dir) kiai-cli--flags))
    (catch 'kiai-cli-exit
      (kiai-cli--run (kiai-cli--arg 0))
      0)))

(defun kiai-shell--command (command dir)
  "Run the shell COMMAND in the repository of DIR and print what it says.
Its standard output and its standard error, then \"[exit N]\" when its
exit status N is not 0.  Return the exit status.  An Emacs with
windows of its own was not started from a terminal: there the command
runs in a login shell, which sets PATH as a terminal does, with the
PATH of this Emacs first."
  (let* ((default-directory (file-name-as-directory (or (kiai-git-toplevel dir) dir)))
         (kiai-start-path (or kiai-start-path (getenv "PATH")))
         (args (kiai-shell-args command (display-graphic-p)))
         status)
    (kiai-cli--print
     (with-temp-buffer
       (setq status (apply #'call-process (car args) nil t nil (cdr args)))
       (unless (or (bobp) (bolp)) (insert "\n"))
       (unless (eql status 0) (insert (format "[exit %s]\n" status)))
       (buffer-string)))
    (if (integerp status) status 1)))

(defun kiai-shell-execute (line dir)
  "Run LINE of the agent shell for the repository of the folder DIR.
What it says is printed as `kiai-cli--print' prints.  Return 0 when
the line ran; the exit status when what it ran failed; a string, the
message on one line, when the line was an error; the symbol `exit'
when it said to leave.  This signals no error and never ends Emacs."
  (let ((dir (file-name-as-directory (expand-file-name dir))))
    (condition-case err
        (pcase (kiai-shell-parse line)
          ('nil 0)
          ('(:exit) 'exit)
          ('(:help) (kiai-cli--print kiai-shell-help) 0)
          (`(:shell ,command) (kiai-shell--command command dir))
          (argv (kiai-shell--kiai argv dir)))
      (kiai-not-a-repository (format "%s is not a git repository" (cadr err)))
      (error (kiai-shell--one-line (error-message-string err))))))

(defun kiai-shell--collect (line dir)
  "Run LINE for the folder DIR; return (TEXT . RESULT).
TEXT is what it printed and RESULT what `kiai-shell-execute' returned.
A quit while it runs is the error \"interrupted\": the text printed
until then is kept."
  (let* (result
         (text (with-output-to-string
                 (setq result (condition-case nil
                                  (kiai-shell-execute line dir)
                                (quit "interrupted"))))))
    (cons (if (or (string-empty-p text) (string-suffix-p "\n" text)) text (concat text "\n"))
          result)))

(defun kiai-shell-run (line &optional dir)
  "Run LINE of the agent shell and return what it printed, a string.
For the repository of the folder DIR, or of `default-directory'.  An
error is the last line of the string, after \"kiai: \": this signals
none to its caller, and never ends Emacs.  `kiai-shell-parse' says what
a line means."
  (let ((r (kiai-shell--collect line (or dir default-directory))))
    (if (stringp (cdr r))
        (format "%skiai: %s\n" (car r) (cdr r))
      (car r))))

;;;; The buffer

(defvar-local kiai-shell--dir nil
  "The folder the agent shell of this buffer works in.")

(defvar-local kiai-shell--standalone nil
  "Non-nil in the shell `kiai sh' opened in a terminal: leaving ends Emacs.")

(defconst kiai-shell--task-commands '("send" "start" "cancel" "rm" "adopt" "log" "diff" "wait")
  "The commands whose first argument is a task.")

(defun kiai-shell--connection ()
  "The connection to the project of this agent shell, or nil."
  (and (bound-and-true-p kiai--root)
       (cdr (assoc kiai--root kiai--conns))))

(defun kiai-shell--attach ()
  "Tie this agent shell to the project of its folder, once it has one.
The tasks of the project then say here when they change state."
  (unless kiai--root
    (when-let* ((top (kiai-git-toplevel kiai-shell--dir)))
      (setq kiai--root (kiai--normalize top))
      (condition-case err
          (kiai-connect top t)
        (error (message "kiAI: %s" (error-message-string err)))))))

(defun kiai-shell--leave (buffer)
  "Leave the agent shell BUFFER.
The one `kiai sh' opened ends Emacs; another closes its buffer."
  (when (buffer-live-p buffer)
    (if (buffer-local-value 'kiai-shell--standalone buffer)
        (save-buffers-kill-emacs)
      (let ((window (get-buffer-window buffer)))
        (if window (quit-window t window) (kill-buffer buffer))))))

(defun kiai-shell-leave ()
  "Leave the agent shell, as its line exit does.
The shell `kiai sh' opened in a terminal ends Emacs; another closes
its buffer."
  (interactive nil kiai-shell-mode)
  (kiai-shell--leave (current-buffer)))

(defun kiai-shell-delete-char-or-leave (n)
  "Delete N characters forward; at an empty prompt, leave the shell.
As \\`C-d' does in the shell of a terminal."
  (interactive "p" kiai-shell-mode)
  (let ((proc (get-buffer-process (current-buffer))))
    (if (and proc (eobp) (= (point) (marker-position (process-mark proc))))
        (kiai-shell-leave)
      (delete-char n))))

(defun kiai-shell--send (proc line)
  "Run LINE, typed in the agent shell of PROC, and show what it says.
The `comint-input-sender' of the agent shell."
  (let* ((buffer (process-buffer proc))
         (r (kiai-shell--collect line (buffer-local-value 'kiai-shell--dir buffer))))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (comint-output-filter
         proc (concat (car r)
                      (and (stringp (cdr r))
                           (propertize (format "kiai: %s\n" (cdr r)) 'font-lock-face 'error))
                      kiai-shell-prompt))
        (kiai-shell--attach)
        ;; Not here: `comint-send-input' still has things to do in the buffer.
        (when (eq (cdr r) 'exit)
          (run-at-time 0 nil #'kiai-shell--leave buffer))))))

(defun kiai-shell--write-history ()
  "Write the lines typed in this agent shell to its history file."
  (when (derived-mode-p 'kiai-shell-mode)
    (with-file-modes #o600
      (ignore-errors (comint-write-input-ring)))))

(defun kiai-shell--write-histories ()
  "Write the history of every agent shell, as Emacs ends."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer (kiai-shell--write-history))))

(defun kiai-shell--candidates (start candidates &optional annotate)
  "Completion data for the text from START to point, among CANDIDATES.
ANNOTATE, a function of a candidate, gives what to show after it."
  (and candidates
       (append (list start (point) candidates :exclusive 'no)
               (and annotate (list :annotation-function annotate)))))

(defun kiai-shell--task-candidates (start)
  "Completion data for the task whose id runs from START to point."
  (when-let* ((conn (kiai-shell--connection)))
    (let ((tasks (append (kiai--conn-tasks conn) nil)))
      (kiai-shell--candidates
       start (mapcar (lambda (tk) (plist-get tk :id)) tasks)
       (lambda (id)
         (when-let* ((tk (seq-find (lambda (x) (equal (plist-get x :id) id)) tasks)))
           (format "  %s %s  %s" (plist-get tk :agent) (plist-get tk :status)
                   (or (plist-get tk :title) ""))))))))

(defun kiai-shell-completion-at-point ()
  "Complete the word at point in the agent shell.
The first word of a line, among the commands; after @, among the agents
of the project; after >, and where a command takes a task, among its
tasks."
  (when-let* ((proc (get-buffer-process (current-buffer)))
              (start (marker-position (process-mark proc)))
              ((>= (point) start)))
    (let ((input (buffer-substring-no-properties start (point)))
          (case-fold-search nil))
      (cond
       ((string-match "\\`@\\(?:[^ \t,]*,\\)*\\([^ \t,]*\\)\\'" input)
        (when-let* ((conn (kiai-shell--connection)))
          (kiai-shell--candidates
           (+ start (match-beginning 1))
           (mapcar (lambda (a) (plist-get a :name)) (append (kiai--conn-agents conn) nil)))))
       ((string-match "\\`>[ \t]*\\([^ \t]*\\)\\'" input)
        (kiai-shell--task-candidates (+ start (match-beginning 1))))
       ((string-match (concat "\\`[ \t]*" (regexp-opt kiai-shell--task-commands) "[ \t]+\\([^ \t]*\\)\\'")
                      input)
        (kiai-shell--task-candidates (+ start (match-beginning 1))))
       ((string-match "\\`[ \t]*\\([^ \t]*\\)\\'" input)
        (kiai-shell--candidates (+ start (match-beginning 1))
                                (append '("help" "ls" "exit") kiai-shell-commands)))))))

(defvar-keymap kiai-shell-mode-map
  :doc "Keymap of the agent shell, over that of `comint-mode'."
  "<remap> <comint-interrupt-subjob>" #'comint-kill-input
  "<remap> <comint-stop-subjob>" #'ignore
  "<remap> <comint-quit-subjob>" #'ignore
  "<remap> <comint-send-eof>" #'kiai-shell-leave
  "<remap> <comint-delchar-or-maybe-eof>" #'kiai-shell-delete-char-or-leave)

(define-derived-mode kiai-shell-mode comint-mode "kiai-sh"
  "Major mode of the agent shell: one short line per action.
Type a line after the prompt and \\`RET':

  @codex fix the parser     a task for that agent (@ alone: the default)
  @claude,codex fix it      the same task for each of them, compared
  >t12 also handle tabs     more for the task t12
  #12   #12,#15   I3        those issues, for the autopilot
  ?fermentation             search your own notes
  ??parser                  search the project memory
  +keep the old output      a lesson for the agents of this project
  !make test                a shell command, in the repository
  ls                        the tasks and their state
  diff t12, adopt t12 ...   any other kiai command, as it is
  help                      these lines

A task that finishes, fails, stops or waits for you says so on a line
above the prompt, and so does a run of the autopilot that ends.  A line
that waits (wait, watch, auto --wait, a long shell command) keeps Emacs
busy until it ends or you type \\`C-g'.

\\{kiai-shell-mode-map}"
  :interactive nil
  (require 'kiai)
  (setq-local comint-prompt-regexp (concat "^" (regexp-quote kiai-shell-prompt)))
  (setq-local comint-prompt-read-only t)
  (setq-local comint-process-echoes nil)
  (setq-local comint-input-ignoredups t)
  (setq-local comint-input-sender #'kiai-shell--send)
  (setq-local mode-line-process nil)
  (add-hook 'completion-at-point-functions #'kiai-shell-completion-at-point nil t)
  (when kiai-shell-history-file
    (setq-local comint-input-ring-file-name kiai-shell-history-file)
    (comint-read-input-ring t)
    (add-hook 'kill-buffer-hook #'kiai-shell--write-history nil t)
    (add-hook 'kill-emacs-hook #'kiai-shell--write-histories)))

(defun kiai-shell--buffer (dir &optional standalone)
  "The agent shell for the folder DIR, a buffer; make it if there is none.
With STANDALONE, leaving it ends Emacs."
  (let* ((dir (file-name-as-directory (expand-file-name dir)))
         (root (file-name-as-directory (or (kiai-git-toplevel dir) dir)))
         (buffer (or (seq-find (lambda (b)
                                 (and (eq (buffer-local-value 'major-mode b) 'kiai-shell-mode)
                                      (equal (buffer-local-value 'kiai-shell--dir b) root)))
                               (buffer-list))
                     ;; Another folder of the same name has the name: <2>.
                     (generate-new-buffer
                      (format "*kiai sh: %s*" (file-name-nondirectory (directory-file-name root)))))))
    (with-current-buffer buffer
      (unless (get-buffer-process buffer)
        (unless (derived-mode-p 'kiai-shell-mode) (kiai-shell-mode))
        (setq default-directory root
              kiai-shell--dir root)
        ;; As ielm does: a process that runs no program holds the place of
        ;; the one comint expects; `kiai-shell--send' does the work.
        (let ((proc (make-pipe-process :name "kiai-sh" :buffer buffer :noquery t
                                       :filter #'ignore :sentinel #'ignore)))
          (goto-char (point-max))
          (let ((inhibit-read-only t))
            (unless (bolp) (insert "\n")))
          (set-marker (process-mark proc) (point))
          (comint-output-filter
           proc (concat (kiai-t "The agent shell of %s.  One line, one action: help lists the lines."
                                (abbreviate-file-name (directory-file-name default-directory)))
                        "\n" kiai-shell-prompt))))
      (when standalone (setq kiai-shell--standalone t))
      (kiai-shell--attach))
    buffer))

;;;###autoload
(defun kiai-shell (&optional dir)
  "Open the agent shell of the project at DIR (the current project by default).
One short line per action: @codex TEXT is a task for that agent, >ID
TEXT more for a task, #12 an issue for the autopilot, ?TEXT a search of
your notes, ??TEXT one of the project memory, !COMMAND a shell command,
ls the tasks; any other line is a `kiai' command.  The line help lists
them.  `kiai sh' is the same shell in a terminal.

With a prefix argument, ask for the project."
  (interactive (list (and current-prefix-arg (read-directory-name (kiai-t "kiAI project: ")))))
  (require 'kiai)
  (let ((conn (if dir (kiai-connect dir) (kiai--conn))))
    (pop-to-buffer-same-window (kiai-shell--buffer (kiai--conn-root conn)))))

;;;###autoload
(defun kiai-shell-command-line ()
  "Open the agent shell as `kiai sh' does in a terminal: alone in its frame.
For the command line of Emacs, as the launcher bin/kiai writes it:

  emacs -nw --init-directory=DIR -f kiai-shell-command-line -- ARGS

ARGS are those of `kiai sh': -w DIR for another folder than the current
one, --init to make it a git repository.  Leaving this shell ends Emacs."
  (let ((args command-line-args-left)
        kiai-cli--pos kiai-cli--flags)
    (setq command-line-args-left nil)
    (when (equal (car args) "--") (pop args))
    (require 'kiai)
    (kiai-cli--parse args)
    (let ((dir (kiai-cli--dir)))
      (when (kiai-cli--flag "init")
        (ignore-errors (kiai-project-root dir t)))
      (pop-to-buffer-same-window (kiai-shell--buffer dir t))
      (delete-other-windows))))

;;;; What the tasks say

(defun kiai-shell--status-line (task)
  "The line that says TASK has changed state: its id, agent and state.
After done come the files it changed, after failed its error."
  (let* ((status (plist-get task :status))
         (stat (plist-get task :diffstat))
         (files (or (plist-get stat :files) 0))
         (more (pcase status
                 ("done" (and (> files 0)
                              (format "%d %s +%d -%d" files (if (= files 1) "file" "files")
                                      (or (plist-get stat :insertions) 0)
                                      (or (plist-get stat :deletions) 0))))
                 ("failed" (let ((e (kiai-shell--one-line (or (plist-get task :error) ""))))
                             (and (not (string-empty-p e)) e))))))
    (concat (format "%s %s " (plist-get task :id) (plist-get task :agent))
            (propertize status 'font-lock-face (kiai--status-face status))
            (if more (concat ": " more) ""))))

(defun kiai-shell--note (buffer text)
  "Insert the line TEXT above the prompt of the agent shell BUFFER.
What is being typed after the prompt stays as it is."
  (with-current-buffer buffer
    (when-let* ((proc (get-buffer-process buffer)))
      (let* ((inhibit-read-only t)
             (at (save-excursion (goto-char (process-mark proc)) (forward-line 0) (point)))
             ;; Nil while a line runs: the prompt is not there yet.
             (prompt (and comint-prompt-read-only (< at (point-max))
                          (get-text-property at 'read-only)))
             ;; A window that begins at the prompt would begin after the
             ;; line: put it back, so that the line is seen.
             (windows (seq-filter (lambda (w) (= (window-start w) at))
                                  (get-buffer-window-list buffer nil t))))
        (save-excursion
          (goto-char at)
          (insert-before-markers
           (propertize (concat text "\n") 'field 'output 'inhibit-line-move-field-capture t
                       'rear-nonsticky t 'front-sticky '(field inhibit-line-move-field-capture)))
          (when prompt
            ;; The newline before the prompt is its fence, as in comint.
            (with-silent-modifications
              (when (and (> at (point-min)) (eq (get-text-property (1- at) 'read-only) 'fence))
                (remove-list-of-text-properties (1- at) at '(read-only)))
              (put-text-property (1- (point)) (point) 'read-only 'fence))))
        (dolist (w windows) (set-window-start w at t))))))

(defun kiai-shell--task-status (conn task _before)
  "Say in the agent shells of CONN that TASK has changed state.
For the states a person waits for: done, failed, stopped, and waiting
for an answer.  One of `kiai-task-status-functions'."
  (when (member (plist-get task :status) '("done" "failed" "stopped" "needs_you"))
    (dolist (buffer (kiai--buffers conn 'kiai-shell-mode))
      (with-demoted-errors "kiai sh: %S"
        (kiai-shell--note buffer (kiai-shell--status-line task))))))

(defun kiai-shell--run-line (run)
  "The line that says the autopilot RUN has changed state.
Its id, its issue and its state, then the last thing its log says."
  (let* ((status (plist-get run :status))
         (issue (or (plist-get run :issue) ""))
         (entry (car (last (append (plist-get run :log) nil))))
         (said (kiai-shell--one-line (or (plist-get entry :text) ""))))
    (concat (plist-get run :id) " "
            (if (string-empty-p issue) "" (concat issue " "))
            (propertize status 'font-lock-face (kiai--status-face status))
            (if (string-empty-p said) "" (concat ": " said)))))

(defun kiai-shell--run-status (conn run _before)
  "Say in the agent shells of CONN that the autopilot RUN has ended.
Merged, stopped, or left for a person: the line #12 of the shell hands
an issue to a run, and this is how it comes back.  One of
`kiai-run-status-functions'."
  (when (member (plist-get run :status) '("done" "failed" "stopped" "needs_you"))
    (dolist (buffer (kiai--buffers conn 'kiai-shell-mode))
      (with-demoted-errors "kiai sh: %S"
        (kiai-shell--note buffer (kiai-shell--run-line run))))))

(add-hook 'kiai-task-status-functions #'kiai-shell--task-status)
(add-hook 'kiai-run-status-functions #'kiai-shell--run-status)

(provide 'kiai-shell)
;;; kiai-shell.el ends here
