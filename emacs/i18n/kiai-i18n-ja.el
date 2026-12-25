;;; kiai-i18n-ja.el --- Japanese messages for kiAI Emacs  -*- lexical-binding: t; -*-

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

;; Each pair is the English text, as written in the code, and its
;; Japanese.  A missing pair shows the English.  `%s' and the other
;; format specs must stay in the same order.

;;; Code:

(require 'kiai-i18n)

(kiai-i18n-define ja
 "kiAI: disconnected from %s (%s)"
 "kiAI: %s から切れました (%s)"

 "kiAI: %s asks: %s  (%s to answer)"
 "kiAI: %s が聞いています: %s  (%s で答える)"

 "%s is waiting for you"
 "%s があなたを待っています"

 "Waits for you"
 "あなた待ち"

 "Working"
 "作業中"

 "Queued"
 "順番待ち"

 "Done, not seen"
 "完了・未確認"

 "Failed, not seen"
 "失敗・未確認"

 "Seen"
 "確認済み"

 "%s finished"
 "%s が終わりました"

 "%s failed"
 "%s が失敗しました"

 "Draft"
 "下書き"

 "Needs you"
 "確認待ち"

 "Done"
 "完了"

 "Failed"
 "失敗"

 "Stopped"
 "停止"

 "Testing"
 "検証中"

 "General"
 "汎用"

 "Design"
 "設計"

 "Implement"
 "実装"

 "Research"
 "調査"

 "Review"
 "レビュー"

 "Lead"
 "統括"

 " \\[kiai-dispatch] every command  \\[kiai-visit] open  \\[kiai-toggle-peek] peek  \\[kiai-new-task] task  \\[kiai-autopilot] autopilot  \\[kiai-answer] answer  \\[kiai-send] send more"
 " \\[kiai-dispatch] すべてのコマンド  \\[kiai-visit] 開く  \\[kiai-toggle-peek] のぞく  \\[kiai-new-task] タスク  \\[kiai-autopilot] 自動運転  \\[kiai-answer] 許可に答える  \\[kiai-send] 続きを送る"

 "Memory"
 "記憶"

 "Compare"
 "比較"

 "   (\\[kiai-memory] list  \\[kiai-memory-search] search)"
 "   (\\[kiai-memory] 一覧  \\[kiai-memory-search] 検索)"

 "Needs you (%d)"
 "確認待ち (%d)"

 "No tasks yet.\n\n  \\[kiai-plan]  plan: turn a goal into design → implement → review tasks, run in order\n  \\[kiai-new-task]  task: give one job to one agent\n  \\[kiai-compare]  compare: give the same request to several agents, side by side\n"
 "タスクはまだありません。\n\n  \\[kiai-plan]  計画: 目標を 設計 → 実装 → レビュー のタスクに分けて順につなぐ\n  \\[kiai-new-task]  タスク: 1 つの仕事を 1 体のエージェントに頼む\n  \\[kiai-compare]  比較: 同じ依頼を複数のエージェントに出して並べる\n"

 "Tasks"
 "タスク"

 "Compare %s  %s  %s%s"
 "比較 %s  %s  %s%s"

 "Plan %s  %s"
 "計画 %s  %s"

 "From %s"
 "%s から"

 " \\[kiai-send] send more  \\[kiai-diff] diff  \\[kiai-cancel] stop  \\[kiai-start] restart  \\[kiai-adopt] adopt  \\[kiai-answer] answer  \\[kiai-toggle-entry] fold  \\[kiai] board"
 " \\[kiai-send] 続きを送る  \\[kiai-diff] 差分  \\[kiai-cancel] 止める  \\[kiai-start] 再開  \\[kiai-adopt] 取り込む  \\[kiai-answer] 許可に答える  \\[kiai-toggle-entry] 開閉  \\[kiai] ボード"

 "This task was deleted."
 "このタスクは削除されました。"

 "   \\[kiai-answer] to answer"
 "   \\[kiai-answer] で答える"

 "%s is working…"
 "%s が作業中…"

 "Starts when the tasks it waits for are done."
 "上流のタスクが終わると始まります。"

 "A draft: \\[kiai-start] starts it."
 "下書きです。\\[kiai-start] で始まります。"

 "Request"
 "依頼"

 "You"
 "あなた"

 "Thinking"
 "思考"

 "Plan"
 "計画"

 "More for %s"
 "%s への続き"

 " \\[kiai-compose-send] send   \\[kiai-compose-abort] cancel   \\[completion-at-point] complete a field"
 " \\[kiai-compose-send] 送る   \\[kiai-compose-abort] やめる   \\[completion-at-point] 欄の値を補完"

 "kiAI: sent to %s"
 "kiAI: %s に送りました"

 "kiAI: gave %s to %s"
 "kiAI: %s を %s に頼みました"

 "kiAI: plan %s"
 "kiAI: 計画 %s"

 "kiAI: comparing %s"
 "kiAI: %s を比べます"

 "kiAI: recorded %s"
 "kiAI: %s を記録しました"

 "kiAI: %s (what you wrote is kept)"
 "kiAI: %s（書いた文は残してあります）"

 "New task"
 "新しいタスク"

 "An empty Agent means the role's agent.  \\[completion-at-point] completes, \\[kiai-compose-send] creates the task"
 "Agent が空なら役割の既定。\\[completion-at-point] で補完、\\[kiai-compose-send] で作る"

 "Question"
 "質問"

 "Design %s → implement %s → review %s   (Template: research starts with research, lead lets a lead agent split the work)"
 "設計 %s → 実装 %s → レビュー %s   (Template: research で調査から、lead で統括役に任せる)"

 "(none: set :test in .kiai/config.eld)"
 "（なし: .kiai/config.eld の :test）"

 "(no report yet)"
 "（報告はまだありません）"

 "Decision"
 "判断"

 "Issue"
 "課題"

 "Experiment"
 "実験"

 "Research note"
 "調査"

 "Note"
 "メモ"

 "Kind"
 "種類"

 "State"
 "状態"

 "Title"
 "題"

 "By"
 "書いた人"

 "Date"
 "日時"

 " [search: %s]"
 " [検索: %s]"

 "kiAI: %s has %d extensions; the board (C-c k k) asks whether to load them"
 "kiAI: %s に拡張が %d 個あります。ボード（C-c k k）で読み込むか聞きます"

 " %s proposes the extension %s.  Read it (edit it if you like), then \\[kiai-extension-accept] loads it, \\[kiai-extension-reject] declines it"
 " %s が拡張 %s を提案しました。読んで（直してもよい）\\[kiai-extension-accept] で読み込む / \\[kiai-extension-reject] で断る"

 "kiAI: ● waits for you  ◐ working  ◉ done, not seen\nmouse-1: what needs you next"
 "kiAI: ● あなた待ち  ◐ 作業中  ◉ 終わって未確認\nmouse-1: 次の要対応へ"

 "kiAI: nothing is waiting for you%s"
 "kiAI: あなたを待っているものはありません%s"

 " (%d working)"
 "（%d 件が作業中）"

 "kiAI: %s %s failed%s"
 "kiAI: %s %s が失敗しました%s"

 "kiAI: %s %s finished%s"
 "kiAI: %s %s が終わりました%s"

 "  %d more (j for the next)"
 "　あと %d 件（j で次へ）"

 "kiAI: no tasks (not connected to any project)"
 "kiAI: タスクがありません（どのプロジェクトにもつながっていません）"

 " No project is\n connected.\n\n"
 " つながっているプロジェクトは\n ありません。\n\n"

 " Opening a file of a project\n with .kiai connects to it.\n \\[kiai] opens the board\n"
 " ファイルを開くと .kiai のある\n プロジェクトにつながります。\n \\[kiai] でボード\n"

 "%d more (k for the board)"
 "ほか %d 件（k でボード）"

 "Other projects"
 "ほかのプロジェクト"

 "RET connects"
 "RET でつなぐ"

 "kiAI: connecting to %s…"
 "kiAI: %s につないでいます…"

 "Quick question"
 "すぐ聞く"

 "Run `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`"
 "`npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp` を実行"

 "Log in to the Codex CLI (bundled with ChatGPT.app, or `npm i -g @openai/codex`)"
 "Codex CLI (ChatGPT.app 同梱か `npm i -g @openai/codex`) にログイン"

 "Run `gemini` once in a terminal to log in"
 "ターミナルで `gemini` を一度起動してログイン"

 "Write a plist such as (:test \"make check\" ...)"
 "(:test \"make check\" ...) のような plist を書いてください"

 "%s is not read: write the settings in config.eld (an Emacs Lisp plist) in the same folder"
 "%s は読みません。設定は同じフォルダの config.eld（Emacs Lisp の plist）に書いてください"

 ";;; sample.el --- A sample kiAI project extension  -*- lexical-binding: t; -*-

;; The .el files in this folder (.kiai/ext/) are loaded when Emacs opens
;; this project (the first time, you are asked).  They are ordinary Emacs
;; Lisp.  Agents can propose extensions too, with the MCP tool
;; extension_write: a proposal is shown in Emacs, and does nothing until
;; you load it with C-c C-c.
;;
;; Hooks (each function gets one argument, the event's plist):
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; Record every failed task as an issue in the project memory.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"Task failed: \" (plist-get task :title))
                                (or (plist-get task :error) \"\")))))

;; M-x kiai-git-status-summary
(defun kiai-git-status-summary ()
  \"Show `git status --short' of the current kiAI project in the echo area.\"
  (interactive)
  (let ((default-directory (kiai-root)))
    (message \"%s\" (string-trim (shell-command-to-string \"git status --short\")))))
"
 ";;; sample.el --- kiAI のプロジェクト拡張のサンプル  -*- lexical-binding: t; -*-

;; このフォルダ（.kiai/ext/）の .el は、Emacs でこのプロジェクトを開いたときに
;; 読み込まれます（初回は読み込むか聞かれます）。中身はふつうの Emacs Lisp です。
;; エージェントも MCP の extension_write で拡張を提案できます。提案は Emacs に
;; 表示され、C-c C-c で読み込むまで動きません。
;;
;; 使えるフック（関数は 1 引数＝イベントの plist）:
;;   kiai-task-created-functions  kiai-task-done-functions  kiai-task-failed-functions
;;   kiai-memory-added-functions  kiai-compare-done-functions  kiai-permission-functions

;; 失敗したタスクを「課題」として記憶に残す
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add \"issue\"
                                (concat \"タスクが失敗: \" (plist-get task :title))
                                (or (plist-get task :error) \"\")))))

;; M-x kiai-git-status-summary
(defun kiai-git-status-summary ()
  \"Show `git status --short' of the current kiAI project in the echo area.\"
  (interactive)
  (let ((default-directory (kiai-root)))
    (message \"%s\" (string-trim (shell-command-to-string \"git status --short\")))))
"

 ";; kiAI settings for this project, merged over ~/.kiai/config.eld.
;; An Emacs Lisp plist: remove the ;; in front of what you use.
(
 ;; :test \"make check\"     ; the project's tests: run by comparisons, checks, reviews and kiai auto
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; who checks finished work: auto (the model on this computer), an agent, or off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: who decides to merge (ai or human), rounds of fixes, who remixes work that keeps failing (an agent, auto or off)
 ;; :review (:watch nil :every 10)  ; t: review new pull requests on GitHub every 10 minutes
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; your notes, read only, for these agents
 ;;   with :grow \"~/Notes/kiAI\" in :brain, kiAI appends what it learned to that folder, and only there
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; lessons from what checks sent back: learn them, how many an implementer gets, who words them (off: the check's words)
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: you decide / allow: always
 ;;                   :mode \"acceptEdits\"))   ; ACP session mode
 )
"
 ";; kiAI のプロジェクト設定。~/.kiai/config.eld の上に重なります。
;; 中身は Emacs Lisp の plist です。使うものだけ ;; を外してください。
(
 ;; :test \"make check\"     ; プロジェクトの試験。比較・確認・レビュー・kiai auto で走らせる
 ;; :max-parallel 4
 ;; :language en            ; en ja zh ko es fr de
 ;; :verify \"auto\"          ; 終わった仕事を確かめる係: auto（このコンピュータのモデル）、エージェント名、または off
 ;; :auto (:merge \"ai\" :rounds 3 :remix \"auto\")  ; kiai auto: マージを決めるのは ai か human、直しの回数、確認に落ち続ける作業をリミックスするエージェント（名前、auto、off）
 ;; :review (:watch nil :every 10)  ; t: GitHub の新しいプルリクエストを 10 分ごとにレビュー
 ;; :brain (:paths (\"~/Notes\") :agents (\"local\"))  ; 自分のノート（読むだけ）と、それを読めるエージェント
 ;;   :brain に :grow \"~/Notes/kiAI\" を足すと、kiAI は学んだことをそのフォルダにだけ書き足します
 ;; :lessons (:learn t :give 3 :writer \"local\")  ; 確認で差し戻された内容からの教訓: 学ぶかどうか、実装役に渡す数、文にするエージェント（off: 確認の言葉のまま）
 ;; :roles (:architect \"claude\" :implementer \"codex\" :researcher \"gemini\" :reviewer \"claude\")
 ;; :agents (:claude (:permissions \"ask\"      ; ask: 許可は人が決める / allow: 自動で許可
 ;;                   :mode \"acceptEdits\"))   ; ACP のセッションモード
 )
"

 "# Project memory\n\nDecisions, open issues, experiments, research and notes left by kiAI and its agents.\nOne Markdown file each, so they are committed and versioned with the code.\n"
 "# プロジェクトの記憶\n\nkiAI と各エージェントが残す、設計判断（decision）・未解決の問題（issue）・実験結果（experiment）・調査（research）・メモ（note）です。\n1 件 1 ファイルの Markdown なので、コードと一緒にコミットして履歴を残せます。\n"

 "Stopped because kiAI restarted.  Send more to go on."
 "kiAI が再起動したため止まりました。続きを送ると再開します。"

 "Could not prepare the task: %s"
 "準備に失敗: %s"

 "The changes of %s conflicted and were not merged: %s"
 "%s の変更は衝突のため取り込めませんでした: %s"

 "Could not start the agent: %s"
 "エージェントを起動できませんでした: %s"

 "The agent stopped (%s)"
 "エージェントが止まりました（%s）"

 "Other tasks wait for this task"
 "他のタスクがこのタスクを待っています"

 "The agent's process ended.  %s"
 "エージェントのプロセスが終了しました。%s"

 "Permission"
 "操作の許可"

 "Allowed automatically: %s"
 "自動で許可: %s"

 "Comparing needs at least two agents"
 "比べるには 2 つ以上のエージェントが必要です"

 "Compare %s: %s"
 "比較 %s: %s"

 "Compare: %s"
 "比較: %s"

 "This task has no branch yet"
 "このタスクにはまだブランチがありません"

 "A task that is still working cannot be adopted"
 "作業中のタスクは取り込めません"

 "Adopted into %s (%s)"
 "%s に取り込み済み (%s)"

 "Adopted “%s” into %s"
 "「%s」を %s に取り込みました"

 "Extension %s was loaded"
 "拡張 %s を読み込みました"

 "Extension %s was not loaded"
 "拡張 %s を読み込みませんでした"

 "kiAI %s: checking the setup"
 "kiAI %s の点検"

 " (29.1 or later is needed)"
 "（29.1 以上が要ります）"

 "Startup"
 "起動"

 "%s s"
 "%s 秒"

 "kiAI's Lisp"
 "kiAI の Lisp"

 "Kernel and agents"
 "カーネルとエージェント"

 "not found"
 "見つかりません"

 "Kernel"
 "カーネル"

 "%s runs kiai-kernel.el"
 "%s で kiai-kernel.el を動かします"

 "ready"
 "使えます"

 "This project"
 "このプロジェクト"

 "%s (its kernel is running)"
 "%s（カーネルは動いています）"

 "%s (its kernel is not running yet)"
 "%s（カーネルはまだ起動していません）"

 "Settings"
 "設定"

 "Other"
 "そのほか"

 "Errors at startup"
 "起動時のエラー"

 "none"
 "ありません"

 "What needs you next"
 "次の要対応へ"

 "Questions waiting for you, then finished tasks you have not seen"
 "あなたを待っている質問、終わって未確認のタスクへ"

 "Sidebar"
 "サイドバー"

 "The agents of every connected project"
 "つながっている全プロジェクトのエージェント"

 "Ask about where you are, in a window from the top"
 "いまの場所について、上から出る窓で聞く"

 "Go to a task..."
 "タスクへ移る..."

 "Board"
 "ボード"

 "The tasks and questions of this project"
 "このプロジェクトのタスクと確認待ち"

 "New task..."
 "新しいタスク..."

 "Ask about the selection..."
 "選んだところについて聞く..."

 "Plan..."
 "計画を立てる..."

 "Compare agents..."
 "エージェントを比べる..."

 "Answer a question"
 "確認待ちに答える"

 "Search memory..."
 "記憶を探す..."

 "Record in memory..."
 "記憶に残す..."

 "Extensions folder"
 "拡張のフォルダ"

 "Check the setup"
 "点検"

 "Open my settings"
 "設定を開く"

 "kiAI: bad message from kernel: %S"
 "kiAI: カーネルからの不正なメッセージ: %S"

 "kiAI: %s timed out"
 "kiAI: %s が時間切れになりました"

 "kiAI needs a git repository"
 "kiAI には git リポジトリが必要です"

 "kiAI: the kernel did not start; see %s"
 "kiAI: カーネルが起動しませんでした。%s を見てください"

 "kiAI project: "
 "kiAI のプロジェクト: "

 "unavailable"
 "使えません"

 "needs setup"
 "準備が必要"

 "%d working"
 "%d 件作業中"

 "No task here"
 "ここにタスクはありません"

 "No task %s"
 "タスク %s はありません"

 "No tasks"
 "タスクがありません"

 "kiAI: started %s"
 "kiAI: %s を始めました"

 "kiAI: stopped %s"
 "kiAI: %s を止めました"

 "kiAI: deleted %s"
 "kiAI: %s を削除しました"

 "kiAI: adopted %s as %s"
 "kiAI: %s を %s として取り込みました"

 "kiAI: no changes yet"
 "kiAI: まだ変更はありません"

 "Task %s has no worktree yet"
 "タスク %s にはまだ worktree がありません"

 "Copied %s"
 "%s をコピーしました"

 "No permission requests"
 "確認待ちはありません"

 "Answer: "
 "答え: "

 "The separator line is missing"
 "区切りの行がありません"

 "Nothing to send"
 "送るものがありません"

 "Write the goal below the separator"
 "目標は区切りの下に書いてください"

 "Discard this text? "
 "この文を捨てますか？ "

 "Comparison: "
 "比較: "

 "Prompt"
 "依頼文"

 "No file for %s"
 "%s のファイルがありません"

 "No record here"
 "ここに記録はありません"

 "Search memory: "
 "記憶を探す: "

 "Kind (empty for all): "
 "種類（空ならすべて）: "

 "Record: "
 "記録: "

 "Kind: "
 "種類: "

 "kiAI: %s proposed extension %s — review it in %s"
 "kiAI: %s が拡張 %s を提案しました。%s で確かめてください"

 "kiAI: loaded %s"
 "kiAI: %s を読み込みました"

 "kiAI: removed %s"
 "kiAI: %s を外しました"

 "Task: "
 "タスク: "

 "Nothing here"
 "ここには何もありません"

 "Not a connected project"
 "つながっているプロジェクトではありません"

 "%s is not waiting for you"
 "%s はあなたを待っていません"

 "Write the request below the separator"
 "依頼は区切りの下に書いてください"

 "Not a task"
 "タスクではありません"

 "Put a .gguf model in ~/.kiai/models, or set :local (:model \"...\") in config.eld"
 "~/.kiai/models に .gguf のモデルを置くか、config.eld に :local (:model \"...\") を書いてください"

 "The model %s does not exist"
 "モデル %s がありません"

 "Install llama.cpp (%s) for llama-server"
 "llama-server を使うために llama.cpp を入れてください（%s）"

 "llama-server did not start in %d minutes%s; see %s"
 "llama-server が %d 分たっても起動しませんでした%s。%s を見てください"

 " (the computer is busy: a load of %.0f on %d cores)"
 "（コンピュータが忙しい状態です：負荷 %.0f、%d コア）"

 "llama-server stopped while it was starting. The end of %s:\n\n%s"
 "llama-server が起動の途中で止まりました。%s の最後：\n\n%s"

 "The local model could not run (%s), so kiAI ran only the project's tests; no one read the code."
 "ローカルモデルが動かなかったので（%s）、kiAI はプロジェクトの試験だけを走らせました。コードはだれも読んでいません。"

 "Local model: %d steps, read %d new tokens at %.0f/s (%d more from the cache), wrote %d at %.1f/s, %.0f s"
 "ローカルモデル: %d 手、新しく %d トークンを %.0f/秒で読み（ほかに %d はキャッシュから）、%d トークンを %.1f/秒で書いた、%.0f 秒"

 "Local model: %s"
 "ローカルモデル: %s"

 "kiAI: stopped the local model"
 "kiAI: ローカルモデルを止めました"

 "kiAI: the local model is not running"
 "kiAI: ローカルモデルは動いていません"

 "Verify"
 "確認"

 "%s found problems in %s: see %s"
 "%s が %s に問題を見つけました。%s を見てください"

 "passed"
 "問題なし"

 "found problems"
 "問題あり"

 "checking"
 "確認中"

 "no verdict"
 "判定なし"

 "named in :roles"
 ":roles で指定"

 "named in :verify"
 ":verify で指定"

 "runs on this computer"
 "このコンピュータで動く"

 "the least busy that can run"
 "動けるうちでいちばん手すき"

 "%s is busy"
 "%s は手がふさがっている"

 "%s cannot run now"
 "%s はいま動けない"

 "in a session of its own"
 "別のセッションで"

 "%d tasks at work"
 "作業中のタスク %d 件"

 "Started: %s"
 "開始: %s"

 "Stopped by a person"
 "人が止めました"

 "Autopilot"
 "自動運転"

 "Stopped: %s"
 "止まりました: %s"

 "Opened by the kiAI autopilot (run %s)."
 "kiAI の自動運転（%s）が開きました。"

 "Opened issue %s"
 "issue %s を開きました"

 "chosen by a person"
 "人が選んだ"

 "No agent can work now"
 "いま動けるエージェントがいません"

 "Implementing: %s"
 "実装: %s"

 "The implementer stopped (%s)"
 "実装役が止まりました（%s）"

 "The implementer changed nothing"
 "実装役は何も変えませんでした"

 "The fix changed nothing"
 "直しで何も変わりませんでした"

 "No agent can check the work now"
 "いま確認できるエージェントがいません"

 "Checking: %s"
 "確認: %s"

 "The check passed (%s)"
 "確認で問題なし（%s）"

 "The check found problems"
 "確認で問題が見つかりました"

 "The check %s gave no verdict"
 "確認 %s が判定を出しませんでした"

 "The check %s did not finish (%s)"
 "確認 %s が終わりませんでした（%s）"

 "%s, and %d rounds of fixes are used up"
 "%s。直しの %d 回を使い切りました"

 "Problems in %s, round %d"
 "%s の問題（%d 回目）"

 "Found by kiAI task %s (%s) for %s."
 "kiAI のタスク %s（%s）が %s について見つけました。"

 "%s, recorded as %s; fixing, round %d"
 "%s。%s に記録して直しています（%d 回目）"

 "The work does not merge cleanly into %s: %s"
 "作業が %s にきれいに合わさりません: %s"

 "The work has no changes against %s"
 "作業に %s との違いがありません"

 "Committed %s on %s"
 "%s を %s にコミットしました"

 "Pushed the fixes to %s"
 "直しを %s に push しました"

 "Opened pull request %s"
 "プルリクエスト %s を開きました"

 "Summary"
 "概要"

 "Background"
 "背景・目的"

 "Issue %s, taken on by the kiAI autopilot (run %s): %s implemented it and %s checked it."
 "issue %s。kiAI の自動運転（%s）が引き受け、%s が実装し、%s が確認しました。"

 "Changes"
 "変更内容"

 "How to test"
 "テスト方法"

 "No test command is set (:test)."
 "試験のコマンドが設定されていません（:test）。"

 "Related issues"
 "関連Issue"

 "Ready for you to merge: %s"
 "マージを人の判断で: %s"

 "No agent can judge the work now"
 "いま判定できるエージェントがいません"

 "Judge"
 "判定"

 "Judging: %s"
 "判定: %s"

 "The judge said merge (%s)"
 "判定はマージする（%s）"

 "The judge said do not merge"
 "判定はマージしない"

 "The judge %s gave no decision"
 "判定 %s が答えを出しませんでした"

 "Ready to merge %s into %s, but your checkout is not on it or has changes"
 "%s を %s にマージできますが、手元の作業コピーがそのブランチにないか、変更があります"

 "Merged into %s%s"
 "%s にマージしました%s"

 "Autopilot %s  %s"
 "自動運転 %s  %s"

 "opening the issue"
 "issue を開いています"

 "working"
 "作業中"

 "fixing, round %d"
 "直し %d 回目"

 "judging"
 "判定中"

 "merging"
 "マージ中"

 "Goal for the autopilot: "
 "自動運転の目標: "

 "Agent: "
 "エージェント: "

 "kiAI: autopilot %s started: %s"
 "kiAI: 自動運転 %s を始めました: %s"

 "Autopilot..."
 "自動運転..."

 "Take a goal to a merged pull request: issue, work, checks, review, merge"
 "目標からマージまで: issue・作業・確認・判定・マージ"

 "Posted a review on #%d: %s"
 "#%d にレビューを載せました: %s"

 "Could not post the review: %s"
 "レビューを載せられませんでした: %s"

 "The review %s did not finish (%s)"
 "レビュー %s が終わりませんでした（%s）"

 "No agent can review now"
 "いまレビューできるエージェントがいません"

 "The head of pull request #%d (%s) could not be fetched"
 "プルリクエスト #%d の先頭（%s）を取ってこられませんでした"

 "Reviewing a pull request needs a GitHub origin and the GitHub CLI (gh)"
 "プルリクエストのレビューには、GitHub の origin と GitHub CLI（gh）が要ります"

 "Give the number of a pull request"
 "プルリクエストの番号を指定してください"

 "Review: changes suggested"
 "レビュー: 直したほうがよい点あり"

 "Review: looks good"
 "レビュー: 問題なし"


 "Judge: merge"
 "判定: マージする"

 "What each check and the judge found is posted below, as reviews."
 "確認と判定が見つけたことは、この下にレビューとして載せます。"

 "Check: found problems"
 "確認: 問題あり"

 "Check: passed"
 "確認: 問題なし"

 "Posted on %s: %s"
 "%s に載せました: %s"

 "By %s in kiAI (task %s)."
 "kiAI の %s による（タスク %s）。"

 "kiAI: %s is reviewing #%d; the review goes on the pull request"
 "kiAI: %s が #%d をレビューしています。結果はプルリクエストに載ります"

 "Pull request number: "
 "プルリクエストの番号: "

 "Review PR"
 "PR レビュー"

 "Review Pull Request..."
 "プルリクエストをレビュー..."

 "Have an agent review a pull request and comment on it"
 "エージェントにプルリクエストをレビューさせ、コメントを載せる"

 "The review %s gave no verdict, so nothing was posted"
 "レビュー %s が判定を出さなかったので、何も載せませんでした"
 "No test command is set (`:test` in .kiai/config.eld), so kiAI ran no tests."
 "試験のコマンドが設定されていない（.kiai/config.eld の `:test`）ので、kiAI は試験を走らせていません。"
 "Tests run by kiAI (`%s`): passed in %.1f s."
 "kiAI が走らせた試験（`%s`）：%.1f 秒で通りました。"
 "Tests run by kiAI (`%s`): failed (exit %d) in %.1f s."
 "kiAI が走らせた試験（`%s`）：落ちました（終了コード %d、%.1f 秒）。"

 "Problems in %s: %s"
 "%s の問題: %s"

 "The fix changed nothing; asking again, with the implementer's answer"
 "直しで何も変わりませんでした。実装役の答えを添えて、もう一度聞きます"

 "Search your notes: "
 "ノートを検索: "

 "Notes that match \"%s\""
 "「%s」に合うノート"

 "No notes match."
 "合うノートはありません。"

 "No notes are set: add :brain (:paths (\"~/Notes\")) to config.eld"
 "ノートが設定されていません。config.eld に :brain (:paths (\"~/Notes\")) を加えてください"

 "Search my notes..."
 "自分のノートを検索..."

 "Search your own notes (Obsidian or another folder), read only"
 "自分のノート（Obsidian などのフォルダ）を検索する。読むだけ"
 "Local model: the reply ran past %d tokens and was cut off"
 "ローカルモデル：返事が %d トークンを超えたので打ち切りました"
 "Remix"
 "リミックス"
 "Remix: %s fixes a copy of the work of %s at the same time (%s)"
 "リミックス：%s が %s の作業の写しを同時に直します（%s）"
 "%s stopped (%s)"
 "%s が止まりました（%s）"
 "%s changed nothing"
 "%s は何も変えませんでした"
 "The fix of %s changed nothing"
 "%s の直しは何も変えませんでした"
 "The check of %s: %s (%s)"
 "%s の確認：%s（%s）"
 "only it passed the check"
 "確認に通ったのはこちらだけ"
 "Neither attempt can go on"
 "どちらの作業も先へ進めません"
 "Keeping the work of %s (%s): %s"
 "%s の作業を残します（%s）：%s"
 "Both attempts passed, and no agent can compare them now"
 "両方とも通りましたが、いま比べられるエージェントがいません"
 "Pick"
 "比べる"
 "Both attempts passed the check; comparing them: %s"
 "両方とも確認に通りました。比べます：%s"
 "%s picked it"
 "%s が選びました"
 "The comparison %s gave no answer"
 "比較 %s は答えを出しませんでした"
 "comparing two attempts"
 "2 つの作業を比較中"
 "The work keeps falling behind %s"
 "作業が %s に何度も追い越されます"
 "Brought %s into the work, which had fallen behind"
 "遅れていた作業に %s を取り込みました"
 "The work conflicts with %s, which moved on; %s resolves it (%s)"
 "先へ進んだ %s と作業がぶつかりました。%s が解消します（%s）"
 "it passed this work before"
 "この作業を前に通したもの"
 "The judge said do not merge (%s)"
 "判定はマージしない（%s）"
 "The tests failed after %s resolved the conflicts"
 "%s が衝突を解消したあと、試験が通りませんでした"
 "Running the tests on the work of %s"
 "%s の作業で試験を走らせています"
 "%s could not resolve the conflicts"
 "%s は衝突を解消できませんでした"
 "%s resolved the conflicts in %s"
 "%s が %s の衝突を解消しました"
 "The work conflicts with %s, which moved on; %s, on this computer, resolves it (%s)"
 "先へ進んだ %s と作業がぶつかりました。このコンピューターの %s が解消します（%s）"
 "Resolve"
 "解消"
 "it passed the check first"
 "先に確認を通った"
 "The tests of %s failed; fixing, round %d"
 "%s の試験が通りませんでした。直しています（%d 回目）"
 "Problems in the work of %s, recorded as %s; fixing, round %d"
 "%s の作業に問題。%s に記録して直しています（%d 回目）"
 "%s used up its %d rounds of fixes"
 "%s は %d 回の直しを使い切りました"
 "%s; fixing, round %d"
 "%s。直しています（%d 回目）"
 "The work has no check that passed"
 "この作業には通った確認がありません"
 "The check passed; waiting for the judge"
 "確認は通りました。判定を待っています"
 "The judge said do not merge; waiting for the check"
 "判定はマージしない。確認を待っています"
 "The tests failed"
 "試験が通りませんでした"
 "The tests failed (%s)"
 "試験が通りませんでした（%s）"
 "The tests passed (%s)"
 "試験が通りました（%s）"
 "%s did not pass, and the other attempt did"
 "%s は確認を通らず、もう一方の試みが通りました"
 "The agent did not start in time; starting it again"
 "エージェントが時間内に起動しなかったので、起動し直しています"
 "kiAI journal, %s"
 "kiAI の記録（%s）"
 "kiAI writes here what happened in this project: one comment each time `kiai` runs, and when a batch of `kiai auto` has ended. Leave it open."
 "このプロジェクトで起きたことを kiAI がここに書きます。`kiai` を実行するたびと、`kiai auto` のひとまとまりが終わったときに、コメントを 1 件ずつ足します。閉じずに置いてください。"
 "Journal: written, not recorded (a dry run)"
 "記録：書きましたが、残していません（試し）"
 "Journal: could not record it: %s"
 "記録：残せませんでした：%s"
 "Journal: recorded in %s"
 "記録：%s に残しました"
 "_Written by %s on this computer from the facts below, which kiAI gathered._"
 "_この文は、kiAI が集めた下の事実から、このコンピューターの %s が書きました。_"
 "Journal"
 "記録"
 "Nothing happened since %s."
 "%s から、何も起きていません。"
 "(on this computer: no cloud tokens)"
 "（このコンピューター上：クラウドのトークンは使いません）"
 "Tokens"
 "トークン"
 "%d for `kiai auto` to take on; %d of them smaller points from checks."
 "`kiai auto` が取りかかるのは %d 件、そのうち %d 件は確認で出た小さな点です。"
 "Open issues (%d)"
 "開いている issue（%d 件）"
 "Commits (%d)"
 "コミット（%d 件）"
 "Stopped by a person (%d)"
 "人が止めたもの（%d 件）"
 "Under way (%d)"
 "進行中（%d 件）"
 "Waiting for a person (%d)"
 "人の判断待ち（%d 件）"
 "Merged (%d)"
 "マージ済み（%d 件）"
 "From %s to %s."
 "%s から %s まで。"
 "Until %s."
 "%s まで。"
 "%d rounds of fixes, %.0f min"
 "直し %d 回、%.0f 分"
 "Merged into %s by the kiAI autopilot (run %s)."
 "%s にマージしました（kiAI の自動運転、%s）。"
 "Smaller points, for later: %s"
 "あとでよい小さな点：%s"
 "Could not record the smaller points: %s"
 "小さな点を記録できませんでした：%s"
 "Listed by kiAI task %s (%s), whose check passed the work of %s: they did not hold up its merge."
 "kiAI のタスク %s（%s）が挙げました。この確認は %s の作業を通しており、これらの点でマージは止めていません。"
 "Follow-ups from %s"
 "%s の小さな点（あとで）"
 "Waiting for its turn: %s"
 "順番待ち：%s"
 "Kept the lines that this work and %s both added (%s)"
 "この作業と %s がどちらも行を足しただけだったので、両方を残しました（%s）"
 "%s hit its usage limit and rests until %s; checking again"
 "%s が使用量の上限に達したので %s まで休ませ、確かめ直します"
 "The check %s did not finish (%s); checking again"
 "確認 %s は終わりませんでした（%s）。確かめ直します"
 "%s hit its usage limit and rests until %s; judging again"
 "%s が使用量の上限に達したので %s まで休ませ、判定し直します"
 "The judge %s did not finish (%s); judging again"
 "判定 %s は終わりませんでした（%s）。判定し直します"
 "The agent shell of %s.  One line, one action: help lists the lines."
 "%s のエージェントシェル。1 行に 1 つの操作を書きます。help で書ける行の一覧が出ます。"
 "Agent shell"
 "エージェントシェル"
 "One short line per action: a task for an agent, an issue for the autopilot, a search"
 "1 行に 1 つの操作: エージェントへのタスク、自動運転に渡す issue、検索"

 "Lesson"
 "教訓"

 "Lessons for kiAI's agents on every project: one a line, as - lesson"
 "kiAI のエージェントに全プロジェクトで伝える教訓。1 行に 1 つ、- 教訓 の形で"

 "kiAI lessons, %s"
 "kiAI の教訓（%s）"

 "Learned a lesson from what was sent back: %s"
 "差し戻された内容から教訓を記録しました: %s"

 "Lesson: "
 "教訓: "

 "Lesson for all your projects: "
 "全プロジェクト向けの教訓: "
 "No plan B: the last %d in this project were not kept (`kiai stats')"
 "プラン B は始めません: このプロジェクトでは直近 %d 回とも採用されませんでした（`kiai stats'）"
 "%s changed nothing in the copy of the work"
 "%s は作業の写しを何も変えませんでした"
 "(this computer)"
 "（このコンピュータ）"
 "kiAI command (C-g to leave): "
 "kiAI のコマンド（C-g でやめる）: "
 "No kiAI command on %s"
 "%s に kiAI のコマンドはありません"
 "This task"
 "このタスク"
 "Open"
 "開く"
 "Peek"
 "のぞく"
 "Send more"
 "続きを送る"
 "Diff"
 "差分"
 "Start or resume"
 "始める・再開する"
 "Stop"
 "止める"
 "Adopt into this branch"
 "このブランチに取りこむ"
 "Delete"
 "削除"
 "Look"
 "見る"
 "Refresh"
 "更新"
 "Ask"
 "聞く"
 "Explain this"
 "これを説明"
 "Find bugs here"
 "ここのバグを探す"
 "Write tests for this"
 "これの試験を書く")

(provide 'kiai-i18n-ja)
;;; kiai-i18n-ja.el ends here
