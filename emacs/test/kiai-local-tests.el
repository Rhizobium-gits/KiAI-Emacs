;;; kiai-local-tests.el --- Tests for kiai-local.el  -*- lexical-binding: t; -*-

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

;; Run: emacs --batch -L emacs -l emacs/test/kiai-local-tests.el -f ert-run-tests-batch-and-exit
;; The last test runs a kernel with scripts/fake-llama.py in place of llama-server.

;;; Code:

(require 'ert)
(require 'kiai-kernel)
(require 'kiai-test-lib (expand-file-name "test/kiai-test-lib" kiai-lisp-directory))
(require 'kiai-local)

(defun kiai-local-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-lt-" t)))))
    (dolist (args '(("init" "-q") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\ntwo\nthree\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(ert-deftest kiai-local-paths-stay-in-the-worktree ()
  (let ((wt (kiai-local-test--repo)))
    (should (equal (kiai-local--path wt "src/x.el") (expand-file-name "src/x.el" wt)))
    (should-error (kiai-local--path wt "../outside"))
    (should-error (kiai-local--path wt "/etc/passwd"))
    (should-error (kiai-local--path wt ".git/config"))))

(ert-deftest kiai-local-file-tools ()
  (let ((wt (kiai-local-test--repo)))
    (should (string-match-p "Wrote b/c.txt" (kiai-local--sync-tool wt "write_file" '(:path "b/c.txt" :content "x\ny\n"))))
    (should (file-exists-p (expand-file-name "b/c.txt" wt)))
    (should (string-match-p "^    2  two$" (kiai-local--sync-tool wt "read_file" '(:path "a.txt"))))
    (should (equal (kiai-local--sync-tool wt "read_file" '(:path "a.txt" :start_line 3 :end_line 3)) "    3  three"))
    (should (string-match-p "Edited" (kiai-local--sync-tool wt "edit_file" '(:path "a.txt" :old_text "two" :new_text "2"))))
    (should (string-search "one\n2\nthree" (with-temp-buffer (insert-file-contents (expand-file-name "a.txt" wt)) (buffer-string))))
    (should-error (kiai-local--sync-tool wt "edit_file" '(:path "a.txt" :old_text "absent" :new_text "x")))
    (kiai-local--sync-tool wt "write_file" '(:path "d.txt" :content "z\nz\n"))
    (should-error (kiai-local--sync-tool wt "edit_file" '(:path "d.txt" :old_text "z" :new_text "q")))
    (should (equal (kiai-local--sync-tool wt "list_files" nil) "a.txt"))
    (should (string-match-p "a.txt:1:one" (kiai-local--sync-tool wt "search" '(:pattern "^on"))))
    (should (equal (kiai-local--sync-tool wt "search" '(:pattern "nothing-like-this")) "No matches."))))

(ert-deftest kiai-local-tools-for-the-model ()
  (let ((names (mapcar (lambda (x) (plist-get (plist-get x :function) :name)) (kiai-local--tool-specs))))
    (dolist (n '("read_file" "list_files" "search" "write_file" "edit_file" "run" "memory_search" "task_create"))
      (should (member n names)))
    ;; Extensions are for the human to review; the local agent does not get them.
    (should-not (member "extension_write" names))
    ;; The whole list must be valid JSON for the server.
    (should (kiai-json-write (vconcat (kiai-local--tool-specs))))
    (should-not (member "search" (mapcar (lambda (x) (plist-get (plist-get x :function) :name)) (kiai-local--tool-specs (list "search")))))))

(ert-deftest kiai-local-settings-and-setup ()
  (let* ((home (make-temp-file "kiai-lt-home-" t))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (kiai-language 'en))
    (should (string-match-p "\\.gguf" (kiai-local-unavailable '(:local (:server "git")))))
    (make-directory (expand-file-name "models" home))
    (with-temp-file (expand-file-name "models/m.gguf" home))
    (should (equal (plist-get (kiai-local-settings '(:local (:server "git"))) :model)
                   (expand-file-name "models/m.gguf" home)))
    (should (null (kiai-local-unavailable '(:local (:server "git")))))
    (should (string-match-p "does not exist" (kiai-local-unavailable '(:local (:model "/no/such.gguf" :server "git")))))
    (should (string-match-p "llama.cpp" (kiai-local-unavailable '(:local (:server "no-such-llama-server")))))
    (should (equal (plist-get (kiai-local-settings '(:local (:port 5000))) :port) 5000))
    (should (equal (plist-get (kiai-local-settings nil) :port) 47181))))

(ert-deftest kiai-local-commands-that-need-no-asking ()
  "The project's test command and git commands that only read."
  (let ((kiai-kernel--config '(:test "make check")))
    (dolist (c '("make check" " make check " "git diff 5ed1a9c" "git diff" "git log -3 --oneline"
                 "git show HEAD:a.txt" "git status --short" "git log --format=\"%h %s\""
                 "git diff 5ed1a9c --stat && git log -3" "git status&&git diff"))
      (should (kiai-local--no-asking-p c)))
    (dolist (c '("make check && rm -rf ." "git push" "git diff --output=/tmp/x" "git diff --ext-diff"
                 "git diff; rm -rf ." "git log | sh" "git show $(id)" "git diff `id`" "git status > f"
                 "git -c core.pager=x diff" "git diff\nrm x" "rm -rf ."
                 "git diff && rm -rf ." "git diff &&" "git diff & rm x" "git diff && make check"))
      (should-not (kiai-local--no-asking-p c))))
  (let ((kiai-kernel--config nil))
    (should-not (kiai-local--no-asking-p ""))
    (should (kiai-local--no-asking-p "git diff"))))

(ert-deftest kiai-local-a-check-that-goes-round-must-answer ()
  "A check that had 8 commands refused, or made one call 6 times, is
asked for its answer with no tools; other calls do not count together."
  (let ((s (list :cwd "/tmp" :refusals 0)))
    (dotimes (i 7)
      (plist-put s :refusals (1+ i))
      (should-not (kiai-local--note-call s "python3 -c 1" t)))
    (plist-put s :refusals 8)
    (should (kiai-local--note-call s "python3 -c 1" t)))
  (let ((s (list :cwd "/tmp")))
    (dotimes (_ 5)
      (should-not (kiai-local--note-call s "read CHANGELOG" nil))
      (should-not (kiai-local--note-call s "git diff" nil)))
    (should-not (kiai-local--note-call s "read setup.py" nil))
    (should (kiai-local--note-call s "read CHANGELOG" nil))
    (should (plist-get s :stuck)))
  (cl-letf (((symbol-function 'kiai-local--verdict-lines) (lambda (_task) "`VERDICT: PASS` or `VERDICT: FAIL`")))
    (should (string-search "brought nothing new" (kiai-local--wrap-up-text "t1" 30 'stuck)))
    (should (string-search "VERDICT: PASS" (kiai-local--wrap-up-text "t1" 30 'stuck)))
    (should (string-search "30 steps" (kiai-local--wrap-up-text "t1" 30 nil)))))

(ert-deftest kiai-local-runs-a-task-end-to-end ()
  "A kernel runs local tasks against a pretend llama-server: the model's
edits land in the worktree, and its commands wait for permission."
  (let* ((repo (kiai-local-test--repo))
         (home (make-temp-file "kiai-lt-home-" t))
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
      (insert (format "(:local (:port %d :model %S :server \"python3\" :idle 1))" port
                      (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (status (lambda (id) (plist-get (kiai-rpc socket "task.get" (list :id id)) :status)))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)" id want (funcall status id)))
                         (while (not (equal (funcall status id) want)) (sleep-for 0.1)))))
               (texts (lambda (id kind)
                        (delq nil (mapcar (lambda (e) (and (equal (plist-get e :kind) kind) (plist-get e :text)))
                                          (kiai-rpc socket "task.transcript" (list :id id)))))))
          (unwind-protect
              (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "write a greeting" :agent "local")) :id)))
                (funcall wait id "done")
                (let ((tk (kiai-rpc socket "task.get" (list :id id))))
                  (should (equal (with-temp-buffer
                                   (insert-file-contents (expand-file-name "hello.txt" (plist-get tk :worktree)))
                                   (buffer-string))
                                 "hello from the local model\n")))
                (should (member "write hello.txt" (funcall texts id "tool")))
                (should (member "Done: the work is finished." (funcall texts id "agent")))
                (should (cl-some (lambda (s) (string-search "Local model: 2 steps" s)) (funcall texts id "thought")))
                ;; What the server was sent: tools, thinking off, the tool result.
                (let ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string)))))
                  (should (> (length (plist-get req :tools)) 6))
                  (should (equal (plist-get req :stream) t))
                  (should (equal (plist-get (aref (plist-get req :messages) 0) :role) "system"))
                  (should (equal (plist-get (aref (plist-get req :messages) 3) :role) "tool")))
                ;; A command asks first.
                (let ((id2 (plist-get (kiai-rpc socket "task.create" (list :prompt "please run-check" :agent "local")) :id)))
                  (funcall wait id2 "needs_you")
                  (let ((perm (aref (plist-get (kiai-rpc socket "state") :permissions) 0)))
                    (should (equal (plist-get perm :title) "echo checked"))
                    (kiai-rpc socket "permission.respond" (list :id (plist-get perm :id) :option "allow_once")))
                  (funcall wait id2 "done")
                  (should (member "Done: the work is finished." (funcall texts id2 "agent"))))
                ;; A model that calls one tool over and over is told, then refused.
                (let ((id3 (plist-get (kiai-rpc socket "task.create" (list :prompt "loop-check" :agent "local")) :id)))
                  (funcall wait id3 "done")
                  (let ((tools (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                           (kiai-rpc socket "task.transcript" (list :id id3)))))
                    (should (= (length tools) 6))
                    (should (string-search "call 3 of memory_search" (plist-get (nth 2 tools) :detail)))
                    (should (string-prefix-p "Not run" (plist-get (nth 5 tools) :detail)))))
                ;; So is one that records without end, each time something new.
                (let ((id5 (plist-get (kiai-rpc socket "task.create" (list :prompt "record-check" :agent "local")) :id)))
                  (funcall wait id5 "done")
                  (let ((tools (seq-filter (lambda (e) (equal (plist-get e :kind) "tool"))
                                           (kiai-rpc socket "task.transcript" (list :id id5)))))
                    (should (= (length tools) 7))
                    (should-not (string-search "records in this turn" (plist-get (nth 2 tools) :detail)))
                    (should (string-search "that is 4 records in this turn" (plist-get (nth 3 tools) :detail)))
                    (should (string-prefix-p "Not run" (plist-get (nth 6 tools) :detail)))
                    (should (= 3 (length (kiai-rpc socket "memory.list" (list :kind "note")))))))
                ;; Thinking that leaks into the reply is shown as thinking.
                (let ((id4 (plist-get (kiai-rpc socket "task.create" (list :prompt "think-check" :agent "local")) :id)))
                  (funcall wait id4 "done")
                  (should (equal (funcall texts id4 "agent") '("Done: the work is finished.")))
                  (should (cl-some (lambda (s) (string-search "I should look first. Then answer." s))
                                   (funcall texts id4 "thought"))))
                ;; So is thinking whose </think> comes late, after it began
                ;; to show as the answer; the report is the answer alone.
                (let ((id6 (plist-get (kiai-rpc socket "task.create" (list :prompt "late-think-check" :agent "local")) :id)))
                  (funcall wait id6 "done")
                  (should (equal (funcall texts id6 "agent") '("Done: the bug is in the sort key.")))
                  (should (cl-some (lambda (s) (and (string-prefix-p "I should look at the sort key first." s)
                                                    (string-suffix-p "So the fix is there." s)))
                                   (funcall texts id6 "thought")))
                  (should (equal (plist-get (kiai-rpc socket "task.get" (list :id id6)) :summary)
                                 "Done: the bug is in the sort key.")))
                ;; A judge has what it needs in its task: it answers at once,
                ;; with no tools, from a short prompt.
                (let ((id7 (plist-get (kiai-rpc socket "task.create"
                                                (list :prompt "auto-check: judge these changes" :agent "local" :role "judge"))
                                      :id)))
                  (funcall wait id7 "done")
                  (should (string-prefix-p "MERGE: NO" (plist-get (kiai-rpc socket "task.get" (list :id id7)) :summary)))
                  (should-not (funcall texts id7 "tool"))
                  (let* ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string))))
                         (messages (plist-get req :messages)))
                    (should-not (plist-member req :tools))
                    (should (= (length messages) 2))
                    (should (string-search "there are no tools" (plist-get (aref messages 0) :content)))
                    (should-not (string-search "## Project memory" (plist-get (aref messages 1) :content)))
                    (should (string-search "Change no file there" (plist-get (aref messages 1) :content))))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-local-a-reply-that-runs-on-is-cut-off ()
  "A reply stops at :max-tokens; the model is then asked, once, for its
answer in a few lines; a second reply cut off ends the turn (#80)."
  (let* ((repo (kiai-local-test--repo))
         (home (make-temp-file "kiai-lt-home-" t))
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
      (insert (format "(:local (:port %d :model %S :server \"python3\" :idle 1 :max-tokens 300))" port
                      (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (kiai-rpc socket "task.get" (list :id id))))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)"
                                                id want (plist-get (funcall get id) :status)))
                         (while (not (equal (plist-get (funcall get id) :status) want)) (sleep-for 0.1)))))
               (texts (lambda (id kind)
                        (delq nil (mapcar (lambda (e) (and (equal (plist-get e :kind) kind) (plist-get e :text)))
                                          (kiai-rpc socket "task.transcript" (list :id id))))))
               (sent (lambda () (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string))))))
          (unwind-protect
              (progn
                (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "ramble-check" :agent "local")) :id)))
                  (funcall wait id "done")
                  (should (member "Done: in short." (funcall texts id "agent")))
                  (should (cl-some (lambda (x) (string-search "the reply ran past 300 tokens and was cut off" x))
                                   (funcall texts id "thought")))
                  (let ((req (funcall sent)))
                    (should (= (plist-get req :max_tokens) 300))
                    (should (equal (plist-get req :tool_choice) "none"))
                    (should (string-prefix-p "Your reply ran past 300 tokens and was cut off."
                                             (plist-get (car (last (append (plist-get req :messages) nil))) :content)))))
                (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "runaway-check" :agent "local")) :id)))
                  (funcall wait id "done")
                  (should (= 2 (cl-count-if (lambda (x) (string-search "was cut off" x)) (funcall texts id "thought"))))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

(ert-deftest kiai-local-a-full-context-still-answers ()
  "A model is asked for its answer when its conversation fills 3/4 of the
context; when the server says it no longer fits, old tool results are
removed and the answer asked for, once; and an error from the server
is shown as the server said it."
  (let* ((repo (kiai-local-test--repo))
         (home (make-temp-file "kiai-lt-home-" t))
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
      (insert (format "(:local (:port %d :model %S :server \"python3\" :idle 1 :ctx 4000))" port
                      (expand-file-name "m.gguf" home))))
    (unwind-protect
        (let* ((up (kiai-ensure-kernel repo))
               (socket (cdr up))
               (get (lambda (id) (kiai-rpc socket "task.get" (list :id id))))
               (wait (lambda (id want)
                       (with-timeout (30 (error "task %s did not become %s (it is %s)"
                                                id want (plist-get (funcall get id) :status)))
                         (while (not (equal (plist-get (funcall get id) :status) want)) (sleep-for 0.1)))))
               (texts (lambda (id kind)
                        (delq nil (mapcar (lambda (e) (and (equal (plist-get e :kind) kind) (plist-get e :text)))
                                          (kiai-rpc socket "task.transcript" (list :id id))))))
               (sent (lambda ()
                       (let ((req (with-temp-buffer (insert-file-contents log) (kiai-json-read (buffer-string)))))
                         (list (plist-get req :tool_choice)
                               (mapcar (lambda (m) (plist-get m :content))
                                       (seq-filter (lambda (m) (equal (plist-get m :role) "tool"))
                                                   (append (plist-get req :messages) nil)))
                               (plist-get (car (last (append (plist-get req :messages) nil))) :content)))))
               (removed (lambda (x) (string-prefix-p "(kiAI: this tool result was removed" x))))
          (unwind-protect
              (progn
                ;; At 3/4 of the context (3500 of 4000 tokens, after four
                ;; tool results), the model is asked for its answer.
                (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "fill-check" :agent "local")) :id)))
                  (funcall wait id "done")
                  (should (member "Done: I read a.txt 4 times." (funcall texts id "agent")))
                  (pcase-let ((`(,choice ,tools ,last) (funcall sent)))
                    (should (equal choice "none"))
                    (should (= 4 (length tools)))
                    (should-not (seq-some removed tools))
                    (should (string-prefix-p "Your conversation fills most of the model's context" last)))
                  ;; The next turn starts in a full conversation: the old
                  ;; tool results go, and this turn can use tools again.
                  (kiai-rpc socket "task.send" (list :id id :text "fill-check, once more"))
                  (with-timeout (30 (error "the second turn did not end"))
                    (while (not (cl-some (lambda (x) (string-search "Done: I read a.txt 8 times." x))
                                         (funcall texts id "agent")))
                      (sleep-for 0.1)))
                  (funcall wait id "done")
                  (pcase-let ((`(,choice ,tools ,last) (funcall sent)))
                    (should (equal choice "none"))
                    (should (= 8 (length tools)))
                    (should (equal (mapcar removed tools) '(t t t t nil nil nil nil)))
                    (should (string-prefix-p "Your conversation fills most" last))))
                ;; When the server says the request no longer fits, the
                ;; old tool results go, and the answer is asked for.
                (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "spill-check" :agent "local")) :id)))
                  (funcall wait id "done")
                  (should (member "Done: I read a.txt 3 times." (funcall texts id "agent")))
                  (pcase-let ((`(,choice ,tools ,last) (funcall sent)))
                    (should (equal choice "none"))
                    (should (equal (mapcar removed tools) '(t nil nil)))
                    (should (string-prefix-p "Your conversation fills most" last))))
                ;; A server that fails before it streams: what it said.
                (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "error-check" :agent "local")) :id)))
                  (funcall wait id "failed")
                  (should (equal (plist-get (funcall get id) :error) "Local model: Loading model"))))
            (kiai-rpc socket "shutdown")
            (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))
      (delete-process server))))

;; #58: a server that stops while it starts fails the turn at once; a
;; check whose model cannot run runs the project's tests instead.
(ert-deftest kiai-local-a-server-that-stops-fails-at-once ()
  (let* ((repo (kiai-local-test--repo))
         (home (make-temp-file "kiai-lt-home-" t))
         (port (kiai-test-free-port))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment)))
    (with-temp-file (expand-file-name "m.gguf" home))
    (make-directory (expand-file-name ".kiai" repo))
    ;; git stands in for a server that cannot start: it does not know
    ;; llama-server's options, and stops.  The tests pass once ok.txt is in.
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:local (:port %d :model %S :server \"git\" :start-wait 10) :test \"git cat-file -e HEAD:ok.txt\")"
                      port (expand-file-name "m.gguf" home))))
    (let* ((up (kiai-ensure-kernel repo))
           (socket (cdr up))
           (get (lambda (id) (kiai-rpc socket "task.get" (list :id id))))
           (finish (lambda (role)
                     (let ((id (plist-get (kiai-rpc socket "task.create"
                                                    (list :prompt "check it" :agent "local" :role role))
                                          :id))
                           (t0 (float-time)))
                       (with-timeout (60 (error "task %s did not end" id))
                         (while (member (plist-get (funcall get id) :status) '("queued" "running"))
                           (sleep-for 0.2)))
                       ;; Not the 10 minutes of :start-wait.
                       (should (< (- (float-time) t0) 30))
                       (funcall get id)))))
      (unwind-protect
          (progn
            (let ((tk (funcall finish "general")))
              (should (equal (plist-get tk :status) "failed"))
              (should (string-search "stopped while it was starting" (plist-get tk :error))))
            (let ((tk (funcall finish "verifier")))
              (should (equal (plist-get tk :status) "done"))
              (should (string-prefix-p "VERDICT: FAIL\n- Tests run by kiAI (`git cat-file -e HEAD:ok.txt`): failed"
                                       (plist-get tk :summary)))
              (should (string-search "no one read the code" (plist-get tk :summary))))
            (with-temp-file (expand-file-name "ok.txt" repo) (insert "ok\n"))
            (kiai-kernel--git repo "add" "ok.txt")
            (kiai-kernel--git repo "commit" "-qm" "ok")
            (let ((tk (funcall finish "verifier")))
              (should (equal (plist-get tk :status) "done"))
              (should (string-prefix-p "Tests run by kiAI (`git cat-file -e HEAD:ok.txt`): passed"
                                       (plist-get tk :summary)))
              (should-not (string-search "VERDICT" (plist-get tk :summary)))))
        (kiai-rpc socket "shutdown")
        (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))))

;; #61: while something answers on the port (a server still loading its
;; model), kiAI waits, even though the server it started itself stopped.
(ert-deftest kiai-local-waits-while-a-server-loads ()
  (let* ((home (make-temp-file "kiai-lt-home-" t))
         (fake (expand-file-name "../scripts/fake-llama.py" (directory-file-name kiai-lisp-directory)))
         (port nil)
         (process-environment (append (list (concat "KIAI_HOME=" home) "FAKE_LLAMA_LOADING=4")
                                      process-environment))
         (kiai-kernel--config nil)
         (server nil) (got 'waiting) (t0 (float-time)))
    (skip-unless (and (executable-find "python3") (file-exists-p fake)))
    (setq server (kiai-test-fake-llama fake) port (process-get server :port))
    (setq kiai-kernel--config (list :local (list :port port :model (expand-file-name "m.gguf" home)
                                                 ;; It stops at once, as one would whose port is taken.
                                                 :server "git" :start-wait 1)))
    (with-temp-file (expand-file-name "m.gguf" home))
    (unwind-protect
        (progn
          ;; Until it answers at all.
          (with-timeout (10 (error "fake-llama did not start"))
            (while (not (eq 0 (call-process "curl" nil nil nil "-s" "-m" "1"
                                            (format "http://127.0.0.1:%d/health" port))))
              (sleep-for 0.1)))
          (kiai-local-ensure-server (lambda (err) (setq got err)))
          (with-timeout (20 (error "ensure-server did not call back"))
            (while (eq got 'waiting) (accept-process-output nil 0.1)))
          (should (null got))
          ;; It waited for the model to load.
          (should (> (- (float-time) t0) 3)))
      (delete-process server))))

;; #63: kernels of other projects share the server.  One must not stop
;; it as idle while another waits on it, and one that waits must see soon
;; that another stopped it.
(ert-deftest kiai-local-kernels-share-the-server ()
  (let* ((home (make-temp-file "kiai-lt-home-" t))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment))
         (kiai-kernel--config (list :local (list :model (expand-file-name "m.gguf" home) :idle 1)))
         (pidf (kiai-local--run-file "llama-server.pid"))
         (used (kiai-local--run-file "llama-server.used"))
         (lock (kiai-local--run-file "llama-server.starting"))
         (age (lambda (f) (- (float-time) (float-time (file-attribute-modification-time (file-attributes f))))))
         (write (lambda (f text &optional ago)
                  (with-temp-file f (insert text))
                  (when ago (set-file-times f (time-subtract nil ago))))))
    (make-directory (file-name-directory pidf) t)
    ;; This Emacs stands in for the server: its pid lives, and it is not
    ;; llama-server, so no one sends it a signal.
    (funcall write pidf (number-to-string (emacs-pid)))
    (funcall write used "0" 3600)
    (let ((kiai-local--busy 1))
      (kiai-local-stop-idle-server)
      (should (file-exists-p pidf))
      (should (< (funcall age used) 60)))
    (funcall write used "0" 3600)
    (let ((kiai-local--busy 0))
      (kiai-local-stop-idle-server)
      (should-not (file-exists-p pidf)))
    ;; Without a pid file, the server may run only just after its start.
    (let ((s (kiai-local-settings)))
      (funcall write lock "0")
      (should (kiai-local--server-alive-p))
      (should-not (kiai-local--start-needed-p s))
      ;; A lock left behind by a kernel that stopped as it waited.
      (funcall write lock "0" (1+ kiai-local-pid-wait))
      (should-not (kiai-local--server-alive-p))
      (should (kiai-local--start-needed-p s))
      (delete-file lock)
      (should-not (kiai-local--server-alive-p))
      (should (kiai-local--start-needed-p s))
      (funcall write pidf (number-to-string (emacs-pid)))
      (should (kiai-local--server-alive-p))
      (funcall write lock "0" 600)
      (should-not (kiai-local--start-needed-p s)))))

(ert-deftest kiai-local-file-tools-keep-line-ends-and-utf-8 ()
  "edit_file writes a file back with the line ends it had, as UTF-8."
  (let* ((dir (make-temp-file "kiai-lt-files-" t))
         (dos (expand-file-name "dos.txt" dir))
         (bytes (lambda (f) (with-temp-buffer (set-buffer-multibyte nil)
                                              (insert-file-contents-literally f) (buffer-string)))))
    (let ((coding-system-for-write 'no-conversion))
      (write-region (encode-coding-string "一行目\r\nsecond line\r\n" 'utf-8) nil dos nil 'silent))
    (should (string-search "一行目" (kiai-local--sync-tool dir "read_file" '(:path "dos.txt"))))
    (kiai-local--sync-tool dir "edit_file" '(:path "dos.txt" :old_text "second" :new_text "2nd"))
    (should (equal (funcall bytes dos) (encode-coding-string "一行目\r\n2nd line\r\n" 'utf-8)))
    (kiai-local--sync-tool dir "write_file" '(:path "new.txt" :content "新しい\n"))
    (should (equal (funcall bytes (expand-file-name "new.txt" dir)) (encode-coding-string "新しい\n" 'utf-8)))))

(provide 'kiai-local-tests)
;;; kiai-local-tests.el ends here
