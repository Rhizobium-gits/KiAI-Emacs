;;; kiai-i18n.el --- kiAI's words in your language  -*- lexical-binding: t; -*-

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

;; Everything kiAI shows (buffers, messages, menus) is written in English
;; in the code, wrapped in `kiai-t':
;;
;;     (kiai-t "%s finished" agent)
;;
;; `kiai-t' looks the English text up in the catalog of `kiai-language'
;; and formats the result, as gettext does.  A catalog is one file,
;; i18n/kiai-i18n-LANG.el, that maps each English text to its
;; translation; a text missing from it is shown in English.  Positional
;; specs (%1$s, %2$s) let a translation put the arguments in another
;; order.
;;
;; The kernel runs in an Emacs of its own: it takes the language from
;; KIAI_LANG, which the editor sets when it starts the kernel.

;;; Code:

(require 'cl-lib)

(defconst kiai-i18n-languages
  '((en . "English") (ja . "日本語") (zh . "简体中文") (ko . "한국어")
    (es . "Español") (fr . "Français") (de . "Deutsch"))
  "The languages kiAI speaks, with their names in themselves.")

(defvar kiai-language-change-hook nil
  "Run after `kiai-language' changes, to redraw what shows its words.")

(defcustom kiai-language 'en
  "The language of kiAI's buffers, messages and menus.
English unless you choose another.  `auto' follows the language
environment of this Emacs (\\[set-language-environment])."
  :type `(choice ,@(mapcar (lambda (l) `(const :tag ,(cdr l) ,(car l))) kiai-i18n-languages)
                 (const :tag "Follow the language environment" auto))
  :set (lambda (symbol value)
         (set-default symbol value)
         (run-hooks 'kiai-language-change-hook))
  :initialize #'custom-initialize-default
  :package-version '(kiai . "0.5")
  :group 'kiai)

(defvar kiai-i18n--catalogs (make-hash-table :test #'eq)
  "Language symbol -> hash table of English text -> translation.")

(defconst kiai-i18n--directory
  (expand-file-name "i18n" (file-name-directory (or load-file-name buffer-file-name default-directory)))
  "Where the catalogs are.")

(defun kiai-i18n--from-name (name)
  "The language NAME stands for, or nil.
NAME is a code such as \"ja_JP.UTF-8\" or the name of an Emacs
language environment such as \"Japanese\"."
  (when (and (stringp name) (not (string-empty-p name)))
    (let ((n (downcase name)))
      (cond ((string-match-p "\\`\\(ja\\|japanese\\)" n) 'ja)
            ((string-match-p "\\`\\(zh\\|chinese\\)" n) 'zh)
            ((string-match-p "\\`\\(ko\\|korean\\)" n) 'ko)
            ((string-match-p "\\`\\(es\\|spanish\\)" n) 'es)
            ((string-match-p "\\`\\(fr\\|french\\)" n) 'fr)
            ((string-match-p "\\`\\(de\\|german\\)" n) 'de)
            ((string-match-p "\\`\\(en\\|english\\)" n) 'en)))))

(defun kiai-i18n-current ()
  "The language kiAI speaks now, as a symbol of `kiai-i18n-languages'."
  (let ((l (if (eq kiai-language 'auto)
               (or (kiai-i18n--from-name current-language-environment) 'en)
             kiai-language)))
    (if (assq l kiai-i18n-languages) l 'en)))

(defmacro kiai-i18n-define (language &rest pairs)
  "Define the catalog of LANGUAGE.
PAIRS alternate an English text and its translation."
  (declare (indent 1))
  `(let ((table (make-hash-table :test #'equal :size ,(/ (length pairs) 2))))
     (cl-loop for (en tr) on (list ,@pairs) by #'cddr do (puthash en tr table))
     (puthash ',language table kiai-i18n--catalogs)
     ',language))

(defun kiai-i18n-catalog (language)
  "The catalog of LANGUAGE (loading it the first time), or nil."
  (unless (eq language 'en)
    (or (gethash language kiai-i18n--catalogs)
        (let ((file (expand-file-name (format "kiai-i18n-%s" language) kiai-i18n--directory)))
          (load file t t)
          ;; Remember a missing catalog as an empty one, not to look again.
          (or (gethash language kiai-i18n--catalogs)
              (puthash language (make-hash-table :test #'equal) kiai-i18n--catalogs))))))

(defun kiai-t (text &rest args)
  "TEXT, an English text, in the current language, formatted with ARGS."
  (let* ((catalog (kiai-i18n-catalog (kiai-i18n-current)))
         (s (or (and catalog (gethash text catalog)) text)))
    (if args (apply #'format s args) s)))

(defun kiai-i18n-language-name (&optional language)
  "Name of LANGUAGE (default: the current one) in English."
  (pcase (or language (kiai-i18n-current))
    ('en "English") ('ja "Japanese") ('zh "Simplified Chinese") ('ko "Korean")
    ('es "Spanish") ('fr "French") ('de "German")))

(provide 'kiai-i18n)
;;; kiai-i18n.el ends here
