;;; kiai-review.el --- kiAI's reviews of pull requests  -*- lexical-binding: t; -*-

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

;; Part of the kernel.  `kiai review N' has an agent review pull request
;; N, whoever opened it, and posts what it found on the pull request as
;; a review comment.  The agent works on the pull request's head commit
;; in a worktree of its own, runs the tests, reads the diff against
;; where the branch left its base, and changes nothing.  Who reviews is
;; chosen as for a check (`kiai-autopilot-pick'): the model on this computer
;; when it is free, so a review spends no cloud tokens.
;;
;; With :review (:watch t), the kernel looks at the open pull requests
;; every :every minutes and reviews each new head, one at a time.  Pull
;; requests of the autopilot are left out: its checks and its judge
;; post their own reviews.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)
(require 'kiai-autopilot)

(defvar kiai-kernel-root)
(defvar kiai-kernel--config)
(defvar kiai-autopilot--runs)
(declare-function kiai-kernel--task "kiai-kernel")
(declare-function kiai-kernel--str "kiai-kernel")
(declare-function kiai-kernel--head "kiai-kernel")
(declare-function kiai-kernel--tail "kiai-kernel")
(declare-function kiai-kernel--now "kiai-kernel")
(declare-function kiai-kernel--emit "kiai-kernel")
(declare-function kiai-kernel--notice "kiai-kernel")
(declare-function kiai-kernel--run-file "kiai-kernel")
(declare-function kiai-kernel--read-json-file "kiai-kernel")
(declare-function kiai-kernel--write-file "kiai-kernel")
(declare-function kiai-kernel--short-id "kiai-kernel")
(declare-function kiai-kernel-create-task "kiai-kernel")
(declare-function kiai-kernel-git-rev "kiai-kernel")

(defvar kiai-review--reviews nil "The reviews of pull requests, oldest first.")
(defvar kiai-review--timer nil "The timer that looks at the open pull requests.")

(defun kiai-review-settings ()
  "The :review settings, with defaults."
  (let ((r (plist-get kiai-kernel--config :review)))
    (list :watch (eq (plist-get r :watch) t)
          :every (let ((n (plist-get r :every))) (if (and (numberp n) (> n 0)) n 10))
          :agent (kiai-kernel--str r :agent))))

(defun kiai-review-load ()
  "Load the reviews the last kernel of this project saved."
  (setq kiai-review--reviews
        (append (kiai-kernel--read-json-file (kiai-kernel--run-file "reviews.json")) nil)))

(defun kiai-review-list ()
  "Return every review, as a vector."
  (vconcat kiai-review--reviews))

(defun kiai-review--changed (review)
  "Save the reviews, and tell the front ends that REVIEW changed."
  (kiai-kernel--write-file (kiai-kernel--run-file "reviews.json") (kiai-json-write (vconcat kiai-review--reviews)))
  (kiai-kernel--emit (list :type "review" :review review)))

(defun kiai-review-role-text ()
  "What the reviewer of a pull request is told about its role."
  "You are reviewing a pull request. Its changes are in this worktree, and the request shows them as a diff against the commit it started from. kiAI runs the project's tests itself when you finish, and posts their result with your review, so you need not run them. Review the diff in the request; where the request says the changes to some files are not shown, read those one file at a time with `git diff BASE -- FILE` (BASE is that commit). Read more of a file only where you need its context. Look for: bugs; missing or weak tests; security problems (secrets, unchecked input); changes the description does not mention; and anything that does not do what the description says. Then, apart from those, give at most three suggestions that would make the code easier to read or change. Name the file and line of each point. Do not change any file and do not record anything. Say only what you did: never say you ran a command you did not run. Start your final answer with `REVIEW: LOOKS GOOD` or `REVIEW: CHANGES SUGGESTED`.")

(defconst kiai-review-diff-limit 24000
  "How many characters of a pull request's diff its reviewer is shown.
The changes to the files past it are named, for the reviewer to read.")

(defun kiai-review--diff (dir since head limit)
  "Return the diff in DIR from SINCE to HEAD: whole files, LIMIT characters.
That is (TEXT . LEFT): the diff of the files that fit, and the names of
the files left out."
  (let ((shown "") (left nil))
    ;; The prefixes are given, so that diff.noprefix cannot hide the names.
    (dolist (part (split-string (kiai-autopilot--git-out dir "diff" "--src-prefix=a/" "--dst-prefix=b/" since head)
                                "^diff --git " t))
      (let* ((first (car (split-string part "\n")))
             ;; git quotes a path with spaces in it: "b/x y".
             (file (and (string-match " \"?b/\\(.*?\\)\"?\\'" first) (match-string 1 first)))
             (text (concat "diff --git " part)))
        (if (and (not left) (<= (+ (length shown) (length text)) limit))
            (setq shown (concat shown text))
          (push (or file "?") left))))
    (cons (string-trim-right shown) (nreverse left))))

(defun kiai-review-verdict (text)
  "Return the verdict of the review TEXT, or nil.
The verdict is \"good\" or \"changes\"."
  (when (and (stringp text)
             (string-match "REVIEW:\\s-*\\*?\\*?\\s-*\\(LOOKS GOOD\\|CHANGES SUGGESTED\\)" text))
    (if (equal (match-string 1 text) "LOOKS GOOD") "good" "changes")))

(defun kiai-review--heading (verdict)
  "The heading of a posted review with VERDICT.
VERDICT is \"good\" or \"changes\"."
  (if (equal verdict "good") (kiai-t "Review: looks good") (kiai-t "Review: changes suggested")))

(defun kiai-review-start (number &optional agent)
  "Have AGENT, or the agent that fits, review pull request NUMBER.
Return the review."
  (unless (and (natnump number) (> number 0))
    (error "%s" (kiai-t "Give the number of a pull request")))
  (unless (kiai-autopilot--github-p)
    (error "%s" (kiai-t "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)")))
  (let* ((n (number-to-string number))
         (pr (kiai-json-read (kiai-autopilot--gh-out kiai-kernel-root "pr" "view" n "--json"
                                                     "number,title,body,url,headRefOid,baseRefName")))
         (head (kiai-kernel--str pr :headRefOid))
         (base (kiai-kernel--str pr :baseRefName)))
    (kiai-autopilot--git-out kiai-kernel-root "fetch" "-q" "origin" base (format "pull/%d/head" number))
    (unless (kiai-kernel-git-rev kiai-kernel-root head)
      (error "%s" (kiai-t "The head of pull request #%d (%s) could not be fetched" number head)))
    (let* ((since (kiai-autopilot--git-out kiai-kernel-root "merge-base" (concat "origin/" base) head))
           (files (kiai-autopilot--git-out kiai-kernel-root "diff" "--stat=100" since head))
           (diff (kiai-review--diff kiai-kernel-root since head kiai-review-diff-limit))
           (pick (if (and agent (not (string-empty-p agent)))
                     (cons agent agent)
                   (kiai-autopilot-pick "check")))
           (title (kiai-kernel--str pr :title)))
      (unless pick (error "%s" (kiai-t "No agent can review now")))
      (let* ((tk (kiai-kernel-create-task
                  :title (format "%s #%d: %s" (kiai-t "Review") number title)
                  :role "pr-reviewer" :agent (car pick) :from head
                  :prompt (format "Review pull request #%d, \"%s\", into %s (%s). Its changes are in this worktree; compare them with commit `%s`.\n\nThe changed files:\n\n```\n%s\n```\n\nThe changes (`git diff %s %s`):\n\n```diff\n%s\n```\n%s\nIts description:\n\n%s\n\n%s"
                                  number title base (kiai-kernel--str pr :url) since
                                  (kiai-kernel--head files 4000)
                                  (substring since 0 (min 12 (length since))) (substring head 0 (min 12 (length head)))
                                  (car diff)
                                  (if (cdr diff)
                                      (format "\nThe changes to these files are not shown above: %s. Read them with `git diff %s -- FILE`.\n"
                                              (string-join (cdr diff) ", ") since)
                                    "")
                                  (kiai-kernel--head (string-trim (kiai-kernel--str pr :body)) 3000)
                                  (kiai-review--test-line))))
             (review (list :id (kiai-kernel--short-id "r") :number number :title title
                           :url (kiai-kernel--str pr :url) :head head :since since
                           :task (plist-get tk :id) :agent (car pick) :status "reviewing"
                           :verdict "" :note "" :created (kiai-kernel--now))))
        (setq kiai-review--reviews (append kiai-review--reviews (list review)))
        (kiai-review--changed review)
        (message "kiai: review of #%d: %s" number (cdr pick))
        review))))

(defun kiai-review--test-line ()
  "Return what the reviewer is told about the test command."
  (let ((test (kiai-kernel--str kiai-kernel--config :test)))
    (if (string-empty-p test)
        "The project has no test command set, so kiAI runs no tests."
      (format "kiAI runs the project's tests (`%s`) when you finish, and posts the result with your review. You may run them too (it runs without asking), but you need not." test))))

(defun kiai-review--run-tests (dir callback)
  "Run the project's `:test' command in DIR; call CALLBACK with what happened.
CALLBACK gets the text to post above the review: how the tests went,
as kiAI saw them, not as the reviewer said."
  (let ((test (kiai-kernel--str kiai-kernel--config :test)))
    (if (or (string-empty-p test) (not (file-directory-p (or dir ""))))
        (funcall callback (kiai-t "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."))
      (let ((t0 (float-time))
            (buf (generate-new-buffer " *kiai-review-test*"))
            (default-directory (file-name-as-directory dir)))
        (make-process
         :name "kiai-review-test" :buffer buf :command (kiai-shell-args test t)
         :connection-type 'pipe :noquery t
         :sentinel (lambda (p _e)
                     (unless (process-live-p p)
                       (let ((code (process-exit-status p))
                             (secs (- (float-time) t0))
                             (out (with-current-buffer buf (buffer-string))))
                         (kill-buffer buf)
                         (funcall callback
                                  (if (eq code 0)
                                      (kiai-t "Tests run by kiAI (`%s`): passed in %.1f s." test secs)
                                    (concat (kiai-t "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s." test code secs)
                                            "\n\n```\n" (kiai-kernel--tail (string-trim out) 1500) "\n```")))))))))))

(defun kiai-review-task-ended (id)
  "If task ID reviewed a pull request, post what it found there.
kiAI runs the project's tests itself first, and posts how they went
above the review."
  (when-let* ((review (cl-find id kiai-review--reviews :key (lambda (r) (plist-get r :task)) :test #'equal))
              (tk (kiai-kernel--task id)))
    (let ((verdict (and (equal (plist-get tk :status) "done")
                        (kiai-review-verdict (plist-get tk :summary)))))
      (if (null verdict)
          (kiai-review--ended review
                              (if (equal (plist-get tk :status) "done")
                                  ;; Without a verdict there is no review to post.
                                  (kiai-t "The review %s gave no verdict, so nothing was posted" id)
                                (kiai-t "The review %s did not finish (%s)" id (plist-get tk :status)))
                              nil)
        (kiai-review--run-tests
         (plist-get tk :worktree)
         (lambda (tests)
           (let ((e (kiai-autopilot-post-review kiai-kernel-root (plist-get review :number)
                                                (kiai-autopilot-review-text (kiai-review--heading verdict) tk tests))))
             (kiai-review--ended review (and e (kiai-t "Could not post the review: %s" e)) verdict))))))))

(defun kiai-review--ended (review err verdict)
  "Mark REVIEW posted with VERDICT, or failed with ERR, and say so."
  (plist-put review :verdict (or verdict ""))
  (plist-put review :status (if err "failed" "posted"))
  (plist-put review :note (or err ""))
  (kiai-kernel--notice (if err "error" "info")
                       (or err (kiai-t "Posted a review on #%d: %s" (plist-get review :number)
                                       (kiai-review--heading verdict))))
  (kiai-review--changed review))

;;;; Looking at the open pull requests

(defun kiai-review-next (prs)
  "The pull request among PRS to review next, or nil.
PRS are as `gh pr list --json number,headRefOid,headRefName,isDraft'
gives them.  Drafts, branches of the autopilot and heads already
reviewed are left out."
  (let ((ours (delq nil (mapcar (lambda (r) (plist-get r :branch)) kiai-autopilot--runs))))
    (seq-find (lambda (p)
                (and (not (eq (plist-get p :isDraft) t))
                     (not (member (plist-get p :headRefName) ours))
                     (not (cl-some (lambda (r) (and (eql (plist-get r :number) (plist-get p :number))
                                                    (equal (plist-get r :head) (plist-get p :headRefOid))))
                                   kiai-review--reviews))))
              prs)))

(defun kiai-review--look ()
  "Review the next open pull request, unless a review is under way."
  (condition-case err
      (when (and (kiai-autopilot--github-p)
                 (not (cl-some (lambda (r) (equal (plist-get r :status) "reviewing")) kiai-review--reviews)))
        (when-let* ((next (kiai-review-next
                           (append (kiai-json-read
                                    (kiai-autopilot--gh-out kiai-kernel-root "pr" "list" "--state" "open" "--limit" "30"
                                                            "--json" "number,headRefOid,headRefName,isDraft"))
                                   nil))))
          (kiai-review-start (plist-get next :number) (plist-get (kiai-review-settings) :agent))))
    (error (message "kiai: looking at pull requests: %s" (error-message-string err)))))

(defun kiai-review-watch ()
  "Look at the open pull requests on a timer, with :review (:watch t)."
  (when kiai-review--timer (cancel-timer kiai-review--timer))
  (setq kiai-review--timer
        (let ((s (kiai-review-settings)))
          (and (plist-get s :watch)
               (run-at-time 10 (* 60 (plist-get s :every)) #'kiai-review--look)))))

(provide 'kiai-review)
;;; kiai-review.el ends here
