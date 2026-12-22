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
;;   issue -> implement -> check -> (fix -> check)... -> commit
;;         -> pull request -> judge -> squash merge
;;
;; It keeps to the usual GitHub flow: an issue first; a branch named
;; after it (feature/12-..., fix/12-...) from the default branch; one
;; Conventional Commit; a pull request with Summary, Background,
;; Changes, How to test and Related issues; a squash merge that deletes
;; the branch.  Each problem a check or the judge finds becomes an issue
;; too, closed by the same pull request.  Without GitHub the issues go
;; to the project memory and the merge is a local squash.
;;
;; Who does each step is chosen when it starts (`kiai-autopilot-pick'): an
;; agent that can run now, the least busy one, the model on this computer for
;; checking and judging when it is free (it spends no cloud tokens),
;; and, where there is a choice, not the agent whose work is judged.
;; Whether to merge is decided by a judge, an agent in a session of its
;; own, unless :auto (:merge "human") leaves it to a person.
;;
;; A remix, as in Scratch: when the checks keep finding problems (from
;; round :remix-after, 2), another agent gets a copy of the work and the
;; problems, and fixes its copy while the implementer fixes its own.
;; Both are checked; the one that passes is kept, and when both pass, an
;; agent compares them and picks the better.  :remix names the agent,
;; "auto" (any agent that is not a model on this computer) or "off".
;;
;; Runs side by side: when other work reaches the base branch first and
;; conflicts with a run's work, kiAI merges the base into that work, its
;; implementer resolves the conflicts, and the work is checked, judged
;; and merged again.  The person's checkout is never left half merged.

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
(declare-function kiai-kernel--task "kiai-kernel")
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
(declare-function kiai-local-settings "kiai-local")

;;;; Runs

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
          :agents (kiai-kernel--strings (plist-get a :agents)))))

(defun kiai-autopilot-load ()
  "Load the autopilot state the last kernel of this project saved."
  (setq kiai-autopilot--runs
        (append (kiai-kernel--read-json-file (kiai-kernel--run-file "auto.json")) nil)))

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

(defun kiai-autopilot-type (goal)
  "The Conventional Commit type of GOAL."
  (let ((case-fold-search t))
    (cond
     ((string-match "\\`\\(feat\\|fix\\|docs\\|refactor\\|test\\|perf\\|chore\\)\\((.*)\\)?!?:" goal)
      (downcase (match-string 1 goal)))
     ((string-match-p "\\b\\(docs?\\|readme\\|documentation\\)\\b\\|ドキュメント\\|説明書\\|README" goal) "docs")
     ((string-match-p "\\b\\(fix\\|bug\\|broken\\|crash\\|fails?\\|wrong\\)\\b\\|直\\|修正\\|バグ\\|不具合" goal) "fix")
     ((string-match-p "\\brefactor\\|リファクタ\\|整理" goal) "refactor")
     ((string-match-p "\\btests?\\b\\|テスト\\|試験" goal) "test")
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

(defun kiai-autopilot-judge-role-text (base)
  "What the judge is told about its role; BASE is where the work began."
  (format "You are the judge. Decide whether this work should be merged: read the issue below, the changes (run `git diff %s`) and the checks. Merge only if it does what the issue asks, the tests pass, it changes nothing unrelated, and it adds no secrets or leftovers. Do not change any file. Start your final answer with `MERGE: YES` or `MERGE: NO`, then give the reasons in a few lines."
          base))

;;;; Choosing who works

(defun kiai-autopilot--busy (agent)
  "How many tasks AGENT has at work or waiting."
  (cl-count-if (lambda (tk) (and (equal (plist-get tk :agent) agent)
                                 (member (plist-get tk :status) kiai-team--busy)))
               kiai-kernel--tasks))

(defun kiai-autopilot--local-p (agent)
  "Non-nil if AGENT is a model on this computer."
  (equal (kiai-kernel--str (kiai-kernel--agent-spec agent) :builtin) "local"))

(defun kiai-autopilot-pick (job &optional avoid prefer)
  "Choose an agent for JOB: \"implement\", \"check\" or \"judge\".
Prefer, in this order: an agent that can run now; one that is not
full; PREFER, if given; for implementing, the one :roles names; for
checking and judging, a model on this computer; not AVOID; the least
busy.  Return \(AGENT . REASON), or nil when no agent can run."
  (let* ((allowed (plist-get (kiai-autopilot-settings) :agents))
         (ready (cl-remove-if-not
                 (lambda (a) (and (plist-get a :available)
                                  (string-empty-p (or (plist-get a :note) ""))
                                  (or (null allowed) (member (plist-get a :name) allowed))))
                 (append (kiai-kernel-agents-view kiai-kernel--config) nil)))
         (preferred (kiai-kernel--agent-for-role "implementer"))
         (verifier (kiai-team-verifier))
         (slots (plist-get (kiai-local-settings) :slots))
         (score (lambda (name)
                  (let ((busy (kiai-autopilot--busy name)) (local (kiai-autopilot--local-p name)))
                    (+ (if (and local (>= busy slots)) 1000 0)
                       (if (and prefer (equal name prefer)) -500 0)
                       (if (equal job "implement")
                           (if (equal name preferred) 0 20)
                         ;; The :verify agent first, among equals.
                         (+ (if local 0 20) (if (equal name verifier) -1 0)))
                       ;; Independence outweighs three busy tasks, not four.
                       (if (equal name avoid) 35 0)
                       (* 10 busy)))))
         (names (sort (mapcar (lambda (a) (plist-get a :name)) ready)
                      (lambda (a b) (< (funcall score a) (funcall score b))))))
    (when names
      (let* ((name (car names))
             (busy (kiai-autopilot--busy name))
             (why (cond ((and prefer (equal name prefer)) (kiai-t "it passed this work before"))
                        ((and (equal job "implement") (equal name preferred)) (kiai-t "named in :roles"))
                        ((and (not (equal job "implement")) (kiai-autopilot--local-p name))
                         (kiai-t "runs on this computer"))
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
  "Start a run for GOAL; OPTS has :agent, :rounds and :merge.  Return the run."
  (when (string-blank-p (or goal "")) (error "Say what to do"))
  (let* ((s (kiai-autopilot-settings))
         (n (1+ (apply #'max 0 (mapcar (lambda (r) (string-to-number (substring (plist-get r :id) 1)))
                                       kiai-autopilot--runs))))
         (title (kiai-kernel--head (string-trim (car (split-string (string-trim goal) "\n"))) 72))
         (type (kiai-autopilot-type goal))
         (agent (kiai-kernel--str opts :agent))
         (merge (let ((m (kiai-kernel--str opts :merge))) (if (string-empty-p m) (plist-get s :merge) m)))
         (run (list :id (format "a%d" n) :goal (string-trim goal) :title title :type type
                    :subject (kiai-autopilot-subject type goal)
                    :status "running" :step "issue" :round 0
                    :rounds (let ((r (plist-get opts :rounds))) (if (natnump r) r (plist-get s :rounds)))
                    :merge merge :agent agent :github (if (kiai-autopilot--github-p) t :false)
                    :issue "" :issues [] :task "" :checks [] :judge ""
                    :base "" :branch "" :worktree "" :pr "" :pr_number 0 :commit "" :body "" :shipped ""
                    :found_by "" :disputed :false
                    :behind 0 :caught_up :false :remix "" :pair :false :pair_verdicts (vector "" "") :pair_checks (vector "" "") :picker ""
                    :log [] :created (kiai-kernel--now))))
    (unless (member merge '("ai" "human")) (error "Merge is \"ai\" or \"human\", not %s" merge))
    (unless (or (string-empty-p agent) (kiai-kernel--agent-spec agent)) (error "No agent %s" agent))
    (setq kiai-autopilot--runs (append kiai-autopilot--runs (list run)))
    (kiai-autopilot--log run (kiai-t "Started: %s" title))
    (run-at-time 0 nil #'kiai-autopilot--advance (plist-get run :id))
    run))

(defun kiai-autopilot-stop (id)
  "Stop the run ID and the task it is waiting for."
  (let ((run (or (kiai-autopilot--run id) (error "No run %s" id))))
    (dolist (tid (list (plist-get run :task) (plist-get run :judge)
                       (let ((c (plist-get run :checks))) (and (> (length c) 0) (aref c (1- (length c)))))))
      (when (and tid (kiai-kernel--task tid)) (ignore-errors (kiai-kernel-cancel tid))))
    (plist-put run :status "stopped")
    (kiai-autopilot--log run (kiai-t "Stopped by a person"))))

(defun kiai-autopilot--wait-for-you (run text)
  "Make RUN wait for a person, and say TEXT."
  (plist-put run :status "needs_you")
  (kiai-autopilot--log run text)
  (kiai-kernel--notice "warn" (format "%s %s: %s" (kiai-t "Autopilot") (plist-get run :id) text)))

(defun kiai-autopilot--finish (run text)
  "End RUN well: say TEXT."
  (plist-put run :status "done")
  (plist-put run :step "done")
  (kiai-autopilot--log run text)
  (kiai-kernel--notice "info" (format "%s %s: %s" (kiai-t "Autopilot") (plist-get run :id) text)))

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
                 :prompt (format "%s\n\nThis is issue %s. Make the change in small, tested steps: add or update tests, and run them%s before you finish. Do not commit or push: kiAI makes the commit and the pull request."
                                 (plist-get run :goal) (plist-get run :issue)
                                 (if (string-empty-p test) "" (format " (`%s`)" test))))))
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
                         (seq-contains-p (plist-get r :checks) id))))
              kiai-autopilot--runs)))
    (when run
      (condition-case err
          (cond ((and (eq (plist-get run :pair) t)
                      (or (equal (plist-get run :task) id) (equal (plist-get run :remix) id)))
                 (kiai-autopilot--pair-work-ended run id))
                ((equal (plist-get run :task) id) (kiai-autopilot--work-ended run))
                ((equal (plist-get run :judge) id) (kiai-autopilot--judge-ended run))
                ((equal (plist-get run :picker) id) (kiai-autopilot--pick-ended run))
                ((eq (plist-get run :pair) t) (kiai-autopilot--pair-check-ended run id))
                (t (kiai-autopilot--check-ended run id)))
        (error (kiai-autopilot--wait-for-you run (kiai-t "Stopped: %s" (error-message-string err))))))))

(defun kiai-autopilot--work-ended (run)
  "The implementer of RUN ended its turn: have its work checked."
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
     (t (kiai-autopilot--check run tk)))))

(defun kiai-autopilot--last-check (run task)
  "The last check of RUN that looked at the work of TASK, or nil."
  (seq-find (lambda (c) (equal (plist-get c :parent) task))
            (reverse (delq nil (mapcar #'kiai-kernel--task (plist-get run :checks))))))

(defun kiai-autopilot--caught-up (run)
  "What RUN's work passed before it caught up with its base, or nil.
A plist: :head, the commit that passed; :ref, what was merged into it;
:check and :checker, the check that passed it; :files, the conflicts."
  (let ((c (plist-get run :caught_up))) (and (consp c) c)))

(defun kiai-autopilot--merge-note (tk up)
  "The request to check a merge, after the work of TK caught up (UP)."
  (format "This work passed the check of task %s, by %s. Since then, other work reached %s, and kiAI merged it into this work%s. Check that merge, not the whole work again: run the tests, and read what changed since that check (`git diff %s`). Both this work and what came from %s should still do what they did."
          (plist-get up :check) (plist-get up :checker) (plist-get up :ref)
          (if (string-empty-p (plist-get up :files)) ""
            (format "; %s resolved the conflicts in %s" (plist-get tk :agent) (plist-get up :files)))
          (plist-get up :head) (plist-get up :ref)))

(defun kiai-autopilot--check (run tk &optional note)
  "Have the work of TK, the implementer of RUN, checked.
NOTE, if given, ends the request to the verifier.  After the work
caught up with its base, the check is of that merge, by the agent
whose check passed the work when it can run."
  (let* ((up (kiai-autopilot--caught-up run))
         (pick (kiai-autopilot-pick "check" (plist-get tk :agent)
                                    (and up (not (string-empty-p (plist-get up :checker)))
                                         (plist-get up :checker)))))
    (when (and up (null note))
      (setq note (kiai-autopilot--merge-note tk up)))
    ;; Once: a later check, after a fix, looks at the whole work again.
    (plist-put run :caught_up :false)
    (if (null pick)
        (kiai-autopilot--wait-for-you run (kiai-t "No agent can check the work now"))
      ;; The check is given the issue, not the implementer's prompt: a
      ;; remix's prompt lists what an earlier check found, and a check
      ;; told of problems looks for them even where there are none.
      (let ((ck (kiai-team-verify (plist-get tk :id) (car pick) note (plist-get run :goal))))
        (kiai-autopilot--push run :checks (plist-get ck :id))
        (plist-put run :step "check")
        (kiai-autopilot--log run (kiai-t "Checking: %s" (cdr pick)))))))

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
       (plist-put run :step "ship")
       (kiai-autopilot--advance (plist-get run :id)))
      ("fail" (kiai-autopilot--rework run ck (kiai-t "The check found problems")))
      (_ (kiai-autopilot--wait-for-you
          run (if (equal (plist-get ck :status) "done")
                  (kiai-t "The check %s gave no verdict" id)
                (kiai-t "The check %s did not finish (%s)" id (plist-get ck :status))))))))

(defun kiai-autopilot--rework (run from what)
  "Record what task FROM found as an issue, and send RUN's work back.
WHAT says who found it."
  (let ((round (1+ (plist-get run :round)))
        (report (string-trim (plist-get from :summary))))
    (if (> round (plist-get run :rounds))
        (kiai-autopilot--wait-for-you run (kiai-t "%s, and %d rounds of fixes are used up" what (plist-get run :rounds)))
      (let ((ref (kiai-autopilot--open-issue
                  run (kiai-t "Problems in %s, round %d" (plist-get run :issue) round)
                  (format "%s\n\n%s" report
                          (kiai-t "Found by kiAI task %s (%s) for %s." (plist-get from :id)
                                  (plist-get from :agent) (plist-get run :issue))))))
        (kiai-autopilot--push run :issues ref)
        (plist-put run :found_by (plist-get from :role))
        (plist-put run :round round)
        (plist-put run :step "work")
        (kiai-autopilot--log run (kiai-t "%s, recorded as %s; fixing, round %d" what ref round))
        (when (kiai-autopilot--remix-due-p run from round)
          (kiai-autopilot--start-remix run from ref report))
        (kiai-kernel-send (plist-get run :task)
                          (format "%s (task %s, %s) found problems in your work, recorded as %s:\n\n%s\n\nFix them, run the tests again, and report what you changed."
                                  (plist-get from :role) (plist-get from :id) (plist-get from :agent) ref report))))))

;;;; The remix: another agent fixes a copy of the work

(defun kiai-autopilot--remix-due-p (run from round)
  "Non-nil if RUN, whose check FROM failed, is to be remixed in ROUND."
  (let ((s (kiai-autopilot-settings)))
    (and (not (equal (plist-get s :remix) "off"))
         (string-empty-p (plist-get run :remix))
         (equal (plist-get from :role) "verifier")
         ;; Before the work is shipped: then there is one branch to merge.
         (string-empty-p (plist-get run :branch))
         (>= round (plist-get s :remix-after)))))

(defun kiai-autopilot-rival (avoid)
  "The agent to remix the work of AVOID, or nil when none can run now.
:remix names it; with \"auto\", the least busy agent that can run, is
not a model on this computer and is not AVOID."
  (let* ((s (kiai-autopilot-settings))
         (set (plist-get s :remix))
         (allowed (plist-get s :agents))
         (ready (cl-remove-if-not
                 (lambda (a)
                   (let ((name (plist-get a :name)))
                     (and (plist-get a :available)
                          (string-empty-p (or (plist-get a :note) ""))
                          (not (equal name avoid))
                          (if (equal set "auto")
                              (and (not (kiai-autopilot--local-p name))
                                   (or (null allowed) (member name allowed)))
                            (equal name set)))))
                 (append (kiai-kernel-agents-view kiai-kernel--config) nil))))
    (car (sort (mapcar (lambda (a) (plist-get a :name)) ready)
               (lambda (a b) (< (kiai-autopilot--busy a) (kiai-autopilot--busy b)))))))

(defun kiai-autopilot--start-remix (run from ref report)
  "Give another agent a copy of RUN's work, with what FROM found (REPORT,
recorded as REF), to fix while the implementer fixes its own."
  (let* ((tk (kiai-kernel--task (plist-get run :task)))
         (agent (kiai-autopilot-rival (plist-get tk :agent)))
         (test (kiai-kernel--str kiai-kernel--config :test)))
    (if (null agent)
        (kiai-autopilot--log run (kiai-t "No other agent can remix the work now"))
      (let ((rt (kiai-kernel-create-task
                 :title (format "%s: %s" (kiai-t "Remix") (plist-get run :title))
                 :role "implementer" :agent agent :group (plist-get run :id)
                 ;; A copy of the work, measured against where it began.
                 :from (kiai-kernel-git-rev (plist-get tk :worktree) "HEAD") :base (plist-get tk :base)
                 :prompt (format "%s\n\nThis is a remix, for issue %s: this worktree holds the work of %s, and %s (task %s) found problems in it, recorded as %s:\n\n%s\n\nFix them in your own way: change or redo whatever you need. Add or update tests, and run them%s before you finish. Do not commit or push: kiAI makes the commit. %s is fixing its own copy at the same time, and kiAI keeps the better of the two."
                                 (plist-get run :goal) (plist-get run :issue) (plist-get tk :agent)
                                 (plist-get from :role) (plist-get from :id) ref report
                                 (if (string-empty-p test) "" (format " (`%s`)" test))
                                 (plist-get tk :agent)))))
        (plist-put run :remix (plist-get rt :id))
        (plist-put run :pair t)
        (plist-put run :pair_verdicts (vector "" ""))
        (plist-put run :pair_checks (vector "" ""))
        (kiai-autopilot--log run (kiai-t "Remix: %s fixes a copy of the work of %s at the same time (%s)"
                                         agent (plist-get tk :agent) (plist-get rt :id)))))))

(defun kiai-autopilot--track (run id)
  "0 if ID is the work of RUN's implementer, 1 if it is the remix, or nil."
  (cond ((equal id (plist-get run :task)) 0)
        ((equal id (plist-get run :remix)) 1)))

(defun kiai-autopilot--pair-work-ended (run id)
  "Task ID, one of the two attempts of RUN, ended its turn: check it."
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
     ((and last (equal (plist-get last :base) head))
      ;; It answered the problems without changing anything, and may be
      ;; right: the check looks again, with its answer, once in a run.
      (if (eq (plist-get run :disputed) t)
          (kiai-autopilot--drop run i (kiai-t "The fix of %s changed nothing" id))
        (kiai-autopilot--dispute run tk)))
     (t (kiai-autopilot--check run tk)))))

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
    (when verdict (kiai-autopilot--post run ck (kiai-autopilot--check-heading verdict)))
    (when i
      (aset (plist-get run :pair_verdicts) i (or verdict "none"))
      (aset (plist-get run :pair_checks) i id)
      (kiai-autopilot--log run (kiai-t "The check of %s: %s (%s)" (plist-get ck :parent)
                                       (or verdict (kiai-t "no verdict")) id)))
    (kiai-autopilot--pair-decide run)))

(defun kiai-autopilot--pair-decide (run)
  "Once both attempts of RUN are checked: keep one, or fix both again."
  (let ((v (append (plist-get run :pair_verdicts) nil)))
    (unless (member "" v)
      (let ((passed (cl-loop for x in v for i from 0 when (equal x "pass") collect i)))
        (pcase (length passed)
          (2 (kiai-autopilot--step-pick run))
          (1 (kiai-autopilot--keep run (car passed) (kiai-t "only it passed the check")))
          (_ (kiai-autopilot--pair-rework run)))))))

(defun kiai-autopilot--pair-rework (run)
  "Neither attempt of RUN passed: send each the problems its check found."
  (let ((round (1+ (plist-get run :round)))
        (v (plist-get run :pair_verdicts))
        sent)
    (if (> round (plist-get run :rounds))
        (kiai-autopilot--wait-for-you
         run (kiai-t "Neither attempt passed the check, and %d rounds of fixes are used up" (plist-get run :rounds)))
      (dotimes (i 2)
        (when (equal (aref v i) "fail")
          (let* ((ck (kiai-kernel--task (aref (plist-get run :pair_checks) i)))
                 (report (string-trim (plist-get ck :summary)))
                 (ref (kiai-autopilot--open-issue
                       run (kiai-t "Problems in %s, round %d" (plist-get run :issue) round)
                       (format "%s\n\n%s" report
                               (kiai-t "Found by kiAI task %s (%s) for %s." (plist-get ck :id)
                                       (plist-get ck :agent) (plist-get run :issue))))))
            (kiai-autopilot--push run :issues ref)
            (aset v i "")
            (setq sent t)
            (kiai-kernel-send (plist-get ck :parent)
                              (format "verifier (task %s, %s) found problems in your work, recorded as %s:\n\n%s\n\nFix them, run the tests again, and report what you changed."
                                      (plist-get ck :id) (plist-get ck :agent) ref report)))))
      (if (not sent)
          (kiai-autopilot--wait-for-you run (kiai-t "Neither attempt can go on"))
        (plist-put run :round round)
        (plist-put run :found_by "verifier")
        (plist-put run :step "work")
        (kiai-autopilot--log run (kiai-t "Neither attempt passed the check; fixing, round %d" round))))))

(defun kiai-autopilot--keep (run i why)
  "Go on with attempt I of RUN, because of WHY: it is the work from now on."
  (let ((winner (if (= i 0) (plist-get run :task) (plist-get run :remix))))
    (plist-put run :task winner)
    (plist-put run :pair :false)
    (kiai-autopilot--log run (kiai-t "Keeping the work of %s (%s): %s"
                                     (plist-get (kiai-kernel--task winner) :agent) winner why))
    (plist-put run :step "ship")
    (kiai-autopilot--advance (plist-get run :id))))

(defun kiai-autopilot-picker-role-text (base)
  "What the agent that compares two attempts is told; BASE is where both began."
  (format "You compare two attempts at the same issue, A and B, which both passed their checks: read the issue below and each attempt's changes (run `git diff %s BRANCH` for each branch below), and run the tests of each if you can. Pick the one that does what the issue asks more completely and correctly, with clearer code and tests; when they are equal, the smaller change. Do not change any file. Start your final answer with `PICK: A` or `PICK: B`, then give the reasons in a few lines."
          base))

(defun kiai-autopilot-pick-answer (text)
  "\"a\" or \"b\" from the answer TEXT of the agent that compares, or nil."
  (when (and (stringp text) (string-match "PICK:\\s-*\\*?\\*?\\s-*\\([AB]\\)\\b" text))
    (downcase (match-string 1 text))))

(defun kiai-autopilot--step-pick (run)
  "Both attempts of RUN passed: have an agent pick the better."
  (let* ((a (kiai-kernel--task (plist-get run :task)))
         (b (kiai-kernel--task (plist-get run :remix)))
         (pick (kiai-autopilot-pick "judge" (plist-get b :agent)))
         (checks (plist-get run :pair_checks)))
    (if (null pick)
        (kiai-autopilot--wait-for-you run (kiai-t "Both attempts passed, and no agent can compare them now"))
      (let ((pt (kiai-kernel-create-task
                 :title (format "%s: %s" (kiai-t "Pick") (plist-get run :title))
                 :role "picker" :agent (car pick) :group (plist-get run :id) :from (plist-get a :base)
                 :prompt (format "Pick the better of two attempts at issue %s:\n\n%s\n\nA: branch %s, by %s. Its check said:\n\n%s\n\nB: branch %s, by %s. Its check said:\n\n%s"
                                 (plist-get run :issue) (plist-get run :goal)
                                 (plist-get a :branch) (plist-get a :agent)
                                 (kiai-kernel--head (plist-get (kiai-kernel--task (aref checks 0)) :summary) 1500)
                                 (plist-get b :branch) (plist-get b :agent)
                                 (kiai-kernel--head (plist-get (kiai-kernel--task (aref checks 1)) :summary) 1500)))))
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
            (branch (kiai-autopilot-branch-name (plist-get run :type) (plist-get run :issue) (plist-get run :title))))
        (when github (kiai-autopilot--git-out kiai-kernel-root "fetch" "-q" "origin"))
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
          (let ((c (plist-get run :checks)))
            (kiai-autopilot--post run (kiai-kernel--task (aref c (1- (length c))))
                                  (kiai-autopilot--check-heading "pass"))))))
    (plist-put run :step "judge")
    (kiai-autopilot--advance (plist-get run :id))))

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
When that merges cleanly, the work is checked again; when it does not,
TK's agent resolves the conflicts first.  Then it goes round again:
check, commit, judge, merge."
  (let ((n (1+ (or (plist-get run :behind) 0)))
        (wt (plist-get tk :worktree)))
    (plist-put run :behind n)
    ;; What passed, so that the next check looks only at the merge.
    (let ((passed (kiai-autopilot--last-check run (plist-get tk :id))))
      (plist-put run :caught_up
                 (list :head (or (kiai-kernel-git-rev wt "HEAD") "") :ref ref
                       :check (or (plist-get passed :id) "") :checker (or (plist-get passed :agent) "")
                       :files "")))
    (if (> n 3)
        (kiai-autopilot--wait-for-you run (kiai-t "The work keeps falling behind %s" ref))
      (let ((r (kiai-kernel--git wt "-c" "user.name=kiAI" "-c" "user.email=kiai@localhost"
                                 "merge" "--no-edit" ref))
            (test (kiai-kernel--str kiai-kernel--config :test)))
        ;; From now on the work is measured against what it stands on.
        (kiai-kernel--update (plist-get tk :id) :base (kiai-kernel-git-rev wt ref))
        (if (kiai-kernel--ok r)
            (progn
              (kiai-autopilot--log run (kiai-t "Brought %s into the work, which had fallen behind" ref))
              (kiai-autopilot--check run tk))
          (let ((files (string-join (split-string (kiai-kernel--out (kiai-kernel--git wt "diff" "--name-only"
                                                                                       "--diff-filter=U"))
                                                  "\n" t)
                                    ", ")))
            (plist-put (kiai-autopilot--caught-up run) :files files)
            (plist-put run :step "work")
            (kiai-autopilot--log run (kiai-t "The work conflicts with %s, which moved on; %s resolves it (%s)"
                                             ref (plist-get tk :agent) files))
            (kiai-kernel-send (plist-get tk :id)
                              (format "Other work reached %s while you worked, and it conflicts with yours. kiAI merged %s into your worktree; these files have conflicts: %s.\n\nResolve them, keeping what both sides do, and run the tests%s. Do not commit: kiAI does."
                                      ref ref files (if (string-empty-p test) "" (format " (`%s`)" test))))))))))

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
     "## " (kiai-t "Related issues") "\n\n" (kiai-autopilot--refs run) "\n")))

(defun kiai-autopilot--step-judge (run &optional note)
  "Have RUN's work judged, or leave the merge to a person.
NOTE, if given, ends the request to the judge."
  (if (equal (plist-get run :merge) "human")
      (kiai-autopilot--finish run (kiai-t "Ready for you to merge: %s"
                                     (if (string-empty-p (plist-get run :pr)) (plist-get run :branch) (plist-get run :pr))))
    (let* ((tk (kiai-kernel--task (plist-get run :task)))
           (pick (kiai-autopilot-pick "judge" (plist-get tk :agent))))
      (if (null pick)
          (kiai-autopilot--wait-for-you run (kiai-t "No agent can judge the work now"))
        (let ((jt (kiai-kernel-create-task
                   :title (format "%s: %s" (kiai-t "Judge") (plist-get run :title))
                   :role "judge" :agent (car pick) :depends_on (vector (plist-get tk :id))
                   :parent (plist-get tk :id) :group (plist-get run :id)
                   :prompt (format "Decide whether %s should be merged into %s.\n\nThe issue, %s:\n\n%s\n\nThe last check said:\n\n%s\n\nChanged files: %s"
                                   (if (string-empty-p (plist-get run :pr)) (format "branch %s" (plist-get run :branch))
                                     (format "pull request %s" (plist-get run :pr)))
                                   (plist-get run :base) (plist-get run :issue) (plist-get run :goal)
                                   (let ((c (plist-get run :checks)))
                                     (kiai-kernel--head (plist-get (kiai-kernel--task (aref c (1- (length c)))) :summary) 1500))
                                   (concat (string-join (append (plist-get (plist-get tk :diffstat) :paths) nil) ", ")
                                           (if note (concat "\n\n" note) ""))))))
          (plist-put run :judge (plist-get jt :id))
          (plist-put run :step "judging")
          (kiai-autopilot--log run (kiai-t "Judging: %s" (cdr pick))))))))

(defun kiai-autopilot--judge-ended (run)
  "The judge of RUN ended: merge, or send the work back."
  (let* ((jt (kiai-kernel--task (plist-get run :judge)))
         (decision (and (equal (plist-get jt :status) "done") (kiai-autopilot-decision (plist-get jt :summary)))))
    (when decision
      (kiai-autopilot--post run jt (if (equal decision "yes") (kiai-t "Judge: merge") (kiai-t "Judge: do not merge"))))
    (pcase decision
      ("yes"
       (kiai-autopilot--log run (kiai-t "The judge said merge (%s)" (plist-get jt :id)))
       (plist-put run :step "merge")
       (kiai-autopilot--advance (plist-get run :id)))
      ("no"
       (plist-put run :judge "")
       (kiai-autopilot--rework run jt (kiai-t "The judge said do not merge")))
      (_ (kiai-autopilot--wait-for-you run (kiai-t "The judge %s gave no decision" (plist-get jt :id)))))))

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
      (unless (kiai-kernel--ok (kiai-kernel--git kiai-kernel-root "merge" "--squash" branch))
        ;; Other work was merged meanwhile and conflicts with this: leave
        ;; the checkout as it was, and bring that work in first.
        (kiai-kernel--git kiai-kernel-root "reset" "-q" "--merge")
        (let ((ref (plist-get run :base)))
          (kiai-autopilot--unship run)
          (throw 'kiai-autopilot--behind
                 (kiai-autopilot--catch-up run (kiai-kernel--task (plist-get run :task)) ref))))
      (kiai-autopilot--commit kiai-kernel-root (format "%s\n\n%s" (plist-get run :subject) body)))
    (kiai-kernel--git kiai-kernel-root "worktree" "remove" "--force" wt)
    (kiai-kernel--git kiai-kernel-root "branch" "-D" branch)
    (kiai-kernel--git kiai-kernel-root "worktree" "prune")
    (when (eq (plist-get run :github) t) (kiai-kernel--git kiai-kernel-root "fetch" "-q" "--prune" "origin"))
    (plist-put run :worktree "")
    (kiai-autopilot--finish run (kiai-t "Merged into %s%s" (plist-get run :base)
                                   (if (string-empty-p (plist-get run :pr)) "" (format " (%s)" (plist-get run :pr)))))))

(provide 'kiai-autopilot)
;;; kiai-autopilot.el ends here
