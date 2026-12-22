;;; kiai-brain-tests.el --- Tests for kiai-brain.el  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-brain-tests.el -f ert-run-tests-batch-and-exit
;; The last test runs a kernel with scripts/fake-llama.py in place of llama-server.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai-local)
(require 'kiai-mcp)
(require 'kiai-cli)

(defun kiai-brain-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-bt-repo-" t)))))
    (dolist (args '(("init" "-q") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(defun kiai-brain-test--write (file text)
  "Write TEXT to FILE, making its folder."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text)))

(defun kiai-brain-test--notes ()
  "A folder of notes like an Obsidian vault, inside a folder with a secret.
Return the folder of notes."
  (let* ((top (directory-file-name (file-truename (make-temp-file "kiai-bt-" t))))
         (dir (expand-file-name "Notes" top)))
    (kiai-brain-test--write (expand-file-name "Sourdough.md" dir)
                            "# Sourdough\n\nKeep the starter warm: the temperature matters.\n発酵の温度は 24 度にする。\n")
    (kiai-brain-test--write (expand-file-name "daily/2026-12-01.md" dir)
                            "Baked with [[Sourdough|my bread]] friends.\n")
    (kiai-brain-test--write (expand-file-name "Projects/Kiai.md" dir)
                            "# kiAI Emacs\n\nAn Emacs for working with AI agents.\n")
    (kiai-brain-test--write (expand-file-name ".obsidian/workspace.md" dir)
                            "# Sourdough secrets\nsourdough sourdough sourdough\n")
    (kiai-brain-test--write (expand-file-name "secret.md" top) "# Sourdough\nnot a note\n")
    dir))

(defmacro kiai-brain-test--with (brain tasks &rest body)
  "Run BODY with :brain BRAIN in the settings and TASKS as (ID . AGENT)."
  (declare (indent 2))
  `(let ((kiai-kernel--config (list :brain ,brain
                                    :agents (list :qwen (list :builtin "local")))))
     (cl-letf (((symbol-function 'kiai-kernel--task)
                (lambda (id) (let ((a (alist-get id ,tasks nil nil #'equal))) (and a (list :id id :agent a))))))
       ,@body)))

(ert-deftest kiai-brain-finds-notes-in-english-and-japanese ()
  (let ((dir (kiai-brain-test--notes)))
    (kiai-brain-test--with (list :paths (list dir)) nil
      (let ((hits (kiai-brain-match "sourdough")))
        ;; The title counts most; hidden folders are left out.
        (should (equal (mapcar (lambda (h) (plist-get h :id)) hits)
                       '("Notes/Sourdough.md" "Notes/daily/2026-12-01.md")))
        (should (equal (plist-get (car hits) :title) "Sourdough"))
        (should (equal (plist-get (car hits) :path) (expand-file-name "Sourdough.md" dir))))
      (let ((h (car (kiai-brain-match "発酵 温度"))))
        (should (equal (plist-get h :id) "Notes/Sourdough.md"))
        (should (= (plist-get h :line) 4))
        (should (equal (plist-get h :snippet) "発酵の温度は 24 度にする。")))
      ;; Japanese has no spaces between words: pairs of characters count.
      (should (equal (plist-get (car (kiai-brain-match "発酵温度")) :id) "Notes/Sourdough.md"))
      (should (equal (plist-get (car (kiai-brain-match "AI agents")) :id) "Notes/Projects/Kiai.md"))
      (should-not (kiai-brain-match "zebra"))
      (should-not (kiai-brain-match "  "))
      (should (= (length (kiai-brain-match "the" 1)) 1))
      (should (string-search "Notes/Sourdough.md:4" (kiai-brain-search-text "発酵")))
      (should (string-prefix-p "No notes match \"zebra\" (there are 3)" (kiai-brain-search-text "zebra"))))))

(ert-deftest kiai-brain-reads-notes-by-name ()
  (let ((dir (kiai-brain-test--notes)))
    (kiai-brain-test--with (list :paths (list dir "~/kiai-no-such-folder")) nil
      (should (equal (plist-get (kiai-brain-settings) :paths) (list dir)))
      (let ((sour (expand-file-name "Sourdough.md" dir)))
        (dolist (name '("Notes/Sourdough.md" "Sourdough.md" "Sourdough" "[[Sourdough|my bread]]"
                        "[[sourdough#Starter]]" " sourdough "))
          (should (equal (kiai-brain-find name) sour))))
      (should (equal (kiai-brain-find "Projects/Kiai") (expand-file-name "Projects/Kiai.md" dir)))
      ;; Two notes with one name: the shorter path, as in Obsidian.
      (kiai-brain-test--write (expand-file-name "archive/2025/Kiai.md" dir) "# old\n")
      (kiai-brain-test--write (expand-file-name "a/Kiai.md" dir) "# a\n")
      (should (equal (kiai-brain-find "[[Kiai]]") (expand-file-name "a/Kiai.md" dir)))
      ;; Nothing outside the folders, nor in hidden ones.
      (dolist (name '("../secret.md" "Notes/../secret.md" "secret" ".obsidian/workspace.md"
                      "Notes/.obsidian/workspace.md" "/etc/passwd" "" "workspace"))
        (should-not (kiai-brain-find name)))
      (let ((text (kiai-brain-read-text "[[Sourdough]]")))
        (should (string-prefix-p "# Notes/Sourdough.md\n\n# Sourdough" text))
        (should (string-search "24 度" text)))
      (should (string-prefix-p "No note \"../secret.md\"" (kiai-brain-read-text "../secret.md")))
      (kiai-brain-test--write (expand-file-name "Long.md" dir) (make-string 13000 ?x))
      (should (string-suffix-p "(the rest of the note is left out)" (kiai-brain-read-text "Long"))))))

(ert-deftest kiai-brain-is-open-only-to-the-agents-named ()
  (let ((dir (kiai-brain-test--notes))
        (tasks '(("t1" . "local") ("t2" . "claude") ("t3" . "qwen") ("t4" . "codex"))))
    ;; By default, only the model on this computer, by name or by :builtin.
    (kiai-brain-test--with (list :paths (list dir)) tasks
      (should (kiai-brain-allowed-p "t1"))
      (should-not (kiai-brain-allowed-p "t2"))
      (should (kiai-brain-allowed-p "t3"))
      (should-not (kiai-brain-allowed-p ""))
      (should-not (kiai-brain-allowed-p "t9"))
      (should (string-prefix-p "Not run" (plist-get (kiai-kernel--call-tool "t2" "brain_search" '(:query "sourdough")) :text)))
      (should (string-prefix-p "Not run" (plist-get (kiai-kernel--call-tool "t2" "brain_read" '(:note "Sourdough")) :text)))
      (should (string-search "Notes/Sourdough.md" (plist-get (kiai-kernel--call-tool "t1" "brain_search" '(:query "sourdough")) :text))))
    (kiai-brain-test--with (list :paths (list dir) :agents '("claude")) tasks
      (should (kiai-brain-allowed-p "t2"))
      (should-not (kiai-brain-allowed-p "t1"))
      (should-not (kiai-brain-allowed-p "t4")))
    (kiai-brain-test--with (list :paths (list dir) :agents '("all")) tasks
      (should (kiai-brain-allowed-p "t4")))
    ;; No folder, no brain.
    (kiai-brain-test--with (list :paths '("~/kiai-no-such-folder")) tasks
      (should-not (kiai-brain-allowed-p "t1")))
    (kiai-brain-test--with nil tasks
      (should-not (kiai-brain-allowed-p "t1"))
      (should-error (kiai-brain-list "x" 5))))
  ;; The model on this computer is not shown the tools it may not use.
  (let ((names (lambda (specs) (mapcar (lambda (s) (plist-get (plist-get s :function) :name)) specs))))
    (should (member "brain_search" (funcall names (kiai-local--tool-specs nil))))
    (should-not (member "brain_search" (funcall names (kiai-local--tool-specs '("brain_search" "brain_read")))))))

(ert-deftest kiai-brain-end-to-end ()
  "A kernel lets the model on this computer search and read the notes, and
keeps them from an agent in the cloud."
  (let* ((repo (kiai-brain-test--repo))
         (notes (kiai-brain-test--notes))
         (home (make-temp-file "kiai-bt-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (log (expand-file-name "request.json" home))
         (process-environment (append (list (concat "KIAI_HOME=" home) (concat "FAKE_LLAMA_LOG=" log))
                                      process-environment))
         (server nil))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:local (:port %d :model %S :server \"python3\" :idle 1) :brain (:paths (%S)))"
                      port (expand-file-name "m.gguf" home) notes)))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (status (lambda (id) (plist-get (kiai-rpc socket "task.get" (list :id id)) :status)))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)" id want (funcall status id)))
                         (while (not (equal (funcall status id) want)) (sleep-for 0.1)))))
               (tools (lambda (id)
                        (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                    (kiai-rpc socket "task.transcript" (list :id id)))))
               (listed (lambda (id)
                         (mapcar (lambda (tl) (plist-get tl :name))
                                 (plist-get (kiai-mcp--answer socket id "tools/list" nil) :tools)))))
          (unwind-protect
              (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "please brain-check" :agent "local")) :id))
                    (cloud (plist-get (kiai-rpc socket "task.create" (list :prompt "x" :agent "claude" :draft t)) :id)))
                (funcall wait id "done")
                (let ((ts (funcall tools id)))
                  (should (= (length ts) 2))
                  (should (string-search "Notes/Sourdough.md:4" (plist-get (nth 0 ts) :detail)))
                  (should (string-search "発酵の温度は 24 度にする。" (plist-get (nth 0 ts) :detail)))
                  (should (string-prefix-p "# Notes/Sourdough.md" (plist-get (nth 1 ts) :detail))))
                (let ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string)))))
                  (should (seq-find (lambda (tl) (equal (plist-get (plist-get tl :function) :name) "brain_read"))
                                    (plist-get req :tools))))
                ;; Who may read: the model on this computer, not Claude.
                (should (eq t (plist-get (kiai-rpc socket "brain.allowed" (list :task id)) :allowed)))
                (should-not (plist-get (kiai-rpc socket "brain.allowed" (list :task cloud)) :allowed))
                ;; `kiai call' shows the answer as the kernel wrote it (#68).
                (should (string-match-p "\"allowed\": *false"
                                        (kiai-cli--call socket "brain.allowed" (format "{\"task\":%S}" cloud))))
                (should (string-match-p "\"allowed\": *true"
                                        (kiai-cli--call socket "brain.allowed" (format "{\"task\":%S}" id))))
                (should (member "brain_search" (funcall listed id)))
                (should-not (member "brain_search" (funcall listed cloud)))
                (should (member "memory_search" (funcall listed cloud)))
                ;; The human searches through the kernel.
                (let ((hits (kiai-rpc socket "brain.search" (list :query "sourdough" :limit 1))))
                  (should (= (length hits) 1))
                  (should (equal (plist-get (aref hits 0) :id) "Notes/Sourdough.md"))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(provide 'kiai-brain-tests)
;;; kiai-brain-tests.el ends here
