;;; kiai-stats.el --- What kiAI measured in a project  -*- lexical-binding: t; -*-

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

;; kiAI keeps every task of a project and every run of its autopilot.
;; This file reads that record: how long each agent took in each role
;; and how many tokens it reported, how often a check failed work, how
;; many runs ended with no round of fixes, and how often plan B, the
;; remix, was kept.  `kiai stats' prints it and M-x kiai-stats shows
;; it; no agent is asked, so it costs no tokens.
;;
;; The autopilot uses one of these numbers itself.  With :remix "auto",
;; it starts no plan B by a model on this computer in a project where
;; the last `kiai-stats-plan-b-tries' of them were not kept
;; (`kiai-stats-plan-b-off-p'): checking an attempt that is not kept
;; spends an agent's tokens for nothing.  And between two agents it
;; would otherwise choose alike, it takes the one whose finished work
;; of that kind was not the slower here (`kiai-stats-slower').
;;
;; The numbers are those of one project on one computer, with the agents
;; that ran there.  They say what happened, not which agent is better:
;; the agents did different work.
;;
;; `kiai-stats-all' and what it calls run in the kernel.  `kiai-stats-text'
;; needs nothing of the kernel: a front end calls it with the answer.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)

(defvar kiai-kernel--tasks)
(defvar kiai-autopilot--runs)
(declare-function kiai-team-verdict "kiai-team")
(declare-function kiai-autopilot--local-p "kiai-autopilot")

(defconst kiai-stats-plan-b-tries 5
  "How many plan Bs in a row must not be kept before kiAI starts no more.
See `kiai-stats-plan-b-off-p'.")

(defconst kiai-stats--roles '("implementer" "verifier" "judge" "picker" "resolver" "journal")
  "The roles, in the order `kiai-stats-agents' lists them; others follow.")

;;;; Reading the record

(defun kiai-stats--num (plist key)
  "KEY of PLIST if it is a number, else 0."
  (let ((v (plist-get plist key))) (if (numberp v) v 0)))

(defun kiai-stats--median (numbers)
  "The median of NUMBERS, or nil when there are none."
  (when numbers
    (let* ((s (sort (copy-sequence numbers) #'<))
           (n (length s))
           (m (/ n 2)))
      (if (cl-oddp n) (nth m s) (/ (+ (nth (1- m) s) (nth m s)) 2.0)))))

(defun kiai-stats--time (iso)
  "The time ISO, as the kernel writes it, in seconds; or nil."
  (and (stringp iso) (not (string-empty-p iso))
       (ignore-errors (float-time (date-to-time iso)))))

(defun kiai-stats-agents (tasks)
  "What each agent did in each role in TASKS: a list of plists.
Only a task that is done and took time counts.  :seconds and :tokens
are medians over those tasks; :tokens are what the agent reported.  Of
the checks, :verdicts is how many gave a verdict and :failed how many
of those failed the work."
  (let ((groups (make-hash-table :test #'equal))
        keys)
    (dolist (tk tasks)
      (when (and (equal (plist-get tk :status) "done") (> (kiai-stats--num tk :elapsed) 0))
        (let ((key (cons (or (plist-get tk :agent) "") (or (plist-get tk :role) ""))))
          (unless (gethash key groups) (push key keys))
          (push tk (gethash key groups)))))
    (mapcar
     (lambda (key)
       (let* ((ts (gethash key groups))
              (verdicts (and (equal (cdr key) "verifier")
                             (delq nil (mapcar (lambda (tk) (kiai-team-verdict (plist-get tk :summary))) ts)))))
         (list :agent (car key) :role (cdr key) :tasks (length ts)
               :seconds (kiai-stats--median (mapcar (lambda (tk) (kiai-stats--num tk :elapsed)) ts))
               :tokens (kiai-stats--median (mapcar (lambda (tk) (kiai-stats--num tk :tokens)) ts))
               :verdicts (length verdicts)
               :failed (cl-count "fail" verdicts :test #'equal))))
     (sort keys
           (lambda (a b)
             (let ((ra (or (cl-position (cdr a) kiai-stats--roles :test #'equal) 99))
                   (rb (or (cl-position (cdr b) kiai-stats--roles :test #'equal) 99)))
               (cond ((/= ra rb) (< ra rb))
                     ((not (equal (cdr a) (cdr b))) (string< (cdr a) (cdr b)))
                     (t (string< (car a) (car b))))))))))

(defun kiai-stats--fixes (run)
  "How many rounds of fixes RUN took.
A run recorded before kiAI counted them has only those of the work it
kept."
  (if (numberp (plist-get run :fixes)) (plist-get run :fixes) (kiai-stats--num run :round)))

(defun kiai-stats--run-seconds (run)
  "From the start of RUN to the last thing it logged, in seconds; or nil."
  (let* ((log (append (plist-get run :log) nil))
         (from (kiai-stats--time (plist-get run :created)))
         (to (kiai-stats--time (plist-get (car (last log)) :ts))))
    (and from to (>= to from) (- to from))))

(defun kiai-stats-runs (runs)
  "How the autopilot's RUNS went: a plist.
A run is :done when it was merged, or is ready for a person to merge;
:no_fix of those took no round of fixes.  :seconds is the median time
of the done ones, from their start to their end."
  (let ((done (seq-filter (lambda (r) (equal (plist-get r :status) "done")) runs)))
    (list :runs (length runs)
          :done (length done)
          :needs_you (cl-count "needs_you" runs :key (lambda (r) (plist-get r :status)) :test #'equal)
          :stopped (cl-count "stopped" runs :key (lambda (r) (plist-get r :status)) :test #'equal)
          :no_fix (cl-count-if (lambda (r) (= 0 (kiai-stats--fixes r))) done)
          :seconds (kiai-stats--median (delq nil (mapcar #'kiai-stats--run-seconds done))))))

(defun kiai-stats--plan-bs (runs tasks &optional local)
  "The plan Bs of RUNS that are decided, oldest first: t for one kept, else nil.
TASKS are the tasks of the project.  With LOCAL, only those a model on
this computer made."
  (let (out)
    (dolist (r runs)
      (let* ((id (plist-get r :remix))
             (tk (and (stringp id) (not (string-empty-p id))
                      (cl-find id tasks :key (lambda (x) (plist-get x :id)) :test #'equal))))
        (when (and tk
                   ;; While both attempts are at work, nothing is decided.
                   (not (eq (plist-get r :pair) t))
                   (or (not local) (kiai-autopilot--local-p (plist-get tk :agent))))
          (push (equal (plist-get r :task) id) out))))
    (nreverse out)))

(defun kiai-stats-plan-b (runs tasks)
  "How often plan B was kept in RUNS, with the project's TASKS: a plist."
  (let ((all (kiai-stats--plan-bs runs tasks)))
    (list :tried (length all) :kept (cl-count t all))))

(defun kiai-stats-plan-b-off-p ()
  "Non-nil when this project's record says not to start a plan B.
That is when the last `kiai-stats-plan-b-tries' plan Bs that a model on
this computer made were decided, and none of them was kept.  One that
is kept later, started by :remix \"local\" or by an agent in the cloud,
does not count here; so the way back is :remix \"local\", or `kiai rm'
of the old tasks."
  (let ((last (last (kiai-stats--plan-bs kiai-autopilot--runs kiai-kernel--tasks t)
                    kiai-stats-plan-b-tries)))
    (and (= (length last) kiai-stats-plan-b-tries)
         (not (memq t last)))))

(defun kiai-stats-all ()
  "What kiAI measured in this project: a plist, for the request `stats'."
  (let* ((tasks kiai-kernel--tasks)
         (runs kiai-autopilot--runs)
         (first (car (sort (delq nil (mapcar (lambda (x) (let ((c (plist-get x :created)))
                                                            (and (stringp c) (not (string-empty-p c)) c)))
                                             (append tasks runs)))
                           #'string<))))
    (list :since (or first "")
          :tasks (length tasks)
          :runs (kiai-stats-runs runs)
          :plan_b (append (kiai-stats-plan-b runs tasks)
                          (list :off (if (kiai-stats-plan-b-off-p) t :false)
                                :tries kiai-stats-plan-b-tries))
          :agents (vconcat (kiai-stats-agents tasks)))))

;;;; A tie between agents

(defconst kiai-stats-enough 3
  "Finished tasks of an agent in a role before their median time counts.")

(defconst kiai-stats-slower 1.5
  "An agent is slower when its median time is this many times the fastest.")

(defun kiai-stats-slower (role agents)
  "Those of AGENTS measured as slower in ROLE than the fastest of them.
Only agents with `kiai-stats-enough' finished tasks in ROLE in this
project are compared: one not yet measured is never called slower, and
neither is one measured alone.  The autopilot uses it between agents
it would otherwise choose alike, and for nothing else: who can run,
:roles, :verify, independence and how busy an agent is come first."
  (let* ((timed (delq nil (mapcar (lambda (r)
                                    (and (equal (plist-get r :role) role)
                                         (member (plist-get r :agent) agents)
                                         (>= (plist-get r :tasks) kiai-stats-enough)
                                         (cons (plist-get r :agent) (plist-get r :seconds))))
                                  (kiai-stats-agents kiai-kernel--tasks))))
         (best (and (cdr timed) (apply #'min (mapcar #'cdr timed)))))
    (and best
         (mapcar #'car (seq-filter (lambda (x) (> (cdr x) (* kiai-stats-slower best))) timed)))))

;;;; Showing it

(defun kiai-stats--minutes (seconds)
  "SECONDS as minutes, for a table; a dash when nil."
  (if (numberp seconds) (format "%.1f min" (/ seconds 60.0)) "-"))

(defun kiai-stats--count (tokens)
  "TOKENS for a table: 1234567 as 1.2M, 12345 as 12k; a dash when nil."
  (cond ((not (numberp tokens)) "-")
        ((>= tokens 1000000) (format "%.1fM" (/ tokens 1000000.0)))
        ((>= tokens 1000) (format "%dk" (round (/ tokens 1000.0))))
        (t (format "%d" (round tokens)))))

(defun kiai-stats-text (s)
  "The answer S of the request `stats', as the text `kiai stats' prints."
  (let* ((runs (plist-get s :runs))
         (pb (plist-get s :plan_b))
         (agents (append (plist-get s :agents) nil))
         (n (kiai-stats--num runs :runs))
         (done (kiai-stats--num runs :done))
         (since (let ((v (plist-get s :since))) (if (and (stringp v) (>= (length v) 10)) (substring v 0 10) "")))
         (lines nil))
    (if (and (= n 0) (null agents))
        "kiAI has no record of this project yet: nothing has run here."
      (push (format "kiAI's own record of this project: %d tasks%s"
                    (kiai-stats--num s :tasks)
                    (if (string-empty-p since) "" (format ", since %s" since)))
            lines)
      (push "" lines)
      (when (> n 0)
        (push (format "Runs of the autopilot: %d.  Done (merged, or ready for you to merge): %d.%s%s"
                      n done
                      (if (> (kiai-stats--num runs :needs_you) 0)
                          (format "  Waiting for you: %d." (plist-get runs :needs_you)) "")
                      (if (> (kiai-stats--num runs :stopped) 0)
                          (format "  Stopped: %d." (plist-get runs :stopped)) ""))
              lines)
        (when (> done 0)
          (push (format "  Done with no round of fixes: %d of %d.  From start to end: %s (median)."
                        (kiai-stats--num runs :no_fix) done
                        (kiai-stats--minutes (plist-get runs :seconds)))
                lines))
        (when (> (kiai-stats--num pb :tried) 0)
          (push (format "  Plan B (the remix): kept %d of %d.%s"
                        (kiai-stats--num pb :kept) (plist-get pb :tried)
                        (if (eq (plist-get pb :off) t)
                            (format "  The last %d on this computer were not kept, so kiAI starts none here (:remix \"local\" starts them all the same)."
                                    (kiai-stats--num pb :tries))
                          ""))
                lines))
        (push "" lines))
      (when agents
        (push (format "%-10s %-12s %5s  %11s  %13s" "Agent" "Role" "Tasks" "Median time" "Median tokens") lines)
        (dolist (a agents)
          (push (string-trim-right
                 (format "%-10s %-12s %5d  %11s  %13s  %s"
                         (plist-get a :agent)
                         (let ((r (plist-get a :role))) (if (string-empty-p (or r "")) "-" r))
                         (kiai-stats--num a :tasks)
                         (kiai-stats--minutes (plist-get a :seconds))
                         (kiai-stats--count (plist-get a :tokens))
                         (if (> (kiai-stats--num a :verdicts) 0)
                             (format "failed the work %d of %d times" (kiai-stats--num a :failed) (plist-get a :verdicts))
                           "")))
                lines))
        (push "" lines)
        (push "Tasks that are done; the tokens are what each agent reported.  This is what happened here, with different work for each agent: it does not say which agent is better." lines))
      (string-join (nreverse lines) "\n"))))

(provide 'kiai-stats)

;;; kiai-stats.el ends here
