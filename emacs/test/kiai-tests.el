;;; kiai-tests.el --- Tests for kiai.el  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-tests.el -f ert-run-tests-batch-and-exit
;; With KIAI_TEST_WS set to a git repository, the live tests also talk to its kernel.

;;; Code:

(require 'ert)
(require 'kiai)

(ert-deftest kiai-upsert-replaces-or-appends ()
  (let ((l (list (list :id "a" :n 1) (list :id "b" :n 2))))
    (should (equal (mapcar (lambda (x) (plist-get x :n)) (kiai--upsert l (list :id "b" :n 3) :id)) '(1 3)))
    (should (equal (mapcar (lambda (x) (plist-get x :id)) (kiai--upsert l (list :id "c") :id)) '("a" "b" "c")))))

(ert-deftest kiai-compose-parts-reads-headers-and-body ()
  (with-temp-buffer
    (kiai-compose-mode)
    (insert "Title: 題\nAgent: codex\nAfter: t1, t2\n" kiai--separator "\n本文の 1 行目\n2 行目\n")
    (pcase-let ((`(,headers . ,body) (kiai--compose-parts)))
      (should (equal (cdr (assoc "Title" headers)) "題"))
      (should (equal (cdr (assoc "Agent" headers)) "codex"))
      (should (equal (kiai--split-list (cdr (assoc "After" headers))) ["t1" "t2"]))
      (should (equal body "本文の 1 行目\n2 行目")))))

(ert-deftest kiai-fontify-keeps-text ()
  (let ((s "use `git grep` and **bold** text"))
    (should (equal (substring-no-properties (kiai--fontify-text s)) s))
    (should (memq 'kiai-code (ensure-list (get-text-property 5 'face (kiai--fontify-text s)))))))

(ert-deftest kiai-duration-and-labels ()
  (should (equal (kiai--duration 0) ""))
  (should (equal (kiai--duration 42) "42s"))
  (should (equal (kiai--duration 125) "2m05s"))
  (should (equal (kiai--status-label "needs_you") "Needs you"))
  (should (equal (kiai--kind-label "decision") "Decision"))
  (let ((kiai-language 'ja))
    (should (equal (kiai--status-label "needs_you") "確認待ち"))
    (should (equal (kiai--kind-label "decision") "判断"))))

(ert-deftest kiai-hook-events-run-hooks ()
  (let* ((seen nil)
         (kiai-task-done-functions (list (lambda (ev) (push (plist-get (plist-get ev :task) :id) seen))))
         (conn (kiai--conn-create :root "/nonexistent" :name "x")))
    (kiai--run-hook conn (list :event "task.done" :payload (list :task (list :id "t1"))))
    (should (equal seen '("t1")))))

(defun kiai-tests--board (body)
  "Call BODY in a board of two tasks, with no kernel behind it."
  (let* ((root "/nonexistent/p")
         (conn (kiai--conn-create
                :root root :name "p" :branch "main"
                :agents (list (list :name "claude" :available t :note "" :local :false)
                              (list :name "local" :available t :note "" :local t))
                :tasks (list (list :id "t1" :title "Add retry" :agent "claude" :role "implementer"
                                   :status "done" :branch "kiai/t1" :tokens 284107 :check "pass"
                                   :checked_by "local" :summary "Changed fetch.\n\nRan the tests."
                                   :prompt "Add retry to fetch" :group "" :elapsed 61
                                   :created "2026-12-25T10:00:00+09:00")
                             (list :id "t2" :title "Verify: Add retry" :agent "local" :role "verifier"
                                   :status "running" :tokens 1500 :summary "" :check ""
                                   :prompt "Verify the work of task t1" :group "" :elapsed 5
                                   :created "2026-12-25T10:01:00+09:00"))))
         (kiai--conns (list (cons root conn)))
         (kiai-language 'en))
    (with-temp-buffer
      (kiai-board-mode)
      (setq kiai--root root)
      (kiai--redraw #'kiai--render-board)
      (funcall body))))

(defun kiai-tests--goto (id)
  "Move to the line of task ID in the board."
  (goto-char (point-min))
  (while (not (equal (get-text-property (point) 'kiai-item) id))
    (when (eobp) (error "No line for %s" id))
    (forward-line 1)))

(ert-deftest kiai-board-counts-tokens-and-peeks ()
  "The board says what each agent spent, and a peek shows a task's
branch, check, tokens and report under its line, as part of its item."
  (kiai-tests--board
   (lambda ()
     (should (string-match-p "^Tokens +claude 284 k +local 2 k (this computer)$" (buffer-string)))
     (should-not (string-search "Ran the tests." (buffer-string)))
     (kiai-tests--goto "t1")
     (kiai-toggle-peek)
     (should (equal (get-text-property (point) 'kiai-item) "t1"))
     (should (string-search "Branch kiai/t1   Check passed (local)   Tokens 284 k" (buffer-string)))
     (should (string-search "Ran the tests." (buffer-string)))
     ;; The lines of a peek belong to its task: commands act on it there too.
     (forward-line 1)
     (should (get-text-property (point) 'kiai-peek))
     (should (equal (kiai--task-at-point) "t1"))
     ;; A task with no report yet shows what it was asked.
     (kiai-toggle-peek-all)
     (should-not (string-search "Ran the tests." (buffer-string)))
     (kiai-toggle-peek-all)
     (should (string-search "Verify the work of task t1" (buffer-string)))
     (kiai-toggle-peek)
     (should-not (string-search "Ran the tests." (buffer-string))))))

(ert-deftest kiai-board-commands-take-the-region ()
  "With an active region, stop, start and delete act on each of its tasks."
  (kiai-tests--board
   (lambda ()
     (let ((sent nil)
           (transient-mark-mode t))
       (cl-letf (((symbol-function 'kiai--async)
                  (lambda (_conn method params &optional _ok) (push (list method (plist-get params :id)) sent)))
                 ((symbol-function 'yes-or-no-p) (lambda (_) t)))
         (kiai-tests--goto "t2")
         (call-interactively #'kiai-cancel)
         (should (equal sent '(("task.cancel" "t2"))))
         (setq sent nil)
         (goto-char (point-min))
         (set-mark (point))
         (goto-char (point-max))
         (activate-mark)
         (should (equal (kiai--region-tasks) '("t2" "t1")))
         (call-interactively #'kiai-delete)
         (should (equal (reverse sent) '(("task.delete" "t2") ("task.delete" "t1"))))
         ;; From Lisp, one id is as good as a list.
         (setq sent nil)
         (kiai-start "t1")
         (should (equal sent '(("task.start" "t1")))))))))

(ert-deftest kiai-dispatch-lists-and-finds-commands ()
  "Every command has one key in the list; yours are added as data."
  (let ((kiai-language 'en)
        (kiai-dispatch-groups (copy-tree kiai-dispatch-groups)))
    (should (eq (kiai-dispatch--command "A") 'kiai-autopilot))
    (should (eq (kiai-dispatch--command "TAB") 'kiai-toggle-peek))
    (should-not (kiai-dispatch--command "Z"))
    ;; No key twice, and each command exists and has the same key on the board.
    (let ((keys (apply #'append (mapcar (lambda (g) (mapcar #'car (cdr g))) kiai-dispatch-groups))))
      (should (equal keys (seq-uniq keys))))
    (dolist (g kiai-dispatch-groups)
      (dolist (e (cdr g))
        (should (commandp (nth 2 e)))
        ;; Asking is about code, not about a task of the board.
        (unless (equal (car g) "Ask")
          (should (eq (keymap-lookup kiai-board-mode-map (car e)) (nth 2 e))))))
    (let ((text (kiai-dispatch--text 200)))
      (should (string-match-p "^Tasks +This task +Look +Memory +Ask$" (car (split-string text "\n"))))
      (should (string-search "Autopilot..." text))
      ;; A narrow window puts the groups under each other.
      (should (> (length (split-string (kiai-dispatch--text 40) "\n")) (length (split-string text "\n")))))
    (kiai-dispatch-add "Mine" "x" "Explain this" #'ignore)
    (should (eq (kiai-dispatch--command "x") 'ignore))
    (kiai-dispatch-add "Tasks" "x" "Explain that" #'undefined)
    (should (eq (kiai-dispatch--command "x") 'undefined))
    (should (null (cdr (assoc "Mine" kiai-dispatch-groups))))
    (cl-letf (((symbol-function 'read-key-sequence-vector) (lambda (&rest _) (kbd "x")))
              ((symbol-function 'undefined) (lambda () (interactive) (throw 'ran 'yes))))
      (should (eq (catch 'ran (kiai-dispatch)) 'yes)))))

(ert-deftest kiai-context-adds-the-function-around-point ()
  "A question from code takes the text of a short function with it."
  (let ((file (make-temp-file "kiai-ctx" nil ".el")))
    (unwind-protect
        (with-current-buffer (find-file-noselect file)
          (emacs-lisp-mode)
          (insert "(defun one ()\n  1)\n\n(defun two (x)\n  (when x\n    (* 2 x)))\n")
          (goto-char (point-min))
          (search-forward "(* 2")
          (let ((ctx (kiai-context nil nil (file-name-directory file))))
            (should (string-search "line 6 (in `two`)" ctx))
            (should (string-search "- The function around it, lines 4-6:" ctx))
            (should (string-search "```el\n(defun two (x)\n  (when x\n    (* 2 x)))\n```" ctx))
            (should-not (string-search "defun one" ctx)))
          ;; A long function goes by its name only, and so with 0.
          (let ((kiai-context-defun-lines 2))
            (should-not (string-search "```" (kiai-context nil nil (file-name-directory file)))))
          (let ((kiai-context-defun-lines 0))
            (should-not (string-search "```" (kiai-context nil nil (file-name-directory file)))))
          ;; The region is what you chose: it goes, not the function.
          (let ((ctx (kiai-context (point-min) (+ (point-min) 13) (file-name-directory file))))
            (should (string-search "```el\n(defun one ()\n```" ctx))
            (should-not (string-search "The function around it" ctx)))
          (set-buffer-modified-p nil)
          (kill-buffer))
      (delete-file file))))

(ert-deftest kiai-requests-are-one-form ()
  "`kiai-define-request' makes a command, and puts it in the list of
commands; the command asks with the context, of the agent it names."
  (let ((kiai-dispatch-groups (copy-tree kiai-dispatch-groups))
        (asked nil))
    (should (eq (kiai-dispatch--command "E") 'kiai-explain))
    (should (commandp 'kiai-write-tests))
    (eval '(kiai-define-request kiai-tests--names
             "Ask for better names.\nIn the code at point."
             :prompt "Suggest better names." :agent local :key "N")
          t)
    (should (commandp 'kiai-tests--names))
    (should (eq (kiai-dispatch--command "N") 'kiai-tests--names))
    (should (equal (nth 1 (assoc "N" (cdr (assoc "Ask" kiai-dispatch-groups)))) "Ask for better names."))
    (should-error (macroexpand '(kiai-define-request kiai-tests--none "No prompt.")))
    (kiai-tests--board
     (lambda ()
       (cl-letf (((symbol-function 'kiai-call)
                  (lambda (method params) (push (cons method params) asked) (list :id "t9")))
                 ((symbol-function 'kiai-show-task) (lambda (id &optional _other) (push (list 'shown id) asked))))
         (should (equal (kiai-local-agent) "local"))
         (should (equal (kiai-tests--names) "t9"))
         (let ((sent (cdr (assoc "task.create" asked))))
           (should (equal (plist-get sent :agent) "local"))
           (should (equal (plist-get sent :role) "general"))
           (should (string-prefix-p "Suggest better names." (plist-get sent :prompt))))
         (should (member '(shown "t9") asked))
         ;; Steps in a row: each waits for the one before.
         (setq asked nil)
         (let ((n 0))
           (cl-letf (((symbol-function 'kiai-call)
                      (lambda (_method params)
                        (push params asked)
                        (list :id (format "p%d" (cl-incf n))))))
             (should (equal (kiai-pipeline '("Build it" :role "implementer")
                                           "Look at it"
                                           '("Review it" :agent "local" :role "reviewer"))
                            '("p1" "p2" "p3")))))
         (let ((sent (reverse asked)))
           (should (equal (mapcar (lambda (p) (append (plist-get p :depends_on) nil)) sent)
                          '(nil ("p1") ("p2"))))
           (should (equal (mapcar (lambda (p) (plist-get p :role)) sent) '("implementer" "" "reviewer")))
           (should (equal (plist-get (nth 2 sent) :agent) "local"))))))))

(defvar kiai-tests-ws (getenv "KIAI_TEST_WS"))

(ert-deftest kiai-live-board-and-memory ()
  (skip-unless kiai-tests-ws)
  (let ((kiai-load-project-extensions nil))
    (kiai kiai-tests-ws)
    (let ((conn (kiai--conn)))
      (should (kiai--conn-process conn))
      (with-current-buffer (format "*kiai: %s*" (kiai--conn-name conn))
        (should (derived-mode-p 'kiai-board-mode))
        (should (string-match-p "^Agents " (buffer-string)))
        (should-not (buffer-modified-p)))
      (should (listp (kiai-call "memory.list" (list :kind "")))))))

(ert-deftest kiai-live-task-buffer-renders-transcript ()
  (skip-unless kiai-tests-ws)
  (let ((kiai-load-project-extensions nil))
    (kiai kiai-tests-ws)
    (let* ((conn (kiai--conn))
           (done (seq-find (lambda (x) (equal (plist-get x :status) "done")) (kiai--conn-tasks conn))))
      (skip-unless done)
      (kiai-show-task (plist-get done :id))
      (should (derived-mode-p 'kiai-task-mode))
      (should (string-match-p "^Request$" (buffer-string))))))

(provide 'kiai-tests)
;;; kiai-tests.el ends here
