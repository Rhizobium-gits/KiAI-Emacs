;;; kiai-journal.el --- kiAI's journal: what happened in a project, recorded  -*- lexical-binding: t; -*-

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

;; Part of the kernel.  `kiai', with nothing after it, writes the
;; journal of the project: what happened since the last entry.  kiAI
;; gathers the facts itself: the autopilot runs and how they ended,
;; their pull requests and the rounds of fixes they took, the commits on
;; the branch, the issues still open, and the tokens each agent used.
;; The model on this computer, when there is one, writes a few sentences
;; above them, from those facts only; it spends no tokens of an agent in
;; the cloud.  Without it, the entry is the facts.
;;
;; The entry is recorded where the project's people look: as a comment
;; on the issue "kiAI journal" on GitHub (kiAI opens it the first time),
;; or, without GitHub, in the project memory as a note.  When a batch of
;; `kiai auto' (one run for each open issue) has ended, kiAI writes an
;; entry too, unless :journal (:after-auto :false).
;;
;; Where the brain grows (:brain (:grow "DIR"), see kiai-brain.el), an
;; entry that was recorded is also appended to the project's journal.md
;; there: its date and the sentences written, or, with no writer, the
;; first lines of the facts.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)
(require 'kiai-autopilot)
(require 'kiai-brain)

(defvar kiai-kernel-root)
(defvar kiai-kernel--tasks)
(defvar kiai-kernel--config)
(declare-function kiai-kernel--task "kiai-kernel")
(declare-function kiai-kernel--str "kiai-kernel")
(declare-function kiai-kernel--num "kiai-kernel")
(declare-function kiai-kernel--head "kiai-kernel")
(declare-function kiai-kernel--now "kiai-kernel")
(declare-function kiai-kernel--out "kiai-kernel")
(declare-function kiai-kernel--ok "kiai-kernel")
(declare-function kiai-kernel--git "kiai-kernel")
(declare-function kiai-kernel--emit "kiai-kernel")
(declare-function kiai-kernel--notice "kiai-kernel")
(declare-function kiai-kernel--run-file "kiai-kernel")
(declare-function kiai-kernel--read-json-file "kiai-kernel")
(declare-function kiai-kernel--write-file "kiai-kernel")
(declare-function kiai-kernel--agent-spec "kiai-kernel")
(declare-function kiai-kernel-create-task "kiai-kernel")
(declare-function kiai-kernel-memory-add "kiai-kernel")
(declare-function kiai-i18n-language-name "kiai-i18n")

(defconst kiai-journal-mark "<!-- kiai:journal -->"
  "Ends the body of the issue on GitHub that holds kiAI's journal.")

(defvar kiai-journal--entries nil "The entries of the journal, oldest first.")

(defun kiai-journal-settings ()
  "The :journal settings, with defaults."
  (let ((j (plist-get kiai-kernel--config :journal)))
    (list :after-auto (not (eq (plist-get j :after-auto) :false))
          :writer (let ((w (kiai-kernel--str j :writer))) (if (string-empty-p w) "local" w)))))

(defun kiai-journal-load ()
  "Load the journal entries the last kernel of this project saved."
  (setq kiai-journal--entries
        (append (kiai-kernel--read-json-file (kiai-kernel--run-file "journal.json")) nil)))

(defun kiai-journal-list ()
  "Every journal entry, as a vector."
  (vconcat kiai-journal--entries))

(defun kiai-journal--changed (entry)
  "Save the journal, and tell the front ends that ENTRY changed."
  (kiai-kernel--write-file (kiai-kernel--run-file "journal.json") (kiai-json-write (vconcat kiai-journal--entries)))
  (kiai-kernel--emit (list :type "journal" :entry entry)))

;;;; The facts

(defun kiai-journal--since ()
  "When the last recorded entry was written, or \"\" before the first."
  (or (seq-some (lambda (e) (and (equal (plist-get e :status) "posted") (plist-get e :until)))
                (reverse kiai-journal--entries))
      ""))

(defun kiai-journal--after-p (ts since)
  "Non-nil if the time stamp TS is after SINCE (\"\" is before all)."
  (and (stringp ts) (not (string-empty-p ts))
       (or (string-empty-p since) (time-less-p (date-to-time since) (date-to-time ts)))))

(defun kiai-journal--last-ts (run)
  "When RUN last did something."
  (let ((log (plist-get run :log)))
    (if (> (length log) 0) (plist-get (aref log (1- (length log))) :ts) (plist-get run :created))))

(defun kiai-journal--minutes (run)
  "How many minutes RUN took, from its start to what it did last."
  (/ (float-time (time-subtract (date-to-time (kiai-journal--last-ts run))
                                (date-to-time (plist-get run :created))))
     60.0))

(defun kiai-journal--tokens (since)
  "Tokens each agent used in the tasks started after SINCE: ((AGENT . N)...)."
  (let (sums)
    (dolist (tk kiai-kernel--tasks)
      ;; What the journal itself took is not news.
      (when (and (kiai-journal--after-p (plist-get tk :created) since)
                 (not (equal (plist-get tk :role) "journal"))
                 (> (kiai-kernel--num tk :tokens) 0))
        (let ((cell (assoc (plist-get tk :agent) sums)))
          (if cell (setcdr cell (+ (cdr cell) (kiai-kernel--num tk :tokens)))
            (push (cons (plist-get tk :agent) (kiai-kernel--num tk :tokens)) sums)))))
    (sort sums (lambda (a b) (> (cdr a) (cdr b))))))

(defun kiai-journal--commits (since)
  "The commits on the project's branch after SINCE, newest first: (LINE...).
At most twenty; with no SINCE, the last five.  The branch is the one
the autopilot merges into: on GitHub, as it is there."
  (let* ((github (kiai-autopilot--github-p))
         (base (kiai-autopilot--base (list :github (if github t :false))))
         (ref (if (and github
                       (progn (kiai-kernel--git kiai-kernel-root "fetch" "-q" "origin")
                              (kiai-kernel--ok (kiai-kernel--git kiai-kernel-root "rev-parse" "-q" "--verify" (cdr base)))))
                  (cdr base)
                (car base)))
         (after (and (not (string-empty-p since)) (float-time (date-to-time since))))
         (r (kiai-kernel--git kiai-kernel-root "log" "--first-parent" "--format=%ct %h %s" "-n" (if after "20" "5")
                              ref "--")))
    (and (kiai-kernel--ok r)
         (delq nil (mapcar (lambda (l)
                             (when (string-match "\\`\\([0-9]+\\) \\(.*\\)" l)
                               ;; Only what came after: --since would count the same second.
                               (and (or (null after) (> (string-to-number (match-string 1 l)) after))
                                    (match-string 2 l))))
                           (split-string (kiai-kernel--out r) "\n" t))))))

(defun kiai-journal-facts (&optional since)
  "What happened in the project after SINCE, as a plist.
:since and :until; :runs, the autopilot runs that did something, each
a plist (:id :status :title :issue :pr :round :minutes :step :last
:follow_up); :commits; :issues, the open issues (:ref :title :follow_up);
:to_take, how many of them `kiai auto' would take on; :tokens."
  (let* ((since (or since (kiai-journal--since)))
         (runs (seq-filter (lambda (r) (kiai-journal--after-p (kiai-journal--last-ts r) since))
                           kiai-autopilot--runs))
         (issues (condition-case nil (kiai-autopilot-open-issues) (error nil))))
    (list :since since :until (kiai-kernel--now)
          :runs (mapcar (lambda (r)
                          (let ((log (plist-get r :log)))
                            (list :id (plist-get r :id) :status (plist-get r :status) :title (plist-get r :title)
                                  :issue (kiai-kernel--str r :issue) :pr (kiai-kernel--str r :pr)
                                  :round (max (kiai-kernel--num r :round) (kiai-kernel--num r :fixes))
                                  :step (kiai-kernel--str r :step)
                                  :minutes (kiai-journal--minutes r)
                                  :follow_up (kiai-kernel--str r :follow_up)
                                  :last (if (> (length log) 0) (plist-get (aref log (1- (length log))) :text) ""))))
                        runs)
          :commits (kiai-journal--commits since)
          :issues (mapcar (lambda (i) (list :ref (plist-get i :ref) :title (plist-get i :title)
                                            :follow_up (and (string-search kiai-autopilot-follow-up-mark
                                                                           (plist-get i :body))
                                                            t)))
                          (seq-remove (lambda (i) (string-search kiai-journal-mark (plist-get i :body))) issues))
          :to_take (length (kiai-autopilot-issues-to-take issues))
          :tokens (kiai-journal--tokens since))))

(defun kiai-journal-nothing-p (facts)
  "Non-nil if nothing happened in FACTS since the last entry.
No run did anything, there is no commit, no agent used tokens.  The
first entry is always written."
  (and (not (string-empty-p (plist-get facts :since)))
       (null (plist-get facts :runs))
       (null (plist-get facts :commits))
       (null (plist-get facts :tokens))))

(defun kiai-journal--count (n)
  "N tokens, short: 1.2 M, 35 k."
  (cond ((>= n 1e6) (format "%.1f M" (/ n 1e6)))
        ((>= n 1e3) (format "%d k" (round (/ n 1e3))))
        (t (format "%d" n))))

(defun kiai-journal-facts-text (facts)
  "FACTS, as Markdown, for people to read."
  (let* ((runs (plist-get facts :runs))
         (of (lambda (status) (seq-filter (lambda (r) (equal (plist-get r :status) status)) runs)))
         (line (lambda (r)
                 (format "- %s%s%s (%s, %s)"
                         (let ((i (plist-get r :issue))) (if (string-empty-p i) "" (concat i " ")))
                         (plist-get r :title)
                         (let ((pr (plist-get r :pr))) (if (string-empty-p pr) "" (concat " → " pr)))
                         (plist-get r :id)
                         (kiai-t "%d rounds of fixes, %.0f min" (plist-get r :round) (plist-get r :minutes)))))
         (out nil)
         (add (lambda (s) (push s out))))
    (funcall add (if (string-empty-p (plist-get facts :since))
                     (kiai-t "Until %s." (substring (plist-get facts :until) 0 16))
                   (kiai-t "From %s to %s." (substring (plist-get facts :since) 0 16)
                           (substring (plist-get facts :until) 0 16))))
    (let ((done (funcall of "done")))
      (when done
        (funcall add (concat "\n**" (kiai-t "Merged (%d)" (length done)) "**\n"
                             (mapconcat line done "\n")))))
    (let ((wait (funcall of "needs_you")))
      (when wait
        (funcall add (concat "\n**" (kiai-t "Waiting for a person (%d)" (length wait)) "**\n"
                             (mapconcat (lambda (r) (concat (funcall line r) "\n  " (plist-get r :last))) wait "\n")))))
    (let ((busy (append (funcall of "running") (funcall of "queued"))))
      (when busy
        (funcall add (concat "\n**" (kiai-t "Under way (%d)" (length busy)) "**\n"
                             (mapconcat (lambda (r) (format "- %s %s (%s, %s)" (plist-get r :issue) (plist-get r :title)
                                                            (plist-get r :id) (plist-get r :step)))
                                        busy "\n")))))
    (let ((stopped (funcall of "stopped")))
      (when stopped
        (funcall add (concat "\n**" (kiai-t "Stopped by a person (%d)" (length stopped)) "**\n"
                             (mapconcat line stopped "\n")))))
    (let ((cs (plist-get facts :commits)))
      (when cs
        (funcall add (concat "\n**" (kiai-t "Commits (%d)" (length cs)) "**\n"
                             (mapconcat (lambda (c) (concat "- " c)) cs "\n")))))
    (let* ((is (plist-get facts :issues))
           (fs (seq-filter (lambda (i) (plist-get i :follow_up)) is)))
      (funcall add (concat "\n**" (kiai-t "Open issues (%d)" (length is)) "**\n"
                           (kiai-t "%d for `kiai auto` to take on; %d of them smaller points from checks."
                                   (plist-get facts :to_take) (length fs)))))
    (let ((ts (plist-get facts :tokens)))
      (when ts
        (funcall add (concat "\n**" (kiai-t "Tokens") "**\n"
                             (mapconcat (lambda (c)
                                          (format "- %s: %s%s" (car c) (kiai-journal--count (cdr c))
                                                  (if (kiai-autopilot--local-p (car c))
                                                      (concat " " (kiai-t "(on this computer: no cloud tokens)"))
                                                    "")))
                                        ts "\n")))))
    (string-join (nreverse out) "\n")))

;;;; Writing an entry

(defun kiai-journal--writer ()
  "The agent on this computer that can write the journal now, or nil."
  (let ((w (plist-get (kiai-journal-settings) :writer)))
    (and (not (member w '("off" "none")))
         (kiai-kernel--agent-spec w)
         (kiai-autopilot--local-p w)
         (member w (kiai-autopilot--ready t))
         w)))

(defun kiai-journal-role-text ()
  "What the writer of the journal is told about its role."
  (format "You write kiAI's journal of a software project for its people. The facts below were gathered by kiAI. In two to four short sentences, in %s, say what was done, what waits for a person, and what is next. Use only these facts and give their numbers as they are: add nothing, guess nothing. Why a run waits for a person, say in the words the facts give for it. Answer with the sentences only, with no heading."
          (kiai-i18n-language-name)))

(defun kiai-journal-write (&optional dry)
  "Write a journal entry of what happened since the last one; return it.
The entry is recorded on GitHub or in the project memory once it is
written, unless DRY.  When nothing happened, nothing is written."
  (or (seq-find (lambda (e) (equal (plist-get e :status) "writing")) kiai-journal--entries)
      (let* ((facts (kiai-journal-facts))
             (n (1+ (length kiai-journal--entries)))
             (entry (list :id (format "j%d" n) :since (plist-get facts :since) :until (plist-get facts :until)
                          :facts (kiai-journal-facts-text facts) :summary "" :text "" :task "" :writer ""
                          :dry (if dry t :false) :where "" :url "" :status "writing" :error ""
                          :created (kiai-kernel--now))))
        (if (kiai-journal-nothing-p facts)
            (progn (plist-put entry :status "nothing")
                   (plist-put entry :text (kiai-t "Nothing happened since %s." (plist-get facts :since)))
                   ;; Not kept: there is nothing to look back on.
                   entry)
          (setq kiai-journal--entries (append kiai-journal--entries (list entry)))
          (let ((w (kiai-journal--writer)))
            (if (null w)
                (kiai-journal--finish entry)
              (let ((tk (kiai-kernel-create-task
                         :title (kiai-t "Journal") :role "journal" :agent w
                         :prompt (plist-get entry :facts)
                         :start t)))
                (plist-put entry :task (plist-get tk :id))
                (plist-put entry :writer w)
                (kiai-journal--changed entry))))
          entry))))

(defun kiai-journal-task-ended (id)
  "If task ID wrote a journal entry, record that entry."
  (when-let* ((entry (cl-find id kiai-journal--entries :key (lambda (e) (plist-get e :task)) :test #'equal))
              (tk (kiai-kernel--task id)))
    (when (equal (plist-get entry :status) "writing")
      (when (equal (plist-get tk :status) "done")
        (plist-put entry :summary (kiai-kernel--head (string-trim (kiai-kernel--str tk :summary)) 1500)))
      (kiai-journal--finish entry))))

(defun kiai-journal--finish (entry)
  "Put ENTRY together and record it, unless it is a dry run."
  (let ((summary (plist-get entry :summary)))
    (plist-put entry :text
               (concat "### " (kiai-t "kiAI journal, %s" (substring (plist-get entry :until) 0 10)) "\n\n"
                       (if (string-empty-p summary) ""
                         (concat summary "\n\n"
                                 (kiai-t "_Written by %s on this computer from the facts below, which kiAI gathered._"
                                         (plist-get entry :writer))
                                 "\n\n"))
                       (plist-get entry :facts) "\n")))
  (condition-case err
      (if (eq (plist-get entry :dry) t)
          (plist-put entry :status "dry")
        (kiai-journal--record entry)
        (plist-put entry :status "posted"))
    (error (plist-put entry :status "failed")
           (plist-put entry :error (error-message-string err))))
  (when (equal (plist-get entry :status) "posted") (kiai-journal--grow entry))
  (kiai-kernel--notice (if (equal (plist-get entry :status) "failed") "error" "info")
                       (pcase (plist-get entry :status)
                         ("posted" (kiai-t "Journal: recorded in %s" (plist-get entry :where)))
                         ("failed" (kiai-t "Journal: could not record it: %s" (plist-get entry :error)))
                         (_ (kiai-t "Journal: written, not recorded (a dry run)"))))
  (kiai-journal--changed entry)
  entry)

(defun kiai-journal--first-lines (text n)
  "TEXT up to its Nth line that is not empty."
  (let ((seen 0) out)
    (catch 'end
      (dolist (line (split-string (string-trim text) "\n"))
        (unless (string-blank-p line)
          (when (>= seen n) (throw 'end nil))
          (setq seen (1+ seen)))
        (push line out)))
    (string-trim-right (string-join (nreverse out) "\n"))))

(defun kiai-journal--grow (entry)
  "Append ENTRY, which was recorded, to the brain, where it grows.
The note is the project's journal.md: the date of ENTRY, then the
sentences written, or with no writer the first lines of the facts.
Nothing here fails the entry: see `kiai-brain-grow'."
  (condition-case err
      (kiai-brain-grow
       "journal.md" (kiai-t "kiAI journal, %s" (kiai-brain-project))
       (concat "## " (substring (plist-get entry :until) 0 10) "\n\n"
               (let ((summary (string-trim (kiai-kernel--str entry :summary))))
                 (if (string-empty-p summary)
                     (kiai-journal--first-lines (kiai-kernel--str entry :facts) 8)
                   summary))))
    (error (message "kiai: journal: the brain did not grow: %s" (error-message-string err)))))

(defun kiai-journal--issue ()
  "The number of the open issue of the journal on GitHub, opened if need be."
  (let* ((found (append (kiai-json-read
                         (kiai-autopilot--gh-out kiai-kernel-root "issue" "list" "--state" "open" "--limit" "50"
                                                 "--search" "\"kiAI journal\" in:title" "--json" "number,body"))
                        nil))
         (it (seq-find (lambda (i) (string-search kiai-journal-mark (kiai-kernel--str i :body))) found)))
    (if it (plist-get it :number)
      (let ((out (kiai-autopilot--gh-out
                  kiai-kernel-root "issue" "create" "--title" "kiAI journal"
                  "--body-file" (kiai-autopilot--body-file
                                 (concat (kiai-t "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open.")
                                         "\n\n" kiai-journal-mark)))))
        (if (string-match "/issues/\\([0-9]+\\)" out)
            (string-to-number (match-string 1 out))
          (error "The GitHub CLI said: %s" out))))))

(defun kiai-journal--record (entry)
  "Record ENTRY: on the journal issue on GitHub, or in the project memory."
  (if (kiai-autopilot--github-p)
      (let* ((n (kiai-journal--issue))
             (out (kiai-autopilot--gh-out kiai-kernel-root "issue" "comment" (number-to-string n)
                                          "--body-file" (kiai-autopilot--body-file (plist-get entry :text)))))
        (plist-put entry :where (format "#%d" n))
        (plist-put entry :url (if (string-match "https://[^ \n]+" out) (match-string 0 out) "")))
    (let ((r (kiai-kernel-memory-add
              (list :kind "note" :title (kiai-t "kiAI journal, %s" (substring (plist-get entry :until) 0 16))
                    :body (plist-get entry :text) :tags ["journal"] :author "kiAI journal"))))
      (plist-put entry :where (plist-get r :id)))))

(defun kiai-journal--after-batch (_batch)
  "A batch of `kiai auto' ended: write the journal, unless told not to."
  (when (plist-get (kiai-journal-settings) :after-auto)
    (condition-case err (kiai-journal-write)
      (error (message "kiai: journal: %s" (error-message-string err))))))

(add-hook 'kiai-autopilot-batch-ended-functions #'kiai-journal--after-batch)

(provide 'kiai-journal)
;;; kiai-journal.el ends here
