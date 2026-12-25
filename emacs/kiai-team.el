;;; kiai-team.el --- How kiAI's agents share work: claims and checks  -*- lexical-binding: t; -*-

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

;; Part of the kernel.
;;
;; Claims say who is doing what, so that no one does it twice.  Every
;; task that is queued or running is a claim of its agent; an agent (with
;; the MCP tool `claim'), a person or an AI outside kiAI (`kiai claim')
;; can claim more.  They are listed at the top of `project_brief', and in
;; .kiai/claims.md for anyone who reads the project's files.  A claim made
;; by a task ends with the task.
;;
;; Checks: when a task of another agent ends with changes, the agent of
;; `:verify' (by default `local', the model on this computer, when it can run)
;; verifies it in a task of its own: it runs the tests and reads the
;; diff, records problems as issues, and changes nothing.  Its verdict is
;; set on the task it checked.  Checking on this computer spends no cloud
;; tokens.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)

(defvar kiai-kernel-root)
(defvar kiai-kernel--tasks)
(defvar kiai-kernel--config)
(declare-function kiai-kernel--task "kiai-kernel")
(declare-function kiai-kernel--run-file "kiai-kernel")
(declare-function kiai-kernel--read-json-file "kiai-kernel")
(declare-function kiai-kernel--write-file "kiai-kernel")
(declare-function kiai-kernel--emit "kiai-kernel")
(declare-function kiai-kernel--notice "kiai-kernel")
(declare-function kiai-kernel--now "kiai-kernel")
(declare-function kiai-kernel--str "kiai-kernel")
(declare-function kiai-kernel--num "kiai-kernel")
(declare-function kiai-kernel--head "kiai-kernel")
(declare-function kiai-kernel-memory-add "kiai-kernel")
(declare-function kiai-kernel--update "kiai-kernel")
(declare-function kiai-kernel--agent-spec "kiai-kernel")
(declare-function kiai-kernel-create-task "kiai-kernel")
(declare-function kiai-kernel-git-rev "kiai-kernel")
(declare-function kiai-local-unavailable "kiai-local")
(declare-function kiai-autopilot-diff "kiai-autopilot")
(declare-function kiai-local-settings "kiai-local")

;;;; Claims

(defvar kiai-team--claims nil
  "Claims made with `claim': plists of :id :who :task :what :since.")

(defconst kiai-team--busy '("queued" "running" "needs_you" "testing")
  "Task states that hold a claim.")

(defun kiai-team-load ()
  "Read the claims saved by the last kernel of this project."
  (setq kiai-team--claims
        (append (kiai-kernel--read-json-file (kiai-kernel--run-file "claims.json")) nil))
  (kiai-team-sync))

(defun kiai-team--save ()
  "Keep the claims for the next kernel, and show them."
  (kiai-team--store)
  (kiai-team-sync))

(defun kiai-team--store ()
  "Save the claims for the next kernel of this project."
  (kiai-kernel--write-file (kiai-kernel--run-file "claims.json")
                           (kiai-json-write (vconcat kiai-team--claims))))

(defun kiai-team--ended-p (c)
  "Non-nil if C was made by a task that is no longer at work."
  (let ((id (plist-get c :task)))
    (and (not (string-empty-p id))
         (not (member (plist-get (kiai-kernel--task id) :status) kiai-team--busy)))))

(defun kiai-team-claims ()
  "Everything taken on now: busy tasks first, then claims."
  (append
   (delq nil
         (mapcar (lambda (tk)
                   (when (member (plist-get tk :status) kiai-team--busy)
                     (list :id (plist-get tk :id) :who (plist-get tk :agent) :task (plist-get tk :id)
                           :what (format "%s (%s)" (plist-get tk :title) (plist-get tk :role))
                           :since (let ((s (plist-get tk :started))) (if (string-empty-p s) (plist-get tk :created) s)))))
                 kiai-kernel--tasks))
   kiai-team--claims))

(defun kiai-team-claim (who what &optional task)
  "Record that WHO takes on WHAT (for TASK, if a task's agent); return the claim."
  (when (string-blank-p what) (error "Say what you take on"))
  (let* ((n (1+ (apply #'max 0 (mapcar (lambda (c) (string-to-number (substring (plist-get c :id) 1)))
                                       kiai-team--claims))))
         (c (list :id (format "c%d" n) :who (if (string-blank-p who) "human" who)
                  :task (or task "") :what (string-trim what) :since (kiai-kernel--now))))
    (setq kiai-team--claims (append kiai-team--claims (list c)))
    (kiai-team--save)
    c))

(defun kiai-team-release (id)
  "Remove the claim ID."
  (unless (cl-find id kiai-team--claims :key (lambda (c) (plist-get c :id)) :test #'equal)
    (error "No claim %s" id))
  (setq kiai-team--claims (cl-remove id kiai-team--claims :key (lambda (c) (plist-get c :id)) :test #'equal))
  (kiai-team--save))

(defun kiai-team-claims-text ()
  "The claims as Markdown lines, or a line saying there are none."
  (let ((cs (kiai-team-claims)))
    (if (null cs) "(Nothing is claimed.)"
      (mapconcat (lambda (c)
                   (format "- %s · %s%s: %s (since %s)"
                           (plist-get c :id) (plist-get c :who)
                           (let ((tk (plist-get c :task)))
                             (if (or (string-empty-p tk) (equal tk (plist-get c :id))) "" (format " (task %s)" tk)))
                           (plist-get c :what)
                           (let ((s (plist-get c :since))) (if (>= (length s) 16) (substring s 0 16) s))))
                 cs "\n"))))

(defvar kiai-team--last-file nil "What .kiai/claims.md says now.")

(defun kiai-team-sync ()
  "Write .kiai/claims.md when the claims changed, and tell the front ends.
A claim made by a task ends with the task; this is where it is dropped."
  (when (cl-some #'kiai-team--ended-p kiai-team--claims)
    (setq kiai-team--claims (cl-remove-if #'kiai-team--ended-p kiai-team--claims))
    (kiai-team--store))
  (let ((text (concat "# Claimed now\n\n"
                      "What agents and people are doing in this project.  Do not start the\n"
                      "same work: take something else, or ask its owner.  Claim what you take\n"
                      "on, inside kiAI with the `claim` tool and outside it with\n"
                      "`kiai claim \"WHAT\" --who NAME`; release it when you drop it\n"
                      "(`kiai release ID`).  kiAI rewrites this file.\n\n"
                      (kiai-team-claims-text) "\n")))
    (unless (or (null kiai-kernel-root) (equal text kiai-team--last-file))
      (setq kiai-team--last-file text)
      (let ((dir (expand-file-name ".kiai" kiai-kernel-root)))
        (when (file-directory-p dir)
          (kiai-kernel--write-file (expand-file-name "claims.md" dir) text)
          ;; It changes all the time: keep it out of the history.
          (let ((ignore (expand-file-name ".gitignore" dir)))
            (unless (and (file-exists-p ignore)
                         (with-temp-buffer (insert-file-contents ignore)
                                           (re-search-forward "^claims\\.md$" nil t)))
              (with-temp-buffer
                (when (file-exists-p ignore) (insert-file-contents ignore))
                (goto-char (point-max))
                (unless (or (bobp) (bolp)) (insert "\n"))
                (insert "claims.md\n")
                (let ((coding-system-for-write 'utf-8-unix))
                  (write-region nil nil ignore nil 'silent)))))))
      (kiai-kernel--emit (list :type "claims" :claims (vconcat (kiai-team-claims)))))))

;;;; Checks

(defconst kiai-team--checked-roles '("general" "implementer")
  "Roles whose work is checked; design, research and reviews are not code.")

(defun kiai-team-verifier ()
  "Return the agent that is to check finished work, or nil."
  (let ((v (plist-get kiai-kernel--config :verify)))
    (cond ((or (null v) (eq v :false) (member v '("off" "none" ""))) nil)
          ((equal v "auto") (and (kiai-kernel--agent-spec "local") (null (kiai-local-unavailable)) "local"))
          ((and (stringp v) (kiai-kernel--agent-spec v)) v))))

(defun kiai-team--test-line ()
  "How the verifier should test the project."
  (let ((test (kiai-kernel--str kiai-kernel--config :test)))
    (if (string-empty-p test)
        "Run the project's tests, if it has any (look for a Makefile, package.json, pyproject.toml, a tests folder...)."
      (format "Run the project's tests: `%s` (it runs without asking)." test))))

(defun kiai-team-maybe-verify (id)
  "Start a check of task ID if it should have one; return the new task."
  (let* ((tk (kiai-kernel--task id))
         (agent (and tk (kiai-team-verifier)))
         (head (and agent (file-directory-p (plist-get tk :worktree))
                    (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD"))))
    (when (and agent
               (equal (plist-get tk :status) "done")
               (member (plist-get tk :role) kiai-team--checked-roles)
               (> (kiai-kernel--num (plist-get tk :diffstat) :files) 0)
               (not (equal (plist-get tk :agent) agent))
               ;; The autopilot checks its own work, after running the tests.
               (not (run-hook-with-args-until-success 'kiai-team-own-check-functions id))
               ;; Once per state of the work: a later turn that changes
               ;; it is checked again.
               (not (cl-some (lambda (x) (and (equal (plist-get x :role) "verifier")
                                              (seq-contains-p (plist-get x :depends_on) id)
                                              (or (member (plist-get x :status) kiai-team--busy)
                                                  (equal (plist-get x :base) head))))
                             kiai-kernel--tasks)))
      (kiai-team-verify id agent))))

(defconst kiai-team-given-diff-limit 24000
  "The most characters of a diff that a check on this computer is handed.")

(defun kiai-team--local-p (agent)
  "Non-nil if AGENT is the model on this computer."
  (equal (kiai-kernel--str (kiai-kernel--agent-spec agent) :builtin) "local"))

(defconst kiai-team-given-diff-context 15
  "Lines shown around each change in the diff a check on this computer gets.")

(defconst kiai-team--given-mark "The changes are below (`git diff "
  "How the request of a check begins to say that the diff is in it.")

(defconst kiai-team--left-out-mark "Left out, as the diff is too long: "
  "How the request of a check says that the diff is not whole.")

(defun kiai-team-diff-given-p (prompt)
  "Non-nil if PROMPT, the request of a check, has the diff in it."
  (and (stringp prompt) (string-search kiai-team--given-mark prompt) t))

(defun kiai-team-answers-at-once-p (prompt)
  "Non-nil if the check asked PROMPT is to answer at once, with no tools.
That is a check on this computer that was handed the whole diff,
unless `:check-reads' of `:local' is set in config.eld."
  (and (kiai-team-diff-given-p prompt)
       (not (string-search kiai-team--left-out-mark prompt))
       (not (plist-get (kiai-local-settings) :check-reads))))

(defun kiai-team--given (tk tested)
  "What a check on this computer is handed of the work of TK: its diff.
With TESTED, it is also told that kiAI ran the tests on it.  A check
there takes about a minute for each step it makes, and may run no
command of its own: with tools it read file after file, the same ones
again and again, and did not always reach the diff.  With the whole
diff in its request, each change with the lines around it, it answers
at once, as a judgment does (see `kiai-team-answers-at-once-p')."
  (let* ((wt (plist-get tk :worktree))
         (base (plist-get tk :base))
         (test (kiai-kernel--str kiai-kernel--config :test))
         (d (and (fboundp 'kiai-autopilot-diff) (stringp base) (not (string-empty-p base))
                 (file-directory-p wt)
                 (kiai-autopilot-diff wt base (kiai-kernel-git-rev wt "HEAD")
                                      kiai-team-given-diff-limit kiai-team-given-diff-context)))
         (whole (and d (null (cdr d)) (not (plist-get (kiai-local-settings) :check-reads)))))
    (when (and d (not (string-empty-p (car d))))
      (concat
       (format "%s%s`), each change with the %d lines around it." kiai-team--given-mark base
               kiai-team-given-diff-context)
       (if (and tested (not (string-empty-p test)))
           (format " kiAI ran the project's tests (`%s`) on them: they pass." test)
         "")
       (if whole
           " That is all you have: you cannot read files or run commands. Judge what the diff shows, say what it does not show if that matters, and give your verdict."
         " You need not run git diff. Read a file only where the diff does not show enough of it to judge, and then give your verdict.")
       "\n\n```diff\n" (car d) "\n```"
       (if (cdr d)
           (format "\n\n%s%s. Read those with `git diff %s -- FILE`."
                   kiai-team--left-out-mark (string-join (cdr d) ", ") base)
         "")))))

(defun kiai-team-verify (id agent &optional note request tested tools-note)
  "Start a check of task ID by AGENT; return the new task.
NOTE, if given, ends the request to the verifier.  REQUEST, if given,
is what the work was asked to do, in place of the task's own prompt.
With TESTED, kiAI ran the project's tests on the work and they pass.
The model on this computer is handed the diff with its request.
TOOLS-NOTE is for a check that can run commands: one that answers at
once from the diff is not told what to run."
  (let* ((tk (kiai-kernel--task id))
         (given (and (kiai-team--local-p agent) (kiai-team--given tk tested))))
    (kiai-kernel--update id :check "pending")
    (kiai-kernel-create-task
     :title (format "%s: %s" (kiai-t "Verify") (plist-get tk :title))
     :role "verifier" :agent agent :depends_on (vector id) :parent id
     :group (plist-get tk :group)
     :prompt (format "Verify the work of task %s, \"%s\", done by %s. Its request was:\n\n%s\n\n%s"
                     id (plist-get tk :title) (plist-get tk :agent)
                     (kiai-kernel--head (or request (plist-get tk :prompt)) 1500)
                     (concat (or given (kiai-team--test-line))
                             ;; A check that answers at once runs nothing.
                             (if (and given (not tested) (not (kiai-team-answers-at-once-p given)))
                                 (concat "\n\n" (kiai-team--test-line))
                               "")
                             (if note (concat "\n\n" note) "")
                             (if (and tools-note (not (and given (kiai-team-answers-at-once-p given))))
                                 (concat "\n\n" tools-note)
                               "")))
     :start t)))

(defun kiai-team-follow-ups-p ()
  "Non-nil if checks fail work only for what should stop its merge.
Then smaller points become follow-up issues; with :follow-ups :false
in config.eld, any problem fails the work, as before."
  (not (eq (plist-get kiai-kernel--config :follow-ups) :false)))

(defun kiai-team-role-text (base &optional given)
  "What the verifier is told about its role; BASE is where the work began.
With GIVEN, the diff is in its task, and it is not told to fetch it."
  (format (concat "You are the verifier. Check the changes in this worktree against commit `%s` "
                  (if given "(the diff of `git diff %s` is in your task below): read it, and look for bugs,"
                    "(run `git diff %s`): run the tests, read the diff, and look for bugs,")
                  " missing tests and anything that does not do what was asked. Judge only the code and the tests: this task has no changes of its own, and kiAI's task reports and memory describe the work, they are not the work. Do not change any file, do not fix anything, and record nothing: kiAI records the problems from your answer. "
                  ;; A model that answers at once has not thought yet when
                  ;; it writes its first word: one that began with FAIL
                  ;; went on to take its own objections back, and the
                  ;; verdict stood.  So it writes what it found first.
                  ;; It also passed a fix that compared with the reported
                  ;; input, and one whose only test was marked xfail, while
                  ;; listing just that as a smaller point: so those are named.
                  (if given "First write what you checked in the diff, in a few lines. A problem counts only if you can name the input, or the test, that goes wrong, and what it gives; what you only suspect is a smaller point. The work does not do what was asked if the fix itself is not in the diff, if it only handles the very example of the request (it compares with that input), or if its test is skipped or marked as expected to fail. Only then write a line `VERDICT: PASS` or `VERDICT: FAIL`; %s"
                    "Start your final answer with `VERDICT: PASS` or `VERDICT: FAIL`; %s"))
          base base
          (if (kiai-team-follow-ups-p)
              "FAIL only for a problem that should stop the merge: the work does not do what was asked, a test fails, or a bug, crash, data loss or security hole that a user would meet. Give each such problem on a line of its own. Smaller points (style, naming, more tests you would like, improvements beyond what was asked) do not fail the work: list them after a line `FOLLOW-UP:`, one per line, and kiAI opens them as an issue for later."
            "with FAIL, give each problem in the code on a line of its own.")))

(defconst kiai-team-follow-up-mark "<!-- kiai:follow-up -->"
  "Ends the issues of smaller points a check listed: work for later.")

(defun kiai-team-follow-ups-body (items check agent target)
  "The body of an issue for the smaller points ITEMS.
The check task CHECK, by AGENT, listed them, and passed the work of
TARGET."
  (format "%s\n\n%s\n\n%s"
          (mapconcat (lambda (i) (concat "- " i)) items "\n")
          (kiai-t "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
                  check agent target)
          kiai-team-follow-up-mark))

(defun kiai-team-follow-ups (text)
  "The smaller points a check listed in TEXT after `FOLLOW-UP:', or nil.
One string per point, at most ten; \"none\" and the like are no point."
  (when (and (stringp text)
             (let ((case-fold-search nil))
               (string-match "^[ \t*#]*FOLLOW[- ]UPS?\\*?\\*?:\\*?\\*?[ \t]*\\(.*\\)$" text)))
    (let ((lines (cons (match-string 1 text)
                       (split-string (substring text (match-end 0)) "\n")))
          items seen)
      (catch 'end
        (dolist (l lines)
          (let ((item (string-trim (replace-regexp-in-string
                                    "\\`[ \t]*\\(?:[-*+•]\\|[0-9]+[.)]\\)[ \t]+" "" l))))
            (cond ((string-empty-p item) (when seen (throw 'end nil)))
                  ((string-match-p "\\`\\(?:VERDICT\\|MERGE\\|#\\)" item) (throw 'end nil))
                  ((string-match-p "\\`\\(?:none\\|nothing\\|n/a\\|-\\)[.!]?\\'" (downcase item))
                   (setq seen t))
                  (t (setq seen t)
                     (when (< (length items) 10) (push (kiai-kernel--head item 300) items)))))))
      (nreverse items))))

(defvar kiai-team-own-check-functions nil
  "Functions of a task id; non-nil if they check its work themselves.
They start its checks and record what the checks find.  When none
does, the work is checked when it is done (`:verify'), and a check that
fails is recorded as an issue in the project memory.")

(defun kiai-team-verdict (text)
  "\"pass\" or \"fail\" from the report TEXT of a check, or nil.
The last verdict in TEXT counts: a check that writes what it found
before it decides may name a verdict on the way."
  (when (stringp text)
    (let ((pos 0) verdict)
      (while (string-match "VERDICT:\\s-*\\*?\\*?\\s-*\\(PASS\\|FAIL\\)" text pos)
        (setq verdict (downcase (match-string 1 text))
              pos (match-end 0)))
      verdict)))

(defun kiai-team-check-ended (id)
  "Set the verdict of the check task ID on the task it checked."
  (let* ((tk (kiai-kernel--task id))
         (target (and tk (equal (plist-get tk :role) "verifier") (plist-get tk :parent))))
    (when (and target (kiai-kernel--task target))
      (let ((verdict (and (equal (plist-get tk :status) "done") (kiai-team-verdict (plist-get tk :summary)))))
        (kiai-kernel--update target :check (or verdict "unknown") :checked_by id)
        (when (and (equal verdict "fail")
                   (not (run-hook-with-args-until-success 'kiai-team-own-check-functions target)))
          (kiai-kernel-memory-add
           (list :kind "issue"
                 :title (kiai-t "Problems in %s: %s" target
                                (kiai-kernel--head (plist-get (kiai-kernel--task target) :title) 60))
                 :body (format "%s\n\n%s" (string-trim (plist-get tk :summary))
                               (kiai-t "Found by kiAI task %s (%s) for %s." id (plist-get tk :agent) target))
                 :author (format "%s (task %s)" (plist-get tk :agent) id))))
        (when-let* ((items (and (equal verdict "pass") (kiai-team-follow-ups-p)
                                (not (run-hook-with-args-until-success 'kiai-team-own-check-functions target))
                                (kiai-team-follow-ups (plist-get tk :summary)))))
          (kiai-kernel-memory-add
           (list :kind "issue" :title (kiai-t "Follow-ups from %s" target)
                 :body (kiai-team-follow-ups-body items id (plist-get tk :agent) target)
                 :author (format "%s (task %s)" (plist-get tk :agent) id))))
        (when (equal verdict "fail")
          (kiai-kernel--notice "info" (kiai-t "%s found problems in %s: see %s"
                                              (plist-get tk :agent) target id)))))))

(provide 'kiai-team)
;;; kiai-team.el ends here
