;;; kiai-test-lib.el --- What kiAI's tests share  -*- lexical-binding: t -*-

;; Copyright (C) 2026 Auralune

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

;; scripts/fake-llama.py, a pretend llama-server, is started here on a
;; port it chooses itself: a port the test chose could be in use, by a
;; kernel or a connection of an earlier test.

;;; Code:

(defun kiai-test-free-port ()
  "A port on 127.0.0.1 that nothing listens on now."
  (let ((p (make-network-process :name "kiai-free-port" :server t :host "127.0.0.1"
                                 :service t :family 'ipv4 :noquery t)))
    (prog1 (process-contact p :service) (delete-process p))))

(defun kiai-test-fake-llama (fake)
  "Start the pretend llama-server FAKE on a free port, and return it.
The port is the process's `:port'.  The server gets the environment of
the caller."
  (let* ((out (generate-new-buffer " *fake-llama*"))
         (p (make-process :name "fake-llama" :buffer out :noquery t :connection-type 'pipe
                          :command (list "python3" "-u" fake "0")))
         (port nil))
    (with-timeout (30 (error "fake-llama did not start: %s" (with-current-buffer out (buffer-string))))
      (while (not port)
        (accept-process-output p 0.1)
        (with-current-buffer out
          (goto-char (point-min))
          (when (re-search-forward "^fake-llama: listening on \\([0-9]+\\)$" nil t)
            (setq port (string-to-number (match-string 1)))))
        (unless (or port (process-live-p p))
          (error "fake-llama stopped: %s" (with-current-buffer out (buffer-string))))))
    (process-put p :port port)
    p))

(provide 'kiai-test-lib)
;;; kiai-test-lib.el ends here
