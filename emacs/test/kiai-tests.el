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
