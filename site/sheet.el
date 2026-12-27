;;; sheet.el --- The cheatsheet of kiAI Emacs  -*- lexical-binding: t -*-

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

;; Loaded by site/build.el.  Two pages, A4 landscape, in the manner of the
;; cheatsheets of the R community: what you want to do, a small picture,
;; the key and the command, what it does, and an example.
;;
;; The keys are read from kiAI's keymaps.  A command that does not exist,
;; a line of the command line that `kiai' does not know, an option it
;; does not take, or a setting the settings template does not name, stops
;; the build: the sheet cannot drift from the code.

;;; Code:

(require 'cl-lib)
(require 'subr-x)

;;;; Pictures (SVG)

(defun kiai-sheet--l (en ja)
  "EN or JA, in the language of the page."
  (if (equal kiai-site--lang "ja") ja en))

(defun kiai-sheet--svg (w h &rest parts)
  "A picture W by H with PARTS."
  (format "<svg class=\"pic\" viewBox=\"0 0 %d %d\" width=\"%d\" height=\"%d\">%s</svg>"
          w h w h (apply #'concat parts)))

(defun kiai-sheet--pill-w (label)
  "The width of a pill with LABEL."
  (+ 7 (* 3.7 (string-width label))))

(defun kiai-sheet--pill (x y label &optional style)
  "A rounded label at X Y.  STYLE: a (an agent), l (the local model),
s (soft), g (grey) or o (outlined)."
  (let ((w (kiai-sheet--pill-w label)))
    (format "<g class=\"pill %s\"><rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"11\" rx=\"3\"/><text x=\"%.1f\" y=\"%.1f\">%s</text></g>"
            (or style "a") x y w (+ x (/ w 2)) (+ y 7.9) (kiai-site--esc label))))

(defun kiai-sheet--text (x y s &optional cls anchor)
  "Small text S at X Y."
  (format "<text class=\"%s\" x=\"%.1f\" y=\"%.1f\" text-anchor=\"%s\">%s</text>"
          (or cls "t") x y (or anchor "middle") (kiai-site--esc s)))

(defun kiai-sheet--arrow (x1 y1 x2 y2 &optional cls)
  "An arrow from X1 Y1 to X2 Y2."
  (format "<line class=\"%s\" x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" marker-end=\"url(#kiai-ah)\"/>"
          (or cls "ar") x1 y1 x2 y2))

(defun kiai-sheet--line (x1 y1 x2 y2 &optional cls)
  "A line from X1 Y1 to X2 Y2."
  (format "<line class=\"%s\" x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\"/>" (or cls "ln") x1 y1 x2 y2))

(defun kiai-sheet--box (x y w h &optional label cls)
  "A box at X Y, W by H, with LABEL in the middle."
  (concat (format "<rect class=\"%s\" x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%.1f\" rx=\"2\"/>"
                  (or cls "bx") x y w h)
          (if label (kiai-sheet--text (+ x (/ w 2.0)) (+ y (/ h 2.0) 2.3) label (if (equal cls "bx on") "t w" "t")) "")))

(defun kiai-sheet--doc (x y &optional w h)
  "A page of text at X Y."
  (let ((w (or w 16)) (h (or h 20)))
    (concat (format "<rect class=\"bx\" x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%.1f\" rx=\"1.5\"/>" x y w h)
            (mapconcat (lambda (i) (kiai-sheet--line (+ x 3) (+ y 4 (* i 4)) (+ x w -3 (if (= i 3) -4 0)) (+ y 4 (* i 4)) "dl"))
                       (number-sequence 0 (min 3 (floor (- h 6) 4))) ""))))

(defun kiai-sheet--dot (x y &optional cls)
  "A commit at X Y."
  (format "<circle class=\"%s\" cx=\"%.1f\" cy=\"%.1f\" r=\"2.6\"/>" (or cls "cm") x y))

(defun kiai-sheet--mark (x y ok)
  "A round mark at X Y: a tick if OK, else a cross."
  (concat (format "<circle class=\"%s\" cx=\"%.1f\" cy=\"%.1f\" r=\"5\"/>" (if ok "ok" "no") x y)
          (if ok
              (format "<polyline class=\"mk\" points=\"%.1f,%.1f %.1f,%.1f %.1f,%.1f\"/>"
                      (- x 2.3) y (- x 0.6) (+ y 1.9) (+ x 2.5) (- y 2))
            (concat (kiai-sheet--line (- x 1.9) (- y 1.9) (+ x 1.9) (+ y 1.9) "mk")
                    (kiai-sheet--line (+ x 1.9) (- y 1.9) (- x 1.9) (+ y 1.9) "mk")))))

(defun kiai-sheet--branch (x y len n &optional label)
  "A task branch off a main line at X Y: it rises and has N commits."
  (concat (kiai-sheet--line x y (+ x len) y "mn")
          (kiai-sheet--dot (+ x 4) y "cg")
          (format "<path class=\"br\" d=\"M%.1f %.1f C %.1f %.1f, %.1f %.1f, %.1f %.1f L %.1f %.1f\"/>"
                  (+ x 4) y (+ x 10) y (+ x 8) (- y 12) (+ x 16) (- y 12) (+ x len) (- y 12))
          (mapconcat (lambda (i) (kiai-sheet--dot (+ x 18 (* i 7)) (- y 12))) (number-sequence 0 (1- n)) "")
          (if label (kiai-sheet--text (+ x 16) (- y 17) label "t s" "start") "")
          (kiai-sheet--text (+ x len) (+ y 8) "main" "t s" "end")))

(defun kiai-sheet--pic-overview ()
  (let ((agents '(("Claude" . "a") ("Codex" . "a") ("Gemini" . "a") ("local" . "l"))))
    (kiai-sheet--svg
     250 118
     (kiai-sheet--box 2 14 50 18 "Emacs  C-c k")
     (kiai-sheet--box 2 40 50 18 (kiai-sheet--l "terminal  kiai" "端末  kiai"))
     (kiai-sheet--arrow 53 23 72 40) (kiai-sheet--arrow 53 49 72 49)
     (kiai-sheet--box 74 32 62 34 nil "bx on")
     (kiai-sheet--text 105 46 (kiai-sheet--l "kernel" "カーネル") "t w b")
     (kiai-sheet--text 105 56 (kiai-sheet--l "one per project" "プロジェクトに 1 つ") "t w s")
     (kiai-sheet--doc 90 84 14 17) (kiai-sheet--doc 94 88 14 17)
     (kiai-sheet--text 102 114 ".kiai/memory/*.md" "t s")
     (kiai-sheet--line 105 67 105 82 "ln d")
     (let ((i 0) (out ""))
       (dolist (a agents out)
         (let ((y (+ 6 (* i 27))))
           (setq out (concat out
                             (kiai-sheet--arrow 137 49 157 (+ y 5.5))
                             (kiai-sheet--pill 159 y (car a) (cdr a))
                             (kiai-sheet--line 196 (+ y 5.5) 248 (+ y 5.5) "mn")
                             (kiai-sheet--dot 201 (+ y 5.5) "cg")
                             (format "<path class=\"br\" d=\"M201 %.1f C 205 %.1f, 205 %.1f, 211 %.1f L 246 %.1f\"/>"
                                     (+ y 5.5) (+ y 5.5) (+ y 14) (+ y 14) (+ y 14))
                             (kiai-sheet--dot 216 (+ y 14)) (kiai-sheet--dot 224 (+ y 14))
                             (kiai-sheet--text 232 (+ y 22) (format "kiai/t%d-…" (1+ i)) "t s")))
           (setq i (1+ i))))))))

(defun kiai-sheet--pic-up ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--box 2 12 30 16 "kiai up")
                   (kiai-sheet--arrow 33 20 48 20)
                   (kiai-sheet--box 50 8 56 24 nil "bx on")
                   (kiai-sheet--text 78 18 (kiai-sheet--l "kernel" "カーネル") "t w b")
                   (kiai-sheet--text 78 27 "~/.kiai/run/*.sock" "t w s")))

(defun kiai-sheet--pic-doctor ()
  (kiai-sheet--svg 110 40
                   (cl-loop for (l . ok) in '(("git" . t) ("Claude" . t) ("Codex" . t) ("local" . t))
                            for i from 0
                            concat (concat (kiai-sheet--mark (+ 8 (* i 27)) 13 ok)
                                           (kiai-sheet--text (+ 8 (* i 27)) 30 l "t s")))))

(defun kiai-sheet--pic-edit ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--text 4 22 "$ kiai edit" "t c" "start")
                   (kiai-sheet--arrow 48 19 62 19)
                   (kiai-sheet--box 64 4 42 32 nil "bx")
                   (kiai-sheet--line 64 10 106 10 "ln")
                   (kiai-sheet--text 85 25 "Emacs" "t")))

(defun kiai-sheet--pic-task ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--doc 2 12 15 19)
                   (kiai-sheet--arrow 18 21 26 21)
                   (kiai-sheet--pill 28 15.5 "Codex")
                   (kiai-sheet--arrow 55 21 62 26)
                   (kiai-sheet--branch 63 36 46 3 "kiai/t1-…")))

(defun kiai-sheet--pic-plan ()
  (let ((labels (list (kiai-sheet--l "design" "設計") (kiai-sheet--l "implement" "実装")
                      (kiai-sheet--l "review" "レビュー"))))
    (kiai-sheet--svg 110 40
                     (cl-loop for l in labels for i from 0
                              concat (concat (kiai-sheet--box (+ 1 (* i 38)) 12 33 16 l (if (= i 0) "bx on" "bx"))
                                             (if (< i 2) (kiai-sheet--arrow (+ 34.5 (* i 38)) 20 (+ 38.5 (* i 38)) 20) ""))))))

(defun kiai-sheet--pic-compare ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--doc 2 12 15 19)
                   (kiai-sheet--arrow 18 18 30 10) (kiai-sheet--arrow 18 26 30 33)
                   (kiai-sheet--pill 32 4 "Claude") (kiai-sheet--pill 32 28 "Codex")
                   (kiai-sheet--mark 70 9.5 t) (kiai-sheet--mark 70 33.5 t)
                   (kiai-sheet--arrow 76 9.5 86 17) (kiai-sheet--arrow 76 33.5 86 27)
                   (kiai-sheet--box 88 12 20 20 nil "bx")
                   (kiai-sheet--line 98 12 98 32 "dl") (kiai-sheet--line 88 18 108 18 "dl")
                   (kiai-sheet--line 88 25 108 25 "dl")))

(defun kiai-sheet--pic-quick ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--box 2 2 106 40 nil "bx")
                   (cl-loop for i from 0 to 2
                            concat (kiai-sheet--line 7 (+ 8 (* i 5)) (- 70 (* i 12)) (+ 8 (* i 5)) "dl"))
                   (format "<rect class=\"hl\" x=\"5\" y=\"11.5\" width=\"52\" height=\"4.5\"/>")
                   (kiai-sheet--box 6 24 98 15 nil "bx on")
                   (kiai-sheet--text 55 34 (kiai-sheet--l "answer, about this line" "この行についての答え") "t w")))

(defun kiai-sheet--pic-attention ()
  (kiai-sheet--svg 110 44
                   (cl-loop for i from 0 to 3
                            concat (let ((y (+ 3 (* i 10))))
                                     (concat (kiai-sheet--box 2 y 80 8 nil (if (= i 2) "bx on" "bx"))
                                             (kiai-sheet--line 6 (+ y 4) (if (= i 2) 50 40) (+ y 4) (if (= i 2) "dl w" "dl")))))
                   (kiai-sheet--arrow 106 27 86 27)
                   (kiai-sheet--text 98 20 "j" "t b")))

(defun kiai-sheet--pic-answer ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--pill 2 14 "Claude")
                   (kiai-sheet--box 36 6 34 16 (kiai-sheet--l "edit?" "編集?") "bx")
                   (kiai-sheet--arrow 72 14 84 14)
                   (kiai-sheet--text 92 17 "y" "t b")
                   (kiai-sheet--mark 103 14 t)
                   (kiai-sheet--text 70 33 (kiai-sheet--l "or :permissions \"allow\"" "または :permissions \"allow\"") "t s")))

(defun kiai-sheet--pic-sidebar ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--box 2 2 106 40 nil "bx")
                   (format "<rect class=\"sd\" x=\"2\" y=\"2\" width=\"34\" height=\"40\" rx=\"2\"/>")
                   (cl-loop for i from 0 to 4
                            concat (concat (format "<circle class=\"%s\" cx=\"8\" cy=\"%d\" r=\"2\"/>"
                                                   (if (= i 1) "cm" "cg") (+ 9 (* i 7)))
                                           (kiai-sheet--line 13 (+ 9 (* i 7)) 32 (+ 9 (* i 7)) "dl")))
                   (cl-loop for i from 0 to 3
                            concat (kiai-sheet--line 42 (+ 10 (* i 7)) (- 100 (* i 9)) (+ 10 (* i 7)) "dl"))))

(defun kiai-sheet--pic-wait ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--pill 2 14 "t1")
                   (kiai-sheet--line 22 19.5 70 19.5 "ln d")
                   (kiai-sheet--arrow 70 19.5 82 19.5)
                   (kiai-sheet--mark 90 19.5 t)
                   (kiai-sheet--text 46 14 "--until done" "t s")
                   (kiai-sheet--text 90 34 "exit 0" "t s")))

(defun kiai-sheet--pic-diff ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--box 2 3 104 34 nil "bx")
                   (format "<rect class=\"dm\" x=\"6\" y=\"12\" width=\"70\" height=\"5\"/>")
                   (format "<rect class=\"dp\" x=\"6\" y=\"18\" width=\"86\" height=\"5\"/>")
                   (format "<rect class=\"dp\" x=\"6\" y=\"24\" width=\"60\" height=\"5\"/>")
                   (kiai-sheet--text 8 9 "@@ -12 +12,2 @@" "t s" "start")))

(defun kiai-sheet--pic-adopt ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--branch 2 36 50 3 "kiai/t1-…")
                   (kiai-sheet--arrow 56 28 68 28)
                   (kiai-sheet--line 70 36 108 36 "mn")
                   (kiai-sheet--dot 76 36 "cg") (kiai-sheet--dot 92 36)
                   (kiai-sheet--text 92 27 "1 commit" "t s")))

(defun kiai-sheet--pic-delete ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--branch 2 32 60 2 "kiai/t1-…")
                   (kiai-sheet--box 70 8 22 16 nil "bx")
                   (kiai-sheet--text 81 30 "worktree" "t s")
                   (kiai-sheet--line 66 4 104 30 "x") (kiai-sheet--line 104 4 66 30 "x")))

(defun kiai-sheet--pic-verify ()
  (kiai-sheet--svg 118 44
                   (kiai-sheet--pill 2 14 "Claude")
                   (kiai-sheet--arrow 32 19.5 38 19.5)
                   (kiai-sheet--doc 39 9 14 21)
                   (kiai-sheet--text 46 38 "diff" "t s")
                   (kiai-sheet--arrow 54 19.5 60 19.5)
                   (kiai-sheet--pill 61 14 "local" "l")
                   (kiai-sheet--text 74 38 ":test" "t s")
                   (kiai-sheet--arrow 87.5 19.5 93 19.5)
                   (kiai-sheet--pill 94 14 "PASS" "s")))

(defun kiai-sheet--pic-review ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--text 12 23 "#42" "t b")
                   (kiai-sheet--arrow 24 20 34 20)
                   (kiai-sheet--pill 36 14.5 "Codex")
                   (kiai-sheet--arrow 64 20 72 20)
                   (kiai-sheet--box 74 6 34 28 nil "bx")
                   (kiai-sheet--text 91 15 ":test ✓" "t s")
                   (kiai-sheet--line 78 21 104 21 "dl") (kiai-sheet--line 78 26 98 26 "dl")))

(defun kiai-sheet--pic-claim ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--box 2 3 106 39 nil "bx")
                   (kiai-sheet--text 6 11 ".kiai/claims.md" "t s" "start")
                   (kiai-sheet--pill 6 15 "Claude") (kiai-sheet--text 38 23 (kiai-sheet--l "the parser" "パーサー") "t" "start")
                   (kiai-sheet--pill 6 27 (kiai-sheet--l "you" "あなた") "g") (kiai-sheet--text 38 35 (kiai-sheet--l "the login page" "ログイン画面") "t" "start")))

(defun kiai-sheet--pic-autopilot ()
  (let* ((steps (list (cons (kiai-sheet--l "goal" "目標") 22) (cons "issue" 22)
                      (cons (kiai-sheet--l "work" "作業") 22) (cons (kiai-sheet--l "tests" "試験") 22)
                      (cons (kiai-sheet--l "check + judge" "確認＋判定") 46)
                      (cons "PR" 20) (cons (kiai-sheet--l "merge" "マージ") 24)))
         (gap 4.5) (x 1) xs)
    (dolist (st steps) (push x xs) (setq x (+ x (cdr st) gap)))
    (setq xs (nreverse xs))
    (let ((mid (lambda (i) (+ (nth i xs) (/ (cdr (nth i steps)) 2.0)))))
      (kiai-sheet--svg
       250 52
       (cl-loop for st in steps for i from 0 for bx in xs
                concat (concat (kiai-sheet--box bx 22 (cdr st) 15 (car st) (if (= i 4) "bx on" "bx"))
                               (if (< i 6) (kiai-sheet--arrow (+ bx (cdr st) 0.5) 29.5 (+ bx (cdr st) gap -0.5) 29.5) "")))
       ;; FAIL: back to the work, at most :rounds times.
       (let ((from (funcall mid 4)) (to (funcall mid 2)))
         (concat (format "<path class=\"ln\" d=\"M%.1f 21 C %.1f 6, %.1f 6, %.1f 20\" marker-end=\"url(#kiai-ah)\"/>"
                         from from to to)
                 (kiai-sheet--text (/ (+ from to) 2) 7 (kiai-sheet--l "FAIL: fix (up to 3 rounds)" "FAIL：直す（3 回まで）") "t s")))
       (kiai-sheet--text 125 49 (kiai-sheet--l "on a failure, the model on this computer fixes a copy too (plan B): the first to pass is kept"
                                               "落ちたら、このコンピュータのモデルも写しを直す（裏の案）。先に通ったほうを残す")
                         "t s")))))

(defun kiai-sheet--pic-ext ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--pill 2 4 "Claude")
                   (kiai-sheet--arrow 18 16 26 22)
                   (kiai-sheet--doc 28 14 18 22)
                   (kiai-sheet--text 37 11 ".el" "t s")
                   (kiai-sheet--arrow 48 25 60 25)
                   (kiai-sheet--text 64 21 "C-c C-c" "t c" "start")
                   (kiai-sheet--text 64 32 (kiai-sheet--l "load" "読み込む") "t s" "start")))

(defun kiai-sheet--pic-memory ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--doc 4 4 16 20) (kiai-sheet--doc 9 9 16 20) (kiai-sheet--doc 14 14 16 20)
                   (cl-loop for k in '("decision" "issue" "experiment") for i from 0
                            concat (kiai-sheet--pill 40 (+ 3 (* i 13)) k "s"))
                   (kiai-sheet--text 22 42 ".kiai/memory/" "t s")))

(defun kiai-sheet--pic-search ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--box 2 12 50 16 nil "bx")
                   (kiai-sheet--text 7 23 "/ cache" "t c" "start")
                   (kiai-sheet--arrow 54 20 64 20)
                   (cl-loop for i from 0 to 2
                            concat (kiai-sheet--line 68 (+ 12 (* i 7)) (- 106 (* i 10)) (+ 12 (* i 7)) (if (= i 0) "dl on" "dl")))))

(defun kiai-sheet--pic-brain ()
  (kiai-sheet--svg 110 44
                   (kiai-sheet--doc 2 10 16 20) (kiai-sheet--doc 7 15 16 20)
                   (kiai-sheet--text 13 42 "~/Notes" "t s")
                   (kiai-sheet--arrow 26 17 44 10) (kiai-sheet--line 26 27 44 33 "ln d")
                   (kiai-sheet--pill 46 4 "local" "l") (kiai-sheet--mark 82 9.5 t)
                   (kiai-sheet--pill 46 28 "Claude" "g") (kiai-sheet--mark 82 33.5 nil)
                   (kiai-sheet--text 98 23 (kiai-sheet--l "read only" "読むだけ") "t s")))

(defun kiai-sheet--pic-local ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--box 2 12 26 16 ".gguf" "bx")
                   (kiai-sheet--arrow 29 20 37 20)
                   (kiai-sheet--box 39 12 36 16 "llama.cpp" "bx on")
                   (kiai-sheet--arrow 76 20 84 20)
                   (kiai-sheet--pill 86 14.5 "local" "l")
                   (kiai-sheet--text 57 37 (kiai-sheet--l "no network" "ネットにつながない") "t s")))

(defun kiai-sheet--pic-status ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--box 2 3 106 34 nil "bx")
                   (cl-loop for (l . c) in '(("t1" . "cm") ("t2" . "cm") ("t3" . "cg")) for i from 0
                            concat (concat (kiai-sheet--dot 9 (+ 11 (* i 9)) c)
                                           (kiai-sheet--text 15 (+ 13 (* i 9)) l "t c" "start")
                                           (kiai-sheet--line 28 (+ 11 (* i 9)) (- 80 (* i 14)) (+ 11 (* i 9)) "dl")))))

(defun kiai-sheet--pic-send ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--box 2 4 46 13 nil "bx")
                   (kiai-sheet--line 6 10.5 40 10.5 "dl")
                   (kiai-sheet--box 30 22 46 13 nil "bx on")
                   (kiai-sheet--line 34 28.5 68 28.5 "dl w")
                   (kiai-sheet--arrow 78 28.5 86 28.5)
                   (kiai-sheet--pill 87 23 "t1")))

(defun kiai-sheet--pic-after ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--pill 2 4 "t1") (kiai-sheet--pill 2 25 "t2")
                   (kiai-sheet--mark 28 9.5 t) (kiai-sheet--mark 28 30.5 t)
                   (kiai-sheet--arrow 34 11 54 18) (kiai-sheet--arrow 34 29 54 22)
                   (kiai-sheet--pill 56 14.5 "t3")
                   (kiai-sheet--text 92 23 "--after" "t c")))

(defun kiai-sheet--pic-roles ()
  (kiai-sheet--svg 110 44
                   (cl-loop for (r a s) in (list (list (kiai-sheet--l "implement" "実装") "Codex" "a")
                                                 (list (kiai-sheet--l "review" "レビュー") "Claude" "a")
                                                 (list (kiai-sheet--l "check" "確認") "local" "l"))
                            for i from 0
                            concat (concat (kiai-sheet--box 2 (+ 2 (* i 14)) 40 11 r "bx")
                                           (kiai-sheet--arrow 43 (+ 7.5 (* i 14)) 55 (+ 7.5 (* i 14)))
                                           (kiai-sheet--pill 57 (+ 2 (* i 14)) a s)))))

(defun kiai-sheet--pic-allow ()
  (kiai-sheet--svg 110 40
                   (kiai-sheet--pill 2 14 "Claude")
                   (kiai-sheet--arrow 32 19.5 44 19.5)
                   (kiai-sheet--box 46 6 60 28 nil "bx")
                   (kiai-sheet--text 76 17 "worktree" "t s")
                   (kiai-sheet--line 52 24 98 24 "dl on")
                   (kiai-sheet--line 52 29 88 29 "dl")))

(defun kiai-sheet--settings ()
  "The settings template as a table: each setting, and what it does.
Read from the template that `kiai up' writes, so the two cannot differ."
  (let (head rows)
    (dolist (line (split-string (kiai-site--settings) "\n"))
      (cond
       ((string-match "\\`;; \\(.*\\)" line) (push (match-string 1 line) head))
       ((string-match "\\` *;; \\( *\\)\\(.*?\\)\\(?: +; \\(.*\\)\\)?\\'" line)
        (let ((more (> (length (match-string 1 line)) 0))
              (code (match-string 2 line)) (note (match-string 3 line)))
          ;; A line indented past the others goes on with the setting above it.
          (if (or (not more) (null rows))
              (push (cons code note) rows)
            (setcar rows (cons (concat (caar rows) "\n" code)
                               (string-join (delq nil (list (cdar rows) note)) "; "))))))))
    (unless rows (error "No settings in the template"))
    (concat (format "<p class=\"doc\">%s</p>" (kiai-site--esc (string-join (nreverse head) " ")))
            "<table class=\"set\">"
            (mapconcat (lambda (r)
                         (format "<tr><td><code>%s</code></td><td>%s</td></tr>"
                                 (replace-regexp-in-string "\n" "<br>" (kiai-site--esc (car r)))
                                 (kiai-site--esc (or (cdr r) ""))))
                       (nreverse rows) "")
            "</table>")))

;;;; What the sheet says

(defconst kiai-sheet--pages
  '(;; Page 1
    (((:title ("How kiAI works" . "kiAI のしくみ") :pic overview
       :points (("One kernel per project runs the agents: Emacs Lisp, run by Emacs in batch mode."
                 . "プロジェクトごとに 1 つのカーネルがエージェントを動かします。Emacs Lisp で書かれ、バッチの Emacs で動きます。")
                ("Each task has its own git worktree and branch: agents edit separate copies, not each other's files or yours."
                 . "タスクごとに git の worktree とブランチがあります。エージェント同士も、あなたのファイルも、ぶつかりません。")
                ("What they decide and find is kept in .kiai/memory/, in the repository, for the next agent and for you."
                 . "決めたこと・分かったことは、リポジトリの .kiai/memory/ に残り、次のエージェントもあなたも読めます。")))
      (:title ("Start" . "始める")
       :items ((:pic up :key kiai :cli "kiai up [-w DIR] [--init]"
                     :doc ("Open the board of the project; from a terminal, start its kernel. --init makes the folder a git repository."
                           . "プロジェクトのボードを開きます。端末からは、カーネルを起こします。--init はフォルダを git のリポジトリにします。")
                     :ex "cd ~/src/app && kiai up")
               (:pic doctor :key kiai-doctor :cli "kiai doctor [--json]"
                     :doc ("Check git, the agents (Claude, Codex, Gemini, the local model) and the editor."
                           . "git・エージェント（Claude・Codex・Gemini・ローカルモデル）・エディタを調べます。")
                     :ex "kiai doctor")
               (:pic status :cli "kiai status"
                     :doc ("The project's tasks, agents and memory, at a glance." . "プロジェクトのタスク・エージェント・記憶を一度に見ます。")
                     :ex "kiai status")
               (:pic edit :cli "kiai edit [PATH...] [-t]"
                     :doc ("Open files in kiAI Emacs; -t in this terminal." . "ファイルを kiAI Emacs で開きます。-t ならこの端末の中で。")
                     :ex "kiai edit src/main.c"))))
     ((:title ("Give work to agents" . "エージェントに頼む")
       :items ((:pic task :key kiai-new-task :cli "kiai task \"PROMPT\" [--agent A]"
                     :doc ("One job for one agent, in its own worktree on a branch kiai/<id>-…. Each turn that changes files is committed."
                           . "1 つの仕事を 1 つのエージェントに。専用の worktree とブランチ kiai/<id>-… で動き、ファイルが変わった往復はそのたびにコミットされます。")
                     :ex "kiai task \"fix the failing test\" --agent codex")
               (:pic plan :key kiai-plan :cli "kiai plan \"GOAL\" [--template T]"
                     :doc ("Turn a goal into design → implement → review tasks that run in order. Each gets the branch and report of the one before."
                           . "目標を 設計 → 実装 → レビュー のタスクにして、順に動かします。後のタスクは前のブランチと報告を受け取ります。")
                     :ex "kiai plan \"add CSV export\"")
               (:pic compare :key kiai-compare :cli "kiai compare \"PROMPT\" --agents A,B [--test \"CMD\"]"
                     :doc ("The same request to several agents at once. kiAI runs your tests in each worktree and shows tests, time, diff and tokens side by side."
                           . "同じ依頼を複数のエージェントに同時に出します。kiAI がそれぞれの worktree で試験を走らせ、試験・時間・差分・トークンを並べます。")
                     :ex "kiai compare \"add a --json flag\" --agents claude,codex --test \"make check\"")
               (:pic send :key kiai-send :cli "kiai send ID \"TEXT\""
                     :doc ("Follow up on a task: the agent goes on in the same worktree, and in the same conversation while its session is open."
                           . "タスクに続きを送ります。エージェントは同じ worktree で、会話が開いていれば同じ会話で続けます。")
                     :ex "kiai send t1 \"also update the README\"")
               (:pic after :cli "kiai task \"PROMPT\" --after ID,ID"
                     :doc ("Start a task when others are done, on top of their work." . "ほかのタスクが済んだら、その作業の上で始めます。")
                     :ex "kiai task \"write the docs\" --after t1,t2")
               (:pic quick :key kiai-quick :also kiai-ask
                     :doc ("A window drops down to ask about where you are: the file, the line, the region, the errors; the answer comes in the same window. C-c k a asks in an ordinary task buffer, where you also choose the agent."
                           . "いまいる所（ファイル・行・選んだ範囲・エラー）について聞く窓が下り、答えも同じ窓に出ます。C-c k a は普通のタスクとして聞き、エージェントも選べます。")))))
     ((:title ("Watch and answer" . "見て、答える")
       :items ((:pic attention :key kiai-next-attention
                     :doc ("Go to what needs you next, in any connected project: a question, or work that has finished."
                           . "つないでいるどのプロジェクトでも、次に自分が見るべきもの（問い・終わった作業）へ移ります。"))
               (:pic answer :key kiai-answer
                     :doc ("Claude, Gemini and the local model ask before they act unless you allow them (Codex works in its sandbox). Answer here, or press y on the board."
                           . "Claude・Gemini・ローカルモデルは、許していなければ動く前に聞きます（Codex はサンドボックスで動きます）。ここか、ボードで y を押して答えます。"))
               (:pic sidebar :key kiai-sidebar-toggle
                     :doc ("The connected projects and their latest tasks, with their state. While Emacs is in the background, the system tells you when an agent asks or finishes."
                           . "つないでいるプロジェクトと最近のタスクを、状態つきで並べます。Emacs が裏にあるときは、エージェントが聞いたり終えたりすると通知が出ます。"))
               (:pic wait :cli "kiai wait ID [--until finished|done|blocked]"
                     :doc ("For scripts: wait until a task finishes, is done, or waits for you."
                           . "スクリプト用：タスクが終わる・済む・答えを待つまで待ちます。")
                     :ex "kiai wait t1 --until done && kiai adopt t1")))
      (:title ("Bring the work in" . "作業を取り込む")
       :items ((:pic diff :key kiai-diff :cli "kiai diff ID"
                     :doc ("What a task changed, in diff-mode." . "タスクが変えたところを diff-mode で見ます。"))
               (:pic adopt :board kiai-adopt :cli "kiai adopt ID"
                     :doc ("Bring a task's branch into your branch as one squashed commit."
                           . "タスクのブランチを、まとめた 1 つのコミットとして今のブランチに取り込みます。"))
               (:pic delete :board kiai-delete :cli "kiai rm ID"
                     :doc ("Remove a task with its worktree and its branch." . "タスクを worktree とブランチごと消します。"))))))
    ;; Page 2
    (((:title ("A second AI checks the work" . "別の AI が確かめる")
       :items ((:pic verify :set "(:verify \"auto\" :test \"make check\")"
                     :doc ("When another agent's implementing task ends with changes, the model on this computer checks it, in a task of its own: it runs :test, reads the diff, and puts PASS or FAIL on the task. No cloud tokens. Without a local model, set :verify to an agent; if the model will not start, kiAI runs :test alone."
                           . "ほかのエージェントの実装のタスクが変更を出して終わると、このコンピュータのモデルが別のタスクで確かめます。:test を走らせ、差分を読み、PASS か FAIL をタスクに付けます。クラウドのトークンは使いません。ローカルモデルが無ければ :verify にエージェントを書きます。モデルが起動しないときは kiAI が :test だけを走らせます。"))
               (:pic review :key kiai-review-pull-request :cli "kiai review N [--agent A]"
                     :doc ("An agent reviews a pull request and posts the review on it. kiAI runs :test itself and puts the result on top. With :review (:watch t), kiAI looks every 10 minutes and reviews new ones."
                           . "エージェントがプルリクエストをレビューし、そこに載せます。kiAI 自身が :test を走らせ、結果を上に載せます。:review (:watch t) なら、10 分ごとに見て新しいものをレビューします。")
                     :ex "kiai review 42")
               (:pic claim :cli "kiai claim \"WHAT\" [--who NAME]"
                     :doc ("Say what you are doing. Agents claim their work too, in .kiai/claims.md, so the same work is not started twice by mistake."
                           . "自分がしていることを宣言します。エージェントも .kiai/claims.md で宣言するので、同じ作業を重ねて始めずにすみます。")
                     :ex "kiai claim \"the login page\" --who me")))
      (:title ("Memory and your notes" . "記憶と自分のノート")
       :items ((:pic memory :key kiai-memory-record :cli "kiai mem add KIND \"TITLE\" [\"BODY\"]"
                     :doc ("A decision, issue, experiment, research or note: one Markdown file each, in your checkout, to commit with the code. Agents record them too."
                           . "決定・課題・実験・調べもの・メモを、1 つずつ Markdown のファイルとして手元に置き、コードと一緒にコミットできます。エージェントも記録します。")
                     :ex "kiai mem add decision \"Use SQLite\" \"One file, no server\"")
               (:pic search :key kiai-memory-search :cli "kiai mem search \"Q\""
                     :doc ("Search it, in English or Japanese. kiai mem brief is what every agent reads first."
                           . "記憶を探します（英語でも日本語でも）。kiai mem brief は、どのエージェントも最初に読むまとめです。")
                     :ex "kiai mem search \"cache\"")
               (:pic brain :key kiai-brain-search :cli "kiai brain \"QUERY\" [--limit N]"
                     :doc ("Your own notes (an Obsidian vault, any folder of Markdown), read only. By default, only the model on this computer gets the tools to read them."
                           . "自分のノート（Obsidian の保管庫や Markdown のフォルダ）を、読むだけで使います。既定では、読む道具を渡すのはこのコンピュータのモデルだけです。")
                     :set "(:brain (:paths (\"~/Notes\")))"))))
     ((:title ("Autopilot: your issues to merged pull requests" . "自動運転：issue からマージまで") :pic autopilot
       :items ((:key kiai-autopilot :cli "kiai auto [--wait]"
                     :doc ("Take on every open issue, 4 at a time: the work, kiAI's test run, a check and a judge side by side, one Conventional Commit, a pull request, a squash merge. Only what should stop the merge sends the work back; smaller points become an issue for later."
                           . "開いている issue を全部、4 件ずつ。作業・kiAI の試験・確認と判定を同時に・Conventional Commit 1 つ・プルリクエスト・squash マージ。差し戻すのはマージを止めるべき問題だけで、小さな点は「あとで」の issue にします。")
                     :ex "kiai auto --wait")
               (:cli "kiai auto \"GOAL\" [--merge ai|human] [--rounds N]"
                     :doc ("The same for one goal; kiAI opens its issue. The model on this computer remixes a copy of failing work in the background (plan B), and the first to pass is kept. -\u2060-\u2060merge human leaves the merge to you."
                           . "目標 1 つで同じことをします（issue は kiAI が開く）。落ちた作業は、このコンピュータのモデルが裏で写しをリミックスし（裏の案）、先に通ったほうを残します。-\u2060-\u2060merge human ならマージはあなたが。")
                     :ex "kiai auto \"add a --json flag\" --merge human")
               (:cli "kiai"
                     :doc ("Write the journal: what was merged, what waits for you, the tokens each agent used. The model on this computer writes it, on the issue \"kiAI journal\", or in the memory."
                           . "記録を書きます：マージしたもの・あなた待ちのもの・エージェントごとのトークン。このコンピュータのモデルが書き、issue「kiAI journal」か記憶に残します。"))
               (:cli "kiai auto list | log [ID] | wait | stop ID"
                     :doc ("List the runs, read one, follow them, or stop one."
                           . "自動運転を一覧する・記録を読む・終わるまで追う・止める。"))))
      (:title ("Choose the agents" . "エージェントを選ぶ")
       :items ((:pic roles :set "(:roles (:implementer \"codex\" :reviewer \"claude\"))"
                     :doc ("Who takes each role in plans; the autopilot prefers the implementer. Who checks is :verify. Claude, Codex, Gemini, the local model, or any agent that speaks ACP."
                           . "計画で、どの役を誰にするか（自動運転は実装役を優先）。確かめる役は :verify で決めます。Claude・Codex・Gemini・ローカルモデル、または ACP で話すどのエージェントでも。"))
               (:pic allow :set "(:agents (:claude (:permissions \"allow\")))"
                     :doc ("Let an agent act without asking. It starts in its own worktree and is told to stay there, but kiAI does not hold it there."
                     . "エージェントが聞かずに動けるようにします。自分の worktree で始まり、そこにいるよう言われますが、閉じ込めるわけではありません。")))))
     ((:title ("Settings: .kiai/config.eld" . "設定：.kiai/config.eld") :settings t)
      (:title ("Extensions in Emacs Lisp" . "Emacs Lisp の拡張")
       :items ((:pic ext :key kiai-extensions
                     :doc ("Commands and hooks in .kiai/ext/*.el. An agent may propose one: read it, then C-c C-c loads it and C-c C-k throws it away."
                           . ".kiai/ext/*.el にコマンドやフックを書きます。エージェントも提案します。読んでから、C-c C-c で読み込み、C-c C-k で捨てます。"))))
      (:title ("The model on this computer" . "このコンピュータのモデル")
       :items ((:pic local :cli "kiai task \"PROMPT\" --agent local"
                     :doc ("A GGUF model in ~/.kiai/models/, run by llama.cpp. kiAI starts it when a task needs it and stops it after :idle minutes; M-x kiai-local-stop stops it now."
                           . "~/.kiai/models/ の GGUF のモデルを llama.cpp で動かします。必要なときに起こし、:idle 分使われなければ止めます。M-x kiai-local-stop ですぐ止まります。")
                     :ex "kiai task \"explain this module\" --agent local"
                     :needs kiai-local-stop))))))
  "The pages of the cheatsheet: each a list of columns, each a list of sections.")

;;;; Checks

(defun kiai-sheet--usage-lines ()
  "The usage lines of `kiai', with their continuations joined."
  (let ((usage (kiai-site--between kiai-cli--help "USAGE\n" "\n\n")))
    (seq-filter (lambda (l) (string-prefix-p "kiai " l))
                (mapcar #'string-trim (split-string usage "\n")))))

(defun kiai-sheet--subcommand-lines (sub)
  "The usage lines of `kiai' that have the subcommand SUB."
  (seq-filter (lambda (l)
                (or (string-match-p (concat "\\`kiai " (regexp-quote sub) "\\b") l)
                    (string-match-p (concat "[|/] \\(kiai \\)?" (regexp-quote sub) "\\b") l)))
              (kiai-sheet--usage-lines)))

(defun kiai-sheet--check-cli (s)
  "Signal an error unless S is a command line `kiai' takes."
  (dolist (part (split-string s "&&\\|;"))
    (let ((part (string-trim part)))
      (when (string-match "\\`kiai \\([a-z]+\\)" part)
        (let* ((sub (match-string 1 part))
               (lines (kiai-sheet--subcommand-lines sub)))
          (unless lines (error "The cheatsheet names `kiai %s', which kiai does not have" sub))
          (let ((start 0))
            (while (string-match "\\(?:^\\| \\)\\(--?[a-z-]+\\)" part start)
              (let ((opt (match-string 1 part)))
                (setq start (match-end 0))
                ;; Inside a quoted prompt, it is not an option.
                (unless (or (cl-oddp (cl-count ?\" (substring part 0 (match-beginning 1))))
                            (seq-some (lambda (l) (string-search opt l)) lines))
                  (error "The cheatsheet gives %s to `kiai %s', which does not take it" opt sub))))))))))

(defun kiai-sheet--check-setting (s)
  "Signal an error unless every keyword of the setting S is in the template."
  (let ((template (concat (kiai-site--settings) (kiai-site--read "README.md"))))
    (dolist (kw (split-string s "[^:a-z-]+" t))
      (when (string-prefix-p ":" kw)
        (unless (string-search (concat kw " ") template)
          (error "The cheatsheet names the setting %s, which kiAI does not document" kw))))
    (read s)))

(defun kiai-sheet--key (cmd &optional map)
  "The key of CMD under C-c k, or in MAP."
  (unless (commandp cmd) (error "The cheatsheet names %s, which is not a command" cmd))
  (let ((k (where-is-internal cmd (or map kiai-command-map) t)))
    (unless k (error "The cheatsheet names %s, which has no key" cmd))
    (concat (if map "" "C-c k ") (key-description k))))

;;;; HTML

(defun kiai-sheet--item (it)
  "The HTML of the item IT."
  (let ((keys (delq nil (list (and (plist-get it :key) (kiai-sheet--key (plist-get it :key)))
                              (and (plist-get it :also) (kiai-sheet--key (plist-get it :also)))
                              (and (plist-get it :board)
                                   (concat (kiai-sheet--key (plist-get it :board) kiai-board-mode-map)
                                           (kiai-sheet--l " on the board" "（ボード）")))))))
    (when (plist-get it :needs)
      (unless (commandp (plist-get it :needs)) (error "%s is not a command" (plist-get it :needs))))
    (when (plist-get it :cli) (kiai-sheet--check-cli (plist-get it :cli)))
    (when (plist-get it :ex) (kiai-sheet--check-cli (plist-get it :ex)))
    (when (plist-get it :set) (kiai-sheet--check-setting (plist-get it :set)))
    (concat "<div class=\"it\">"
            (if (plist-get it :pic)
                (format "<div class=\"pc\">%s</div>"
                        (funcall (intern (format "kiai-sheet--pic-%s" (plist-get it :pic)))))
              "<div class=\"pc\"></div>")
            "<div class=\"tx\"><p class=\"sig\">"
            (mapconcat (lambda (k) (format "<kbd>%s</kbd>" (kiai-site--esc k))) keys " ")
            (if (plist-get it :cli) (format " <code>%s</code>" (kiai-site--esc (plist-get it :cli))) "")
            (if (plist-get it :set) (format " <code>%s</code>" (kiai-site--esc (plist-get it :set))) "")
            "</p>"
            (format "<p class=\"doc\">%s</p>" (kiai-site--esc (let ((d (plist-get it :doc))) (kiai-sheet--l (car d) (cdr d)))))
            (if (plist-get it :ex) (format "<p class=\"ex\">%s</p>" (kiai-site--esc (plist-get it :ex))) "")
            "</div></div>\n")))

(defun kiai-sheet--section (sec)
  "The HTML of the section SEC."
  (let ((title (plist-get sec :title)))
    (concat "<section>"
            (format "<h2>%s</h2>" (kiai-site--esc (kiai-sheet--l (car title) (cdr title))))
            (if (plist-get sec :pic)
                (format "<div class=\"big\">%s</div>" (funcall (intern (format "kiai-sheet--pic-%s" (plist-get sec :pic)))))
              "")
            (if (plist-get sec :points)
                (concat "<ul>"
                        (mapconcat (lambda (p) (format "<li>%s</li>" (kiai-site--esc (kiai-sheet--l (car p) (cdr p)))))
                                   (plist-get sec :points) "")
                        "</ul>")
              "")
            (mapconcat #'kiai-sheet--item (plist-get sec :items) "")
            (if (plist-get sec :settings) (kiai-sheet--settings) "")
            "</section>\n")))

(defun kiai-sheet--html ()
  "The cheatsheet, as a page to print."
  (concat
   "<!DOCTYPE html>\n<html lang=\"" kiai-site--lang "\">\n<head>\n<meta charset=\"utf-8\">\n"
   (format "<title>%s</title>\n" (kiai-sheet--l "kiAI Emacs cheatsheet" "kiAI Emacs チートシート"))
   "<link rel=\"stylesheet\" href=\"sheet.css\">\n</head>\n<body>\n"
   "<svg width=\"0\" height=\"0\" style=\"position:absolute\"><defs><marker id=\"kiai-ah\" viewBox=\"0 0 6 6\" refX=\"5\" refY=\"3\" markerWidth=\"5\" markerHeight=\"5\" orient=\"auto\"><path d=\"M0 0 L6 3 L0 6 z\" fill=\"#777\"/></marker></defs></svg>\n"
   (let ((n 0))
     (mapconcat
      (lambda (page)
        (setq n (1+ n))
        (concat
         "<div class=\"page\">\n"
         (if (= n 1)
             (concat "<header><h1>kiAI Emacs <span>: : CHEATSHEET</span></h1>"
                     (format "<p>%s</p></header>\n"
                             (kiai-site--esc
                              (kiai-sheet--l "kiAI Emacs is GNU Emacs for a human and several AI agents on one project. In Emacs, start from C-c k and the board; in a terminal, from the kiai command."
                                             "kiAI Emacs は、人と複数の AI エージェントが 1 つのプロジェクトで働くための GNU Emacs です。Emacs では C-c k とボードから、端末では kiai コマンドから使います。"))))
           "")
         "<div class=\"cols\">\n"
         (mapconcat (lambda (col) (concat "<div class=\"col\">" (mapconcat #'kiai-sheet--section col "") "</div>\n"))
                    page "")
         "</div>\n"
         (format "<footer>%s</footer>\n"
                 (kiai-site--esc
                  (format "GNU GPL v3 or later • Auralune • %s • kiAI Emacs %s • %s"
                          (replace-regexp-in-string "\\`https://" "" kiai-site-repo) kiai-version
                          (kiai-sheet--l "A distribution of GNU Emacs, not part of the GNU Project."
                                         "GNU Emacs のディストリビューション（GNU プロジェクトの一部ではない）"))))
         "</div>\n"))
      kiai-sheet--pages ""))
   "</body>\n</html>\n"))

(defun kiai-sheet-write ()
  "Write the cheatsheet in each language."
  (dolist (lang '("en" "ja"))
    (let ((kiai-site--lang lang))
      (kiai-site--write (format "cheatsheet%s.html" (if (equal lang "en") "" "-ja")) (kiai-sheet--html)))))

(provide 'kiai-sheet)
;;; sheet.el ends here
