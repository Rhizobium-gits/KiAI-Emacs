;;; kiai-brain.el --- Your own notes, for kiAI's agents  -*- lexical-binding: t; -*-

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

;; Part of the kernel.  The brain is your own notes: folders of Markdown
;; files, such as an Obsidian vault or Mnemo's ~/.mnemo/brain.  With
;;
;;   :brain (:paths ("~/Notes") :agents ("local"))
;;
;; in config.eld, the agents named in :agents get two more tools,
;; brain_search and brain_read, and you get `kiai-brain-search'.  They
;; only read the notes: no agent can write to them.  Unless :agents says
;; otherwise, only the model on this computer may read them, so your notes do
;; not leave the Mac until you name an agent in the cloud.
;;
;; The brain can grow.  With
;;
;;   :brain (:paths ("~/Notes") :grow "~/Notes/kiAI")
;;
;; kiAI itself writes what it learned into the folder :grow names, and
;; only there: for each project a folder of its own, with lessons.md
;; (the lessons learned or taught in the project, one a line; see
;; kiai-lesson.el) and journal.md (the entries of the journal that were
;; recorded; see kiai-journal.el).  kiAI only appends to these files: it
;; never deletes or rewrites a note, and it writes nothing when :grow is
;; not set.  When the folder is inside one of :paths, as above, these
;; notes are found like any other, by `kiai brain' and by brain_search,
;; in every project: what one project learned can be looked up from
;; another.
;;
;; The search needs no index: it reads the notes each time.  A word
;; counts in the title and in the text; Japanese, which is not written
;; with spaces between words, also counts by the pairs of characters a
;; word shares with a note.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'kiai-base)

(defvar kiai-kernel--config)
(defvar kiai-kernel-root)
(declare-function kiai-kernel--task "kiai-kernel")

(defconst kiai-brain-refusal
  "Not run: the human's notes are not open to this agent (:brain :agents in .kiai/config.eld)."
  "What an agent is told when the brain is not open to it.")

(defun kiai-brain-settings ()
  "The :brain settings, with defaults.
:paths are the folders that exist, :agents who may read them; :grow is
the folder where kiAI writes what it learned, or nil."
  (let* ((b (plist-get kiai-kernel--config :brain))
         (agents (append (plist-get b :agents) nil)))
    (list :paths (delq nil (mapcar (lambda (p)
                                     (and (stringp p)
                                          (let ((d (directory-file-name (expand-file-name p))))
                                            (and (file-directory-p d) d))))
                                   (append (plist-get b :paths) nil)))
          :agents (or agents '("local"))
          :limit (let ((n (plist-get b :limit))) (if (and (natnump n) (> n 0)) n 5))
          :grow (let ((g (plist-get b :grow)))
                  (and (stringp g) (not (string-blank-p g))
                       (directory-file-name (expand-file-name g)))))))

(defun kiai-brain--on-this-mac-p (agent)
  "Non-nil if AGENT is the model on this computer, by name or by :builtin."
  (or (equal agent "local")
      (equal (plist-get (plist-get (plist-get kiai-kernel--config :agents) (intern (concat ":" agent))) :builtin)
             "local")))

(defun kiai-brain-allowed-p (task)
  "Non-nil if the agent of TASK may read the brain."
  (let* ((s (kiai-brain-settings))
         (who (plist-get s :agents))
         (agent (plist-get (and (stringp task) (not (string-empty-p task)) (kiai-kernel--task task)) :agent)))
    (and (plist-get s :paths) (stringp agent)
         (or (member "all" who) (member agent who)
             (and (member "local" who) (kiai-brain--on-this-mac-p agent)))
         t)))

;;;; The notes

(defun kiai-brain--notes (roots)
  "Every note under ROOTS: (ROOT . FILE) for each Markdown file.
Hidden folders, such as .obsidian and .trash, are left out."
  (cl-loop for root in roots
           nconc (mapcar (lambda (f) (cons root f))
                         (directory-files-recursively
                          root "\\`[^.].*\\.md\\'" nil
                          (lambda (dir) (not (string-prefix-p "." (file-name-nondirectory dir))))))))

(defun kiai-brain--id (root file)
  "How the note FILE under ROOT is named to agents: ROOT's name/its path."
  (concat (file-name-nondirectory root) "/" (file-relative-name file root)))

(defun kiai-brain--read-file (file)
  "The text of FILE."
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8))
      (insert-file-contents file))
    (buffer-string)))

(defun kiai-brain--title (text file)
  "The title of the note TEXT in FILE: its first heading, or its name."
  (if (string-match "^#[ \t]+\\(.+\\)$" text)
      (string-trim (match-string 1 text))
    (file-name-base file)))

;;;; Searching

(defun kiai-brain--terms (query)
  "The words of QUERY, in lower case."
  (seq-uniq (split-string (downcase (or query "")) "[ \t\n\u3000]+" t)))

(defun kiai-brain--pairs (term)
  "The pairs of characters in TERM, if it is not plain ASCII and is long."
  (when (and (string-match-p "[^[:ascii:]]" term) (>= (length term) 3))
    (seq-uniq (cl-loop for i from 0 below (1- (length term)) collect (substring term i (+ i 2))))))

(defun kiai-brain--count (needle hay cap)
  "How many times NEEDLE is in HAY, up to CAP."
  (let ((n 0) (i 0))
    (while (and (< n cap) (setq i (string-search needle hay i)))
      (setq n (1+ n) i (+ i (length needle))))
    n))

(defun kiai-brain--score (terms title text)
  "How well the note with TITLE and TEXT (both in lower case) fits TERMS."
  (let ((score 0))
    (dolist (term terms score)
      (let ((in-title (string-search term title))
            (in-text (kiai-brain--count term text 20)))
        (if (or in-title (> in-text 0))
            (setq score (+ score (if in-title 5 0) in-text))
          ;; No whole word: Japanese gets credit for the pairs it shares,
          ;; when at least half of them are there.
          (let* ((pairs (kiai-brain--pairs term))
                 (hit (seq-count (lambda (p) (string-search p text)) pairs)))
            (when (and pairs (>= (* 2 hit) (length pairs)))
              (setq score (+ score (/ (* 2.0 hit) (length pairs)))))))))))

(defun kiai-brain--best-line (terms text)
  "The line of TEXT where TERMS (or their pairs) are most: (NUMBER . LINE)."
  (let ((keys (append terms (mapcan #'kiai-brain--pairs terms)))
        (best 0) (found nil) (n 0))
    (dolist (line (split-string text "\n"))
      (setq n (1+ n))
      (let* ((low (downcase line))
             (k (seq-count (lambda (key) (string-search key low)) keys)))
        (when (> k best) (setq best k found (cons n (string-trim line))))))
    found))

(defun kiai-brain-match (query &optional limit)
  "Search the brain for QUERY; return up to LIMIT notes, best first.
Each is a plist with :id, :path, :title, :line, :snippet and :score."
  (let* ((s (kiai-brain-settings))
         (terms (kiai-brain--terms query))
         (hits nil))
    (when terms
      (dolist (rf (kiai-brain--notes (plist-get s :paths)))
        (let* ((text (kiai-brain--read-file (cdr rf)))
               (title (kiai-brain--title text (cdr rf)))
               (score (kiai-brain--score terms (downcase title) (downcase text))))
          (when (> score 0)
            (push (list :id (kiai-brain--id (car rf) (cdr rf)) :path (cdr rf) :title title
                        :score score :text text
                        :mtime (float-time (file-attribute-modification-time (file-attributes (cdr rf)))))
                  hits)))))
    ;; The line to show is looked for in the notes shown only.
    (mapcar (lambda (h)
              (let ((best (kiai-brain--best-line terms (plist-get h :text))))
                (list :id (plist-get h :id) :path (plist-get h :path) :title (plist-get h :title)
                      :line (or (car best) 1)
                      :snippet (truncate-string-to-width (or (cdr best) "") 200 nil nil "…")
                      :score (plist-get h :score) :mtime (plist-get h :mtime))))
            (seq-take (sort hits (lambda (a b)
                                   (let ((x (plist-get a :score)) (y (plist-get b :score)))
                                     (or (> x y) (and (= x y) (> (plist-get a :mtime) (plist-get b :mtime)))))))
                      (or limit (plist-get s :limit))))))

(defun kiai-brain-search-text (query &optional limit)
  "The answer to an agent's search of the brain for QUERY, up to LIMIT notes."
  (let ((hits (kiai-brain-match query limit)))
    (if (null hits)
        (format "No notes match \"%s\" (there are %d). Try other words, or fewer."
                query (length (kiai-brain--notes (plist-get (kiai-brain-settings) :paths))))
      (concat (format "The human's notes that match \"%s\", best first (read one with brain_read):\n\n" query)
              (mapconcat (lambda (h)
                           (format "- %s — %s:%d\n  %s" (plist-get h :title) (plist-get h :id)
                                   (plist-get h :line) (plist-get h :snippet)))
                         hits "\n")))))

;;;; Reading

(defun kiai-brain--inside (root rel)
  "ROOT/REL if that is a note inside ROOT, not in a hidden folder; else nil."
  (let ((f (expand-file-name rel root)))
    (and (string-prefix-p (file-name-as-directory root) f)
         (not (string-match-p "/\\." (substring f (length root))))
         (string-suffix-p ".md" f)
         (file-regular-p f)
         ;; On a Mac, names that differ only in case are the same file:
         ;; give back the name the file has.
         (member (file-name-nondirectory f) (directory-files (file-name-directory f)))
         f)))

(defun kiai-brain-find (note)
  "The file of NOTE, or nil.
NOTE is a name as `kiai-brain-match' gives it (ROOT/PATH.md), a path
inside the brain, or the name of an Obsidian link ([[Name]], with or
without the brackets, an alias or a heading).  When several notes have
the name, the one with the shortest path is read."
  (let* ((roots (plist-get (kiai-brain-settings) :paths))
         (name (string-trim (or note "")))
         (name (string-trim (string-remove-suffix "]]" (string-remove-prefix "[[" name))))
         (name (car (split-string name "[|#]"))))
    (unless (string-empty-p (or name ""))
      (or (cl-loop for root in roots
                   for prefix = (concat (file-name-nondirectory root) "/")
                   thereis (and (string-prefix-p prefix name)
                                (kiai-brain--inside root (substring name (length prefix)))))
          (cl-loop for root in roots
                   thereis (or (kiai-brain--inside root name) (kiai-brain--inside root (concat name ".md"))))
          ;; Several notes with the name: as Obsidian does, the one with
          ;; the shortest path.
          (let* ((base (downcase (file-name-base name)))
                 (same (seq-filter (lambda (rf) (equal (downcase (file-name-base (cdr rf))) base))
                                   (kiai-brain--notes roots)))
                 (rel (lambda (rf) (file-relative-name (cdr rf) (car rf)))))
            (cdr (car (sort same (lambda (a b)
                                   (let ((x (funcall rel a)) (y (funcall rel b)))
                                     (or (< (length x) (length y))
                                         (and (= (length x) (length y)) (string< x y)))))))))))))

(defun kiai-brain-read-text (note)
  "The answer to an agent that asked for NOTE from the brain."
  (let ((f (kiai-brain-find note)))
    (if (null f)
        (format "No note \"%s\" in the human's notes. Use a name that brain_search gave." note)
      (let ((text (kiai-brain--read-file f))
            (root (cl-find-if (lambda (r) (string-prefix-p (file-name-as-directory r) f))
                              (plist-get (kiai-brain-settings) :paths))))
        (concat "# " (kiai-brain--id root f) "\n\n"
                (if (> (length text) 12000)
                    (concat (substring text 0 12000) "\n\n… (the rest of the note is left out)")
                  text))))))

(defun kiai-brain-list (query limit)
  "The notes that match QUERY, up to LIMIT, for the human's front ends."
  (unless (plist-get (kiai-brain-settings) :paths)
    (error "%s" (kiai-t "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld")))
  (vconcat (mapcar (lambda (h) (list :id (plist-get h :id) :path (plist-get h :path) :title (plist-get h :title)
                                     :line (plist-get h :line) :snippet (plist-get h :snippet)))
                   (kiai-brain-match query limit))))

;;;; Growing

;; The agents only read the notes.  kiAI itself appends what it learned
;; to them, in the folder :grow names and nowhere else.

(defun kiai-brain-project ()
  "The name of this project's folder in the folder where the brain grows.
It is the name of the project's folder, with every character outside
[A-Za-z0-9._-] replaced by -.  It is never empty, \".\" or \"..\", and
it does not begin with a dot: a hidden folder is not read as notes."
  (let ((name (replace-regexp-in-string
               "[^A-Za-z0-9._-]" "-"
               (file-name-nondirectory
                (directory-file-name (or (bound-and-true-p kiai-kernel-root) default-directory))))))
    (cond ((string-empty-p name) "project")
          ((string-prefix-p "." name) (concat "-" (substring name 1)))
          (t name))))

(defun kiai-brain--ends-with-newline-p (file)
  "Non-nil if FILE is empty or ends with a newline."
  (let ((size (file-attribute-size (file-attributes file))))
    (or (not (integerp size)) (= size 0)
        (with-temp-buffer
          (set-buffer-multibyte nil)
          (insert-file-contents-literally file nil (1- size) size)
          (eq (char-before (point-max)) ?\n)))))

(defun kiai-brain-grow (file heading text)
  "Append TEXT to the note FILE of this project, where the brain grows.
The note is DIR/PROJECT/FILE: DIR is :grow of :brain, and PROJECT is
`kiai-brain-project'.  The folder and the note are made when they are
missing, the note begun with the heading HEADING.  A TEXT that begins
with a heading is set apart by an empty line.  kiAI only appends here:
it never deletes or rewrites a note.

Return the note's file.  When :grow is not set, write nothing and
return nil.  A FILE that would be outside DIR is refused with an error,
and so is one that a link takes outside it."
  (when-let* ((dir (plist-get (kiai-brain-settings) :grow)))
    (let* ((folder (expand-file-name (kiai-brain-project) dir))
           (target (expand-file-name file folder))
           (text (string-trim-right (or text "")))
           (coding-system-for-write 'utf-8-unix)
           (create-lockfiles nil))
      (unless (and (not (file-name-absolute-p file))
                   (string-prefix-p (file-name-as-directory folder) target)
                   (string-prefix-p (file-name-as-directory (file-truename dir)) (file-truename target)))
        (error "kiAI writes its notes only inside %s: not to %s" (abbreviate-file-name dir) file))
      (unless (string-empty-p text)
        (make-directory (file-name-directory target) t)
        (if (file-exists-p target)
            (write-region (concat (if (kiai-brain--ends-with-newline-p target) "" "\n")
                                  (if (string-prefix-p "#" text) "\n" "")
                                  text "\n")
                          nil target t 'silent)
          (write-region (concat "# " heading "\n\n" text "\n") nil target nil 'silent)))
      target)))

(provide 'kiai-brain)
;;; kiai-brain.el ends here
