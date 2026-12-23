;;; kiai-stats-tests.el --- Tests of kiAI's own measurements  -*- lexical-binding: t; -*-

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

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'kiai-kernel)
(require 'kiai-stats)

(defun kiai-stats-test--task (id agent role seconds tokens &rest more)
  "A task that is done: ID by AGENT in ROLE, SECONDS long, with TOKENS; then MORE."
  (append (list :id id :agent agent :role role :status "done" :elapsed seconds :tokens tokens
                :created "2026-12-24T10:00:00+09:00")
          more))

(defun kiai-stats-test--run (id status &rest more)
  "A run of the autopilot: ID in STATUS; then MORE."
  (append (list :id id :status status :created "2026-12-24T10:00:00+09:00"
                :log (vector (list :ts "2026-12-24T10:00:00+09:00" :text "Started")
                             (list :ts "2026-12-24T10:20:00+09:00" :text "Merged into main")))
          more))

(ert-deftest kiai-stats-medians ()
  (should-not (kiai-stats--median nil))
  (should (= (kiai-stats--median '(5)) 5))
  (should (= (kiai-stats--median '(9 1 5)) 5))
  (should (= (kiai-stats--median '(4 1 3 2)) 2.5)))

(ert-deftest kiai-stats-counts-what-each-agent-did-in-each-role ()
  "Tasks that are done are counted by agent and role; of the checks, how
many failed the work."
  (let* ((tasks (list (kiai-stats-test--task "t1" "claude" "implementer" 240 500000)
                      (kiai-stats-test--task "t2" "claude" "implementer" 120 300000)
                      (kiai-stats-test--task "t3" "claude" "implementer" 600 900000)
                      (kiai-stats-test--task "t4" "codex" "verifier" 300 120000 :summary "VERDICT: FAIL\n\nfoo")
                      (kiai-stats-test--task "t5" "codex" "verifier" 100 80000 :summary "VERDICT: PASS")
                      ;; No verdict: counted as a task, not as a verdict.
                      (kiai-stats-test--task "t6" "codex" "verifier" 200 90000 :summary "I could not tell.")
                      (kiai-stats-test--task "t7" "local" "judge" 20 2000 :summary "MERGE: yes")
                      ;; Not done, or took no time: left out.
                      (append (list :status "stopped") (kiai-stats-test--task "t8" "claude" "implementer" 50 1))
                      (list :id "t9" :agent "claude" :role "implementer" :status "done" :elapsed 0.0 :tokens 0)
                      (kiai-stats-test--task "t10" "gemini" "" 60 1000)))
         (rows (kiai-stats-agents tasks)))
    ;; The roles in the order of the work, then the others.
    (should (equal (mapcar (lambda (r) (cons (plist-get r :agent) (plist-get r :role))) rows)
                   '(("claude" . "implementer") ("codex" . "verifier") ("local" . "judge") ("gemini" . ""))))
    (let ((impl (nth 0 rows)) (check (nth 1 rows)))
      (should (= (plist-get impl :tasks) 3))
      (should (= (plist-get impl :seconds) 240))
      (should (= (plist-get impl :tokens) 500000))
      (should (= (plist-get impl :verdicts) 0))
      (should (= (plist-get check :tasks) 3))
      (should (= (plist-get check :seconds) 200))
      (should (= (plist-get check :verdicts) 2))
      (should (= (plist-get check :failed) 1)))))

(ert-deftest kiai-stats-counts-how-the-runs-went ()
  (let* ((runs (list (kiai-stats-test--run "a1" "done" :fixes 0)
                     (kiai-stats-test--run "a2" "done" :fixes 2)
                     ;; A run recorded before :fixes: its rounds.
                     (kiai-stats-test--run "a3" "done" :round 0)
                     (kiai-stats-test--run "a4" "needs_you" :fixes 3)
                     (kiai-stats-test--run "a5" "stopped")
                     (kiai-stats-test--run "a6" "running")))
         (s (kiai-stats-runs runs)))
    (should (= (plist-get s :runs) 6))
    (should (= (plist-get s :done) 3))
    (should (= (plist-get s :needs_you) 1))
    (should (= (plist-get s :stopped) 1))
    (should (= (plist-get s :no_fix) 2))
    ;; From the start to the last line of the log: 20 minutes.
    (should (= (plist-get s :seconds) 1200))
    (should-not (plist-get (kiai-stats-runs nil) :seconds))))

(ert-deftest kiai-stats-plan-b-kept-or-not ()
  "A plan B counts once it is decided; it was kept when its task became
the work of the run."
  (let ((tasks (list (list :id "t1" :agent "claude") (list :id "r1" :agent "local")
                     (list :id "t2" :agent "claude") (list :id "r2" :agent "local")
                     (list :id "t3" :agent "claude") (list :id "r3" :agent "codex")
                     (list :id "t4" :agent "claude") (list :id "r4" :agent "local")))
        (runs (list (list :id "a1" :task "r1" :remix "r1" :pair :false)   ; kept
                    (list :id "a2" :task "t2" :remix "r2" :pair :false)   ; not kept
                    (list :id "a3" :task "t3" :remix "r3" :pair :false)   ; not kept, by an agent in the cloud
                    (list :id "a4" :task "t4" :remix "r4" :pair t)        ; both still at work
                    (list :id "a5" :task "t5" :remix "" :pair :false))))  ; no plan B
    (cl-letf (((symbol-function 'kiai-autopilot--local-p) (lambda (a) (equal a "local"))))
      (should (equal (kiai-stats-plan-b runs tasks) '(:tried 3 :kept 1)))
      (should (equal (kiai-stats--plan-bs runs tasks) '(t nil nil)))
      (should (equal (kiai-stats--plan-bs runs tasks t) '(t nil))))))

(ert-deftest kiai-stats-stops-plan-b-that-is-never-kept ()
  "No plan B by a model on this computer once the last five were not kept."
  (cl-letf (((symbol-function 'kiai-autopilot--local-p) (lambda (a) (equal a "local"))))
    (let* ((n 0)
           (run (lambda (kept agent)
                  (setq n (1+ n))
                  (list (list :id (format "a%d" n) :task (if kept (format "r%d" n) (format "t%d" n))
                              :remix (format "r%d" n) :pair :false)
                        (list :id (format "r%d" n) :agent agent))))
           (record (lambda (&rest specs)
                     (let ((pairs (mapcar (lambda (s) (funcall run (car s) (cadr s))) specs)))
                       (cons (mapcar #'car pairs) (mapcar #'cadr pairs)))))
           (off (lambda (r) (let ((kiai-autopilot--runs (car r)) (kiai-kernel--tasks (cdr r)))
                              (kiai-stats-plan-b-off-p)))))
      ;; No record, or a short one: plan B goes on.
      (should-not (funcall off (funcall record)))
      (should-not (funcall off (funcall record '(nil "local") '(nil "local") '(nil "local") '(nil "local"))))
      ;; Five in a row that were not kept.
      (should (funcall off (funcall record '(nil "local") '(nil "local") '(nil "local") '(nil "local") '(nil "local"))))
      ;; One of the last five was kept.
      (should-not (funcall off (funcall record '(nil "local") '(nil "local") '(t "local") '(nil "local")
                                        '(nil "local") '(nil "local"))))
      ;; An older one that was kept does not count.
      (should (funcall off (funcall record '(t "local") '(nil "local") '(nil "local") '(nil "local")
                                    '(nil "local") '(nil "local"))))
      ;; Those of an agent in the cloud say nothing about the local model.
      (should-not (funcall off (funcall record '(nil "codex") '(nil "codex") '(nil "codex") '(nil "codex")
                                        '(nil "codex") '(nil "local")))))))

(ert-deftest kiai-stats-prints-the-record ()
  (should (equal (kiai-stats-text '(:since "" :tasks 0 :runs (:runs 0 :done 0) :plan_b (:tried 0 :kept 0) :agents []))
                 "kiAI has no record of this project yet: nothing has run here."))
  (let ((text (kiai-stats-text
               (list :since "2026-12-24T01:11:33+09:00" :tasks 27
                     :runs (list :runs 7 :done 6 :needs_you 1 :stopped 0 :no_fix 5 :seconds 852.0)
                     :plan_b (list :tried 6 :kept 0 :off t :tries 5)
                     :agents (vector (list :agent "claude" :role "implementer" :tasks 7 :seconds 229.0
                                           :tokens 320000 :verdicts 0 :failed 0)
                                     (list :agent "codex" :role "verifier" :tasks 9 :seconds 288.8
                                           :tokens 1200000 :verdicts 9 :failed 2)
                                     (list :agent "local" :role "" :tasks 1 :seconds 30 :tokens 900
                                           :verdicts 0 :failed 0))))))
    (dolist (s '("kiAI's own record of this project: 27 tasks, since 2026-12-24"
                 "Runs of the autopilot: 7.  Done (merged, or ready for you to merge): 6.  Waiting for you: 1."
                 "Done with no round of fixes: 5 of 6.  From start to end: 14.2 min (median)."
                 "Plan B (the remix): kept 0 of 6.  The last 5 on this computer were not kept, so kiAI starts none here"
                 "claude     implementer      7      3.8 min           320k"
                 "codex      verifier         9      4.8 min           1.2M  failed the work 2 of 9 times"
                 "local      -                1      0.5 min            900"
                 "it does not say which agent is better"))
      (should (string-search s text)))
    (should-not (string-search "Stopped:" text))))

(defun kiai-stats-test--timed (&rest rows)
  "Tasks from ROWS of (AGENT ROLE STATUS SECONDS TOKENS)."
  (mapcar (lambda (r) (list :agent (nth 0 r) :role (nth 1 r) :status (nth 2 r)
                            :elapsed (nth 3 r) :tokens (nth 4 r)))
          rows))

(ert-deftest kiai-stats-calls-slower-only-what-was-measured ()
  "An agent is slower when its median is well above the fastest one's;
one not yet measured is never slower, and one agent alone is not."
  (let ((kiai-kernel--tasks
         (kiai-stats-test--timed '("a" "verifier" "done" 300.0 1) '("a" "verifier" "done" 310.0 1)
                                 '("a" "verifier" "done" 290.0 1) '("b" "verifier" "done" 100.0 1)
                                 '("b" "verifier" "done" 110.0 1) '("b" "verifier" "done" 90.0 1)
                                 '("c" "verifier" "done" 900.0 1) '("d" "verifier" "done" 120.0 1)
                                 '("d" "verifier" "done" 120.0 1) '("d" "verifier" "done" 120.0 1))))
    (should (equal (kiai-stats-slower "verifier" '("a" "b" "c" "d")) '("a")))
    (should-not (kiai-stats-slower "verifier" '("a" "c")))
    (should-not (kiai-stats-slower "judge" '("a" "b")))))

(ert-deftest kiai-stats-breaks-a-tie-between-agents ()
  "Between two agents the autopilot would choose alike, the one whose
finished checks were faster checks; :verify and a busy agent still
come first."
  (let* ((home (make-temp-file "kiai-st-home-" t))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (kiai-language 'en)
         (config (lambda (&rest more)
                   (kiai-kernel--merge (kiai-kernel-default-config)
                                       (append (list :agents '(:one (:command "git") :two (:command "git"))
                                                     :auto '(:agents ("one" "two")))
                                               more))))
         (kiai-kernel--config (funcall config))
         (slow (kiai-stats-test--timed '("one" "verifier" "done" 300.0 1) '("one" "verifier" "done" 300.0 1)
                                       '("one" "verifier" "done" 300.0 1) '("two" "verifier" "done" 100.0 1)
                                       '("two" "verifier" "done" 100.0 1) '("two" "verifier" "done" 100.0 1)))
         (kiai-kernel--tasks nil))
    (should (equal (car (kiai-autopilot-pick "check")) "one"))
    (setq kiai-kernel--tasks slow)
    (should (equal (car (kiai-autopilot-pick "check")) "two"))
    ;; What was measured of checks says nothing of implementing.
    (let ((kiai-kernel--config (funcall config :roles '(:implementer "one"))))
      (should (equal (car (kiai-autopilot-pick "implement")) "one")))
    ;; The agent :verify names checks, slower or not.
    (let ((kiai-kernel--config (funcall config :verify "one")))
      (should (equal (car (kiai-autopilot-pick "check")) "one")))
    ;; A task at work outweighs it.
    (setq kiai-kernel--tasks (append slow (kiai-stats-test--timed '("two" "verifier" "running" 0.0 0))))
    (should (equal (car (kiai-autopilot-pick "check")) "one"))))

(provide 'kiai-stats-tests)
;;; kiai-stats-tests.el ends here
