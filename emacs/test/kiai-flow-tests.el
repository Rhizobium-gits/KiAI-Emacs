;;; kiai-flow-tests.el --- Tests for what needs you, the sidebar and the quick window  -*- lexical-binding: t; -*-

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

;; Run: emacs -Q --batch -L . -l test/kiai-flow-tests.el -f ert-run-tests-batch-and-exit
;;
;; No kernel is needed: the connections here are made up.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'kiai)

(defmacro kiai-test--with-project (tasks perms &rest body)
  "Run BODY with one made-up connected project holding TASKS and PERMS.
CONN is bound to it; seen tasks are kept in a temporary file."
  (declare (indent 2))
  `(let* ((kiai-seen-file (make-temp-file "kiai-seen" nil ".eld"))
          (kiai--seen nil)
          (kiai--seen-timer nil)
          (kiai-notify nil)
          (conn (kiai--conn-create :root "/tmp/kiai-test-proj" :name "proj" :branch "main"
                                   :tasks ,tasks :perms ,perms))
          (kiai--conns (list (cons "/tmp/kiai-test-proj" conn))))
     (delete-file kiai-seen-file)
     (unwind-protect (progn ,@body)
       (when (timerp kiai--seen-timer) (cancel-timer kiai--seen-timer))
       (when (timerp (kiai--conn-timer conn)) (cancel-timer (kiai--conn-timer conn))))))

(defun kiai-test--task (id status &rest more)
  (append (list :id id :status status :agent "claude" :title (concat "task " id)
                :created (concat "2026-12-22T10:00:0" (substring id 1)) :role "general" :turns 1)
          more))

(ert-deftest kiai-flow-states-and-seen ()
  (kiai-test--with-project
      (list (kiai-test--task "t1" "done" :finished "A"))
      nil
    ;; The first time a project is seen, what finished before counts as seen.
    (kiai--seen-baseline conn)
    (should (eq (kiai-task-state conn (kiai--task conn "t1")) 'idle))
    ;; Then tasks finish while you are elsewhere.
    (setf (kiai--conn-tasks conn)
          (append (kiai--conn-tasks conn)
                  (list (kiai-test--task "t2" "done" :finished "B")
                        (kiai-test--task "t3" "failed" :finished "C")
                        (kiai-test--task "t4" "running")
                        (kiai-test--task "t5" "needs_you")
                        (kiai-test--task "t6" "queued"))))
    (setf (kiai--conn-perms conn) (list (list :id "p1" :task "t5" :title "Edit a.py?")))
    (should (equal (mapcar (lambda (id) (kiai-task-state conn (kiai--task conn id)))
                           '("t1" "t2" "t3" "t4" "t5" "t6"))
                   '(idle unseen failed working blocked queued)))
    ;; Most urgent first: the question, then the failure, then the unseen.
    (should (equal (mapcar (lambda (a) (list (car a) (plist-get (nth 2 a) :id))) (kiai-attention))
                   '((blocked "t5") (failed "t3") (unseen "t2"))))
    (should (equal (kiai-attention-counts) '(:blocked 1 :working 1 :unseen 2)))
    (should (equal (substring-no-properties (kiai-attention-summary)) "●1 ◐1 ◉2"))
    (should (equal (substring-no-properties (kiai-attention-summary t)) "●1 ◉2"))
    ;; Looking at t2 makes it seen, and that is remembered across restarts.
    (kiai-mark-seen conn (kiai--task conn "t2"))
    (kiai--seen-save)
    (setq kiai--seen nil)
    (should (eq (kiai-task-state conn (kiai--task conn "t2")) 'idle))
    ;; Resumed and finished again: unseen again.
    (plist-put (kiai--task conn "t2") :finished "D")
    (should (eq (kiai-task-state conn (kiai--task conn "t2")) 'unseen))))

(ert-deftest kiai-flow-notifies-only-when-away ()
  (kiai-test--with-project (list (kiai-test--task "t1" "running")) nil
    (kiai--seen-baseline conn)
    (let* ((sent nil)
           (kiai-notify 'unfocused)
           (kiai-notify-function (lambda (title _body kind) (push (cons kind title) sent)))
           (focus nil))
      (cl-letf (((symbol-function 'frame-focus-state) (lambda (&rest _) focus)))
        ;; In another app: the finish is announced.
        (kiai--on-event conn (list :type "task" :task (kiai-test--task "t1" "done" :finished "X")))
        (should (equal sent '((done . "claude finished"))))
        ;; In Emacs: nothing is announced.
        (setq sent nil focus t)
        (kiai--on-event conn (list :type "task" :task (kiai-test--task "t1" "failed" :finished "Y")))
        (should (null sent))
        ;; The same status again is not a change.
        (setq focus nil)
        (kiai--on-event conn (list :type "task" :task (kiai-test--task "t1" "failed" :finished "Y")))
        (should (null sent))))))

(ert-deftest kiai-flow-context-says-where-you-are ()
  (let ((dir (make-temp-file "kiai-ctx" t)))
    (with-temp-buffer
      (setq buffer-file-name (expand-file-name "src/app.py" dir))
      (insert "import os\n\ndef main():\n    print(os.getcwd())\n    return 1\n")
      (python-mode)
      (goto-char (point-min))
      (search-forward "print")
      (let ((plain (kiai-context nil nil dir)))
        (should (string-match-p "^- File: `src/app.py` line 4 (in `main`)$" plain))
        ;; With no region, the function around point goes with it.
        (should (string-search "- The function around it, lines 3-5:\n```py\ndef main():" plain)))
      (let ((kiai-context-defun-lines 0))
        (should-not (string-match-p "```" (kiai-context nil nil dir))))
      (let* ((beg (line-beginning-position))
             (end (save-excursion (forward-line 2) (point)))
             (ctx (kiai-context beg end dir)))
        (should (string-match-p "lines 4-5" ctx))
        (should (string-match-p "```py\n    print(os.getcwd())\n    return 1\n\n```" ctx)))
      (set-buffer-modified-p nil))
    ;; From a compilation buffer, its last lines go along.
    (with-temp-buffer
      (compilation-mode)
      (let ((inhibit-read-only t))
        (dotimes (i 50) (insert (format "line %d\n" i))))
      (let ((kiai-context-output-lines 3))
        (let ((ctx (kiai-context nil nil dir)))
          (should (string-match-p "last 3 lines" ctx))
          (should (string-match-p "line 49" ctx))
          (should-not (string-match-p "line 40" ctx)))))))

(ert-deftest kiai-flow-transcript-redraws-only-what-changed ()
  (kiai-test--with-project (list (kiai-test--task "t1" "running")) nil
    (let ((tr (list (list :i 0 :kind "user" :text "依頼の本文")
                    (list :i 1 :kind "agent" :text "はじめの返事"))))
      (puthash "t1" tr (kiai--conn-transcripts conn))
      (with-temp-buffer
        (kiai-task-mode)
        (setq kiai--root (kiai--conn-root conn) kiai--task-id "t1")
        (kiai--redraw #'kiai--render-task)
        (let ((head-marker (copy-marker (point-min))))
          (let ((inhibit-read-only t))
            (put-text-property (point-min) (1+ (point-min)) 'kiai-test-untouched t))
          ;; The agent goes on: one entry grows, one is new.
          (setf (plist-get (nth 1 tr) :text) "はじめの返事、続き")
          (nconc tr (list (list :i 2 :kind "tool" :status "completed" :tool_kind "edit" :text "edit app.py")))
          (kiai--redraw-entries-from 1)
          (let ((incremental (buffer-string)))
            ;; The top was not redrawn...
            (should (get-text-property (point-min) 'kiai-test-untouched))
            (should (= head-marker (point-min)))
            ;; ...and the result is what a full redraw gives.
            (kiai--redraw #'kiai--render-task)
            (should (equal (substring-no-properties incremental) (substring-no-properties (buffer-string))))
            (should (string-match-p "はじめの返事、続き" incremental))
            (should (string-match-p "edit app.py" incremental))
            (should (string-match-p "claude is working…" incremental))))))))

(ert-deftest kiai-flow-sidebar-lists-projects-by-urgency ()
  (kiai-test--with-project
      (list (kiai-test--task "t1" "done" :finished "A")
            (kiai-test--task "t2" "running")
            (kiai-test--task "t3" "needs_you"))
      (list (list :id "p1" :task "t3" :title "Run the tests?"))
    (kiai--seen-baseline conn)
    (let ((kiai-sidebar-other-projects nil)
          (kiai-sidebar-idle-tasks 4))
      (with-temp-buffer
        (kiai-sidebar-mode)
        (kiai-sidebar--render)
        (let ((text (buffer-string)))
          (should (string-match-p "^ ● proj main$" text))
          ;; Waiting for you comes first and shows the question.
          (should (< (string-match "● t3" text) (string-match "◐ t2" text) (string-match "○ t1" text)))
          (should (string-match-p "Run the tests\\?" text)))
        (goto-char (point-min))
        (kiai-sidebar-next)
        (should (equal (get-text-property (point) 'kiai-sidebar-item) '(project . "/tmp/kiai-test-proj")))
        (kiai-sidebar-next)
        (should (equal (get-text-property (point) 'kiai-sidebar-item) '(task . "t3")))))))

(ert-deftest kiai-flow-next-attention-answers-the-oldest-question ()
  (kiai-test--with-project
      (list (kiai-test--task "t1" "done" :finished "A")
            (kiai-test--task "t2" "needs_you"))
      (list (list :id "p9" :task "t2" :title "Edit?"))
    (puthash "t1" nil (kiai--conn-transcripts conn))
    (puthash "t2" nil (kiai--conn-transcripts conn))
    (let ((answered nil))
      (cl-letf (((symbol-function 'kiai-answer) (lambda (&optional id) (setq answered id))))
        (kiai-next-attention)
        (should (equal answered "p9"))
        (should (equal kiai--task-id "t2"))
        ;; With no question left, the finished task is next; opening it marks it seen.
        (setf (kiai--conn-perms conn) nil)
        (plist-put (kiai--task conn "t2") :status "running")
        (should (eq (kiai-task-state conn (kiai--task conn "t1")) 'unseen))
        (kiai-next-attention)
        (should (equal kiai--task-id "t1"))
        (should (eq (kiai-task-state conn (kiai--task conn "t1")) 'idle))
        (should (null (kiai-attention)))))))

(ert-deftest kiai-flow-quick-window-toggles ()
  (kiai-test--with-project (list (kiai-test--task "t1" "done" :finished "A")) nil
    (let ((kiai--quick-buffer nil))
      (cl-letf (((symbol-function 'kiai--conn) (lambda (&optional _) conn)))
        (with-temp-buffer
          (setq buffer-file-name "/tmp/kiai-test-proj/notes.txt")
          (insert "hello\n")
          (switch-to-buffer (current-buffer))
          (kiai-quick)
          (let* ((w (kiai--quick-window)) (q (window-buffer w)))
            (should w)
            (should (eq (window-parameter w 'window-side) 'top))
            (should (eq (selected-window) w))
            (with-current-buffer q
              (should (derived-mode-p 'kiai-compose-mode))
              (should (string-match-p "File: `notes.txt` line 2" (buffer-string)))
              ;; Point waits above the context, where the question goes.
              (goto-char (window-point w))
              (should (looking-at "\n\nContext:")))
            ;; The same key puts it away; again brings the unsent question back.
            (kiai-quick)
            (should-not (kiai--quick-window))
            (kiai-quick)
            (should (eq (window-buffer (kiai--quick-window)) q))
            (let ((kill-buffer-query-functions nil))
              (with-current-buffer q (set-buffer-modified-p nil))
              (kill-buffer q)))
          (set-buffer-modified-p nil))))))

(provide 'kiai-flow-tests)
;;; kiai-flow-tests.el ends here
