;;; kiai-autopilot.el --- kiAI's autopilot: from a goal to a merged pull request  -*- lexical-binding: t; -*-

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

;; Part of the kernel.  `kiai auto "GOAL"' takes one goal all the way:
;;
;;   issue -> implement -> tests -> check + judge -> (fix -> ...)...
;;         -> commit -> pull request -> squash merge
;;
;; It keeps to the usual GitHub flow: an issue first; a branch named
;; after it (feature/12-..., fix/12-...) from the default branch; one
;; Conventional Commit; a pull request with Summary, Background,
;; Changes, How to test and Related issues; a squash merge that deletes
;; the branch.  Each problem a check or the judge finds becomes an issue
;; too, closed by the same pull request.  Without GitHub the issues go
;; to the project memory and the merge is a local squash.
;;
;; kiAI runs the project's tests itself when an implementer ends its
;; turn: work whose tests fail goes straight back, and no check is spent
;; on it.  Then a check and the judge look at the work side by side;
;; kiAI merges only when the check passes and the judge says merge.  The
;; judge is given the changes, so that it answers at once.
;;
;; Who does each step is chosen when it starts (`kiai-autopilot-pick').
;; The agents in the cloud implement: the one :roles names, or the least
;; busy.  The model on this computer stays behind them: it checks and
;; judges their work and reviews pull requests, and spends no tokens.
;; Its work waits for its turn rather than going to the cloud.  Without
;; such a model, or with :verify naming another agent, an agent in the
;; cloud checks, and where there is a choice, not the one whose work it is.
;; Whether to merge is decided by a judge, an agent in a session of its
;; own, unless :auto (:merge "human") leaves it to a person.
;;
;; A remix, as in Scratch, is plan B: when the work fails its tests or a
;; check, another agent gets a copy of the work and the problems, sees
;; whether they are real, and fixes its copy its own way, in the
;; background, while the implementer fixes its own.  With :remix "auto"
;; that is the model on this computer from the first failure (it spends
;; no tokens), and no agent in the cloud; :remix may name an agent, which
;; remixes from round :remix-after (2), or be "off".  The attempt that passes its check first
;; is kept, and the other stops; when the other is being checked at that
;; moment, kiAI waits for that check only, and when both pass, an agent
;; compares them and picks the better.
;;
;; Runs side by side: when other work reaches the base branch first,
;; kiAI merges the base into a run's work before shipping it, and runs
;; the tests on the two together, conflict or not.  Where both only
;; added lines at the same place (a changelog, tests at the end of a
;; file), kiAI keeps both, and the merge is as a clean one: tested, and
;; not checked again.  Other
;; conflicts the implementer resolves, or, with :resolve "local" or
;; when the implementer is that model, the model on this computer in
;; one answer first (kiAI tests it); the merge of such a conflict is
;; checked.  The work is merged without being judged again.  The
;; person's checkout is never left half merged.
;;
;; A run learns: its implementer is given the lessons that fit its
;; issue, and when work that a check or the judge sent back is merged,
;; what was found is kept as a lesson for the next run (kiai-lesson.el).

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)
(require 'kiai-team)

(defvar kiai-kernel-root)
(defvar kiai-kernel--tasks)
(defvar kiai-kernel--config)
(defvar kiai-kernel--run-dir)
(defvar kiai-kernel--memory)
(declare-function kiai-kernel--task "kiai-kernel")
(declare-function kiai-stats-plan-b-off-p "kiai-stats")
(declare-function kiai-stats-slower "kiai-stats")
(defvar kiai-stats-plan-b-tries)
(declare-function kiai-kernel--run "kiai-kernel")
(declare-function kiai-kernel--git "kiai-kernel")
(declare-function kiai-kernel--ok "kiai-kernel")
(declare-function kiai-kernel--out "kiai-kernel")
(declare-function kiai-kernel--err "kiai-kernel")
(declare-function kiai-kernel--which "kiai-kernel")
(declare-function kiai-kernel--run-file "kiai-kernel")
(declare-function kiai-kernel--read-json-file "kiai-kernel")
(declare-function kiai-kernel--write-file "kiai-kernel")
(declare-function kiai-kernel--emit "kiai-kernel")
(declare-function kiai-kernel--notice "kiai-kernel")
(declare-function kiai-kernel--now "kiai-kernel")
(declare-function kiai-kernel--str "kiai-kernel")
(declare-function kiai-kernel--num "kiai-kernel")
(declare-function kiai-kernel--tail "kiai-kernel")
(declare-function kiai-kernel--update "kiai-kernel")
(declare-function kiai-kernel--git-diffstat "kiai-kernel")
(declare-function kiai-kernel--head "kiai-kernel")
(declare-function kiai-kernel--strings "kiai-kernel")
(declare-function kiai-kernel--agent-spec "kiai-kernel")
(declare-function kiai-kernel--agent-for-role "kiai-kernel")
(declare-function kiai-kernel-agents-view "kiai-kernel")
(declare-function kiai-kernel-create-task "kiai-kernel")
(declare-function kiai-kernel-send "kiai-kernel")
(declare-function kiai-kernel-cancel "kiai-kernel")
(declare-function kiai-kernel-git-rev "kiai-kernel")
(declare-function kiai-kernel-git-branch "kiai-kernel")
(declare-function kiai-kernel-memory-add "kiai-kernel")
(declare-function kiai-kernel-memory-list "kiai-kernel")
(declare-function kiai-kernel-memory-update "kiai-kernel")
(declare-function kiai-kernel--issue-open-p "kiai-kernel")
(declare-function kiai-local-settings "kiai-local")
(declare-function kiai-lesson-text "kiai-lesson")
(declare-function kiai-lesson-from-run "kiai-lesson")

;;;; Runs

(defconst kiai-autopilot-skip-labels
  '("question" "discussion" "duplicate" "invalid" "wontfix" "blocked" "human" "kiai-skip")
  "The labels of issues that `kiai auto' with no goal leaves to people.
:auto (:skip-labels (...)) in config.eld replaces them.")

(defconst kiai-autopilot-check-mark "<!-- kiai:check -->"
  "Ends the issues that record what a check of a run found.
They are closed with the run's work: they are not work of their own.")

(defconst kiai-autopilot-follow-up-mark kiai-team-follow-up-mark
  "Ends the issues of smaller points a check listed; work for later.")

(defvar kiai-autopilot-batch-ended-functions nil
  "Functions of a batch id, run when every run of that batch has ended.
`kiai auto' with no goal starts a batch: one run for each open issue.")

(defvar kiai-autopilot--runs nil "The autopilot runs of this project, oldest first.")

(defun kiai-autopilot-settings ()
  "The :auto settings, with defaults."
  (let ((a (plist-get kiai-kernel--config :auto)))
    (list :github (if (plist-member a :github) (plist-get a :github) "auto")
          :merge (let ((m (kiai-kernel--str a :merge))) (if (string-empty-p m) "ai" m))
          :rounds (let ((n (plist-get a :rounds))) (if (natnump n) n 3))
          :base (kiai-kernel--str a :base)
          :remix (if (plist-member a :remix)
                     (let ((r (plist-get a :remix))) (if (and (stringp r) (not (string-empty-p r))) r "off"))
                   "auto")
          :remix-after (let ((n (plist-get a :remix-after))) (if (and (natnump n) (> n 0)) n 2))
          :resolve (let ((r (kiai-kernel--str a :resolve))) (if (string-empty-p r) "implementer" r))
          :parallel (let ((n (plist-get a :parallel))) (if (and (natnump n) (> n 0)) n 4))
          :skip-labels (if (plist-member a :skip-labels) (kiai-kernel--strings (plist-get a :skip-labels))
                         kiai-autopilot-skip-labels)
          :agents (kiai-kernel--strings (plist-get a :agents)))))
(defun kiai-autopilot-load ()
  "Load the autopilot state the last kernel of this project saved."
  (setq kiai-autopilot--runs
        (append (kiai-kernel--read-json-file (kiai-kernel--run-file "auto.json")) nil))
  ;; Runs that waited for their turn when the last kernel ended.
  (run-at-time 1 nil #'kiai-autopilot--start-queued))

(defun kiai-autopilot-runs ()
  "Return every run, as a vector."
  (vconcat kiai-autopilot--runs))

(defun kiai-autopilot--run (id)
  "The run ID, or nil."
  (cl-find id kiai-autopilot--runs :key (lambda (r) (plist-get r :id)) :test #'equal))

(defun kiai-autopilot--changed (run)
  "Save the state, and tell the front ends that RUN changed."
  (kiai-kernel--write-file (kiai-kernel--run-file "auto.json") (kiai-json-write (vconcat kiai-autopilot--runs)))
  (kiai-kernel--emit (list :type "auto" :run run)))

(defun kiai-autopilot--set (run &rest props)
  "Set PROPS (keys and values) on RUN, and save."
  (cl-loop for (k v) on props by #'cddr do (plist-put run k v))
  (kiai-autopilot--changed run))

(defun kiai-autopilot--log (run text)
  "Add TEXT to the log of RUN."
  (plist-put run :log (vconcat (plist-get run :log) (list (list :ts (kiai-kernel--now) :text text))))
  (message "kiai: auto %s: %s" (plist-get run :id) text)
  (kiai-autopilot--changed run))

(defun kiai-autopilot--push (run key value)
  "Add VALUE to the vector at KEY of RUN."
  (plist-put run key (vconcat (plist-get run key) (list value))))

;;;; Names: Conventional Commits and branches

(defconst kiai-autopilot--types
  '(("docs" . "docs") ("fix" . "fix") ("refactor" . "refactor") ("test" . "test")
    ("feat" . "feature") ("perf" . "feature") ("chore" . "feature"))
  "Conventional Commit types, and the prefix of their branches.")

(defconst kiai-autopilot--type-words
  '(("docs" . "\\b\\(docs?\\|readme\\|documentation\\)\\b\\|ドキュメント\\|説明書\\|README")
    ("fix" . "\\b\\(fix\\|bugs?\\|broken\\|breaks?\\|crash\\(es\\)?\\|fails?\\|wrong\\|errors?\\|raises?\\|exceptions?\\|traceback\\|unable\\|can't\\|cannot\\|incorrect\\(ly\\)?\\)\\b\\|直\\|修正\\|バグ\\|不具合\\|エラー")
    ("refactor" . "\\brefactor\\|リファクタ\\|整理")
    ("test" . "\\btests?\\b\\|テスト\\|試験")
    ("feat" . "\\`\\(add\\|support\\|allow\\|show\\|let\\|implement\\|introduce\\|new\\)\\b\\|追加\\|対応"))
  "The words of a title that say its Conventional Commit type, in the order tried.")

(defconst kiai-autopilot--bug-report
  "describe the bug\\|to reproduce\\|steps to reproduce\\|traceback (most recent call last)\\|expected behaviou?r\\|actual \\(behaviou?r\\|output\\|result\\)\\|再現\\|バグ\\|不具合"
  "Words that make the body of an issue a bug report.")

(defconst kiai-autopilot--type-labels
  '(("bug" . "fix") ("fix" . "fix") ("regression" . "fix") ("crash" . "fix")
    ("documentation" . "docs") ("docs" . "docs")
    ("enhancement" . "feat") ("feature" . "feat")
    ("refactor" . "refactor") ("refactoring" . "refactor") ("test" . "test") ("tests" . "test"))
  "Issue labels that say the type of the work.")

(defun kiai-autopilot-type (goal &optional labels)
  "The Conventional Commit type of GOAL, an issue's title and body.
A type written before the title wins, then the issue's LABELS, then the
words of the title.  The body counts only when it is a bug report: a bug
report names the docs or the tests as often as a change to them does."
  (let* ((case-fold-search t)
         (title (car (split-string (string-trim goal) "\n")))
         (by-words (lambda (text)
                     (car (seq-find (lambda (w) (string-match-p (cdr w) text))
                                    kiai-autopilot--type-words)))))
    (cond
     ((string-match "\\`\\(feat\\|fix\\|docs\\|refactor\\|test\\|perf\\|chore\\)\\((.*)\\)?!?:" title)
      (downcase (match-string 1 title)))
     ((seq-some (lambda (l) (cdr (assoc (downcase l) kiai-autopilot--type-labels))) labels))
     ((funcall by-words title))
     ((string-match-p kiai-autopilot--bug-report goal) "fix")
     (t "feat"))))

(defun kiai-autopilot-subject (type goal)
  "A Conventional Commit subject of TYPE for GOAL, at most 50 columns."
  (let* ((line (string-trim (car (split-string goal "\n"))))
         (line (replace-regexp-in-string
                "\\`\\(feat\\|fix\\|docs\\|refactor\\|test\\|perf\\|chore\\)\\((.*)\\)?!?:\\s-*" "" line))
         (line (replace-regexp-in-string "[.。]+\\'" "" line))
         (line (if (and (> (length line) 1)
                        (<= ?A (aref line 0) ?Z) (not (<= ?A (aref line 1) ?Z)))
                   (concat (downcase (substring line 0 1)) (substring line 1))
                 line))
         (s (format "%s: %s" type line)))
    (if (<= (string-width s) 50) s
      ;; Cut at a word when there are words to cut at.
      (let ((cut (truncate-string-to-width s 50)))
        (if (string-match "\\`\\(.\\{20,\\}\\) [^ ]*\\'" cut) (match-string 1 cut) cut)))))

(defun kiai-autopilot-branch-name (type issue title)
  "The branch for ISSUE (#12 or a memory id) of TYPE, named after TITLE."
  (let ((slug (kiai-slug title))
        (n (downcase (string-remove-prefix "#" issue))))
    ;; `kiai-slug' says "task" when TITLE has no ASCII letters or digits.
    (when (and (equal slug "task") (not (string-match-p "task" (downcase title))))
      (setq slug ""))
    (format "%s/%s%s" (or (cdr (assoc type kiai-autopilot--types)) "feature")
            n (if (string-empty-p slug) "" (concat "-" slug)))))

(defun kiai-autopilot-decision (text)
  "\"yes\" or \"no\" from the report TEXT of a judge, or nil."
  (let ((case-fold-search t))
    (when (and (stringp text) (string-match "MERGE:\\s-*\\*?\\*?\\s-*\\(YES\\|NO\\)\\b" text))
      (downcase (match-string 1 text)))))

;;;; Choosing who works

(defun kiai-autopilot--busy (agent)
  "How many tasks AGENT has at work or waiting."
  (cl-count-if (lambda (tk) (and (equal (plist-get tk :agent) agent)
                                 (member (plist-get tk :status) kiai-team--busy)))
               kiai-kernel--tasks))

(defun kiai-autopilot--local-p (agent)
  "Non-nil if AGENT is a model on this computer."
  (equal (kiai-kernel--str (kiai-kernel--agent-spec agent) :builtin) "local"))

;;;; Agents that hit the limit of their plan

(defvar kiai-autopilot--resting (make-hash-table :test #'equal)
  "Agents that hit their usage limit: the name, to the time they may run again.")

(defconst kiai-autopilot-limit-re
  (concat "\\(?:usage limit\\|rate limit\\|rate_limit\\|limit reached\\|hit your limit\\|"
          "quota\\|too many requests\\)")
  "What the error of an agent says when it hit the limit of its plan.")

(defun kiai-autopilot-limit-until (text &optional now)
  "When an agent that failed with TEXT may run again, as a float time.
Nil unless TEXT says that it hit a usage limit.  The time TEXT names,
as \"try again at 7:05 PM\" or \"resets 3am\": the next such time
after NOW, in local time; or a Unix time after a `|'; else an hour
after NOW."
  (let ((now (or now (float-time)))
        (case-fold-search t))
    (when (and (stringp text) (string-match-p kiai-autopilot-limit-re text))
      (or (and (string-match "|\\([0-9]\\{10\\}\\)\\b" text)
               (let ((u (float (string-to-number (match-string 1 text)))))
                 (and (> u now) (< u (+ now 86400)) u)))
          (let ((hm (cond ((string-match "\\b\\([0-9]\\{1,2\\}\\)\\(?::\\([0-5][0-9]\\)\\)? ?\\([ap]\\)\\.?m\\b" text)
                           (let ((h (string-to-number (match-string 1 text))))
                             (and (<= 1 h 12)
                                  (cons (+ (mod h 12) (if (equal (downcase (match-string 3 text)) "p") 12 0))
                                        (if (match-string 2 text) (string-to-number (match-string 2 text)) 0)))))
                          ((string-match "\\b\\([01]?[0-9]\\|2[0-3]\\):\\([0-5][0-9]\\)\\b" text)
                           (cons (string-to-number (match-string 1 text))
                                 (string-to-number (match-string 2 text)))))))
            (when hm
              (let* ((d (decode-time now))
                     (at (float-time (encode-time (list 0 (cdr hm) (car hm) (nth 3 d) (nth 4 d) (nth 5 d)
                                                        nil -1 nil)))))
                (if (<= at now) (+ at 86400) at))))
          (+ now 3600)))))

(defun kiai-autopilot--rest (task)
  "If TASK failed on its agent's usage limit, let the agent rest till then.
Return the time it may run again, or nil."
  (let ((until (and (equal (plist-get task :status) "failed")
                    (kiai-autopilot-limit-until (plist-get task :error)))))
    (when until (puthash (plist-get task :agent) until kiai-autopilot--resting))
    until))

(defun kiai-autopilot--resting-p (name)
  "Non-nil if the agent NAME hit its usage limit and may not run yet."
  (let ((until (gethash name kiai-autopilot--resting)))
    (and until (< (float-time) until))))

(defun kiai-autopilot-pick (job &optional avoid prefer)
  "Choose an agent for JOB: \"implement\", \"check\" or \"judge\".
Prefer, in this order: an agent that can run now; PREFER, if given;
for implementing, an agent in the cloud, and of those the one :roles
names; for checking, the agent :verify names, which is the model on
this computer when it can run; for judging (and picking), a model on
this computer; the least busy.  AVOID comes last of those that can run,
whatever else speaks for it.  A model on this computer
that is full is passed over for implementing only: a check or a
judgment waits for its turn there, and spends no tokens.  Return
\(AGENT . REASON), or nil when no agent can run."
  (let* ((allowed (plist-get (kiai-autopilot-settings) :agents))
         (ready (cl-remove-if-not
                 (lambda (a) (and (plist-get a :available)
                                  (string-empty-p (or (plist-get a :note) ""))
                                  (not (kiai-autopilot--resting-p (plist-get a :name)))
                                  (or (null allowed) (member (plist-get a :name) allowed))))
                 (append (kiai-kernel-agents-view kiai-kernel--config) nil)))
         (preferred (kiai-kernel--agent-for-role "implementer"))
         (verifier (kiai-team-verifier))
         (slots (plist-get (kiai-local-settings) :slots))
         ;; Measured here: slower at this kind of work than another that
         ;; is ready.  Half a point: it decides between equals only.
         (slower (kiai-stats-slower (pcase job ("implement" "implementer") ("check" "verifier") (_ "judge"))
                                    (mapcar (lambda (a) (plist-get a :name)) ready)))
         (score (lambda (name)
                  (let ((busy (kiai-autopilot--busy name)) (local (kiai-autopilot--local-p name)))
                    (+ (if (and prefer (equal name prefer)) -500 0)
                       (pcase job
                         ;; The agents in the cloud implement; a model on
                         ;; this computer only when none of them can run.
                         ("implement" (+ (if (equal name preferred) 0 20)
                                         (if local (if (>= busy slots) 1000 300) 0)))
                         ;; The :verify agent checks, however busy: by
                         ;; default the model on this computer, where a
                         ;; check waits for its turn and spends no tokens.
                         ;; A model on this computer comes before the cloud
                         ;; in any case.
                         ("check" (+ (if local -300 0) (if (equal name verifier) -600 0)))
                         (_ (+ (if local -300 0) (if (equal name verifier) -1 0))))
                       ;; Independence outweighs all of that: no agent
                       ;; checks or judges its own work where another can.
                       (if (equal name avoid) 1000 0)
                       (if (member name slower) 0.5 0)
                       (* 10 busy)))))
         (names (sort (mapcar (lambda (a) (plist-get a :name)) ready)
                      (lambda (a b) (< (funcall score a) (funcall score b))))))
    (when names
      (let* ((name (car names))
             (busy (kiai-autopilot--busy name))
             (why (cond ((and prefer (equal name prefer)) (kiai-t "it passed this work before"))
                        ((and (equal job "implement") (equal name preferred)) (kiai-t "named in :roles"))
                        ((and (member job '("judge" "check")) (kiai-autopilot--local-p name))
                         (kiai-t "runs on this computer"))
                        ((and (equal job "check") (equal name verifier)) (kiai-t "named in :verify"))
                        (t (kiai-t "the least busy that can run")))))
        (when (and (equal job "implement") (not (equal name preferred)))
          (setq why (concat why ", " (if (member preferred (mapcar (lambda (a) (plist-get a :name)) ready))
                                         (kiai-t "%s is busy" preferred)
                                       (kiai-t "%s cannot run now" preferred)))))
        (when (equal name avoid)
          (setq why (concat why ", " (kiai-t "in a session of its own"))))
        (cons name (format "%s (%s; %s)" name why (kiai-t "%d tasks at work" busy)))))))

;;;; GitHub, or the memory

(defun kiai-autopilot--gh ()
  "The GitHub CLI, as a list of the program and its first arguments; or nil.
KIAI_GH may name another program, with arguments: `python3 fake-gh.py'."
  (let ((env (getenv "KIAI_GH")))
    (if (and env (not (string-blank-p env)))
        (if (file-exists-p env) (list env) (split-string-shell-command env))
      (let ((gh (kiai-kernel--which "gh"))) (and gh (list gh))))))

(defun kiai-autopilot--gh-run (dir &rest args)
  "Run the GitHub CLI with ARGS in DIR; return (CODE STDOUT STDERR)."
  (let ((gh (kiai-autopilot--gh)))
    (apply #'kiai-kernel--run dir (car gh) (append (cdr gh) args))))

(defun kiai-autopilot--github-p ()
  "Return non-nil if the autopilot of this project is to use GitHub."
  (let ((g (plist-get (kiai-autopilot-settings) :github)))
    (cond ((member g '(nil :false "off" "no")) nil)
          ((not (kiai-autopilot--gh)) nil)
          ((or (eq g t) (equal g "on")) t)
          (t (and (string-search "github.com"
                                 (kiai-kernel--out (kiai-kernel--git kiai-kernel-root "remote" "get-url" "origin")))
                  t)))))

(defun kiai-autopilot--gh-out (dir &rest args)
  "Run gh with ARGS in DIR; return its output, or signal what went wrong."
  (let ((r (apply #'kiai-autopilot--gh-run dir args)))
    (unless (kiai-kernel--ok r)
      (error "GitHub CLI, %s: %s" (string-join (seq-take args 2) " ") (kiai-kernel--err r)))
    (kiai-kernel--out r)))

(defun kiai-autopilot--git-out (dir &rest args)
  "Run git with ARGS in DIR; return its output, or signal what went wrong."
  (let ((r (apply #'kiai-kernel--git dir args)))
    (unless (kiai-kernel--ok r)
      (error "Git %s: %s" (car args) (kiai-kernel--err r)))
    (kiai-kernel--out r)))

(defun kiai-autopilot-diff (dir since head limit &optional context)
  "Return the diff in DIR from SINCE to HEAD: whole files, LIMIT characters.
That is (TEXT . LEFT): the diff of the files that fit, and the names of
the files left out.  With CONTEXT, each change is shown with that many
lines around it, where git shows three."
  (let ((shown "") (left nil))
    ;; The prefixes are given, so that diff.noprefix cannot hide the names.
    (dolist (part (split-string (apply #'kiai-autopilot--git-out dir "diff"
                                       (append (and context (list (format "-U%d" context)))
                                               (list "--src-prefix=a/" "--dst-prefix=b/" since head)))
                                "^diff --git " t))
      (let* ((first (car (split-string part "\n")))
             ;; git quotes a path with spaces in it: "b/x y".
             (file (and (string-match " \"?b/\\(.*?\\)\"?\\'" first) (match-string 1 first)))
             (text (concat "diff --git " part)))
        (if (and (not left) (<= (+ (length shown) (length text)) limit))
            (setq shown (concat shown text))
          (push (or file "?") left))))
    (cons (string-trim-right shown) (nreverse left))))

(defun kiai-autopilot-scrub (text)
  "TEXT without the path of this computer's home folder, for what kiAI posts.
Agents report paths of their worktrees, under the home folder.  On
MS-Windows the path may also be written with backslashes, doubled in
JSON, in any case, and as the profile folder."
  (let ((case-fold-search (eq system-type 'windows-nt))
        (text (or text "")))
    (dolist (home (delete-dups
                   (delq nil (list (directory-file-name (expand-file-name "~"))
                                   (and (eq system-type 'windows-nt) (getenv "USERPROFILE")
                                        (directory-file-name (expand-file-name (getenv "USERPROFILE"))))))))
      (setq text (replace-regexp-in-string
                  (if (eq system-type 'windows-nt)
                      (mapconcat #'regexp-quote (split-string home "/") "\\(?:/\\|\\\\\\\\?\\)")
                    (regexp-quote home))
                  "~" text t t)))
    text))

(defun kiai-autopilot--body-file (text)
  "TEXT in a file, for gh's --body-file, without the home folder."
  (let ((f (kiai-kernel--run-file "auto-body.md")))
    (kiai-kernel--write-file f (kiai-autopilot-scrub text))
    f))

(defun kiai-autopilot--from-verdict (text)
  "TEXT from the line of its verdict on, or all of TEXT if it has none.
What an agent said before its verdict (\"Let me run the tests\") is not
part of its answer."
  (let ((i (string-match "^.*\\(?:VERDICT\\|MERGE\\|REVIEW\\):" text)))
    (if i (substring text i) text)))

(defun kiai-autopilot-review-text (heading task &optional facts)
  "A review comment: HEADING, then the report of TASK and who wrote it.
FACTS, if given, is what kiAI saw itself (how the tests went); it goes
first."
  (format "### %s\n\n%s%s\n\n%s\n" heading (if facts (concat facts "\n\n") "")
          ;; The report is already short enough (`kiai-kernel-report-limit').
          (string-trim (kiai-autopilot--from-verdict (or (plist-get task :summary) "")))
          (kiai-t "By %s in kiAI (task %s)." (plist-get task :agent) (plist-get task :id))))

(defun kiai-autopilot-post-review (dir number text)
  "Post TEXT on pull request NUMBER as a review comment, running gh in DIR.
Return nil, or what went wrong."
  (let* ((file (kiai-autopilot--body-file text))
         (n (number-to-string number))
         (r (kiai-autopilot--gh-run dir "pr" "review" n "--comment" "--body-file" file)))
    (unless (kiai-kernel--ok r)
      ;; Where a review is refused, a comment still shows.
      (let ((c (kiai-autopilot--gh-run dir "pr" "comment" n "--body-file" file)))
        (unless (kiai-kernel--ok c)
          (string-trim (concat (kiai-kernel--err r) "\n" (kiai-kernel--err c))))))))

(defun kiai-autopilot--post (run task heading)
  "Post the report of TASK on RUN's pull request, under HEADING.
Without a pull request this does nothing; a failure is logged, and
the run goes on."
  (when (and (eq (plist-get run :github) t)
             (let ((n (plist-get run :pr_number))) (and (integerp n) (> n 0))))
    (let ((err (condition-case e
                   (kiai-autopilot-post-review (plist-get run :worktree) (plist-get run :pr_number)
                                               (kiai-autopilot-review-text heading task))
                 (error (error-message-string e)))))
      (kiai-autopilot--log run (if err (kiai-t "Could not post the review: %s" err)
                                 (kiai-t "Posted on %s: %s" (plist-get run :pr) heading))))))

(defun kiai-autopilot--check-heading (verdict)
  "The heading of a posted check with VERDICT, \"pass\" or \"fail\"."
  (if (equal verdict "pass") (kiai-t "Check: passed") (kiai-t "Check: found problems")))

(defun kiai-autopilot--open-issue (run title body)
  "Open an issue for RUN, with TITLE and BODY; return #N or a memory id."
  (if (eq (plist-get run :github) t)
      (let ((out (kiai-autopilot--gh-out kiai-kernel-root "issue" "create" "--title" title
                                    "--body-file" (kiai-autopilot--body-file body))))
        (if (string-match "/issues/\\([0-9]+\\)" out)
            (concat "#" (match-string 1 out))
          (error "The GitHub CLI said: %s" out)))
    (plist-get (kiai-kernel-memory-add
                (list :kind "issue" :title title :body body
                      :author (format "kiAI autopilot (%s)" (plist-get run :id))))
               :id)))

(defun kiai-autopilot--refs (run)
  "The lines that close RUN's GitHub issues, or name its memory issue."
  (let ((c (kiai-autopilot--closing run)))
    (if (string-empty-p c) (format "Refs %s" (plist-get run :issue)) c)))

(defun kiai-autopilot--closing (run)
  "The lines that close RUN's GitHub issues."
  (mapconcat (lambda (ref) (format "Closes %s" ref))
             (seq-filter (lambda (ref) (string-prefix-p "#" ref))
                         (cons (plist-get run :issue) (append (plist-get run :issues) nil)))
             "\n"))

;;;; The steps

(defun kiai-autopilot-start (goal &rest opts)
  "Start a run for GOAL; OPTS has :agent, :rounds and :merge.  Return the run.
With :issue, the issue GOAL comes from (#N, or a memory id), the run
opens none of its own; with :queued, it waits for room among the runs
\(:auto (:parallel N)); :batch names the batch it is part of."
  (when (string-blank-p (or goal "")) (error "Say what to do"))
  (let* ((s (kiai-autopilot-settings))
         (n (1+ (apply #'max 0 (mapcar (lambda (r) (string-to-number (substring (plist-get r :id) 1)))
                                       kiai-autopilot--runs))))
         (title (kiai-kernel--head (string-trim (car (split-string (string-trim goal) "\n"))) 72))
         (type (kiai-autopilot-type goal (plist-get opts :labels)))
         (agent (kiai-kernel--str opts :agent))
         (merge (let ((m (kiai-kernel--str opts :merge))) (if (string-empty-p m) (plist-get s :merge) m)))
         (run (list :id (format "a%d" n) :goal (string-trim goal) :title title :type type
                    :subject (kiai-autopilot-subject type goal)
                    :status "running" :step "issue" :round 0 :fixes 0
                    :rounds (let ((r (plist-get opts :rounds))) (if (natnump r) r (plist-get s :rounds)))
                    :merge merge :agent agent :github (if (kiai-autopilot--github-p) t :false)
                    :issue "" :issues [] :task "" :checks [] :judge ""
                    :base "" :branch "" :worktree "" :pr "" :pr_number 0 :commit "" :body "" :shipped ""
                    :found_by "" :sent_back "" :disputed :false
                    :behind 0 :caught_up :false :remix "" :remix_round 0 :pair :false :pair_verdicts (vector "" "") :pair_checks (vector "" "") :picker ""
                    :judged "" :tested "" :resolver "" :follow_up ""
                    :batch (kiai-kernel--str opts :batch)
                    :log [] :created (kiai-kernel--now))))
    (let ((issue (kiai-kernel--str opts :issue)))
      (unless (string-empty-p issue)
        (plist-put run :issue issue)
        (plist-put run :step "implement")))
    (unless (member merge '("ai" "human")) (error "Merge is \"ai\" or \"human\", not %s" merge))
    (unless (or (string-empty-p agent) (kiai-kernel--agent-spec agent)) (error "No agent %s" agent))
    (setq kiai-autopilot--runs (append kiai-autopilot--runs (list run)))
    (if (plist-get opts :queued)
        (progn (plist-put run :status "queued")
               (kiai-autopilot--log run (kiai-t "Waiting for its turn: %s" title)))
      (kiai-autopilot--log run (kiai-t "Started: %s" title))
      (run-at-time 0 nil #'kiai-autopilot--advance (plist-get run :id)))
    run))

;;;; The open issues, one run each

(defun kiai-autopilot-open-issues ()
  "The open issues of the project, oldest first.
GitHub's, or without GitHub the project memory's.  Each is a plist:
:ref (#N or a memory id), :title, :body and :labels (strings)."
  (if (kiai-autopilot--github-p)
      (let ((l (append (kiai-json-read
                        (kiai-autopilot--gh-out kiai-kernel-root "issue" "list" "--state" "open" "--limit" "200"
                                                "--json" "number,title,body,labels"))
                       nil)))
        (mapcar (lambda (i) (list :ref (format "#%d" (plist-get i :number)) :number (plist-get i :number)
                                  :title (kiai-kernel--str i :title) :body (kiai-kernel--str i :body)
                                  :labels (mapcar (lambda (x) (kiai-kernel--str x :name)) (append (plist-get i :labels) nil))))
                (sort l (lambda (a b) (< (plist-get a :number) (plist-get b :number))))))
    (mapcar (lambda (r) (list :ref (plist-get r :id) :title (kiai-kernel--str r :title)
                              :body (kiai-kernel--str r :body)
                              :labels (kiai-kernel--strings (plist-get r :tags))))
            (sort (seq-filter (lambda (r) (kiai-kernel--issue-open-p (kiai-kernel--str r :status)))
                              (kiai-kernel-memory-list "issue"))
                  ;; Oldest first; those of one second by their number.
                  (lambda (a b)
                    (let ((ca (plist-get a :created)) (cb (plist-get b :created)))
                      (if (equal ca cb)
                          (< (string-to-number (substring (plist-get a :id) 1))
                             (string-to-number (substring (plist-get b :id) 1)))
                        (string< ca cb))))))))

(defun kiai-autopilot-file-issue (title body)
  "File an issue with TITLE and BODY where `kiai-autopilot-open-issues' reads.
On GitHub when the project uses it, else in the project memory.  Return
a plist: :ref (#N or a memory id), :title, :where (\"github\" or
\"memory\") and :url (empty in the memory)."
  (if (kiai-autopilot--github-p)
      (let ((out (kiai-autopilot--gh-out kiai-kernel-root "issue" "create" "--title" title
                                         "--body-file" (kiai-autopilot--body-file body))))
        (if (string-match "\\(https?://[^ \n]*/issues/\\([0-9]+\\)\\)" out)
            (list :ref (concat "#" (match-string 2 out)) :title title :where "github" :url (match-string 1 out))
          (error "The GitHub CLI said: %s" out)))
    (list :ref (plist-get (kiai-kernel-memory-add (list :kind "issue" :title title :body body :author "human")) :id)
          :title title :where "memory" :url "")))

(defun kiai-autopilot-issue-list ()
  "The open issues, each with why the autopilot leaves it out, if it does.
A vector of plists: :ref, :title, :labels and :left_out (a phrase to
put after \"it\", or empty for an issue `kiai auto' takes on)."
  (vconcat
   (mapcar (lambda (i)
             (list :ref (plist-get i :ref) :title (plist-get i :title)
                   :labels (vconcat (plist-get i :labels))
                   :left_out (or (kiai-autopilot--left-out i) "")))
           (kiai-autopilot-open-issues))))

(defun kiai-autopilot--left-out (issue &optional named)
  "Why the autopilot leaves ISSUE out, or nil if it is one to take on.
ISSUE is one of `kiai-autopilot-open-issues'.  The reason is a phrase
to put after the reference of the issue; `kiai-autopilot-issues-to-take'
says which issues are left out.

With NAMED, a person named the issue: one whose last run was stopped
is then taken on again, in a new run.  One whose last run waits for a
person is not, until that run is stopped: it still holds its work."
  (let* ((run (car (last (seq-filter (lambda (r) (equal (plist-get r :issue) (plist-get issue :ref)))
                                     kiai-autopilot--runs))))
         (skip (mapcar #'downcase (plist-get (kiai-autopilot-settings) :skip-labels)))
         (label (seq-find (lambda (l) (member (downcase l) skip)) (plist-get issue :labels))))
    (cond ((and run named (equal (plist-get run :status) "stopped")) nil)
          ((and run named (equal (plist-get run :status) "needs_you"))
           (format "waits for you in the run %s: stop that run (`kiai auto stop %s`), then name the issue again"
                   (plist-get run :id) (plist-get run :id)))
          (run (format "was taken on by the run %s already (%s)" (plist-get run :id) (plist-get run :status)))
          (label (format "has the label %s, which the autopilot leaves out (:skip-labels)" label))
          ((string-match-p (regexp-opt (list kiai-autopilot-check-mark "<!-- kiai:journal -->"))
                           (plist-get issue :body))
           "is a record kiAI keeps (what a check found, or the journal), not work to take on"))))

(defun kiai-autopilot-issues-to-take (issues)
  "The ISSUES, as `kiai-autopilot-open-issues' gives them, to take on.
Left out: issues with a label in :skip-labels; issues that record what
a check of a run found, or kiAI's journal; issues a run has already
taken on, whatever became of it (a person looks at those)."
  (seq-remove #'kiai-autopilot--left-out issues))

(defun kiai-autopilot--issues-named (refs issues)
  "The ISSUES that REFS name, in the order of REFS, each of them once.
ISSUES are the open ones, as `kiai-autopilot-open-issues' gives them.
A reference to none of them, or to one the autopilot leaves out, is an
error that names it and says why.  An issue whose last run was stopped
is not left out here: naming it starts a new run for it."
  (mapcar (lambda (ref)
            (let* ((issue (or (seq-find (lambda (i) (equal (plist-get i :ref) ref)) issues)
                              (error "%s is not an open issue" ref)))
                   (why (kiai-autopilot--left-out issue t)))
              (when why (error "%s %s" ref why))
              issue))
          (seq-uniq refs)))

(defun kiai-autopilot-start-issues (&rest opts)
  "Start a run for each open issue to take on; return them, as a vector.
They run :parallel at a time, oldest issue first, as one batch.  OPTS
are passed to each run, as to `kiai-autopilot-start'.

With :only in OPTS, a list of references (#N, or ids of the project
memory), the runs are for exactly those issues, in that order.  Each
must be an open issue to take on: one that is not is an error that
names it, and then no run is started."
  (let* ((open (kiai-autopilot-open-issues))
         (todo (if (plist-member opts :only)
                   (kiai-autopilot--issues-named (plist-get opts :only) open)
                 (kiai-autopilot-issues-to-take open)))
         (opts (cl-loop for (k v) on opts by #'cddr unless (eq k :only) nconc (list k v)))
         (batch (format "b%d" (1+ (length (delete-dups (delete "" (mapcar (lambda (r) (kiai-kernel--str r :batch))
                                                                           kiai-autopilot--runs)))))))
         (runs (mapcar (lambda (i)
                         (apply #'kiai-autopilot-start
                                (let ((body (string-trim (plist-get i :body))))
                                  (if (string-empty-p body) (plist-get i :title)
                                    (format "%s\n\n%s" (plist-get i :title) (kiai-kernel--head body 6000))))
                                :issue (plist-get i :ref) :labels (plist-get i :labels)
                                :queued t :batch batch opts))
                       todo)))
    (kiai-autopilot--start-queued)
    (vconcat runs)))

(defun kiai-autopilot--start-queued ()
  "Start the runs that wait for their turn, while there is room.
Then, when every run of a batch has ended, say so to
`kiai-autopilot-batch-ended-functions'."
  (let ((room (- (plist-get (kiai-autopilot-settings) :parallel)
                 (cl-count "running" kiai-autopilot--runs :key (lambda (r) (plist-get r :status)) :test #'equal))))
    (dolist (r kiai-autopilot--runs)
      (when (and (> room 0) (equal (plist-get r :status) "queued"))
        (cl-decf room)
        (plist-put r :status "running")
        (kiai-autopilot--log r (kiai-t "Started: %s" (plist-get r :title)))
        (run-at-time 0 nil #'kiai-autopilot--advance (plist-get r :id)))))
  (dolist (b (delete-dups (delete "" (mapcar (lambda (r) (kiai-kernel--str r :batch)) kiai-autopilot--runs))))
    (let ((runs (seq-filter (lambda (r) (equal (kiai-kernel--str r :batch) b)) kiai-autopilot--runs)))
      (unless (or (cl-some (lambda (r) (member (plist-get r :status) '("running" "queued"))) runs)
                  (cl-some (lambda (r) (eq (plist-get r :batch_ended) t)) runs))
        (dolist (r runs) (plist-put r :batch_ended t))
        (kiai-autopilot--changed (car runs))
        (run-at-time 0 nil (lambda () (run-hook-with-args 'kiai-autopilot-batch-ended-functions b)))))))

(defun kiai-autopilot-stop (id)
  "Stop the run ID and the task it is waiting for.
A run that is done stays as it is."
  (let ((run (or (kiai-autopilot--run id) (error "No run %s" id))))
    (unless (equal (plist-get run :status) "done")
      (dolist (tid (append (list (plist-get run :task) (plist-get run :judge) (plist-get run :remix)
                                 (plist-get run :picker) (plist-get run :resolver))
                           (plist-get run :checks) nil))
        (let ((tk (and (stringp tid) (not (string-empty-p tid)) (kiai-kernel--task tid))))
          (when (and tk (member (plist-get tk :status) kiai-team--busy))
            (ignore-errors (kiai-kernel-cancel tid)))))
      (plist-put run :status "stopped")
      (kiai-autopilot--log run (kiai-t "Stopped by a person"))
      (kiai-autopilot--start-queued))))

(defun kiai-autopilot--wait-for-you (run text)
  "Make RUN wait for a person, and say TEXT."
  (plist-put run :status "needs_you")
  (kiai-autopilot--log run text)
  (kiai-kernel--notice "warn" (format "%s %s: %s" (kiai-t "Autopilot") (plist-get run :id) text))
  (kiai-autopilot--start-queued))

(defun kiai-autopilot--finish (run text)
  "End RUN well: say TEXT."
  (plist-put run :status "done")
  (plist-put run :step "done")
  (kiai-autopilot--log run text)
  (kiai-kernel--notice "info" (format "%s %s: %s" (kiai-t "Autopilot") (plist-get run :id) text))
  (kiai-autopilot--start-queued))

(defun kiai-autopilot--advance (id)
  "Take the next step of the run ID."
  (let ((run (kiai-autopilot--run id)))
    (when (and run (equal (plist-get run :status) "running"))
      (condition-case err
          (pcase (plist-get run :step)
            ("issue" (kiai-autopilot--step-issue run))
            ("implement" (kiai-autopilot--step-implement run))
            ("ship" (kiai-autopilot--step-ship run))
            ("judge" (kiai-autopilot--step-judge run))
            ("merge" (kiai-autopilot--step-merge run)))
        (error (kiai-autopilot--wait-for-you run (kiai-t "Stopped: %s" (error-message-string err))))))))

(defconst kiai-autopilot-keep-text
  "Change only what the issue asks for: what the code gives for an input the issue does not name must stay as it was. If you change such a result on purpose, say which and why in your report."
  "What an implementer is told about results the issue does not ask to change.
Work that passes every test still changes such results (issue #110):
on 7 real issues, checks sent work back for them 6 times in 6 runs,
and missed as many.")

(defun kiai-autopilot--step-issue (run)
  "Open the issue of RUN."
  (let ((ref (kiai-autopilot--open-issue
              run (plist-get run :title)
              (format "%s\n\n%s" (plist-get run :goal)
                      (kiai-t "Opened by the kiAI autopilot (run %s)." (plist-get run :id))))))
    (plist-put run :issue ref)
    (plist-put run :step "implement")
    (kiai-autopilot--log run (kiai-t "Opened issue %s" ref))
    (kiai-autopilot--advance (plist-get run :id))))

(defun kiai-autopilot--lessons (run)
  "The lessons the implementer of RUN is given, as a part of its prompt.
They are those of `kiai-lesson-text' for the goal of RUN, or \"\" when
there is none.  Lessons never stop a run."
  (let ((text (condition-case err (kiai-lesson-text (plist-get run :goal))
                (error (message "kiai: lesson: %s" (error-message-string err))
                       nil))))
    (if text (concat text "\n\n") "")))

(defun kiai-autopilot--step-implement (run)
  "Give the work of RUN to an agent."
  (let* ((forced (plist-get run :agent))
         (pick (if (string-empty-p forced) (kiai-autopilot-pick "implement")
                 (cons forced (format "%s (%s)" forced (kiai-t "chosen by a person")))))
         (test (kiai-kernel--str kiai-kernel--config :test)))
    (if (null pick)
        (kiai-autopilot--wait-for-you run (kiai-t "No agent can work now"))
      (let ((tk (kiai-kernel-create-task
                 :title (plist-get run :title) :role "implementer" :agent (car pick)
                 :group (plist-get run :id)
                 :prompt (format "%s\n\n%sThis is issue %s. Make the change in small, tested steps: add or update tests, and run them%s before you finish. %s Do not commit or push: kiAI makes the commit and the pull request."
                                 (plist-get run :goal) (kiai-autopilot--lessons run) (plist-get run :issue)
                                 (if (string-empty-p test) ""
                                   ;; An agent whose commands run in a login shell
                                   ;; may find another program of that name.
                                   (let ((program (kiai-autopilot--tests-program)))
                                     (if program (format " (`%s`; kiAI runs them with `%s`)" test program)
                                       (format " (`%s`)" test))))
                                 kiai-autopilot-keep-text))))
        (plist-put run :task (plist-get tk :id))
        (plist-put run :step "work")
        (kiai-autopilot--log run (kiai-t "Implementing: %s" (cdr pick)))))))

(defun kiai-autopilot--owns-task-p (id)
  "Non-nil if a running autopilot run waits on the work of task ID.
The run records what checks of that work find (see
`kiai-team-own-check-functions')."
  (cl-some (lambda (r) (and (equal (plist-get r :status) "running")
                            (or (equal (plist-get r :task) id) (equal (plist-get r :remix) id))))
           kiai-autopilot--runs))

(add-hook 'kiai-team-own-check-functions #'kiai-autopilot--owns-task-p)

(defun kiai-autopilot-task-ended (id)
  "Move on the run that waited for task ID, if any."
  (let ((run (cl-find-if
              (lambda (r)
                (and (equal (plist-get r :status) "running")
                     (or (equal (plist-get r :task) id) (equal (plist-get r :judge) id)
                         (equal (plist-get r :remix) id) (equal (plist-get r :picker) id)
                         (equal (plist-get r :resolver) id)
                         (seq-contains-p (plist-get r :checks) id))))
              kiai-autopilot--runs)))
    (when run
      (condition-case err
          (let ((pair (eq (plist-get run :pair) t)))
            (cond ((and pair (kiai-autopilot--track run id)) (kiai-autopilot--pair-work-ended run id))
                  ((equal (plist-get run :task) id) (kiai-autopilot--work-ended run))
                  ((equal (plist-get run :judge) id) (kiai-autopilot--judge-ended run))
                  ((equal (plist-get run :picker) id) (kiai-autopilot--pick-ended run))
                  ((equal (plist-get run :resolver) id) (kiai-autopilot--resolve-ended run))
                  ;; The attempt that was not kept, or its check, which it stopped.
                  ((not (seq-contains-p (plist-get run :checks) id)) nil)
                  (pair (kiai-autopilot--pair-check-ended run id))
                  ((equal (plist-get (kiai-kernel--task id) :parent) (plist-get run :task))
                   (kiai-autopilot--check-ended run id))))
        (error (kiai-autopilot--wait-for-you run (kiai-t "Stopped: %s" (error-message-string err))))))))

(defun kiai-autopilot--live-p (run id)
  "Non-nil if task ID is work RUN still goes on with.
While two attempts race, both are; once one is kept, only it is."
  (or (equal (plist-get run :task) id)
      (and (eq (plist-get run :pair) t) (equal (plist-get run :remix) id))))

(defun kiai-autopilot--work-ended (run)
  "The implementer of RUN ended its turn: test its work, then have it checked."
  (let* ((tk (kiai-kernel--task (plist-get run :task)))
         (head (and tk (file-directory-p (plist-get tk :worktree))
                    (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD")))
         (last (kiai-autopilot--last-check run (plist-get run :task))))
    (cond
     ((not (equal (plist-get tk :status) "done"))
      (kiai-autopilot--wait-for-you run (kiai-t "The implementer stopped (%s)" (plist-get tk :status))))
     ((= 0 (kiai-kernel--num (plist-get tk :diffstat) :files))
      (kiai-autopilot--wait-for-you run (kiai-t "The implementer changed nothing")))
     ((and last (equal (plist-get last :base) head))
      (if (eq (plist-get run :disputed) t)
          (kiai-autopilot--wait-for-you run (kiai-t "The fix changed nothing"))
        (kiai-autopilot--dispute run tk)))
     (t (kiai-autopilot--screen run tk)))))

(defun kiai-autopilot--last-check (run task)
  "The last check of RUN that looked at the work of TASK, or nil."
  (seq-find (lambda (c) (equal (plist-get c :parent) task))
            (reverse (delq nil (mapcar #'kiai-kernel--task (plist-get run :checks))))))

(defun kiai-autopilot--caught-up (run)
  "What RUN's work passed before it caught up with its base, or nil.
A plist: :head, the commit that passed; :ref, what was merged into it;
:check and :checker, the check that passed it; :files, the conflicts;
:resolved_by, the agent that resolved them."
  (let ((c (plist-get run :caught_up))) (and (consp c) c)))

(defun kiai-autopilot--merge-note (tk up)
  "The request to check a merge, after the work of TK caught up (UP)."
  (format "This work passed the check of task %s, by %s. Since then, other work reached %s, and kiAI merged it into this work%s. Check that merge, not the whole work again: run the tests, and read what changed since that check (`git diff %s`). Both this work and what came from %s should still do what they did."
          (plist-get up :check) (plist-get up :checker) (plist-get up :ref)
          (if (string-empty-p (plist-get up :files)) ""
            (format "; %s resolved the conflicts in %s"
                    (let ((by (plist-get up :resolved_by)))
                      (if (and (stringp by) (not (string-empty-p by))) by (plist-get tk :agent)))
                    (plist-get up :files)))
          (plist-get up :head) (plist-get up :ref)))

;;;; The tests, which kiAI runs itself

(defun kiai-autopilot-run-tests (dir callback)
  "Run the project's `:test' command in DIR; call CALLBACK with how it went.
CALLBACK gets the exit code, the output and the seconds it took."
  (let ((t0 (float-time))
        (buf (generate-new-buffer " *kiai-test*"))
        (default-directory (file-name-as-directory dir)))
    (make-process
     :name "kiai-test" :buffer buf :noquery t :connection-type 'pipe
     :command (kiai-shell-args (kiai-kernel--str kiai-kernel--config :test) t)
     :sentinel (lambda (p _e)
                 (unless (process-live-p p)
                   (let ((out (with-current-buffer buf (buffer-string))))
                     (kill-buffer buf)
                     (funcall callback (process-exit-status p) out (- (float-time) t0))))))))

(defun kiai-autopilot-tests-text (test code out secs)
  "How the tests TEST went, for a person: exit CODE, output OUT, SECS seconds."
  (if (eq code 0)
      (kiai-t "Tests run by kiAI (`%s`): passed in %.1f s." test secs)
    (concat (kiai-t "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s." test code secs)
            "\n\n```\n" (kiai-kernel--tail (string-trim out) 1500) "\n```")))

(defun kiai-autopilot--tests-program ()
  "The program of the `:test' command as kiAI's own run of it finds it.
Nil when the command does not begin with the plain name of a program,
or when that program is not in a folder of the PATH the kernel started
with (`kiai-start-path-first').  An agent's own shell may find another
one: a login shell leaves out a virtual environment, and the python3 it
finds instead may lack what the tests need."
  (let ((word (car (split-string (kiai-kernel--str kiai-kernel--config :test)))))
    (and word (not (string-match-p "[/=\\$`'\"]" word))
         ;; On MS-Windows the file has a suffix the command leaves out.
         (cl-loop for d in (kiai-start-path-first)
                  thereis (cl-loop for suffix in (if (member "" exec-suffixes) exec-suffixes
                                                   (append exec-suffixes '("")))
                                   for f = (expand-file-name (concat word suffix) d)
                                   when (and (file-executable-p f) (not (file-directory-p f)))
                                   return f)))))

(defun kiai-autopilot--tests-note ()
  "What a check is told when kiAI's run of the tests passed."
  (let ((program (kiai-autopilot--tests-program)))
    (concat
     (format "kiAI ran the project's tests (`%s`) on this work: they pass. You need not run them again; read the changes, and run anything else you need."
             (kiai-kernel--str kiai-kernel--config :test))
     (if program
         (format " kiAI ran them with `%s`: use that one if the `%s` your shell finds lacks what you need."
                 ;; The name as the command gives it: on MS-Windows the file has a suffix.
                 program (car (split-string (kiai-kernel--str kiai-kernel--config :test))))
       ""))))

(defun kiai-autopilot--screen (run tk &optional joined)
  "Run the project's tests on the work of TK, then have it checked.
Work whose tests fail goes back to its implementer without spending a
check on it; the check of work whose tests pass is told so.  Without a
test command the work is checked at once.  JOINED: the work passed its
check, and other work was merged into it without a conflict; if the
tests pass, it goes on with no new check."
  (let ((wt (plist-get tk :worktree))
        (id (plist-get tk :id))
        (rid (plist-get run :id)))
    (if (or (string-empty-p (kiai-kernel--str kiai-kernel--config :test)) (not (file-directory-p wt)))
        (kiai-autopilot--check run tk)
      (let ((head (kiai-kernel-git-rev wt "HEAD")))
        (unless (eq (plist-get run :pair) t) (plist-put run :step "testing"))
        (kiai-autopilot--log run (kiai-t "Running the tests on the work of %s" id))
        (kiai-autopilot-run-tests
         wt (lambda (code out _secs)
              (let ((run (kiai-autopilot--run rid))
                    (tk (kiai-kernel--task id)))
                ;; The run may have moved on, or stopped, meanwhile.
                (when (and run tk (equal (plist-get run :status) "running")
                           (kiai-autopilot--live-p run id)
                           (equal (kiai-kernel-git-rev wt "HEAD") head))
                  (condition-case err
                      (if (eq code 0)
                          (progn
                            (plist-put run :tested head)
                            (kiai-autopilot--log run (kiai-t "The tests passed (%s)" id))
                            (if joined
                                (kiai-autopilot--gate run)
                              (kiai-autopilot--check run tk (kiai-autopilot--tests-note))))
                        (kiai-autopilot--tests-failed run tk code out))
                    (error (kiai-autopilot--wait-for-you
                            run (kiai-t "Stopped: %s" (error-message-string err)))))))))))))

(defun kiai-autopilot--tests-failed (run tk code out)
  "kiAI's run of the tests on the work of TK failed with CODE and OUT."
  (let ((from (list :id "" :role "tests" :agent "kiAI" :parent (plist-get tk :id)
                    :summary (format "kiAI ran the project's tests (`%s`) on this work, and they fail (exit %d):\n\n```\n%s\n```"
                                     (kiai-kernel--str kiai-kernel--config :test) code
                                     (kiai-kernel--tail (string-trim out) 1500)))))
    (if (eq (plist-get run :pair) t)
        (progn
          (kiai-autopilot--log run (kiai-t "The tests failed (%s)" (plist-get tk :id)))
          (kiai-autopilot--attempt-failed run (kiai-autopilot--track run (plist-get tk :id)) from))
      (kiai-autopilot--rework run from (kiai-t "The tests failed")))))

;;;; The check, and the judge beside it

(defun kiai-autopilot--sent-back-note (run)
  "What a check of RUN's work is told of the problems it was sent back for.
Nil before the work was sent back by a check or a judge, or with
:follow-ups :false.  A check after a fix fails the work only for those
problems, a failing test, or a crash, loss of data or security hole:
any other wrong result becomes a follow-up, so each round finds less."
  (let ((sent (string-trim (or (plist-get run :sent_back) ""))))
    (unless (or (string-empty-p sent) (not (kiai-team-follow-ups-p)))
      (format "This work was sent back before, for the problems below, and fixed since. A check after a fix should find less, not more: FAIL only if one of these problems is still there, a test fails, or the work crashes, loses data or opens a security hole. Any other wrong result you find, however real, goes after `FOLLOW-UP:`: kiAI opens it as an issue for later, and the work is merged.\n\nThe problems sent back:\n\n%s"
              sent))))

(defun kiai-autopilot--check (run tk &optional note)
  "Have the work of TK, the implementer of RUN, checked, and judged meanwhile.
NOTE, if given, ends the request to a verifier that can run commands
\(what kiAI ran, and with which program).  After the work
caught up with its base, the check is of that merge, by the agent
whose check passed the work when it can run, and the judgment the work
had stands.  The judge starts with the check only with :merge \"ai\",
and not while two attempts race: then it judges the one that is kept."
  (let* ((up (kiai-autopilot--caught-up run))
         (pick (kiai-autopilot-pick "check" (plist-get tk :agent)
                                    (and up (not (string-empty-p (plist-get up :checker)))
                                         (plist-get up :checker))))
         (parts (delq nil (list (and up (kiai-autopilot--merge-note tk up))
                                (kiai-autopilot--sent-back-note run))))
         (tools-note note)
         (note (and parts (string-join parts "\n\n"))))
    ;; Once: a later check, after a fix, looks at the whole work again.
    (plist-put run :caught_up :false)
    (if (null pick)
        (kiai-autopilot--wait-for-you run (kiai-t "No agent can check the work now"))
      ;; The check is given the issue, not the implementer's prompt: a
      ;; remix's prompt lists what an earlier check found, and a check
      ;; told of problems looks for them even where there are none.
      (let ((ck (kiai-team-verify (plist-get tk :id) (car pick) note (plist-get run :goal)
                                  (equal (plist-get run :tested)
                                         (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD"))
                                  tools-note)))
        (kiai-autopilot--push run :checks (plist-get ck :id))
        (plist-put run :step "check")
        (kiai-autopilot--log run (kiai-t "Checking: %s" (cdr pick)))
        (when (and (equal (plist-get run :merge) "ai")
                   (not (eq (plist-get run :pair) t))
                   (not (equal (plist-get run :judged) "yes"))
                   (string-empty-p (plist-get run :judge)))
          (kiai-autopilot--start-judge run))))))

(defun kiai-autopilot--dispute (run tk)
  "Ask again about the problems that TK, RUN's implementer, did not fix.
TK answered them without changing anything, and may be right: the
check or judge that found them looks again, with that answer.  This
happens once in a run; the next time, a person decides."
  (let* ((issues (plist-get run :issues))
         (ref (if (> (length issues) 0) (aref issues (1- (length issues))) (plist-get run :issue)))
         (note (format "The implementer answered the problems found in %s without changing anything:\n\n%s\n\nLook at the code again. If the answer is right, the work passes."
                       ref (kiai-kernel--head (string-trim (plist-get tk :summary)) 3000))))
    (plist-put run :disputed t)
    (kiai-autopilot--log run (kiai-t "The fix changed nothing; asking again, with the implementer's answer"))
    (if (equal (plist-get run :found_by) "judge")
        (kiai-autopilot--step-judge run note)
      (kiai-autopilot--check run tk note))))

(defun kiai-autopilot--check-ended (run id)
  "The check ID of RUN ended: ship the work, or send it back."
  (let* ((ck (kiai-kernel--task id))
         (verdict (and (equal (plist-get ck :status) "done") (kiai-team-verdict (plist-get ck :summary)))))
    ;; Only a verdict is posted: anything else is no review.
    (when verdict (kiai-autopilot--post run ck (kiai-autopilot--check-heading verdict)))
    (pcase verdict
      ("pass"
       (kiai-autopilot--log run (kiai-t "The check passed (%s)" id))
       (kiai-autopilot--follow-ups run ck)
       (kiai-autopilot--gate run))
      ("fail" (kiai-autopilot--rework run ck (kiai-t "The check found problems") (kiai-autopilot--drop-judge run)))
      (_ (unless (kiai-autopilot--check-again run ck)
           (kiai-autopilot--drop-judge run)
           (kiai-autopilot--wait-for-you
            run (if (equal (plist-get ck :status) "done")
                    (kiai-t "The check %s gave no verdict" id)
                  (kiai-t "The check %s did not finish (%s)" id (plist-get ck :status)))))))))

(defun kiai-autopilot--check-again (run ck)
  "Have RUN's work checked again, when its check CK failed to run.
Twice in a run at most, and when an agent can check now.  An agent
that failed on its usage limit rests, so that another one checks; the
judge goes on.  Return non-nil if a new check began."
  (let ((n (or (plist-get run :rechecks) 0))
        (tk (kiai-kernel--task (plist-get run :task))))
    (when (and tk (equal (plist-get ck :status) "failed") (< n 2))
      (let ((until (kiai-autopilot--rest ck)))
        (when (kiai-autopilot-pick "check" (plist-get tk :agent))
          (plist-put run :rechecks (1+ n))
          (kiai-autopilot--log
           run (if until
                   (kiai-t "%s hit its usage limit and rests until %s; checking again"
                           (plist-get ck :agent) (format-time-string "%H:%M" until))
                 (kiai-t "The check %s did not finish (%s); checking again" (plist-get ck :id) (plist-get ck :status))))
          (kiai-autopilot--check run tk)
          t)))))

(defun kiai-autopilot--follow-ups (run ck)
  "Open one issue for the smaller points the check CK of RUN listed.
Once in a run; they do not hold up its merge, and `kiai auto' takes
them on later."
  (let ((items (and (kiai-team-follow-ups-p) (string-empty-p (kiai-kernel--str run :follow_up))
                    (kiai-team-follow-ups (plist-get ck :summary)))))
    (when items
      (condition-case err
          (let ((ref (kiai-autopilot--open-issue
                      run (kiai-t "Follow-ups from %s" (plist-get run :issue))
                      (kiai-team-follow-ups-body items (plist-get ck :id) (plist-get ck :agent)
                                                 (plist-get run :issue)))))
            (plist-put run :follow_up ref)
            (kiai-autopilot--log run (kiai-t "Smaller points, for later: %s" ref)))
        (error (kiai-autopilot--log run (kiai-t "Could not record the smaller points: %s" (error-message-string err))))))))

(defun kiai-autopilot--gate (run)
  "Ship RUN's work once its check passed and its judge said merge.
The two work side by side: while one has not answered, the run waits
for it.  A judge that says no sends the work back once the check is
done, with what the check found too."
  (let* ((ck (kiai-autopilot--last-check run (plist-get run :task)))
         (passed (and ck (equal (plist-get ck :status) "done")
                      (equal (kiai-team-verdict (plist-get ck :summary)) "pass")))
         (checking (and ck (member (plist-get ck :status) kiai-team--busy)))
         (jt (let ((j (plist-get run :judge))) (and (not (string-empty-p j)) (kiai-kernel--task j))))
         (judging (and jt (member (plist-get jt :status) kiai-team--busy)))
         (no (and jt (equal (plist-get jt :status) "done")
                  (equal (kiai-autopilot-decision (plist-get jt :summary)) "no"))))
    (cond
     ;; With :merge "human" there is no judge: the person is.
     ((and passed (or (equal (plist-get run :merge) "human") (equal (plist-get run :judged) "yes")))
      (plist-put run :step "ship")
      (kiai-autopilot--advance (plist-get run :id)))
     ((and no checking)
      (kiai-autopilot--log run (kiai-t "The judge said do not merge; waiting for the check")))
     (no
      (plist-put run :judge "")
      (kiai-autopilot--rework run jt (kiai-t "The judge said do not merge")))
     ((and passed judging)
      (plist-put run :step "judging")
      (kiai-autopilot--log run (kiai-t "The check passed; waiting for the judge")))
     (passed (kiai-autopilot--step-judge run))
     (checking nil)
     (t (kiai-autopilot--wait-for-you run (kiai-t "The work has no check that passed"))))))

(defun kiai-autopilot--drop-judge (run)
  "Stop RUN's judge: the work it judges goes back.
Return what it said against the work, if it said no, or nil."
  (let* ((j (plist-get run :judge))
         (jt (and (not (string-empty-p j)) (kiai-kernel--task j))))
    (plist-put run :judge "")
    (when jt
      (if (member (plist-get jt :status) kiai-team--busy)
          (progn (ignore-errors (kiai-kernel-cancel j)) nil)
        (when (and (equal (plist-get jt :status) "done")
                   (equal (kiai-autopilot-decision (plist-get jt :summary)) "no"))
          (format "The judge (task %s, %s) also said not to merge it:\n\n%s"
                  j (plist-get jt :agent)
                  (string-trim (kiai-autopilot--from-verdict (plist-get jt :summary)))))))))

(defun kiai-autopilot--count-fix (run)
  "Count a round of fixes in RUN's :fixes, of either attempt.
:round counts those of the work that goes on; when a remix's work is
kept, it is that work's own."
  (plist-put run :fixes (1+ (kiai-kernel--num run :fixes))))

(defun kiai-autopilot--rework (run from what &optional also)
  "Send RUN's work back with what task FROM found; WHAT says who found it.
FROM may stand for the tests kiAI ran (:role \"tests\"): a failing test
is not recorded as an issue.  ALSO, if given, is what else was found,
added to the report."
  (let ((round (1+ (plist-get run :round)))
        (report (concat (string-trim (plist-get from :summary)) (if also (concat "\n\n" also) ""))))
    (if (> round (plist-get run :rounds))
        (kiai-autopilot--wait-for-you run (kiai-t "%s, and %d rounds of fixes are used up" what (plist-get run :rounds)))
      (let ((ref (unless (equal (plist-get from :role) "tests")
                   (kiai-autopilot--record run from report round)))
            (rival (kiai-autopilot--remix-due-p run from round)))
        (plist-put run :found_by (plist-get from :role))
        ;; What a check or a judge sent back: the later checks are told.
        (unless (equal (plist-get from :role) "tests")
          (plist-put run :sent_back
                     (kiai-kernel--head
                      (string-trim (concat (or (plist-get run :sent_back) "") "\n\n" report))
                      4000)))
        (plist-put run :round round)
        (kiai-autopilot--count-fix run)
        ;; The work changes: what was judged no longer stands.
        (plist-put run :judged "")
        (plist-put run :judge "")
        (plist-put run :step "work")
        (kiai-autopilot--log run (if ref (kiai-t "%s, recorded as %s; fixing, round %d" what ref round)
                                   (kiai-t "%s; fixing, round %d" what round)))
        (when (and (null rival) (= round 1) (kiai-autopilot--remix-held-p run from))
          (kiai-autopilot--log run (kiai-t "No plan B: the last %d in this project were not kept (`kiai stats')"
                                           kiai-stats-plan-b-tries)))
        (when rival (kiai-autopilot--start-remix run from ref report rival))
        (kiai-kernel-send (plist-get run :task) (kiai-autopilot--fix-request from ref report))))))

(defun kiai-autopilot--record (run from report round)
  "Open an issue for REPORT, what task FROM found in RUN's work in ROUND.
Return its ref."
  (let ((ref (kiai-autopilot--open-issue
              run (kiai-t "Problems in %s, round %d" (plist-get run :issue) round)
              (format "%s\n\n%s\n\n%s" report
                      (kiai-t "Found by kiAI task %s (%s) for %s." (plist-get from :id)
                              (plist-get from :agent) (plist-get run :issue))
                      kiai-autopilot-check-mark))))
    (kiai-autopilot--push run :issues ref)
    ref))

(defun kiai-autopilot--fix-request (from ref report)
  "What an implementer is asked: to fix REPORT, what FROM found, recorded as REF."
  (if (equal (plist-get from :role) "tests")
      (format "%s\n\nFix the work so that the tests pass, and report what you changed." report)
    (format "%s (task %s, %s) found problems in your work, recorded as %s:\n\n%s\n\nFix them, run the tests again, and report what you changed."
            (plist-get from :role) (plist-get from :id) (plist-get from :agent) ref report)))

;;;; The remix: another agent fixes a copy of the work

(defun kiai-autopilot--remix-due-p (run from round)
  "The agent to remix RUN's work now that FROM found problems in ROUND, or nil.
Only once in a run, after a check or kiAI's tests, before the work is
shipped: then there is one branch to merge."
  (and (string-empty-p (plist-get run :remix))
       (member (plist-get from :role) '("verifier" "tests"))
       (string-empty-p (plist-get run :branch))
       (kiai-autopilot-rival (plist-get (kiai-kernel--task (plist-get run :task)) :agent) round)))

(defun kiai-autopilot--ready (&optional any)
  "The names of the agents that can run now.
Unless ANY, only those that :auto :agents allows."
  (let ((allowed (and (not any) (plist-get (kiai-autopilot-settings) :agents))))
    (delq nil (mapcar (lambda (a)
                        (and (plist-get a :available)
                             (string-empty-p (or (plist-get a :note) ""))
                             (not (kiai-autopilot--resting-p (plist-get a :name)))
                             (or (null allowed) (member (plist-get a :name) allowed))
                             (plist-get a :name)))
                      (append (kiai-kernel-agents-view kiai-kernel--config) nil)))))

(defun kiai-autopilot--room-p (name)
  "Non-nil if NAME, a model on this computer, can take background work.
One of its slots is kept for answers: judging, picking, resolving."
  (< (kiai-autopilot--busy name) (max 1 (1- (plist-get (kiai-local-settings) :slots)))))

(defun kiai-autopilot--least-busy (names)
  "The least busy of NAMES, or nil."
  (car (sort (copy-sequence names) (lambda (a b) (< (kiai-autopilot--busy a) (kiai-autopilot--busy b))))))

(defun kiai-autopilot-rival (avoid &optional round)
  "The agent to remix the work of AVOID in ROUND, or nil when none can now.
:remix names it, from round :remix-after (2).  With \"auto\": a model on
this computer from the first round, as it spends no tokens, when it can
take the work and AVOID is not one, unless the last plan Bs of this
project were not kept (`kiai-stats-plan-b-off-p'); an agent in the
cloud remixes only when :remix names it.  Never AVOID."
  (let* ((s (kiai-autopilot-settings))
         (set (plist-get s :remix))
         (late (>= (or round most-positive-fixnum) (plist-get s :remix-after)))
         (names (remove avoid (kiai-autopilot--ready (not (equal set "auto"))))))
    (cond
     ((equal set "off") nil)
     ((not (equal set "auto")) (and late (member set names) set))
     (t (and (not (kiai-stats-plan-b-off-p))
             (kiai-autopilot--local-rival avoid names))))))

(defun kiai-autopilot--local-rival (avoid names)
  "The model on this computer, of NAMES, that can remix the work of AVOID now.
Nil when AVOID is such a model itself, or none has room."
  (and (not (kiai-autopilot--local-p avoid))
       (kiai-autopilot--least-busy
        (seq-filter (lambda (n) (and (kiai-autopilot--local-p n) (kiai-autopilot--room-p n))) names))))

(defun kiai-autopilot--remix-held-p (run from)
  "Non-nil when only the record of this project keeps RUN from a plan B.
FROM found the problems.  See `kiai-stats-plan-b-off-p'."
  (let ((agent (plist-get (kiai-kernel--task (plist-get run :task)) :agent)))
    (and (string-empty-p (plist-get run :remix))
         (member (plist-get from :role) '("verifier" "tests"))
         (string-empty-p (plist-get run :branch))
         (equal (plist-get (kiai-autopilot-settings) :remix) "auto")
         (kiai-stats-plan-b-off-p)
         (kiai-autopilot--local-rival agent (remove agent (kiai-autopilot--ready))))))

(defun kiai-autopilot--start-remix (run from ref report agent)
  "Have AGENT fix a copy of RUN's work while the implementer fixes its own.
REPORT is what FROM found, recorded as REF if it was."
  (let* ((tk (kiai-kernel--task (plist-get run :task)))
         (test (kiai-kernel--str kiai-kernel--config :test))
         (rt (kiai-kernel-create-task
              :title (format "%s: %s" (kiai-t "Remix") (plist-get run :title))
              :role "implementer" :agent agent :group (plist-get run :id)
              ;; A copy of the work, measured against where it began.
              :from (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD") :base (plist-get tk :base)
              ;; It is given the lessons the implementer was given.
              :prompt (format "%s\n\n%sThis is a remix, for issue %s: this worktree holds the work of %s, and %s found problems in it%s:\n\n%s\n\nFirst see for yourself whether each problem is real: run the tests and read the code; if one is not, say so, with what shows it. Then fix the work in your own way: change or redo whatever you need. Add or update tests, and run them%s before you finish. Do not commit or push: kiAI makes the commit. %s is fixing its own copy at the same time; kiAI keeps the attempt that passes its check first, or, when both pass together, the better of the two."
                              (plist-get run :goal) (kiai-autopilot--lessons run) (plist-get run :issue) (plist-get tk :agent)
                              (if (equal (plist-get from :role) "tests") "kiAI's run of the tests"
                                (format "%s (task %s)" (plist-get from :role) (plist-get from :id)))
                              (if ref (format ", recorded as %s" ref) "")
                              report
                              (if (string-empty-p test) "" (format " (`%s`)" test))
                              (plist-get tk :agent)))))
    (plist-put run :remix (plist-get rt :id))
    (plist-put run :remix_round 0)
    (plist-put run :pair t)
    (plist-put run :pair_verdicts (vector "" ""))
    (plist-put run :pair_checks (vector "" ""))
    (kiai-autopilot--log run (kiai-t "Remix: %s fixes a copy of the work of %s at the same time (%s)"
                                     agent (plist-get tk :agent) (plist-get rt :id)))))

(defun kiai-autopilot--track (run id)
  "0 if ID is the work of RUN's implementer, 1 if it is the remix, or nil."
  (cond ((equal id (plist-get run :task)) 0)
        ((equal id (plist-get run :remix)) 1)))

(defun kiai-autopilot--pair-work-ended (run id)
  "Task ID, one of the two attempts of RUN, ended its turn: test and check it."
  (let* ((tk (kiai-kernel--task id))
         (i (kiai-autopilot--track run id))
         (last (kiai-autopilot--last-check run id))
         (head (and tk (file-directory-p (plist-get tk :worktree))
                    (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD"))))
    (cond
     ((not (equal (plist-get tk :status) "done"))
      (kiai-autopilot--drop run i (kiai-t "%s stopped (%s)" id (plist-get tk :status))))
     ((= 0 (kiai-kernel--num (plist-get tk :diffstat) :files))
      (kiai-autopilot--drop run i (kiai-t "%s changed nothing" id)))
     ;; The remix left the copy as the work it was sent back: a check of
     ;; it would find what the first one found.
     ((and (eql i 1) (null last) head (equal head (plist-get tk :from)))
      (kiai-autopilot--drop run i (kiai-t "%s changed nothing in the copy of the work" id)))
     ((and last (equal (plist-get last :base) head))
      ;; It answered the problems without changing anything, and may be
      ;; right: the check looks again, with its answer, once in a run.
      (if (eq (plist-get run :disputed) t)
          (kiai-autopilot--drop run i (kiai-t "The fix of %s changed nothing" id))
        (kiai-autopilot--dispute run tk)))
     (t (kiai-autopilot--screen run tk)))))

(defun kiai-autopilot--drop (run i why)
  "Leave attempt I of RUN out from now on, because of WHY."
  (aset (plist-get run :pair_verdicts) i "out")
  (kiai-autopilot--log run why)
  (kiai-autopilot--pair-decide run))

(defun kiai-autopilot--pair-check-ended (run id)
  "The check ID of one of RUN's two attempts ended."
  (let* ((ck (kiai-kernel--task id))
         (verdict (and (equal (plist-get ck :status) "done") (kiai-team-verdict (plist-get ck :summary))))
         (i (kiai-autopilot--track run (plist-get ck :parent))))
    (when i
      (when verdict (kiai-autopilot--post run ck (kiai-autopilot--check-heading verdict)))
      (aset (plist-get run :pair_checks) i id)
      (kiai-autopilot--log run (kiai-t "The check of %s: %s (%s)" (plist-get ck :parent)
                                       (or verdict (kiai-t "no verdict")) id))
      (pcase verdict
        ("pass" (aset (plist-get run :pair_verdicts) i "pass")
                (kiai-autopilot--pair-decide run))
        ("fail" (kiai-autopilot--attempt-failed run i ck))
        (_ (kiai-autopilot--rest ck)
           (aset (plist-get run :pair_verdicts) i "out")
           (kiai-autopilot--pair-decide run))))))

(defun kiai-autopilot--attempt-failed (run i from)
  "Attempt I of RUN failed what FROM found: send it back on its own.
Each attempt has :rounds rounds of fixes; one that has used them up is
left out, and the other goes on alone.  When the other attempt has
passed its check already, this one is left out at once: kiAI waited
only to see whether it passed too."
  (let* ((key (if (= i 0) :round :remix_round))
         (round (1+ (or (plist-get run key) 0)))
         (id (if (= i 0) (plist-get run :task) (plist-get run :remix)))
         (v (plist-get run :pair_verdicts)))
    (cond
     ((equal (aref v (- 1 i)) "pass")
      (kiai-autopilot--drop run i (kiai-t "%s did not pass, and the other attempt did" id)))
     ((> round (plist-get run :rounds))
      (kiai-autopilot--drop run i (kiai-t "%s used up its %d rounds of fixes" id (plist-get run :rounds))))
     (t
      (let* ((report (string-trim (plist-get from :summary)))
             (ref (unless (equal (plist-get from :role) "tests")
                    (kiai-autopilot--record run from report round))))
        (plist-put run key round)
        (kiai-autopilot--count-fix run)
        (plist-put run :found_by (plist-get from :role))
        (aset v i "")
        (kiai-autopilot--log run (if ref (kiai-t "Problems in the work of %s, recorded as %s; fixing, round %d" id ref round)
                                   (kiai-t "The tests of %s failed; fixing, round %d" id round)))
        (kiai-kernel-send id (kiai-autopilot--fix-request from ref report)))))))

(defun kiai-autopilot--checking-p (run i)
  "Non-nil if a check of attempt I of RUN is at work now."
  (let ((id (if (= i 0) (plist-get run :task) (plist-get run :remix))))
    (cl-some (lambda (c) (let ((ck (kiai-kernel--task c)))
                           (and ck (equal (plist-get ck :parent) id)
                                (member (plist-get ck :status) kiai-team--busy))))
             (plist-get run :checks))))

(defun kiai-autopilot--pair-decide (run)
  "Keep the attempt of RUN that passed its check first.
When the other is being checked at that moment, wait for its check: if
both pass, an agent picks the better.  When neither can go on, a person
decides."
  (let* ((v (plist-get run :pair_verdicts))
         (passed (cl-loop for x across v for i from 0 when (equal x "pass") collect i)))
    (pcase (length passed)
      (2 (kiai-autopilot--step-pick run))
      (1 (let* ((i (car passed)) (o (- 1 i)))
           (cond ((equal (aref v o) "out") (kiai-autopilot--keep run i (kiai-t "only it passed the check")))
                 ((kiai-autopilot--checking-p run o) nil)
                 (t (kiai-autopilot--keep run i (kiai-t "it passed the check first"))))))
      (_ (when (cl-every (lambda (x) (equal x "out")) v)
           (kiai-autopilot--wait-for-you run (kiai-t "Neither attempt can go on")))))))

(defun kiai-autopilot--keep (run i why)
  "Go on with attempt I of RUN, because of WHY: it is the work from now on.
The other attempt stops, and its check, if it is at work."
  (let ((winner (if (= i 0) (plist-get run :task) (plist-get run :remix)))
        (loser (if (= i 0) (plist-get run :remix) (plist-get run :task))))
    (plist-put run :task winner)
    (plist-put run :pair :false)
    (when (= i 1) (plist-put run :round (plist-get run :remix_round)))
    (kiai-autopilot--log run (kiai-t "Keeping the work of %s (%s): %s"
                                     (plist-get (kiai-kernel--task winner) :agent) winner why))
    (dolist (id (cons loser (seq-filter (lambda (c) (equal (plist-get (kiai-kernel--task c) :parent) loser))
                                        (plist-get run :checks))))
      (when (member (plist-get (kiai-kernel--task id) :status) kiai-team--busy)
        (ignore-errors (kiai-kernel-cancel id))))
    (kiai-autopilot--gate run)))

(defun kiai-autopilot-picker-role-text (base)
  "What the agent that compares two attempts is told; BASE is where both began."
  (format "You compare two attempts at the same issue, A and B, which both passed their checks: the issue and the changes of each are below (`git diff %s BRANCH` shows all of one, if some is left out). Pick the one that does what the issue asks more completely and correctly, with clearer code and tests; when they are equal, the smaller change. Do not change any file. Start your final answer with `PICK: A` or `PICK: B`, then give the reasons in a few lines."
          base))

(defun kiai-autopilot-pick-answer (text)
  "\"a\" or \"b\" from the answer TEXT of the agent that compares, or nil."
  (when (and (stringp text) (string-match "PICK:\\s-*\\*?\\*?\\s-*\\([AB]\\)\\b" text))
    (downcase (match-string 1 text))))

(defconst kiai-autopilot-diff-limit 24000
  "The most characters of changes a judge is given.
The agent that picks between two attempts is given half for each.")

(defun kiai-autopilot--changes (tk limit)
  "The changes of the work of TK, in a fenced diff of at most LIMIT characters."
  (let ((d (kiai-autopilot-diff (plist-get tk :worktree) (plist-get tk :base)
                                (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD") limit)))
    (concat "```diff\n" (car d) "\n```"
            (if (cdr d) (format "\n\nLeft out, as the diff is too long: %s." (string-join (cdr d) ", ")) ""))))

(defun kiai-autopilot--step-pick (run)
  "Both attempts of RUN passed: have an agent pick the better."
  (let* ((a (kiai-kernel--task (plist-get run :task)))
         (b (kiai-kernel--task (plist-get run :remix)))
         (pick (kiai-autopilot-pick "judge" (plist-get b :agent)))
         (checks (plist-get run :pair_checks))
         (half (/ kiai-autopilot-diff-limit 2)))
    (if (null pick)
        (kiai-autopilot--wait-for-you run (kiai-t "Both attempts passed, and no agent can compare them now"))
      (let ((pt (kiai-kernel-create-task
                 :title (format "%s: %s" (kiai-t "Pick") (plist-get run :title))
                 :role "picker" :agent (car pick) :group (plist-get run :id) :from (plist-get a :base)
                 :prompt (format "Pick the better of two attempts at issue %s:\n\n%s\n\nA: branch %s, by %s. Its check said:\n\n%s\n\nIts changes:\n\n%s\n\nB: branch %s, by %s. Its check said:\n\n%s\n\nIts changes:\n\n%s"
                                 (plist-get run :issue) (plist-get run :goal)
                                 (plist-get a :branch) (plist-get a :agent)
                                 (kiai-kernel--head (plist-get (kiai-kernel--task (aref checks 0)) :summary) 1500)
                                 (kiai-autopilot--changes a half)
                                 (plist-get b :branch) (plist-get b :agent)
                                 (kiai-kernel--head (plist-get (kiai-kernel--task (aref checks 1)) :summary) 1500)
                                 (kiai-autopilot--changes b half)))))
        (plist-put run :picker (plist-get pt :id))
        (plist-put run :step "picking")
        (kiai-autopilot--log run (kiai-t "Both attempts passed the check; comparing them: %s" (cdr pick)))))))

(defun kiai-autopilot--pick-ended (run)
  "The agent that compared RUN's two attempts ended: keep the one it picked."
  (let* ((pt (kiai-kernel--task (plist-get run :picker)))
         (answer (and (equal (plist-get pt :status) "done") (kiai-autopilot-pick-answer (plist-get pt :summary)))))
    (pcase answer
      ("a" (kiai-autopilot--keep run 0 (kiai-t "%s picked it" (plist-get pt :id))))
      ("b" (kiai-autopilot--keep run 1 (kiai-t "%s picked it" (plist-get pt :id))))
      (_ (kiai-autopilot--wait-for-you run (kiai-t "The comparison %s gave no answer" (plist-get pt :id)))))))

(defun kiai-autopilot--base (run)
  "The branch RUN merges into, and the ref to start from."
  (let* ((set (plist-get (kiai-autopilot-settings) :base))
         (github (eq (plist-get run :github) t))
         (name (cond ((not (string-empty-p set)) set)
                     (github
                      (let ((r (kiai-kernel--git kiai-kernel-root "symbolic-ref" "--short" "refs/remotes/origin/HEAD")))
                        (if (kiai-kernel--ok r) (string-remove-prefix "origin/" (kiai-kernel--out r)) "main")))
                     (t (kiai-kernel-git-branch kiai-kernel-root)))))
    (cons name (if github (concat "origin/" name) name))))

(defun kiai-autopilot--commit (wt message)
  "Commit what is staged in WT with MESSAGE; return the commit."
  (let ((r (kiai-kernel--git wt "commit" "-q" "-m" message)))
    ;; A repository without a name and email for commits: commit as kiAI.
    (unless (kiai-kernel--ok r)
      (setq r (kiai-kernel--git wt "-c" "user.name=kiAI" "-c" "user.email=kiai@localhost" "commit" "-q" "-m" message)))
    (unless (kiai-kernel--ok r) (error "Commit failed: %s" (kiai-kernel--err r)))
    (kiai-kernel-git-rev wt "HEAD")))

(defun kiai-autopilot--free-branch (branch id)
  "BRANCH, or BRANCH-ID when the repository has a branch BRANCH already.
An earlier run for the same issue, stopped after its commit, left one:
the run ID then ships on a branch of its own, and the old one stays."
  (if (kiai-kernel--ok (kiai-kernel--git kiai-kernel-root "rev-parse" "-q" "--verify"
                                         (concat "refs/heads/" branch)))
      (format "%s-%s" branch id)
    branch))

(defun kiai-autopilot--step-ship (run)
  "Make RUN's work one commit on its branch; push it and open the pull request."
  (catch 'kiai-autopilot--behind
    (kiai-autopilot--ship run)))

(defun kiai-autopilot--ship (run)
  "The work of `kiai-autopilot--step-ship'."
  (let* ((tk (kiai-kernel--task (plist-get run :task)))
         (github (eq (plist-get run :github) t))
         (first (string-empty-p (plist-get run :branch)))
         (wt (plist-get run :worktree)))
    (when first
      (let ((base (kiai-autopilot--base run))
            (branch (kiai-autopilot--free-branch
                     (kiai-autopilot-branch-name (plist-get run :type) (plist-get run :issue) (plist-get run :title))
                     (plist-get run :id))))
        (when github (kiai-autopilot--git-out kiai-kernel-root "fetch" "-q" "origin"))
        ;; Other work reached the base after this work began: even when
        ;; the two join without a conflict, they may not work together.
        ;; Bring it in, and test the two together, before shipping.
        (unless (kiai-autopilot--contains-p (plist-get tk :worktree) (cdr base))
          (throw 'kiai-autopilot--behind (kiai-autopilot--catch-up run tk (cdr base))))
        (setq wt (expand-file-name (concat "auto/" (plist-get run :id)) kiai-kernel--run-dir))
        (make-directory (file-name-directory wt) t)
        (kiai-autopilot--git-out kiai-kernel-root "worktree" "add" "-q" "-b" branch wt (cdr base))
        (plist-put run :base (car base))
        (plist-put run :branch branch)
        (plist-put run :worktree wt)))
    ;; The first time, all of the work; then what was done since.
    (let* ((head (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD"))
           (r (if first
                  (kiai-kernel--git wt "merge" "--squash" (plist-get tk :branch))
                (kiai-kernel--git wt "cherry-pick" "--no-commit" (concat (plist-get run :shipped) ".." head)))))
      (unless (kiai-kernel--ok r)
        (kiai-kernel--git wt "cherry-pick" "--abort")
        (kiai-kernel--git wt "reset" "-q" "--merge")
        (when first
          ;; Other work reached the base meanwhile and conflicts with this.
          (let ((ref (if github (concat "origin/" (plist-get run :base)) (plist-get run :base))))
            (kiai-autopilot--unship run)
            (throw 'kiai-autopilot--behind (kiai-autopilot--catch-up run tk ref))))
        (error "%s" (kiai-t "The work does not merge cleanly into %s: %s" (plist-get run :base)
                            (kiai-kernel--head (concat (kiai-kernel--err r) (kiai-kernel--out r)) 300))))
      (plist-put run :shipped head))
    (if (kiai-kernel--ok (kiai-kernel--git wt "diff" "--cached" "--quiet"))
        (when first (error "%s" (kiai-t "The work has no changes against %s" (plist-get run :base))))
      (when first
        (plist-put run :body (kiai-autopilot-scrub (kiai-kernel--head (string-trim (plist-get tk :summary)) 2000))))
      (plist-put run :commit
                 (kiai-autopilot--commit
                  wt (if first
                         (format "%s\n\n%s\n\n%s" (plist-get run :subject) (plist-get run :body)
                                 (kiai-autopilot--refs run))
                       (format "fix: address the problems in %s\n\n%s"
                               (let ((is (plist-get run :issues))) (if (> (length is) 0) (aref is (1- (length is))) ""))
                               (kiai-autopilot-scrub (kiai-kernel--head (string-trim (plist-get tk :summary)) 2000))))))
      (kiai-autopilot--log run (kiai-t "Committed %s on %s" (substring (plist-get run :commit) 0 8) (plist-get run :branch))))
    (when github
      (kiai-autopilot--git-out wt "push" "-q" "-u" "origin" (plist-get run :branch))
      (if (not (string-empty-p (plist-get run :pr)))
          (progn
            ;; The description lists every issue found so far.
            (kiai-autopilot--gh-out wt "pr" "edit" (number-to-string (plist-get run :pr_number))
                                    "--body-file" (kiai-autopilot--body-file (kiai-autopilot--pr-body run)))
            (kiai-autopilot--log run (kiai-t "Pushed the fixes to %s" (plist-get run :pr))))
        (let ((out (kiai-autopilot--gh-out wt "pr" "create" "--base" (plist-get run :base) "--head" (plist-get run :branch)
                                      "--title" (plist-get run :subject)
                                      "--body-file" (kiai-autopilot--body-file (kiai-autopilot--pr-body run)))))
          (unless (string-match "/pull/\\([0-9]+\\)" out) (error "The GitHub CLI said: %s" out))
          (plist-put run :pr (car (last (split-string out "\n" t))))
          (plist-put run :pr_number (string-to-number (match-string 1 out)))
          (kiai-autopilot--log run (kiai-t "Opened pull request %s" (plist-get run :pr)))
          ;; What let it through: the check that passed, and the judge.
          (let ((c (plist-get run :checks))
                (jt (let ((j (plist-get run :judge))) (and (not (string-empty-p j)) (kiai-kernel--task j)))))
            (kiai-autopilot--post run (kiai-kernel--task (aref c (1- (length c))))
                                  (kiai-autopilot--check-heading "pass"))
            (when (and jt (equal (kiai-autopilot-decision (plist-get jt :summary)) "yes"))
              (kiai-autopilot--post run jt (kiai-t "Judge: merge")))))))
    (if (equal (plist-get run :merge) "human")
        (kiai-autopilot--finish run (kiai-t "Ready for you to merge: %s"
                                       (if (string-empty-p (plist-get run :pr)) (plist-get run :branch) (plist-get run :pr))))
      (plist-put run :step "merge")
      (kiai-autopilot--advance (plist-get run :id)))))

(defun kiai-autopilot--contains-p (wt ref)
  "Non-nil if HEAD of the worktree WT has REF in it, or REF is unknown."
  (let ((rev (kiai-kernel-git-rev wt ref)))
    (or (null rev) (string-empty-p rev)
        (kiai-kernel--ok (kiai-kernel--git wt "merge-base" "--is-ancestor" rev "HEAD")))))

(defun kiai-autopilot--unship (run)
  "Take back RUN's branch and its worktree: the work goes round again."
  (let ((wt (plist-get run :worktree))
        (branch (plist-get run :branch)))
    (unless (string-empty-p wt) (kiai-kernel--git kiai-kernel-root "worktree" "remove" "--force" wt))
    (unless (string-empty-p branch) (kiai-kernel--git kiai-kernel-root "branch" "-D" branch))
    (kiai-kernel--git kiai-kernel-root "worktree" "prune")
    (dolist (k '(:branch :worktree :shipped :commit :base)) (plist-put run k ""))))

(defun kiai-autopilot--catch-up (run tk ref)
  "Bring REF, which moved on and conflicts with the work of TK, into it.
When that merges cleanly, the work is tested and checked again; when
it does not, the model on this computer resolves the conflicts if it
can, and TK's agent if it cannot.  Then the merge is checked, and the
work is committed and merged: what the judge said of it stands."
  (let ((n (1+ (or (plist-get run :behind) 0)))
        (wt (plist-get tk :worktree)))
    (plist-put run :behind n)
    ;; What passed, so that the next check looks only at the merge.
    (let ((passed (kiai-autopilot--last-check run (plist-get tk :id))))
      (plist-put run :caught_up
                 (list :head (or (kiai-kernel-git-rev wt "HEAD") "") :ref ref
                       :check (or (plist-get passed :id) "") :checker (or (plist-get passed :agent) "")
                       :files "" :resolved_by "")))
    (let ((r (kiai-kernel--git wt "-c" "user.name=kiAI" "-c" "user.email=kiai@localhost"
                               "-c" "merge.conflictStyle=diff3" "merge" "--no-edit" ref)))
      (if (or (> n 8) (and (> n 3) (not (kiai-kernel--ok r))))
          (progn
            (unless (kiai-kernel--ok r) (kiai-kernel--git wt "merge" "--abort"))
            (kiai-autopilot--wait-for-you run (kiai-t "The work keeps falling behind %s" ref)))
        ;; From now on the work is measured against what it stands on.
        (kiai-kernel--update (plist-get tk :id) :base (kiai-kernel-git-rev wt ref))
        (if (kiai-kernel--ok r)
            (progn
              (kiai-autopilot--log run (kiai-t "Brought %s into the work, which had fallen behind" ref))
              (kiai-autopilot--screen run tk t))
          (let ((files (split-string (kiai-kernel--out (kiai-kernel--git wt "diff" "--name-only" "--diff-filter=U"))
                                     "\n" t)))
            (if (kiai-autopilot-join-additions wt files)
                ;; Both sides only added lines, at the same place: a
                ;; changelog, tests at the end of a file.  Joined, it is
                ;; as a clean merge: tested, and not checked again.
                (progn
                  (apply #'kiai-autopilot--git-out wt "add" "--" files)
                  (kiai-autopilot--git-out wt "-c" "user.name=kiAI" "-c" "user.email=kiai@localhost"
                                           "commit" "-q" "--no-edit" "--no-verify")
                  (kiai-autopilot--log run (kiai-t "Kept the lines that this work and %s both added (%s)"
                                                   ref (string-join files ", ")))
                  (kiai-autopilot--screen run tk t))
              ;; The usual markers, for the agent or the model that resolves them.
              (apply #'kiai-kernel--git wt "checkout" "--conflict=merge" "--" files)
              (plist-put (kiai-autopilot--caught-up run) :files (string-join files ", "))
              (unless (kiai-autopilot--start-resolver run tk ref files)
                (kiai-autopilot--resolve-by-implementer run tk ref)))))))))

(defconst kiai-autopilot--diff3-re
  (concat "^<<<<<<<\\(?: .*\\)?\n\\(\\(?:.*\n\\)*?\\)"
          "|||||||\\(?: .*\\)?\n\\(\\(?:.*\n\\)*?\\)"
          "=======\n\\(\\(?:.*\n\\)*?\\)"
          ">>>>>>>\\(?: .*\\)?\\(?:\n\\|\\'\\)")
  "A conflict with diff3 markers: this side, the base, the other side.")

(defun kiai-autopilot--join (ours theirs)
  "The lines OURS and then THEIRS, which both sides added at one place.
Their first lines in common are written once, up to and with the last
blank line among them; others may start two things alike (two tests
with the same decorator), and are kept in each."
  (if (equal ours theirs)
      ours
    (let* ((a (split-string ours "\n")) (b (split-string theirs "\n"))
           ;; Both end in a newline: the last element is "".
           (n (cl-loop for x in (butlast a) for y in (butlast b)
                       for i from 0 while (equal x y) finally return i))
           (k (cl-loop for i downfrom (1- n) to 0
                       when (string-blank-p (nth i a)) return (1+ i)
                       finally return 0)))
      (concat (string-join (seq-take a k) "\n") (if (> k 0) "\n" "")
              (string-join (nthcdr k a) "\n")
              (string-join (nthcdr k b) "\n")))))

(defun kiai-autopilot-join-additions (wt files)
  "Join the conflicts in FILES of the worktree WT that only add lines.
The merge must have written diff3 markers, which put in a conflict
the whole of what each side added.  When in every conflict of every
file of FILES the base is empty, both sides added lines at the same
place: each conflict becomes the lines of this side and then those of
the other, or one copy of them when they are the same, and the result
is non-nil.  Lines that both begin with, up to a blank line (the
heading of a changelog that both added, say), are written once.
Otherwise no file is changed, and it is nil.  A file that both sides
created is not joined: two versions of it are no lines added to one."
  (let ((staged (split-string (kiai-kernel--out (apply #'kiai-kernel--git wt "ls-files" "-u" "-z" "--" files))
                              "\0" t))
        texts)
    (and files
         ;; Each file was in the base: its stage 1.
         (cl-every (lambda (f)
                     (member (concat "1\t" f)
                             (mapcar (lambda (l) (and (string-match "\\` *[0-7]+ [0-9a-f]+ \\([0-3]\t.*\\)\\'" l)
                                                      (match-string 1 l)))
                                     staged)))
                   files)
         (catch 'no
           (dolist (f files)
             (let ((path (expand-file-name f wt)))
               (unless (file-regular-p path) (throw 'no nil))
               (with-temp-buffer
                 (insert-file-contents path)
                 (let ((coding last-coding-system-used)
                       (text (buffer-string)) (start 0) (parts nil) (n 0))
                   (while (string-match kiai-autopilot--diff3-re text start)
                     (let ((ours (match-string 1 text)) (base (match-string 2 text))
                           (theirs (match-string 3 text))
                           (from (match-beginning 0)) (to (match-end 0)))
                       (unless (string-empty-p base) (throw 'no nil))
                       (push (substring text start from) parts)
                       (push (kiai-autopilot--join ours theirs) parts)
                       (setq start to n (1+ n))))
                   (push (substring text start) parts)
                   (let ((joined (apply #'concat (nreverse parts))))
                     (when (or (= n 0)
                               (string-match-p "^\\(?:<<<<<<<\\|>>>>>>>\\||||||||\\)\\(?: \\|$\\)" joined))
                       (throw 'no nil))
                     (push (list path joined coding) texts))))))
           t)
         (progn
           (dolist (x texts)
             (with-temp-buffer
               (insert (nth 1 x))
               (let ((coding-system-for-write (nth 2 x)))
                 (write-region nil nil (nth 0 x) nil 'silent))))
           t))))

(defun kiai-autopilot--resolve-by-implementer (run tk ref)
  "Have TK's agent resolve the conflicts of RUN's work with REF."
  (let ((files (plist-get (kiai-autopilot--caught-up run) :files))
        (test (kiai-kernel--str kiai-kernel--config :test)))
    (plist-put run :step "work")
    (kiai-autopilot--log run (kiai-t "The work conflicts with %s, which moved on; %s resolves it (%s)"
                                     ref (plist-get tk :agent) files))
    (kiai-kernel-send (plist-get tk :id)
                      (format "Other work reached %s while you worked, and it conflicts with yours. kiAI merged %s into your worktree; these files have conflicts: %s.\n\nResolve them, keeping what both sides do, and run the tests%s. Do not commit: kiAI does."
                              ref ref files (if (string-empty-p test) "" (format " (`%s`)" test))))))

;;;; Conflicts, resolved by the model on this computer

(defconst kiai-autopilot-resolve-limit 12000
  "The most characters of conflicts, with what is around them, that the
model on this computer is given to resolve; more go to the implementer.")

(defun kiai-autopilot-resolver-role-text ()
  "What the agent that resolves merge conflicts is told about its role."
  "You are the resolver: you resolve git merge conflicts. In each conflict, keep what both sides do: where both changed the same lines, combine the changes, so that each side still does what it did. Change no file and run nothing: kiAI writes your answer into the files and runs the tests. Answer only in the form the task asks for.")

(defun kiai-autopilot-conflicts (wt files)
  "The conflicts in FILES of the worktree WT, in order, or nil.
Nil too when a file has no conflict markers (it was deleted on one
side, say).  Each conflict is a plist: :file; :start and :end, where it
is in the file; :text; :before and :after, up to three lines around it."
  (let (all)
    (catch 'none
      (dolist (f files)
        (let ((path (expand-file-name f wt)) found)
          (unless (file-regular-p path) (throw 'none nil))
          (with-temp-buffer
            (insert-file-contents path)
            (goto-char (point-min))
            (while (re-search-forward "^<<<<<<< .*\n" nil t)
              (let ((start (match-beginning 0)))
                (unless (re-search-forward "^>>>>>>> .*\\(?:\n\\|\\'\\)" nil t) (throw 'none nil))
                (let ((end (match-end 0)))
                  (push (list :file f :start start :end end
                              :text (buffer-substring-no-properties start end)
                              :before (buffer-substring-no-properties
                                       (save-excursion (goto-char start) (forward-line -3) (point)) start)
                              :after (buffer-substring-no-properties
                                      end (save-excursion (goto-char end) (forward-line 3) (point))))
                        all)
                  (setq found t)))))
          (unless found (throw 'none nil))))
      (nreverse all))))

(defun kiai-autopilot-resolutions (answer)
  "The resolutions in ANSWER: an alist of (N . LINES)."
  (let (out (start 0))
    (while (string-match "^=== RESOLVED \\([0-9]+\\)[ \t]*\n\\(\\(?:.*\n\\)*?\\)=== END[ \t]*$" answer start)
      (let ((n (string-to-number (match-string 1 answer)))
            (lines (match-string 2 answer)))
        (setq start (match-end 0))
        ;; A model may put the lines in a code fence anyway.
        (when (string-match "\\````[^\n]*\n\\(\\(?:.*\n\\)*?\\)```[ \t]*\n\\'" lines)
          (setq lines (match-string 1 lines)))
        (push (cons n lines) out)))
    (nreverse out)))

(defun kiai-autopilot--sides (text)
  "The two sides of the conflict TEXT, as two lists of lines."
  (let (ours theirs (where 'none))
    (dolist (line (split-string text "\n"))
      (cond ((string-match-p "^<<<<<<<\\(?: \\|$\\)" line) (setq where 'ours))
            ((string-match-p "^|||||||\\(?: \\|$\\)" line) (setq where 'base))
            ((string-match-p "^=======$" line) (setq where 'theirs))
            ((string-match-p "^>>>>>>>\\(?: \\|$\\)" line) (setq where 'none))
            ((eq where 'ours) (push line ours))
            ((eq where 'theirs) (push line theirs))))
    (list (nreverse ours) (nreverse theirs))))

(defun kiai-autopilot--trim-context (lines block)
  "LINES, the resolution of the conflict BLOCK, without the lines around it.
A model may write again the lines before or after the conflict that it
was shown; written twice, they would be in the file twice.  Lines that
one side of the conflict also begins or ends with are kept."
  (let* ((res (split-string (string-remove-suffix "\n" lines) "\n"))
         (sides (kiai-autopilot--sides (plist-get block :text)))
         (around (lambda (text) (split-string (string-remove-suffix "\n" text) "\n")))
         (before (funcall around (plist-get block :before)))
         (after (funcall around (plist-get block :after)))
         (blank (lambda (ls) (cl-every (lambda (l) (string-blank-p l)) ls))))
    (cl-loop for k downfrom (min (length after) (1- (length res))) to 1
             for tail = (last res k) for head = (seq-take after k)
             when (and (equal tail head) (not (funcall blank head))
                       (cl-notany (lambda (side) (equal (last side k) head)) sides))
             do (setq res (butlast res k)) and return nil)
    (cl-loop for k downfrom (min (length before) (1- (length res))) to 1
             for head = (seq-take res k) for tail = (last before k)
             when (and (equal head tail) (not (funcall blank tail))
                       (cl-notany (lambda (side) (equal (seq-take side k) tail)) sides))
             do (setq res (nthcdr k res)) and return nil)
    (concat (string-join res "\n") "\n")))

(defun kiai-autopilot--markers-p (wt files)
  "Non-nil if a file of FILES in WT still has a conflict marker."
  (cl-some (lambda (f)
             (with-temp-buffer
               (insert-file-contents (expand-file-name f wt))
               (goto-char (point-min))
               (re-search-forward "^\\(?:<<<<<<<\\|>>>>>>>\\)\\(?: \\|$\\)" nil t)))
           files))

(defun kiai-autopilot--apply-resolutions (wt files answer)
  "Write the resolutions in ANSWER over the conflicts in FILES of WT.
Return non-nil if every conflict had one and no conflict marker is
left; else write nothing, and return nil."
  (let ((blocks (kiai-autopilot-conflicts wt files))
        (res (kiai-autopilot-resolutions (or answer ""))))
    (when (and blocks
               (cl-loop for i from 1 to (length blocks) always (assq i res))
               (cl-notany (lambda (r) (string-match-p "^\\(?:<<<<<<<\\|>>>>>>>\\)\\(?: \\|$\\)" (cdr r))) res))
      (dolist (f files)
        (let ((path (expand-file-name f wt)) coding)
          (with-temp-buffer
            (insert-file-contents path)
            (setq coding last-coding-system-used)
            ;; From the last conflict to the first, so that the places hold.
            (cl-loop for b in (reverse blocks) for n downfrom (length blocks)
                     when (equal (plist-get b :file) f)
                     do (progn (delete-region (plist-get b :start) (plist-get b :end))
                               (goto-char (plist-get b :start))
                               (insert (kiai-autopilot--trim-context (cdr (assq n res)) b))))
            (let ((coding-system-for-write coding))
              (write-region nil nil path nil 'silent)))))
      (not (kiai-autopilot--markers-p wt files)))))

(defun kiai-autopilot--resolver ()
  "A model on this computer that can resolve conflicts now, or nil."
  (kiai-autopilot--least-busy
   (seq-filter (lambda (n) (and (kiai-autopilot--local-p n)
                                (< (kiai-autopilot--busy n) (plist-get (kiai-local-settings) :slots))))
               (kiai-autopilot--ready))))

(defun kiai-autopilot--resolver-prompt (run ref blocks wt)
  "What the model that resolves RUN's conflicts with REF is asked.
BLOCKS are the conflicts, in the worktree WT."
  (let ((theirs (kiai-kernel--out (kiai-kernel--git wt "log" "--no-merges" "-n" "10" "--format=- %s"
                                                    "HEAD..MERGE_HEAD")))
        (fence (lambda (text) (concat "```\n" text (if (string-suffix-p "\n" text) "" "\n") "```"))))
    (concat
     (format "Resolve the merge conflicts below. This work, for issue %s (%s), was made while other work reached %s; when kiAI merged %s into it, git could not join these places. Between `<<<<<<<` and `=======` is this work; between `=======` and `>>>>>>>`, the other work."
             (plist-get run :issue) (plist-get run :title) ref ref)
     (if (string-empty-p theirs) "" (format "\n\nThe other work:\n%s" theirs))
     "\n\nFor each conflict, write the lines that take its place, from its `<<<<<<<` line to its `>>>>>>>` line, as\n\n=== RESOLVED 1\nthe lines\n=== END\n\nwith the number of the conflict. Write every conflict, in order, and nothing else: no code fences, no explanations, no conflict markers. Keep the indentation."
     (cl-loop for b in blocks for n from 1
              concat (format "\n\n## Conflict %d, in %s\n\nBefore it (unchanged; do not write it):\n%s\n\nThe conflict:\n%s\n\nAfter it (unchanged; do not write it):\n%s"
                             n (plist-get b :file)
                             (if (string-empty-p (plist-get b :before)) "(the start of the file)"
                               (funcall fence (plist-get b :before)))
                             (funcall fence (plist-get b :text))
                             (if (string-empty-p (plist-get b :after)) "(the end of the file)"
                               (funcall fence (plist-get b :after))))))))

(defun kiai-autopilot--start-resolver (run tk ref files)
  "Have the model on this computer resolve the conflicts of RUN's work with REF.
FILES are the files with conflicts, in TK's worktree.  With :resolve
\"local\", or when TK is the work of that model.  Return non-nil if it
was asked; nil if none can run now or the conflicts are too big."
  (let* ((agent (and (or (equal (plist-get (kiai-autopilot-settings) :resolve) "local")
                         ;; Its own work: the model answers once, far
                         ;; sooner than it edits files in its turns.
                         (kiai-autopilot--local-p (plist-get tk :agent)))
                     (kiai-autopilot--resolver)))
         (wt (plist-get tk :worktree))
         (blocks (and agent (kiai-autopilot-conflicts wt files))))
    (when (and blocks
               (<= (apply #'+ (mapcar (lambda (b) (+ (length (plist-get b :text)) (length (plist-get b :before))
                                                     (length (plist-get b :after))))
                                      blocks))
                   kiai-autopilot-resolve-limit))
      (let ((rt (kiai-kernel-create-task
                 :title (format "%s: %s" (kiai-t "Resolve") (plist-get run :title))
                 :role "resolver" :agent agent :group (plist-get run :id) :parent (plist-get tk :id)
                 :from (kiai-kernel-git-rev wt "HEAD")
                 :prompt (kiai-autopilot--resolver-prompt run ref blocks wt))))
        (plist-put run :resolver (plist-get rt :id))
        (plist-put run :step "resolving")
        (kiai-autopilot--log run (kiai-t "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
                                         ref agent (string-join files ", ")))
        t))))

(defun kiai-autopilot--resolve-ended (run)
  "The model that resolved RUN's conflicts answered.
Its resolution is written into the files and tested; when the tests
pass, kiAI commits the merge and has it checked.  Otherwise the
conflicts are put back, and the implementer resolves them."
  (let* ((rt (kiai-kernel--task (plist-get run :resolver)))
         (tk (kiai-kernel--task (plist-get run :task)))
         (wt (plist-get tk :worktree))
         (up (kiai-autopilot--caught-up run))
         (files (split-string (plist-get up :files) ", " t))
         (ref (plist-get up :ref))
         (by (plist-get rt :agent))
         (rid (plist-get run :id))
         (give-back (lambda (run why)
                      (apply #'kiai-kernel--git wt "checkout" "-m" "--" files)
                      (kiai-autopilot--log run why)
                      (kiai-autopilot--resolve-by-implementer run tk ref)))
         (commit (lambda (run)
                   (apply #'kiai-autopilot--git-out wt "add" "--" files)
                   (kiai-autopilot--git-out wt "-c" "user.name=kiAI" "-c" "user.email=kiai@localhost"
                                            "commit" "-q" "--no-edit" "--no-verify")
                   (plist-put up :resolved_by by)
                   (kiai-kernel--update (plist-get tk :id)
                                        :diffstat (kiai-kernel--git-diffstat wt (plist-get tk :base)))
                   (kiai-autopilot--log run (kiai-t "%s resolved the conflicts in %s" by (plist-get up :files))))))
    (plist-put run :resolver "")
    (cond
     ((not (and (equal (plist-get rt :status) "done")
                (kiai-autopilot--apply-resolutions wt files (plist-get rt :summary))))
      (funcall give-back run (kiai-t "%s could not resolve the conflicts" by)))
     ((string-empty-p (kiai-kernel--str kiai-kernel--config :test))
      (funcall commit run)
      (kiai-autopilot--check run tk))
     (t
      (plist-put run :step "testing")
      (kiai-autopilot--log run (kiai-t "Running the tests on the work of %s" (plist-get tk :id)))
      (kiai-autopilot-run-tests
       wt (lambda (code _out _secs)
            (let ((run (kiai-autopilot--run rid)))
              (when (and run (equal (plist-get run :status) "running")
                         (equal (plist-get run :task) (plist-get tk :id)))
                (condition-case err
                    (if (not (eq code 0))
                        (funcall give-back run (kiai-t "The tests failed after %s resolved the conflicts" by))
                      (funcall commit run)
                      (plist-put run :tested (kiai-kernel-git-rev wt "HEAD"))
                      (kiai-autopilot--check run tk (kiai-autopilot--tests-note)))
                  (error (kiai-autopilot--wait-for-you
                          run (kiai-t "Stopped: %s" (error-message-string err)))))))))))))

(defun kiai-autopilot--pr-body (run)
  "The description of RUN's pull request."
  (let* ((tk (kiai-kernel--task (plist-get run :task)))
         (checks (plist-get run :checks))
         (ck (kiai-kernel--task (aref checks (1- (length checks)))))
         (test (kiai-kernel--str kiai-kernel--config :test))
         (paths (append (plist-get (plist-get tk :diffstat) :paths) nil)))
    (concat
     "## " (kiai-t "Summary") "\n\n" (plist-get run :goal) "\n\n"
     "## " (kiai-t "Background") "\n\n"
     (kiai-t "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
             (plist-get run :issue) (plist-get run :id) (plist-get tk :agent) (plist-get ck :agent))
     "\n\n## " (kiai-t "Changes") "\n\n"
     (mapconcat (lambda (p) (format "- `%s`" p)) paths "\n") "\n\n"
     (kiai-kernel--head (string-trim (plist-get tk :summary)) 3000) "\n\n"
     "## " (kiai-t "How to test") "\n\n"
     (if (string-empty-p test) (kiai-t "No test command is set (:test).") (format "```sh\n%s\n```" test))
     "\n\n" (kiai-t "What each check and the judge found is posted below, as reviews.") "\n\n"
     "## " (kiai-t "Related issues") "\n\n" (kiai-autopilot--refs run) "\n"
     (let ((f (kiai-kernel--str run :follow_up)))
       (if (string-empty-p f) ""
         (concat "\n" (kiai-t "Smaller points, for later: %s" f) "\n"))))))

;;;; The judge

(defun kiai-autopilot-judge-role-text (base)
  "What the judge is told about its role; BASE is where the work began."
  (format "You are the judge. Decide whether this work should be merged: the issue and the changes are below (`git diff %s` shows all of them, if some are left out). Merge only if it does what the issue asks, it changes nothing unrelated, and it adds no secrets or leftovers. kiAI runs the tests, and a check reads the work too: kiAI merges only if the check and you both say yes.%s Do not change any file. Start your final answer with `MERGE: YES` or `MERGE: NO`, then give the reasons in a few lines."
          base
          (if (kiai-team-follow-ups-p)
              " A smaller point that should not stop the merge (style, naming, more tests one would like) is no reason for NO."
            "")))

(defun kiai-autopilot--judge-prompt (run tk note)
  "What the judge of the work of TK, RUN's implementer, is asked.
NOTE, if given, ends it."
  (let ((test (kiai-kernel--str kiai-kernel--config :test))
        (head (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD")))
    (format "Decide whether the work on issue %s should be merged into %s.\n\nThe issue:\n\n%s\n\n%s\n\nThe changes (`git diff %s`):\n\n%s%s"
            (plist-get run :issue) (car (kiai-autopilot--base run)) (plist-get run :goal)
            (cond ((string-empty-p test) "The project has no test command.")
                  ((equal (plist-get run :tested) head)
                   (format "kiAI ran the project's tests (`%s`) on it: they pass." test))
                  (t (format "The project's tests: `%s`." test)))
            (plist-get tk :base) (kiai-autopilot--changes tk kiai-autopilot-diff-limit)
            (if note (concat "\n\n" note) ""))))

(defun kiai-autopilot--start-judge (run &optional note)
  "Start the judge of RUN's work; return its task, or nil if none can judge now.
NOTE, if given, ends the request to the judge."
  (let* ((tk (kiai-kernel--task (plist-get run :task)))
         (pick (kiai-autopilot-pick "judge" (plist-get tk :agent))))
    (when pick
      (let ((jt (kiai-kernel-create-task
                 :title (format "%s: %s" (kiai-t "Judge") (plist-get run :title))
                 :role "judge" :agent (car pick) :depends_on (vector (plist-get tk :id))
                 :parent (plist-get tk :id) :group (plist-get run :id)
                 :prompt (kiai-autopilot--judge-prompt run tk note))))
        (plist-put run :judge (plist-get jt :id))
        (kiai-autopilot--log run (kiai-t "Judging: %s" (cdr pick)))
        jt))))

(defun kiai-autopilot--step-judge (run &optional note)
  "Have RUN's work judged on its own, or leave the merge to a person.
NOTE, if given, ends the request to the judge."
  (cond ((equal (plist-get run :merge) "human")
         (kiai-autopilot--finish run (kiai-t "Ready for you to merge: %s"
                                        (if (string-empty-p (plist-get run :pr)) (plist-get run :branch) (plist-get run :pr)))))
        ((kiai-autopilot--start-judge run note) (plist-put run :step "judging"))
        (t (kiai-autopilot--wait-for-you run (kiai-t "No agent can judge the work now")))))

(defun kiai-autopilot--judge-ended (run)
  "The judge of RUN ended: merge, once the check passed too; or send the work back."
  (let* ((jt (kiai-kernel--task (plist-get run :judge)))
         (decision (and (equal (plist-get jt :status) "done") (kiai-autopilot-decision (plist-get jt :summary)))))
    (pcase decision
      ("yes"
       (plist-put run :judged "yes")
       (kiai-autopilot--log run (kiai-t "The judge said merge (%s)" (plist-get jt :id)))
       (kiai-autopilot--gate run))
      ("no"
       (kiai-autopilot--log run (kiai-t "The judge said do not merge (%s)" (plist-get jt :id)))
       (kiai-autopilot--gate run))
      (_ (plist-put run :judge "")
         (unless (kiai-autopilot--judge-again run jt)
           (kiai-autopilot--wait-for-you run (kiai-t "The judge %s gave no decision" (plist-get jt :id))))))))

(defun kiai-autopilot--judge-again (run jt)
  "Have RUN's work judged again, when its judge JT failed to run.
As `kiai-autopilot--check-again'.  Return non-nil if a new judge began."
  (let ((n (or (plist-get run :rejudges) 0))
        (tk (kiai-kernel--task (plist-get run :task))))
    (when (and tk (equal (plist-get jt :status) "failed") (< n 2))
      (let ((until (kiai-autopilot--rest jt)))
        (when (kiai-autopilot-pick "judge" (plist-get tk :agent))
          (plist-put run :rejudges (1+ n))
          (kiai-autopilot--log
           run (if until
                   (kiai-t "%s hit its usage limit and rests until %s; judging again"
                           (plist-get jt :agent) (format-time-string "%H:%M" until))
                 (kiai-t "The judge %s did not finish (%s); judging again" (plist-get jt :id) (plist-get jt :status))))
          (kiai-autopilot--start-judge run))))))

(defun kiai-autopilot--step-merge (run)
  "Squash-merge RUN's work, and delete its branch."
  (catch 'kiai-autopilot--behind
    (kiai-autopilot--merge run)))

(defun kiai-autopilot--merge (run)
  "The work of `kiai-autopilot--step-merge'."
  (let ((wt (plist-get run :worktree))
        (branch (plist-get run :branch))
        ;; What was done, and every issue it closes, found ones included.
        (body (format "%s\n\n%s" (plist-get run :body) (kiai-autopilot--refs run))))
    (if (eq (plist-get run :github) t)
        (progn
          (kiai-autopilot--gh-out wt "api" "-X" "PUT"
                             (format "repos/{owner}/{repo}/pulls/%d/merge" (plist-get run :pr_number))
                             "-f" "merge_method=squash"
                             "-f" (format "commit_title=%s (#%d)" (plist-get run :subject) (plist-get run :pr_number))
                             "-f" (concat "commit_message=" body))
          ;; GitHub may have deleted it already.
          (kiai-kernel--git wt "push" "-q" "origin" "--delete" branch))
      ;; No GitHub: squash into the base branch of the person's checkout,
      ;; only if it is there and clean.
      (unless (and (equal (kiai-kernel-git-branch kiai-kernel-root) (plist-get run :base))
                   (string-empty-p (kiai-kernel--out (kiai-kernel--git kiai-kernel-root "status" "--porcelain"
                                                                       "--untracked-files=no"))))
        (error "%s" (kiai-t "Ready to merge %s into %s, but your checkout is not on it or has changes"
                            branch (plist-get run :base))))
      (unless (and (kiai-autopilot--contains-p wt (plist-get run :base))
                   (kiai-kernel--ok (kiai-kernel--git kiai-kernel-root "merge" "--squash" branch)))
        ;; Other work was merged meanwhile: leave the checkout as it was,
        ;; and bring that work in first, then test the two together.
        (kiai-kernel--git kiai-kernel-root "reset" "-q" "--merge")
        (let ((ref (plist-get run :base)))
          (kiai-autopilot--unship run)
          (throw 'kiai-autopilot--behind
                 (kiai-autopilot--catch-up run (kiai-kernel--task (plist-get run :task)) ref))))
      (kiai-autopilot--commit kiai-kernel-root (format "%s\n\n%s" (plist-get run :subject) body))
      ;; The issues in the project memory that the work closes.
      (dolist (ref (cons (plist-get run :issue) (append (plist-get run :issues) nil)))
        (when (and (stringp ref) (gethash ref kiai-kernel--memory))
          (ignore-errors
            (kiai-kernel-memory-update ref "resolved" nil
                                       (kiai-t "Merged into %s by the kiAI autopilot (run %s)."
                                               (plist-get run :base) (plist-get run :id))
                                       (format "kiAI autopilot (%s)" (plist-get run :id)))))))
    (kiai-kernel--git kiai-kernel-root "worktree" "remove" "--force" wt)
    (kiai-kernel--git kiai-kernel-root "branch" "-D" branch)
    (kiai-kernel--git kiai-kernel-root "worktree" "prune")
    (when (eq (plist-get run :github) t) (kiai-kernel--git kiai-kernel-root "fetch" "-q" "--prune" "origin"))
    (plist-put run :worktree "")
    ;; What a check sent back becomes a lesson for the next agent (see
    ;; kiai-lesson.el).  Nothing there can stop or fail a merge.
    (condition-case err (kiai-lesson-from-run run)
      (error (message "kiai: lesson: %s" (error-message-string err))))
    (kiai-autopilot--finish run (kiai-t "Merged into %s%s" (plist-get run :base)
                                   (if (string-empty-p (plist-get run :pr)) "" (format " (%s)" (plist-get run :pr)))))))

(provide 'kiai-autopilot)
;;; kiai-autopilot.el ends here
