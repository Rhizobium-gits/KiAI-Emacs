;;; kiai-kernel-tests.el --- Tests for the kiAI kernel  -*- lexical-binding: t; -*-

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

;; Run: emacs -Q --batch -L . -l test/kiai-kernel-tests.el -f ert-run-tests-batch-and-exit
;;
;; The last test starts a real kernel (a batch Emacs) on a temporary
;; repository, with scripts/fake-agent.py as its agent: no AI is used.

;;; Code:

(require 'ert)
(require 'kiai-kernel)

(defun kiai-kernel-test--repo ()
  "A new git repository with one commit; return its root."
  (let ((dir (directory-file-name (file-truename (make-temp-file "kiai-kt-" t)))))
    (dolist (args '(("init" "-q") ("config" "user.name" "t") ("config" "user.email" "t@t")))
      (apply #'kiai-kernel--git dir args))
    (with-temp-file (expand-file-name "a.txt" dir) (insert "one\n"))
    (kiai-kernel--git dir "add" ".")
    (kiai-kernel--git dir "commit" "-qm" "init")
    dir))

(ert-deftest kiai-kernel-login-shells-keep-the-starting-path-first ()
  "A login shell sets PATH again, as a terminal does; the folders the
kernel was started with (a virtual environment activated in the
terminal, say) come first, and the system's own are left to the shell."
  (skip-unless (not (eq system-type 'windows-nt)))
  (let* ((venv (make-temp-file "kiai-kt-venv-" t))
         (bin (expand-file-name "bin" venv))
         (kiai-start-path (string-join (list bin "/usr/bin" "/bin") path-separator)))
    (make-directory bin)
    (with-temp-file (expand-file-name "kiai-kt-probe" bin) (insert "#!/bin/sh\necho from-the-venv\n"))
    (set-file-modes (expand-file-name "kiai-kt-probe" bin) #o755)
    (should (equal (kiai-start-path-first) (list bin)))
    (let ((args (kiai-shell-args "kiai-kt-probe" t)))
      (with-temp-buffer
        (apply #'call-process (car args) nil t nil (cdr args))
        (should (equal (string-trim (buffer-string)) "from-the-venv"))))
    (let ((kiai-start-path "/usr/bin:/bin:/usr/sbin:/sbin"))
      (should-not (kiai-start-path-first))
      (should (equal (last (kiai-shell-args "make check" t)) '("make check"))))
    (should (equal (kiai-shell-args "make check") '("/bin/sh" "-c" "make check")))))

(ert-deftest kiai-kernel-codex-gets-the-effort-of-the-role ()
  "A task's role picks the reasoning effort Codex is run at (#107).
A check runs at medium unless the config says otherwise."
  (let ((kiai-kernel--config '(:effort (:verifier "high" :implementer "low")))
        (kiai-kernel--tasks (list (list :id "t1" :role "verifier") (list :id "t2" :role "implementer")
                                  (list :id "t3" :role "judge"))))
    (should (equal (kiai-kernel--effort "t1") "high"))
    (should (equal (kiai-kernel--effort "t2") "low"))
    (should-not (kiai-kernel--effort "t3"))
    (should-not (kiai-kernel--effort "nope"))
    ;; Nothing in the config: a check at medium, the rest as the agent is set.
    (let ((kiai-kernel--config nil))
      (should (equal (kiai-kernel--effort "t1") "medium"))
      (should-not (kiai-kernel--effort "t2"))
      (should-not (kiai-kernel--effort "t3")))
    (let ((kiai-kernel--config '(:effort (:implementer "low"))))
      (should (equal (kiai-kernel--effort "t1") "medium")))
    ;; An empty level: the agent's own setting, for a check too.
    (let ((kiai-kernel--config '(:effort (:verifier ""))))
      (should-not (kiai-kernel--effort "t1"))))
  (let ((args (kiai-kernel--codex-args '(:thread "th1") "/w" "medium")))
    (should (member "model_reasoning_effort=\"medium\"" args))
    ;; The settings come before `resume', and the prompt last.
    (should (< (cl-position "model_reasoning_effort=\"medium\"" args :test #'equal)
               (cl-position "resume" args :test #'equal)))
    (should (equal (last args) '("-"))))
  (should-not (seq-some (lambda (a) (string-prefix-p "model_reasoning_effort" a))
                        (kiai-kernel--codex-args nil "/w" nil))))

(ert-deftest kiai-json-as-is-keeps-false-and-null ()
  "JSON read with `kiai-json-as-is' is written out as it came (#68)."
  (let ((text "{\"a\":false,\"b\":null,\"c\":true,\"d\":[false]}"))
    (should (equal (let ((kiai-json-as-is t)) (kiai-json-write (kiai-json-read text))) text))
    (should (equal (kiai-json-read text) '(:a nil :b nil :c t :d [nil])))))

(ert-deftest kiai-kernel-path-hash-is-stable ()
  ;; FNV-1a (64 bits, low 48 kept), as the kernel has always computed it,
  ;; so sockets and state carry over between versions.
  (should (equal (kiai-path-hash "/Users/me/project") "df583e7aabcf"))
  (should (equal (kiai-slug "Top_Words を追加!") "top-words"))
  (should (equal (kiai-slug "日本語だけ") "task")))

(ert-deftest kiai-kernel-memory-roundtrip ()
  (let ((kiai-kernel-root (kiai-kernel-test--repo))
        (kiai-kernel--memory (make-hash-table :test #'equal)))
    (let ((d (kiai-kernel-memory-add-record
              (list :kind "decision" :title "記憶はリポジトリの Markdown に置く"
                    :body "## Rationale\nGit で差分が見えるから。" :tags ["memory"]))))
      (should (equal (plist-get d :id) "D1")))
    (let ((i (kiai-kernel-memory-add-record (list :kind "issue" :title "Search ignores tags"))))
      (should (equal (plist-get i :id) "I1"))
      (should (equal (plist-get i :status) "open")))
    (should (equal (plist-get (cdr (car (kiai-kernel-memory-search "マークダウン Markdown"))) :id) "D1"))
    (should (equal (plist-get (cdr (car (kiai-kernel-memory-search "tags" "issue"))) :id) "I1"))
    (kiai-kernel-memory-update-record "I1" "resolved" nil "fixed in t1" "codex")
    ;; Read back from the files.
    (kiai-kernel--memory-reload)
    (should (equal (plist-get (gethash "I1" kiai-kernel--memory) :status) "resolved"))
    (should (string-search "fixed in t1" (plist-get (gethash "I1" kiai-kernel--memory) :body)))
    (should (equal (plist-get (gethash "D1" kiai-kernel--memory) :title) "記憶はリポジトリの Markdown に置く"))
    (should (string-search "[D1]" (kiai-kernel-memory-brief)))
    (should-error (kiai-kernel-memory-add-record (list :kind "bogus" :title "x")))))

(ert-deftest kiai-kernel-tokens-handle-mixed-text ()
  (let ((tk (kiai-kernel-memory-tokens "ACP接続の設計 v2")))
    (should (member "acp" tk))
    (should (member "接続" tk))
    (should (member "v2" tk))))

(ert-deftest kiai-kernel-worktree-commit-diff-adopt ()
  (let* ((repo (kiai-kernel-test--repo))
         (base (kiai-kernel-git-head repo))
         (wt (expand-file-name "wt" (make-temp-file "kiai-kt-wt-" t))))
    (kiai-kernel--git-add-worktree repo wt "kiai/t1" base)
    (with-temp-file (expand-file-name "a.txt" wt) (insert "one\ntwo\n"))
    (with-temp-file (expand-file-name "b.txt" wt) (insert "new\n"))
    (let ((s (kiai-kernel--git-diffstat wt base)))
      (should (equal (list (plist-get s :files) (plist-get s :insertions)) '(2 2))))
    (should (string-search "+two" (kiai-kernel--git-diff wt base)))
    (should (kiai-kernel--git-auto-commit wt "codex" "t1"))
    (should-not (kiai-kernel--git-auto-commit wt "codex" "t1 again"))
    (should-not (string-empty-p (kiai-kernel--git-adopt repo "kiai/t1" "Adopt t1")))
    (should (file-exists-p (expand-file-name "b.txt" repo)))))

(ert-deftest kiai-kernel-commits-leave-out-new-artifacts ()
  "What tests leave behind stays out of a commit, unless it is tracked."
  (let* ((repo (kiai-kernel-test--repo))
         (kiai-kernel--config (kiai-kernel-default-config))
         (wt (expand-file-name "wt" (make-temp-file "kiai-kt-wt-" t))))
    (with-temp-file (expand-file-name "kept.pyc" repo) (insert "tracked\n"))
    (kiai-kernel--git repo "add" "kept.pyc")
    (kiai-kernel--git repo "commit" "-qm" "track kept.pyc")
    (kiai-kernel--git-add-worktree repo wt "kiai/t1" (kiai-kernel-git-head repo))
    (dolist (f '("b.py" "sub/c.py" "sub/__pycache__/c.cpython-314.pyc" "__pycache__/b.pyc"
                 "top.pyc" "node_modules/x/i.js" ".DS_Store" "kept.pyc"))
      (make-directory (file-name-directory (expand-file-name f wt)) t)
      (with-temp-file (expand-file-name f wt) (insert "changed\n")))
    (let ((s (kiai-kernel--git-diffstat wt "HEAD")))
      (should (equal (sort (append (plist-get s :paths) nil) #'string<) '("b.py" "kept.pyc" "sub/c.py"))))
    (should (kiai-kernel--git-auto-commit wt "codex" "t1"))
    (should (equal (split-string (kiai-kernel--out (kiai-kernel--git wt "show" "--name-only" "--format=" "HEAD")))
                   '("b.py" "kept.pyc" "sub/c.py")))
    ;; Only leftovers changed: nothing to commit.
    (with-temp-file (expand-file-name "more.pyc" wt) (insert "x\n"))
    (should-not (kiai-kernel--git-auto-commit wt "codex" "t1 again"))
    ;; :artifacts () adds everything, as before.
    (let ((kiai-kernel--config (plist-put (copy-sequence kiai-kernel--config) :artifacts nil)))
      (should (kiai-kernel--git-auto-commit wt "codex" "t1 all"))
      (should (string-search "more.pyc" (kiai-kernel--out (kiai-kernel--git wt "show" "--name-only" "HEAD")))))))

(ert-deftest kiai-kernel-config-merges-project-settings ()
  (let ((repo (kiai-kernel-test--repo)))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert "(:test \"make check\" :roles (:implementer \"claude\")\n"
              " :agents (:claude (:permissions \"allow\") :fake (:command \"python3\")))"))
    (let* ((c (kiai-kernel-load-config repo))
           (cfg (car c)))
      (should (null (cdr c)))
      (should (equal (plist-get cfg :test) "make check"))
      ;; Merged key by key: the rest of the defaults stay.
      (should (equal (plist-get (plist-get cfg :roles) :implementer) "claude"))
      (should (equal (plist-get (plist-get cfg :roles) :researcher) "gemini"))
      (should (equal (plist-get (plist-get (plist-get cfg :agents) :claude) :permissions) "allow"))
      (should (equal (plist-get (plist-get (plist-get cfg :agents) :claude) :command) "node"))
      (should (member "fake" (kiai-kernel-agent-names cfg))))
    (with-temp-file (expand-file-name ".kiai/config.toml" repo) (insert "test = \"x\"\n"))
    (should (string-search "config.toml" (car (cdr (kiai-kernel-load-config repo)))))))

(ert-deftest kiai-kernel-listens-on-tcp-when-the-socket-path-is-too-long ()
  "A kiAI folder so deep that the path of a kernel's socket is too long
for a Unix-domain socket: the kernel listens on TCP, and answers."
  (let* ((repo (kiai-kernel-test--repo))
         (home (expand-file-name (make-string 110 ?d) (make-temp-file "kiai-kt-long-" t)))
         (process-environment (cons (concat "KIAI_HOME=" home) process-environment)))
    (make-directory home t)
    (let* ((up (kiai-ensure-kernel repo))
           (socket (cdr up)))
      (unwind-protect
          (progn
            (should (> (string-bytes socket) kiai-socket-path-max))
            (should (kiai--tcp-endpoint socket))
            (should (equal (plist-get (kiai-rpc socket "state") :workspace) (car up))))
        (kiai-rpc socket "shutdown")
        (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))))))

;; An Emacs that runs with --batch ends at an error in a sentinel or a
;; filter.  On MS-Windows the kernel ended so when a task of the local
;; model was stopped while its request was being sent (#114).

(ert-deftest kiai-kernel-sending-to-a-deleted-process-is-no-error ()
  "Sending to a process that was deleted meanwhile gives nil, not an error."
  (let ((p (make-pipe-process :name "kiai-kt-gone" :noquery t)))
    (delete-process p)
    (should-not (kiai-kernel--send-all p "text")))
  (let ((p (make-pipe-process :name "kiai-kt-there" :noquery t :filter #'ignore)))
    (unwind-protect
        (should (kiai-kernel--send-all p "text"))
      (delete-process p))))

(ert-deftest kiai-kernel-goes-on-after-an-error-in-a-sentinel ()
  "With the kernel's `command-error-function', a batch Emacs goes on
after an error in a sentinel, and the error is in its log."
  (with-temp-buffer
    (let ((status
           (call-process
            (kiai-emacs-program) nil t nil "-Q" "--batch" "-L" kiai-lisp-directory "-l" "kiai-kernel" "--eval"
            (prin1-to-string
             '(progn
                (setq command-error-function #'kiai-kernel--command-error)
                (delete-process (make-pipe-process :name "x" :sentinel (lambda (&rest _) (error "boom"))))
                (accept-process-output nil 0.3)
                (princ "went on\n"))))))
      (should (equal status 0))
      (should (string-match-p "kiai: error in process sentinel: boom" (buffer-string)))
      (should (string-match-p "went on" (buffer-string))))))

(ert-deftest kiai-kernel-serves-a-task-end-to-end ()
  "A kernel in its own Emacs runs a task with a pretend agent, survives
clients that hang up, asks for permission, and stops its agents."
  (let* ((repo (kiai-kernel-test--repo))
         (agent (expand-file-name "../scripts/fake-agent.py" (directory-file-name kiai-lisp-directory)))
         (process-environment (cons (concat "KIAI_HOME=" (make-temp-file "kiai-kt-home-" t)) process-environment)))
    (skip-unless (and (executable-find "python3") (file-exists-p agent)))
    (make-directory (expand-file-name ".kiai" repo))
    (with-temp-file (expand-file-name ".kiai/config.eld" repo)
      (insert (format "(:agents (:fake (:command \"python3\" :args (\"-u\" %S) :permissions \"ask\")))" agent)))
    (let* ((up (kiai-ensure-kernel repo))
           (socket (cdr up))
           (status (lambda (id) (plist-get (kiai-rpc socket "task.get" (list :id id)) :status)))
           (wait (lambda (id want)
                   (with-timeout (20 (error "task %s did not become %s: %S" id want
                                            (let ((tk (kiai-rpc socket "task.get" (list :id id))))
                                              (list (plist-get tk :status) (plist-get tk :error)
                                                    (kiai-rpc socket "task.transcript" (list :id id))))))
                     (while (not (equal (funcall status id) want)) (sleep-for 0.1))))))
      (unwind-protect
          (let ((id (plist-get (kiai-rpc socket "task.create" (list :prompt "stream a reply" :agent "fake")) :id)))
            ;; A client that subscribes and hangs up at once must not take the kernel down.
            (dotimes (_ 3)
              (let ((p (kiai-open-connection socket "kiai-kt" :noquery t)))
                (process-send-string p "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"subscribe\"}\n")
                (delete-process p)))
            (funcall wait id "done")
            (let ((kinds (mapcar (lambda (e) (plist-get e :kind)) (kiai-rpc socket "task.transcript" (list :id id)))))
              (should (equal (car kinds) "user"))
              (should (member "agent" kinds)))
            (should (string-prefix-p "kiai/" (plist-get (kiai-rpc socket "task.get" (list :id id)) :branch)))
            ;; Permission: the agent asks, the human answers.
            (let* ((id2 (plist-get (kiai-rpc socket "task.create" (list :prompt "please ask first" :agent "fake")) :id)))
              (funcall wait id2 "needs_you")
              (let ((perm (aref (plist-get (kiai-rpc socket "state") :permissions) 0)))
                (kiai-rpc socket "permission.respond"
                          (list :id (plist-get perm :id)
                                :option (plist-get (aref (plist-get perm :options) 0) :optionId))))
              (funcall wait id2 "done")))
        (kiai-rpc socket "shutdown")
        (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))
        (should-not (kiai-socket-live-p socket))))))

;; Where Emacs has no Unix-domain sockets (MS-Windows), the kernel listens
;; on TCP; KIAI_TCP=1 makes it do so here too.
(ert-deftest kiai-kernel-tcp-endpoint-waits-for-the-whole-file ()
  "A socket file read while the kernel writes it gives no endpoint."
  (let* ((dir (make-temp-file "kiai-kt-file-" t))
         (f (expand-file-name "k.sock" dir))
         (secret (kiai-tcp-secret)))
    (should (= (length secret) 64))
    (kiai-write-private-file f (format "kiai-tcp 51234 %s" (substring secret 0 20)))
    (should-not (kiai--tcp-endpoint f))
    (kiai-write-private-file f (format "kiai-tcp 51234 %s\n" secret))
    (should (equal (kiai--tcp-endpoint f) (cons 51234 secret)))
    (should-not (directory-files dir nil "\\.tmp\\'"))
    (unless (eq system-type 'windows-nt)
      (should (= (file-modes f) #o600)))))

(ert-deftest kiai-kernel-tcp-lets-in-only-those-with-the-secret ()
  (let* ((repo (kiai-kernel-test--repo))
         (process-environment (append (list (concat "KIAI_HOME=" (make-temp-file "kiai-kt-home-" t))
                                            "KIAI_TCP=1")
                                      process-environment)))
    (let* ((up (kiai-ensure-kernel repo))
           (socket (cdr up))
           (attempt (lambda (first)
                      ;; Send FIRST, then a request; return the reply, or nil if hung up on.
                      (let* ((out "")
                             (p (make-network-process :name "kiai-kt-raw" :family 'ipv4 :host "127.0.0.1"
                                                      :service (car (kiai--tcp-endpoint socket)) :noquery t
                                                      :filter (lambda (_p s) (setq out (concat out s))))))
                        (when first (process-send-string p (concat first "\n")))
                        (ignore-errors
                          (process-send-string p "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"state\"}\n"))
                        (with-timeout (3 nil)
                          (while (and (process-live-p p) (not (string-search "\n" out)))
                            (accept-process-output p 0.05)))
                        (delete-process p)
                        (and (string-search "\"id\":7" out) out)))))
      (unwind-protect
          (let ((ep (kiai--tcp-endpoint socket)))
            (should (and (integerp (car ep)) (= (length (cdr ep)) 64)))
            (unless (eq system-type 'windows-nt)
              (should (= (file-modes socket) #o600)))
            (should-not (funcall attempt nil))
            (should-not (funcall attempt "{\"jsonrpc\":\"2.0\",\"method\":\"hello\",\"params\":{\"secret\":\"nope\"}}"))
            (should (funcall attempt (format "{\"jsonrpc\":\"2.0\",\"method\":\"hello\",\"params\":{\"secret\":%S}}"
                                             (cdr ep))))
            (should (plist-get (kiai-rpc socket "state") :tasks)))
        (kiai-rpc socket "shutdown")
        (with-timeout (5 nil) (while (kiai-socket-live-p socket) (sleep-for 0.1)))
        (should-not (kiai-socket-live-p socket))))))

(provide 'kiai-kernel-tests)
;;; kiai-kernel-tests.el ends here
