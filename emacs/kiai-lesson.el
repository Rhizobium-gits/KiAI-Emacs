;;; kiai-lesson.el --- Lessons: what a project learned, kept for the next agent  -*- lexical-binding: t; -*-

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

;; Part of the kernel.  A lesson is one sentence that whoever works on
;; the project next should follow.  kiAI keeps three sorts of them:
;;
;; - Your own, for every project: the file lessons.md in ~/.kiai, one
;;   lesson a line, as "- lesson".  `kiai lesson "..." --all' adds a
;;   line; you may also edit the file by hand.  In lists they are Y1,
;;   Y2, ... by their order in the file.
;; - Those you taught this project, with `kiai lesson "..."' or
;;   `kiai-lesson' in Emacs.  They are records of the project memory, of
;;   the kind lesson (.kiai/memory/lesson/L1.md), so they travel with the
;;   code.
;; - Those kiAI learned.  When a check or a judge sent the work of an
;;   autopilot run back, and the work was then fixed and merged, what
;;   was found is recorded as a lesson, in the check's words.  The model
;;   on this computer, when there is one, then words it as a rule in one
;;   sentence; it spends no tokens of an agent in the cloud.
;;
;; The implementer of an autopilot run is told your own lessons, those
;; you taught, and the learned ones that fit its issue.  Other tasks see
;; the lessons in the brief of the project memory.  Checks and judges
;; are not told them: they look at the work as it is.  Agents cannot
;; write lessons, so that what one agent says is not handed to the next
;; as a rule.
;;
;;   :lessons (:learn t :give 3 :writer "local")
;;
;; in config.eld: :learn :false stops the learning; :give is how many
;; learned lessons an implementer gets (0: none); :writer "off" keeps the
;; check's own words.
;;
;; Where the brain grows (:brain (:grow "DIR"), see kiai-brain.el), each
;; lesson of the project is also appended to its lessons.md there.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)
(require 'kiai-autopilot)
(require 'kiai-brain)

(defvar kiai-kernel--config)
(defvar kiai-kernel--memory)
(declare-function kiai-kernel--task "kiai-kernel")
(declare-function kiai-kernel--str "kiai-kernel")
(declare-function kiai-kernel--head "kiai-kernel")
(declare-function kiai-kernel--strings "kiai-kernel")
(declare-function kiai-kernel--read-file "kiai-kernel")
(declare-function kiai-kernel--write-file "kiai-kernel")
(declare-function kiai-kernel--agent-spec "kiai-kernel")
(declare-function kiai-kernel--record-summary "kiai-kernel")
(declare-function kiai-kernel-create-task "kiai-kernel")
(declare-function kiai-kernel-memory-add "kiai-kernel")
(declare-function kiai-kernel-memory-update "kiai-kernel")
(declare-function kiai-kernel-memory-list "kiai-kernel")
(declare-function kiai-kernel-memory-tokens "kiai-kernel")
(declare-function kiai-i18n-language-name "kiai-i18n")

(defconst kiai-lesson-refusal
  "Not run: an agent does not write lessons. The human teaches them (`kiai lesson`), and kiAI learns them from what checks find. Record a decision, an issue or a note instead."
  "What an agent is told when it tries to record or change a lesson.")

(defvar kiai-lesson--writing nil
  "The tasks that word a lesson now: ((TASK . LESSON)...), by their ids.
It is not saved: when the kernel stops first, the lesson keeps the
check's words.")

(defun kiai-lesson-settings ()
  "The :lessons settings, with defaults.
:learn, whether kiAI learns from what checks sent back; :give, how many
learned lessons an implementer gets; :writer, the agent on this computer
that words a learned lesson (\"off\": it keeps the check's words)."
  (let ((l (plist-get kiai-kernel--config :lessons)))
    (list :learn (not (and (plist-member l :learn) (memq (plist-get l :learn) '(nil :false))))
          :give (let ((n (plist-get l :give))) (if (natnump n) n 3))
          :writer (let ((w (kiai-kernel--str l :writer))) (if (string-empty-p w) "local" w)))))

(defun kiai-lesson--clip (text n)
  "TEXT on one line, N characters at most."
  (let ((s (string-trim (replace-regexp-in-string "[ \t\r\n]+" " " (or text "")))))
    (if (> (length s) n) (concat (string-trim-right (substring s 0 (1- n))) "…") s)))

(defun kiai-lesson--same-p (a b)
  "Non-nil if the lessons A and B say the same, but for case and spaces."
  (string-equal-ignore-case (kiai-lesson--clip a 1000) (kiai-lesson--clip b 1000)))

;;;; Your own lessons, for every project

(defun kiai-lesson-own-file ()
  "The file of your own lessons."
  (expand-file-name "lessons.md" (kiai-home)))

(defun kiai-lesson--own-lines ()
  "The lines of the file of your own lessons; nil if it cannot be read."
  (let ((f (kiai-lesson-own-file)))
    (and (file-regular-p f) (file-readable-p f)
         (condition-case nil (split-string (kiai-kernel--read-file f) "\n")
           (error nil)))))

(defun kiai-lesson--own-text (line)
  "The lesson that LINE of the file of your own lessons holds, or nil.
A lesson is an item of a list: \"- lesson\"."
  (and (string-match "\\`[ \t]*[-*+][ \t]+\\(.*\\)" line)
       (let ((s (string-trim (match-string 1 line))))
         (and (not (string-empty-p s)) s))))

(defun kiai-lesson-own ()
  "Your own lessons, which are for every project: ((ID . TEXT)...).
They are the items of the list in lessons.md in kiAI's home folder, one
lesson a line; their ids are Y1, Y2, ... by their order there.  A
person may edit the file by hand, so it is read each time, and anything
in it that is not such an item is passed over.  A long line is cut."
  (let ((n 0))
    (delq nil (mapcar (lambda (line)
                        (when-let* ((s (kiai-lesson--own-text line)))
                          (cons (format "Y%d" (cl-incf n)) (kiai-lesson--clip s 300))))
                      (kiai-lesson--own-lines)))))

(defun kiai-lesson-add-own (text)
  "Add TEXT to your own lessons; return the lesson, as (ID . TEXT).
It becomes a new line at the end of the file, which is made, with a
heading, when it is missing.  A lesson that is there already is not
added again."
  (let ((text (kiai-lesson--clip text 200))
        (f (kiai-lesson-own-file))
        (coding-system-for-write 'utf-8-unix)
        (create-lockfiles nil))
    (when (string-empty-p text) (error "The lesson is empty"))
    (or (cl-find-if (lambda (l) (kiai-lesson--same-p (cdr l) text)) (kiai-lesson-own))
        (progn
          (make-directory (file-name-directory f) t)
          (if (file-exists-p f)
              ;; Appended, so that what a person wrote there stays as it is.
              (write-region (concat (let ((old (kiai-kernel--read-file f)))
                                      (if (or (string-empty-p old) (string-suffix-p "\n" old)) "" "\n"))
                                    "- " text "\n")
                            nil f t 'silent)
            (write-region (concat "# " (kiai-t "Lessons for kiAI's agents on every project: one a line, as - lesson")
                                  "\n\n- " text "\n")
                          nil f nil 'silent))
          (or (car (last (kiai-lesson-own))) (cons "Y1" text))))))

(defun kiai-lesson--drop-own (id)
  "Remove the line of your own lesson ID from its file; return (ID . TEXT)."
  (let ((n 0) found out)
    (dolist (line (kiai-lesson--own-lines))
      (let ((s (kiai-lesson--own-text line)))
        (if (and s (equal (format "Y%d" (cl-incf n)) id))
            (setq found (cons id s))
          (push line out))))
    (unless found (error "No lesson %s" id))
    (kiai-kernel--write-file (kiai-lesson-own-file) (string-join (nreverse out) "\n"))
    found))

;;;; The lessons of the project

(defun kiai-lesson--active-p (r)
  "Non-nil if the lesson record R is active: it was not retired."
  (equal (downcase (kiai-kernel--str r :status)) "active"))

(defun kiai-lesson--learned-p (r)
  "Non-nil if kiAI learned the lesson record R; nil if a person taught it."
  (string-prefix-p "kiAI" (kiai-kernel--str r :author)))

(defun kiai-lesson--records (&optional all)
  "The lessons of the project, newest first: the active ones, or ALL."
  (let ((number (lambda (r) (string-to-number (substring (plist-get r :id) 1)))))
    (sort (seq-filter (lambda (r) (or all (kiai-lesson--active-p r)))
                      (kiai-kernel-memory-list "lesson"))
          ;; Those of one second, by their number.
          (lambda (a b)
            (let ((x (kiai-kernel--str a :created)) (y (kiai-kernel--str b :created)))
              (if (equal x y) (> (funcall number a) (funcall number b)) (string> x y)))))))

(defun kiai-lesson--grow (lesson)
  "Append LESSON, the summary of a record, to the brain, where it grows.
Nothing here keeps a lesson from being recorded: see `kiai-brain-grow'."
  (condition-case err
      (kiai-brain-grow "lessons.md" (kiai-t "kiAI lessons, %s" (kiai-brain-project))
                       (format "- %s [%s] %s" (format-time-string "%Y-%m-%d")
                               (plist-get lesson :id) (plist-get lesson :title)))
    (error (message "kiai: lesson: the brain did not grow: %s" (error-message-string err)))))

(defun kiai-lesson--add (text author body tags)
  "Add the lesson TEXT to the project memory; return (LESSON . NEW).
LESSON is the summary of its record.  NEW is nil when an active lesson
with the same title was there already: that one is returned, and
nothing is added.  AUTHOR, BODY and TAGS are as for `kiai-lesson-add'."
  (let ((title (kiai-lesson--clip text 200)))
    (when (string-empty-p title) (error "The lesson is empty"))
    (let ((same (cl-find-if (lambda (r) (kiai-lesson--same-p (plist-get r :title) title))
                            (kiai-lesson--records))))
      (if same
          (cons (kiai-kernel--record-summary same) nil)
        (cons (kiai-kernel-memory-add
               (list :kind "lesson" :title title :body (or body "")
                     :tags (vconcat (kiai-kernel--strings tags))
                     :author (if (string-blank-p (or author "")) "human" author)))
              t)))))

(defun kiai-lesson-add (text &optional author body tags)
  "Add the lesson TEXT to the project memory; return the lesson.
Its title is TEXT on one line, 200 characters at most.  AUTHOR is who
teaches it, \"human\" if not given: one that begins with \"kiAI\" marks
a lesson kiAI learned.  BODY is the text of its record, TAGS its tags.
When an active lesson has the same title, that one is returned and
nothing is added.  Where the brain grows, a new lesson is appended to
it too."
  (let ((made (kiai-lesson--add text author body tags)))
    (when (cdr made) (kiai-lesson--grow (car made)))
    (car made)))

;;;; Giving lessons

(defun kiai-lesson--terms (text)
  "The terms of TEXT that count when a lesson is matched with a goal.
They are those of `kiai-kernel-memory-tokens' that have four characters
or more, or are not ASCII: shorter words are in every text."
  (seq-filter (lambda (tk) (or (>= (length tk) 4) (string-match-p "[^[:ascii:]]" tk)))
              (kiai-kernel-memory-tokens (or text ""))))

(defun kiai-lesson--score (r goal)
  "How well the lesson record R fits a goal with the terms GOAL.
A term of its title that is in the goal counts two, one of its body
one, those of the body six at most."
  (let ((shared (lambda (text) (seq-count (lambda (tk) (member tk goal)) (kiai-lesson--terms text)))))
    (+ (* 2 (funcall shared (plist-get r :title)))
       (min 6 (funcall shared (plist-get r :body))))))

(defun kiai-lesson-for (goal)
  "The lessons to give for GOAL, as a list of (ID . TEXT).
GOAL is a string: the title and the text of an issue.  First come your
own lessons, the newest five; then the active lessons of the project
that a person taught, the newest five; then those kiAI learned that fit
GOAL, :give of :lessons at most, the best first and the newer first
among equals.  A learned lesson fits with a score of four or more: see
`kiai-lesson--score'."
  (let* ((records (kiai-lesson--records))
         (terms (kiai-lesson--terms goal))
         (pair (lambda (r) (cons (plist-get r :id) (plist-get r :title))))
         (fit (delq nil (mapcar (lambda (r)
                                  (let ((n (kiai-lesson--score r terms)))
                                    (and (>= n 4) (cons n r))))
                                (seq-filter #'kiai-lesson--learned-p records)))))
    (append (last (kiai-lesson-own) 5)
            (mapcar pair (seq-take (seq-remove #'kiai-lesson--learned-p records) 5))
            (mapcar (lambda (x) (funcall pair (cdr x)))
                    ;; The sort keeps the newer first among equals.
                    (seq-take (sort fit (lambda (a b) (> (car a) (car b))))
                              (plist-get (kiai-lesson-settings) :give))))))

(defun kiai-lesson-text (goal)
  "The lessons for GOAL as a part of a prompt, or nil when there is none.
See `kiai-lesson-for'."
  (when-let* ((lessons (kiai-lesson-for goal)))
    (concat "Lessons from earlier work, kept by kiAI. Follow them unless the task says otherwise:\n"
            (mapconcat (lambda (l) (format "- [%s] %s" (car l) (cdr l))) lessons "\n"))))

(defun kiai-lesson-brief ()
  "The lessons for the brief of the project memory: ((ID . TEXT)...).
Your own, the newest five; those a person taught the project; then
those kiAI learned; the newer first."
  (let ((records (kiai-lesson--records))
        (pair (lambda (r) (cons (plist-get r :id) (plist-get r :title)))))
    (append (last (kiai-lesson-own) 5)
            (mapcar pair (seq-remove #'kiai-lesson--learned-p records))
            (mapcar pair (seq-filter #'kiai-lesson--learned-p records)))))

;;;; Learning from what a check sent back

(defconst kiai-lesson--verdict-re "\\`[ \t>*#`_]*\\(?:VERDICT\\|MERGE\\)[*`_]*:"
  "A line that gives the verdict of a check or of a judge.")

(defun kiai-lesson--problem (text)
  "The first line of TEXT, what checks sent back, that says a problem.
Nil if no line does.  What an agent said before its verdict is not its
answer.  A line with a verdict says no problem; nor does a Markdown
heading, the line kiAI writes before what a judge said, or a line with
no letter or digit.  What follows `FOLLOW-UP:' are smaller points, up
to the next verdict.  A list marker is left out.  When nothing else
says a problem, what the line of the verdict goes on to say is taken,
or else a line of code or output that was quoted."
  (let* ((case-fold-search nil)
         (text (or text ""))
         (start (string-match "^.*\\(?:VERDICT\\|MERGE\\)[*`_]*:" text))
         later quoted found spare code)
    (dolist (line (split-string (if start (substring text start) text) "\n"))
      (unless found
        (cond
         ((string-match kiai-lesson--verdict-re line)
          (setq later nil)
          (let ((rest (string-trim
                       (replace-regexp-in-string
                        "\\`[ \t*`_]*\\(?:PASS\\|FAIL\\|YES\\|NO\\)?\\b[ \t*`_.:;,—–-]*" ""
                        (substring line (match-end 0))))))
            (when (and (not spare) (string-match-p "[[:alnum:]]" rest)) (setq spare rest))))
         ((string-match-p "\\`[ \t]*\\(?:```\\|~~~\\)" line) (setq quoted (not quoted)))
         ((string-match-p "\\`[ \t*#]*FOLLOW[- ]UPS?\\*?\\*?:" line) (setq later t))
         (later nil)
         (quoted (when (and (not code) (string-match-p "[[:alnum:]]" line))
                   (setq code (string-trim line))))
         ((string-match-p "\\`[ \t]*#" line) nil)
         ((string-match-p "\\`The judge (task [^)]*) also said not to merge it:[ \t]*\\'" line) nil)
         (t (let ((s (string-trim (replace-regexp-in-string
                                   "\\`[ \t]*\\(?:[-*+•]\\|[0-9]+[.)]\\)[ \t]+" "" line))))
              (when (string-match-p "[[:alnum:]]" s) (setq found s)))))))
    (when-let* ((s (or found spare code)))
      (kiai-lesson--clip s 200))))

(defun kiai-lesson--answered-p (run)
  "Non-nil if what was sent back in RUN was answered, and not fixed.
The implementer answered the problems without changing anything, and
the check passed the work on that answer: the check was wrong, and
there is nothing to learn from it.  That is so when the run asked a
check again once and only one report of problems was recorded."
  (and (eq (plist-get run :disputed) t)
       (<= (length (plist-get run :issues)) 1)))

(defun kiai-lesson--writer ()
  "The agent on this computer that can word a lesson now, or nil."
  (let ((w (plist-get (kiai-lesson-settings) :writer)))
    (and (not (member w '("off" "none")))
         (kiai-kernel--agent-spec w)
         (kiai-autopilot--local-p w)
         (member w (kiai-autopilot--ready t))
         w)))

(defun kiai-lesson-role-text ()
  "What the agent that words a lesson is told about its role."
  (format "You keep the lessons of a software project. Below is what a check found in a change, which was then fixed and merged. In one sentence of at most 30 words, in %s, write the rule that whoever changes this code next must follow so that the problem is not made again. Name the function, file or input it is about. Write the rule, not what happened. Answer with the sentence only."
          (kiai-i18n-language-name)))

(defun kiai-lesson--ask (writer lesson body)
  "Have WRITER word LESSON as a rule; BODY is what it is told.
Return the task, or nil if it could not be started."
  (condition-case err
      (let ((tk (kiai-kernel-create-task :title (kiai-t "Lesson") :role "lesson" :agent writer
                                         :prompt body :start t)))
        (push (cons (plist-get tk :id) (plist-get lesson :id)) kiai-lesson--writing)
        tk)
    (error (message "kiai: lesson: %s" (error-message-string err))
           nil)))

(defun kiai-lesson-from-run (run)
  "Learn a lesson from RUN, an autopilot run whose work is merged.
When a check or a judge sent the work back, and :learn of :lessons is
on, what was found is recorded as a lesson at once, in the check's
words.  Then the writer of :lessons, if it is an agent on this computer
that is ready, is asked to word it as a rule: see
`kiai-lesson-task-ended'.  Return the lesson, or nil when there is
nothing to learn: nothing was sent back, or what was sent back was
answered and not fixed, or it names no problem."
  (let ((sent (string-trim (kiai-kernel--str run :sent_back))))
    (when (and (plist-get (kiai-lesson-settings) :learn)
               (not (string-empty-p sent))
               (not (kiai-lesson--answered-p run)))
      (when-let* ((title (kiai-lesson--problem sent)))
        (let* ((id (kiai-kernel--str run :id))
               (issue (kiai-kernel--str run :issue))
               (tk (kiai-kernel--task (kiai-kernel--str run :task)))
               (paths (kiai-kernel--strings (plist-get (plist-get tk :diffstat) :paths)))
               (body (concat (format "Learned in run %s%s: %s\n\n" id
                                     (if (string-empty-p issue) "" (format " (%s)" issue))
                                     (kiai-kernel--str run :title))
                             "A check sent the work back for:\n\n"
                             (kiai-kernel--head sent 1500) "\n"
                             (if paths (format "\nFiles: %s\n" (string-join paths ", ")) "")))
               (made (kiai-lesson--add title (format "kiAI (%s)" id) body (seq-take paths 8)))
               (lesson (car made)))
          (when (cdr made)
            (kiai-autopilot--log run (kiai-t "Learned a lesson from what was sent back: %s"
                                             (plist-get lesson :id)))
            ;; With a writer, the brain gets the lesson once it is worded.
            (let ((w (kiai-lesson--writer)))
              (unless (and w (kiai-lesson--ask w lesson body))
                (kiai-lesson--grow lesson))))
          lesson)))))

(defun kiai-lesson--sentence (answer)
  "The one sentence in ANSWER, what the writer of a lesson said, or nil.
It is a rule if, without a list marker and quotation marks around it,
it has 20 to 300 characters and no empty line."
  (let* ((s (string-trim (or answer "")))
         (s (string-trim (replace-regexp-in-string "\\`\\(?:[-*+•]\\|[0-9]+[.)]\\)[ \t]+" "" s)))
         (s (if (and (> (length s) 1) (memq (aref s 0) '(?\" ?“)) (memq (aref s (1- (length s))) '(?\" ?”)))
                (string-trim (substring s 1 -1))
              s)))
    (and (<= 20 (length s) 300)
         (not (string-match-p "\n[ \t]*\n" s))
         (kiai-lesson--clip s 300))))

(defun kiai-lesson-task-ended (id)
  "If task ID worded a lesson, make its answer the title of the lesson.
That is done when the task is done and its answer is one sentence: see
`kiai-lesson--sentence'.  The title the lesson had goes into its record,
as the check's words.  With any other answer the lesson stays as it
is.  Either way the lesson is then appended to the brain, where it
grows."
  (when-let* ((cell (assoc id kiai-lesson--writing)))
    (setq kiai-lesson--writing (delq cell kiai-lesson--writing))
    (condition-case err
        (let* ((tk (kiai-kernel--task id))
               (r (gethash (cdr cell) kiai-kernel--memory))
               (sentence (and (equal (plist-get tk :status) "done")
                              (kiai-lesson--sentence (kiai-kernel--str tk :summary)))))
          ;; A lesson that a person retired meanwhile is left alone.
          (when (and r (kiai-lesson--active-p r))
            (kiai-lesson--grow
             (if (and sentence (not (kiai-lesson--same-p sentence (plist-get r :title))))
                 (kiai-kernel-memory-update (cdr cell) nil sentence
                                            (concat "In the check's words: " (plist-get r :title))
                                            (format "%s (task %s)" (plist-get tk :agent) id))
               (kiai-kernel--record-summary r)))))
      (error (message "kiai: lesson: %s" (error-message-string err))))))

;;;; What the front ends ask for

(defun kiai-lesson-teach (text &optional all)
  "Teach the lesson TEXT to this project, or with ALL to every project.
With ALL it becomes one of your own lessons.  Return the lesson: the
summary of its record, or (:id ID :text TEXT) for one of your own."
  (if all
      (let ((own (kiai-lesson-add-own text)))
        (list :id (car own) :text (cdr own)))
    (kiai-lesson-add text)))

(defun kiai-lesson-list ()
  "Your own lessons and those of the project, for the front ends.
A plist: :own, a vector of (:id ID :text TEXT); :project, a vector of
the summaries of the lesson records, the active ones first, and the
newer first."
  (let ((all (kiai-lesson--records t)))
    (list :own (vconcat (mapcar (lambda (l) (list :id (car l) :text (cdr l))) (kiai-lesson-own)))
          :project (vconcat (mapcar #'kiai-kernel--record-summary
                                    (append (seq-filter #'kiai-lesson--active-p all)
                                            (seq-remove #'kiai-lesson--active-p all)))))))

(defun kiai-lesson-drop (id)
  "Drop the lesson ID; return it.
A lesson of the project is retired: its record stays, and it is given to
no one.  One of your own (Yn) loses its line in the file."
  (let ((id (upcase (string-trim (or id "")))))
    (if (string-match-p "\\`Y[0-9]+\\'" id)
        (let ((own (kiai-lesson--drop-own id)))
          (list :id (car own) :text (cdr own)))
      (let ((r (gethash id kiai-kernel--memory)))
        (unless (and r (equal (plist-get r :kind) "lesson")) (error "No lesson %s" id))
        (kiai-kernel-memory-update id "retired" nil nil "human")))))

(provide 'kiai-lesson)
;;; kiai-lesson.el ends here
