;;; early-init.el --- kiAI Emacs: what must be set before the first frame  -*- lexical-binding: t; no-byte-compile: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; kiAI Emacs is GNU Emacs started with this directory as its init directory:
;;
;;   emacs --init-directory=/path/to/kiai/emacs      (kiAI Emacs.app does this)
;;
;; It looks and works like the Emacs it is.  kiAI changes no default, no
;; key and no face of Emacs; what it adds is reached with C-c k, M-x kiai-...
;; and the Tools menu.  It keeps to its own files:
;;
;;   ~/.kiai/init.el      your settings (written on first start)
;;   ~/.kiai/custom.el    what M-x customize saves
;;   ~/.kiai/emacs/       history, caches, backups and installed packages
;;
;; It never reads ~/.emacs or ~/.emacs.d, so your own Emacs is unaffected.

;;; Code:

(defvar kiai-distribution-directory
  (file-name-directory (file-truename (or load-file-name buffer-file-name)))
  "Directory of kiAI's own Emacs Lisp.")

(defvar kiai-user-directory (expand-file-name "~/.kiai/")
  "Your kiAI settings.  The kernel keeps its own files here as well.")

(defvar kiai-state-directory (expand-file-name "emacs/" kiai-user-directory)
  "History, caches, backups and installed packages.")

;; Keep away from the user's other Emacs configuration.  Emacs prefers
;; ~/.emacs to <init-directory>/init.el, so kiAI does not rely on that
;; lookup: init.el is loaded in the place of the site start file, and
;; Emacs is told there is no user init file to look for afterwards.
(setq site-run-file (expand-file-name "init" kiai-distribution-directory)
      init-file-user nil
      user-emacs-directory kiai-state-directory)
(make-directory kiai-state-directory t)
(when (featurep 'native-compile)
  (startup-redirect-eln-cache (expand-file-name "eln-cache/" kiai-state-directory)))

;;; early-init.el ends here
