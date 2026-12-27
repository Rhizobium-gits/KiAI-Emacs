;;; build.el --- Build the kiAI Emacs site and command catalog  -*- lexical-binding: t; -*-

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

;; Writes the site of kiAI Emacs into docs/ (for GitHub Pages), in
;; English and in Japanese, and the pages of the command catalog that
;; site/build.sh prints to PDF.
;;
;; The keys, commands, command line and settings are read from kiAI's
;; own Emacs Lisp; the longer text comes from README.md, README.ja.md
;; and etc/NEWS.  The site says nothing they do not.
;;
;;   site/build.sh                                             pages and PDFs
;;   emacs -Q --batch -L emacs -L emacs/lisp -l site/build.el  pages only

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'kiai)
(require 'kiai-kernel)
(require 'kiai-cli)
(require 'kiai-editor)
(require 'kiai-doctor)

(defconst kiai-site-root
  (file-name-directory (directory-file-name (file-name-directory (or load-file-name buffer-file-name))))
  "The top of the repository.")

(defconst kiai-site-out (expand-file-name "docs/" kiai-site-root)
  "Where the site is written.")

(defconst kiai-site-repo "https://github.com/Rhizobium-gits/KiAI-Emacs"
  "The repository on GitHub.")

(defvar kiai-site--lang "en" "The language of the page being written: en or ja.")

;;;; Text

(defconst kiai-site--ja
  '(("Home" . "ホーム") ("Download" . "入手") ("Commands" . "コマンド") ("News" . "変更点")
    ("Source" . "ソース")
    ("Introduction" . "はじめに") ("Features" . "できること")
    ("Compared with other editors" . "他のエディタとの比べ")
    ("With real agents" . "本物のエージェントで")
    ("What is new" . "何が新しいか")
    ("Against VS Code, on six issues" . "VS Code との比べ（6 件の課題）")
    ("Against VS Code, on 7 real issues" . "VS Code との比べ（実際の 7 件）")
    ("The kiai command" . "kiai コマンド")
    ("Releases" . "リリース")
    ("Why kiAI" . "kiAI の強み")
    ("How it works" . "しくみ")
    ("Measurements" . "測定")
    ("How it does it" . "それを支えるもの")
    ("How it does it, part by part" . "それを支えるものを、ひとつずつ")
    ("Every number, and how it was measured" . "すべての数字と、測り方")
    ("<em>kiAI Emacs %s is out</em>, get it <a href=\"%s\">here</a>!"
     . "<em>kiAI Emacs %s</em> が出ました。入手は<a href=\"%s\">こちら</a>。")
    ("A new Emacs for the age of AI." . "AI 時代の新しい Emacs。")
    ("Hand it your open issues: you get back merged pull requests, each tested by kiAI and checked by another AI first."
     . "開いている issue を渡すと、kiAI が試験し、別の AI が確かめてから、マージしたプルリクエストが返ってきます。")
    ("With GNU Emacs 30 and Git." . "GNU Emacs 30 と Git が要ります。")
    ("Between the operating system and the text editor: it runs your agents as a system runs programs, and you work in it as in an editor."
     . "OS とテキストエディタのあいだ。OS がプログラムを動かすようにエージェントを動かし、エディタと同じようにその中で作業します。")
    ("See it run" . "動いているところ")
    ("Watch it run (88 seconds)" . "動いているところを見る（88 秒）")
    ("A recording of a terminal. A small Python program has three tests and two open issues; one command, <code>kiai auto</code>, takes both issues on, and both come back merged. A script typed the commands; what the terminal shows is as it came, with nothing added and nothing cut."
     . "端末の録画です。試験が 3 つ、開いている issue が 2 つの小さな Python のプログラムに、<code>kiai auto</code> を 1 回打ちます。2 件ともマージされて返ってきます。コマンドは台本どおりにスクリプトが打ち、端末に出たものには何も足さず、何も削っていません。")
    ("In a terminal, or as an editor" . "端末の中でも、エディタとしても")
    ("kiAI Emacs runs in a terminal and in a window of its own, and both are the same Emacs with the same keys. <code>kiai board</code> opens the board in the terminal it is typed in (below), <code>kiai sh</code> the agent shell and <code>kiai edit -t</code> a file; the app, <code>kiai board -g</code> and <code>kiai edit</code> open a window."
     . "kiAI Emacs は端末の中でも、専用の窓でも動きます。どちらも同じ Emacs で、キーも同じです。<code>kiai board</code> は打った端末の中にボードを開き（下の図）、<code>kiai sh</code> はエージェントシェルを、<code>kiai edit -t</code> はファイルを開きます。アプリ、<code>kiai board -g</code>、<code>kiai edit</code> は窓を開きます。")
    ("kiai board in a terminal: the agents, the roles, the memory and two tasks, with the keys in the line above"
     . "端末の中の kiai board：エージェント・役・記憶とタスク 2 件。上の行にキーが出ている")
    ("A recording of a terminal: kiai auto takes on two open issues, and both are merged"
     . "端末の録画：kiai auto が開いている issue 2 件を引き受け、2 件ともマージする")
    ("The waits are shortened: the clock at the lower right shows the real time. The recording is 20 min 55 s long, and the video 88 s."
     . "待ち時間は縮めてあります。右下の時計が実際の時間です。録画は 20 分 55 秒、動画は 88 秒です。")
    ("What you see" . "何が映っているか")
    ("<strong>The project.</strong> Three tests pass, and two issues are open."
     . "<strong>プロジェクト。</strong> 試験 3 つが通り、issue が 2 件開いています。")
    ("<strong><code>kiai auto --wait</code>.</strong> Codex works on the two issues at the same time. kiAI runs the tests, and the model on this computer checks the work and judges it. The second issue is merged 6 min 19 s after the command."
     . "<strong><code>kiai auto --wait</code>。</strong> Codex が 2 件を同時に作業します。kiAI が試験を走らせ、このコンピュータのモデルが確かめて判定します。2 件目の issue は、コマンドから 6 分 19 秒でマージされます。")
    ("<strong>A failure nobody had to see.</strong> Joined with what was just merged, the tests of the first issue fail. kiAI has it fixed: the tests pass after one round of fixes, the check passes again, and the issue is merged 19 min 5 s after the command. The model on this computer fixed a copy at the same time (plan B); it was not kept."
     . "<strong>人が見なくてよかった失敗。</strong> 先にマージされた分と合わせると、1 件目の試験が落ちます。kiAI が直させ、1 回の直しで試験が通り、確認にもう一度通って、コマンドから 19 分 5 秒でマージされます。同時に、このコンピュータのモデルが写しを直しました（プラン B）が、こちらは採られませんでした。")
    ("<strong><code>kiai auto log a1</code>.</strong> Every step of that run, with its time."
     . "<strong><code>kiai auto log a1</code>。</strong> その実行の全部の段を、時刻つきで。")
    ("<strong>The result.</strong> Two new commits on main, and 11 tests pass."
     . "<strong>結果。</strong> main に新しいコミットが 2 つ、試験は 11 個が通ります。")
    ("<strong><code>kiai stats</code>.</strong> The time and the tokens of each agent, by role. The checks and the judging ran on this computer."
     . "<strong><code>kiai stats</code>。</strong> エージェントと役割ごとの時間とトークン。確認と判定は、このコンピュータの中で動きました。")
    ("<strong><code>kiai sh</code>.</strong> The agent shell: <code>+TEXT</code> teaches a lesson, <code>@claude TEXT</code> starts a task, <code>ls</code> lists the tasks."
     . "<strong><code>kiai sh</code>。</strong> エージェント用のシェル。<code>+文</code> で教訓を教え、<code>@claude 文</code> でタスクを始め、<code>ls</code> でタスクを一覧します。")
    ("This run took 19 min for two small issues, with one round of fixes. A run of the same two issues just before the recording took 5 min, with none. The files that made the recording are in <a href=\"%s\">scripts/demo</a>."
     . "この実行は、小さな issue 2 件に 19 分かかり、直しが 1 回ありました。録画の直前に同じ 2 件を通したときは 5 分で、直しはありませんでした。録画に使ったファイルは <a href=\"%s\">scripts/demo</a> にあります。")
    ("New to kiAI?" . "kiAI は初めて？")
    ("→ Read the cheatsheet!" . "→ チートシートを読む！")
    ("kiAI Emacs %s has these new features, among others:" . "kiAI Emacs %s のおもな新しい点（etc/NEWS の見出し、英語）：")
    ("Every change, in etc/NEWS" . "すべての変更点（etc/NEWS）")
    ("Cheatsheet" . "チートシート")
    ("Cheatsheet (PDF)" . "チートシート（PDF）")
    ("Two pages to print: the keys and commands, with pictures of how kiAI works."
     . "印刷用の 2 ページです。よく使うキーとコマンドを、しくみの図と一緒にまとめました。")
    ("The ones used most are also on two pages to print, with pictures of how kiAI works."
     . "よく使うものは、しくみの図と一緒に、印刷用の 2 ページにもまとめてあります。")
    ("The kiAI Emacs cheatsheet, page %d" . "kiAI Emacs チートシート %d ページ目")
    ("Version %s" . "版 %s")
    ("Install kiAI Emacs" . "kiAI Emacs を入れる")
    ("Command catalog (PDF)" . "コマンド一覧（PDF）")
    ("What changed" . "変更点")
    ("For macOS, GNU/Linux and MS-Windows, with GNU Emacs 30 and Git."
     . "macOS・GNU/Linux・MS-Windows 用。GNU Emacs 30 と Git が要ります。")
    ("macOS" . "macOS") ("GNU/Linux" . "GNU/Linux") ("MS-Windows" . "MS-Windows")
    ("What differs between systems" . "OS による違い")
    ("kiAI Emacs: the board of a project, and Claude and Codex compared on the same task"
     . "kiAI Emacs：プロジェクトのボードと、同じ依頼に対する Claude と Codex の比較")
    ("Step %d" . "手順 %d")
    ("What you need" . "必要なもの")
    ("Get the agents ready" . "エージェントを用意する")
    ("Every key and command of kiAI Emacs, read from its Emacs Lisp."
     . "kiAI Emacs のキーとコマンドの全部。Emacs Lisp から読み出したものです。")
    ("Key" . "キー") ("Command" . "コマンド") ("What it does" . "すること")
    ("Keys under C-c k" . "C-c k の下のキー")
    ("On the board" . "ボードの上で") ("In a task" . "タスクのバッファで")
    ("In the memory list" . "記憶の一覧で") ("In the sidebar" . "サイドバーで")
    ("In a comparison" . "比較のバッファで") ("In a compose buffer" . "書くバッファで")
    ("Reviewing an extension" . "提案された拡張を読むとき")
    ("With M-x only" . "M-x だけで")
    ("Command line" . "コマンドライン")
    ("Settings" . "設定")
    ("In %s or ~/.kiai/config.eld. The settings of the model on this computer (:local) are in the README."
     . "%s か ~/.kiai/config.eld に書きます。このコンピュータのモデルの設定（:local）は README にあります。")
    ("The history of user-visible changes, in English, as in GNU Emacs."
     . "目に見える変更の記録です。GNU Emacs と同じく英語で書いています。")
    ("Commands of kiAI Emacs" . "kiAI Emacs のコマンド")
    ("kiAI Emacs is free software: GNU GPL, version 3 or later. It is a distribution of GNU Emacs, not part of the GNU Project."
     . "kiAI Emacs はフリーソフトウェアです（GNU GPL 第 3 版以降）。GNU Emacs のディストリビューションで、GNU プロジェクトの一部ではありません。")
    ("This site is written by site/build.el, in Emacs Lisp." . "このサイトは site/build.el（Emacs Lisp）が書いています。"))
  "The Japanese of the site's own text.")

(defun kiai-site--t (s &rest args)
  "S in the language of the page, formatted with ARGS."
  (let ((x (if (equal kiai-site--lang "en") s
             (or (cdr (assoc s kiai-site--ja)) (error "No Japanese for %S" s)))))
    (if args (apply #'format x args) x)))

(defconst kiai-site--ja-commands
  '((kiai . "プロジェクトのボードを開く")
    (kiai-new-task . "1 つのエージェントに新しいタスクを書く")
    (kiai-ask . "選んだ範囲か、いまいる所について、新しいタスクでエージェントに聞く")
    (kiai-plan . "目標を書くと、設計 → 実装 → レビューのタスクにする")
    (kiai-compare . "同じ依頼を複数のエージェントに出し、結果を比べる")
    (kiai-send . "タスクのエージェントに続きを書いて送る")
    (kiai-answer . "許可の問い合わせに答える")
    (kiai-diff . "タスクが変えたところを diff-mode で見る")
    (kiai-memory . "プロジェクトの記憶の一覧（種類で絞れる）")
    (kiai-memory-search . "記憶を探す（英語でも日本語でも）")
    (kiai-memory-record . "決定・課題・実験・調べもの・メモを記録する")
    (kiai-extensions . "プロジェクトの拡張のフォルダ（.kiai/ext）を Dired で開く")
    (kiai-show-task . "タスクを専用のバッファで見る")
    (kiai-show-compare . "比較を見る")
    (kiai-autopilot . "目標を、マージされたプルリクエストまで任せる")
    (kiai-review-pull-request . "プルリクエストをエージェントにレビューさせ、コメントを載せる")
    (kiai-brain-search . "自分のノート（Obsidian など）を探し、合った行を開く")
    (kiai-shell . "エージェントシェルを開く：1 行に 1 つの操作でエージェントを動かす")
    (kiai-lesson . "このプロジェクトのエージェントに教訓を 1 文で教える（前置引数で、自分の全プロジェクトに）")
    (kiai-stats . "kiAI がこのプロジェクトで測ったことを見せる（エージェントには聞かない）")
    (kiai-sidebar-toggle . "サイドバーを出す・しまう（出したらそこへ移る）")
    (kiai-goto . "接続中のどのプロジェクトのタスクでも、状態と題名で選んで開く")
    (kiai-quick . "いまいる所について聞く窓を下ろす")
    (kiai-next-attention . "次に自分が見るべきところへ移る（接続中の全プロジェクト）")
    (kiai-open-user-init . "kiAI Emacs の設定ファイル ~/.kiai/init.el を開く")
    (kiai-doctor . "git・エージェント・エディタを調べる")
    (kiai-visit . "その行のタスクを開く")
    (kiai-visit-other-window . "その行のタスクを別の窓で開く")
    (kiai-next-item . "次のタスク（記録）の行へ")
    (kiai-toggle-peek . "その行のタスクをのぞく：ブランチ・確認・トークン・報告を行の下に開く・閉じる")
    (kiai-toggle-peek-all . "すべてのタスクをのぞく・すべて閉じる")
    (kiai-dispatch . "すべてのコマンドとキーを出し、押したキーのコマンドを動かす")
    (kiai-explain . "いまいる所のコードを、このコンピュータのモデルに説明させる")
    (kiai-find-bugs . "いまいる所のコードのバグを、このコンピュータのモデルに探させる")
    (kiai-write-tests . "いまいる所のコードの試験を、エージェントに書かせる")
    (kiai-refresh . "カーネルから状態を取り直して描き直す")
    (kiai-previous-item . "前のタスク（記録）の行へ")
    (kiai-start . "下書きのタスクを始める。止まった・失敗したタスクを再開する")
    (kiai-cancel . "タスクを止める（待ちの列から外す）")
    (kiai-delete . "タスクを worktree とブランチごと消す")
    (kiai-adopt . "タスクのブランチを、まとめた 1 つのコミットとして今のブランチに取り込む")
    (kiai-find-worktree . "タスクの worktree を Dired で開く")
    (kiai-copy-branch . "タスクのブランチ名を写す")
    (kiai-next-entry . "次の記録の項目へ")
    (kiai-previous-entry . "前の記録の項目へ")
    (kiai-toggle-entry . "ツールの出力や考えを開く・たたむ")
    (kiai-show-prompt . "エージェントに送った最初の依頼の全文を見る")
    (kiai-memory-visit . "その行の記録を開く（リポジトリの Markdown ファイル）")
    (kiai-memory-visit-other-window . "その行の記録を別の窓で開く")
    (kiai-memory-filter . "種類で絞る（空ならすべて）")
    (kiai-memory-set-status . "記録の状態を変える")
    (kiai-sidebar-visit . "その行のタスクを開く・問いに答える・プロジェクトにつなぐ")
    (kiai-sidebar-next . "サイドバーの次の行へ")
    (kiai-sidebar-previous . "サイドバーの前の行へ")
    (kiai-sidebar-board . "その行のプロジェクトのボード")
    (kiai-sidebar-new-task . "その行のプロジェクトに新しいタスク")
    (kiai-sidebar-answer . "その行のタスクの問いに答える")
    (kiai-sidebar-diff . "その行のタスクの変更")
    (kiai-sidebar-refresh . "サイドバーを描き直す")
    (kiai-sidebar-hide . "サイドバーをしまう")
    (kiai-sidebar-click . "クリックしたものを開く")
    (kiai-sidebar-show . "サイドバーを出す（移らない）")
    (kiai-connect . "プロジェクトのカーネルにつなぐ（動いていなければ起こす）")
    (kiai-refresh . "カーネルから状態を取り直して描き直す")
    (kiai-local-stop . "このコンピュータのモデルのサーバーをすぐ止め、メモリを返す")
    (kiai-setup-keys . "kiai-super-keys を全体のキーにする")
    (kiai-previous-window . "前の窓を選ぶ（Ghostty の goto_split:previous と同じ）")
    (kiai-compose-send . "書いたものを kiAI に送る")
    (kiai-compose-abort . "書いたものを捨てる")
    (kiai-extension-accept . "提案された拡張を保存して読み込む")
    (kiai-extension-reject . "提案された拡張のファイルを消す"))
  "The Japanese of what each command does.")

(defconst kiai-site--cli
  '(("kiai edit" "Open PATH in kiAI Emacs, the app on macOS (-t: in this terminal)." "PATH を kiAI Emacs（macOS ではアプリ）で開く（-t: この端末の中で）")
    ("kiai doctor" "Check git, the agents and the editor." "git・エージェント・エディタを調べる")
    ("kiai version" "Print the version." "版を表示する")
    ("kiai serve" "Run the kernel in the foreground." "カーネルを前面で動かす")
    ("kiai up" "Start or stop the kernel in the background." "カーネルを裏で起こす・止める")
    ("kiai status" "Tasks, agents and memory (also: kiai ls)." "タスク・エージェント・記憶（kiai ls でも）")
    ("kiai task" "Give a task to one agent." "1 つのエージェントにタスクを出す")
    ("kiai plan" "Turn a goal into tasks that run in order." "目標を、順に動くタスクにする")
    ("kiai compare" "Give the same request to several agents, and compare." "同じ依頼を複数のエージェントに出して比べる")
    ("kiai send" "Follow up on a task; start, stop or remove it." "タスクに続きを送る・始める・止める・消す")
    ("kiai log" "A task's transcript or diff; bring its branch in." "タスクの記録・差分を見る。ブランチを取り込む")
    ("kiai mem" "Record, search, brief or list the project memory." "プロジェクトの記憶に記録する・探す・まとめる・一覧する")
    ("kiai lesson list" "List the lessons, or drop one: a lesson of the project is retired, one of your own loses its line."
     "教訓を一覧する・外す（プロジェクトの教訓は引退、自分の教訓は行を消す）")
    ("kiai lesson" "Teach the agents of this project a lesson, one sentence (--all: of all your projects)."
     "このプロジェクトのエージェントに教訓を 1 文で教える（--all: 自分の全プロジェクトに）")
    ("kiai auto \"" "Take GOAL to a merged pull request: issue, work, checks and fixes, commit, pull request, judge, merge."
     "目標を、マージされたプルリクエストまで進める：issue・作業・確認と直し・コミット・プルリクエスト・判定・マージ")
    ("kiai auto [" "Take on every open issue: the work, kiAI's run of the tests, a check by another agent, a judgment, the merge."
     "開いている issue を全部引き受ける：作業・kiAI の試験・別のエージェントの確認・判定・マージ")
    ("kiai auto '" "The same for the open issues you name, and no other, in that order."
     "名前を挙げた issue だけを、その順に引き受ける")
    ("kiai auto list" "List the autopilot runs, read what one did (the latest, without ID), or stop one."
     "自動運転を一覧する・記録を見る（ID なしなら最新）・止める")
    ("kiai auto wait" "Follow the runs at work, or those named, until they end." "動いている実行（または名前を挙げた実行）を、終わるまで追う")
    ("kiai issues" "The open issues, and which of them kiai auto leaves out." "開いている issue と、そのうち kiai auto が除くもの")
    ("kiai issue" "File an issue where kiai auto reads them: on GitHub, or without GitHub in the project memory."
     "kiai auto が読む場所に issue を立てる：GitHub、GitHub がなければプロジェクトの記憶")
    ("kiai board" "The board of the project, in this terminal: the tasks, the agents, every command on a key (-g: in a window of its own)."
     "プロジェクトのボードをこの端末で開く：タスク・エージェント・キー 1 つで全部のコマンド（-g: 専用の窓で）")
    ("kiai init" "Find the project's test command, write it to .kiai/config.eld, and say which agents are ready."
     "プロジェクトの試験のコマンドを見つけて .kiai/config.eld に書き、使えるエージェントを答える")
    ("kiai completion" "Completion for your shell: eval \"$(kiai completion zsh)\"." "シェルの補完：eval \"$(kiai completion zsh)\"")
    ("kiai help" "The commands of every day; all of them; those of one word." "毎日使うコマンド・全部のコマンド・1 語についてのコマンド")
    ("kiai stats" "What kiAI measured in this project, from its own record: each agent's time and tokens by role, the runs, plan B."
     "kiAI がこのプロジェクトで測ったこと（自分の記録から）：エージェントと役ごとの時間とトークン・実行・裏の案")
    ("kiai sh -c" "Run one line of the agent shell." "エージェントシェルの 1 行を走らせる")
    ("kiai sh <" "Run each line of the standard input in the agent shell." "標準入力の各行をエージェントシェルで走らせる")
    ("kiai sh" "The agent shell, in this terminal: one short line per action." "エージェントシェルをこの端末で開く：1 行に 1 つの操作")
    ("kiai journal" "Write the journal without recording it (--dry-run), or list the entries."
     "記録を書くだけで残さない（--dry-run）・これまでの記録を一覧する")
    ("kiai review N" "Review pull request N and post the review on it." "プルリクエスト N をレビューし、そこに載せる")
    ("kiai review list" "List the reviews." "レビューの一覧")
    ("kiai brain" "Search your own notes (:brain in config.eld), read only." "自分のノート（config.eld の :brain）を探す。読むだけ")
    ("kiai claims" "Who is doing what (also in .kiai/claims.md)." "誰が何をしているか（.kiai/claims.md にも）")
    ("kiai claim \"" "Say you take WHAT on, so no one does it twice." "WHAT を引き受けたと宣言し、二重の作業を防ぐ")
    ("kiai release" "Withdraw a claim." "宣言を取り下げる")
    ("kiai ext" "The project's extensions (.kiai/ext/*.el, loaded by Emacs)." "プロジェクトの拡張（.kiai/ext/*.el、Emacs が読み込む）")
    ("kiai wait" "Wait until a task finishes, is done, or waits for an answer; for scripts."
     "タスクが終わる・済む・答えを待つまで待つ（スクリプト用）")
    ("kiai watch" "Stream the kernel's events (--json: one JSON object a line)." "カーネルの出来事を流す（--json: 1 行に JSON 1 つ）")
    ("kiai call" "Send a raw request to the kernel." "カーネルにそのまま要求を送る")
    ;; Last: every line begins with it.
    ("kiai" "Write the journal: what happened since last time, on the issue \"kiAI journal\" or in the project memory."
     "記録を書く：前回からあったことを、issue「kiAI journal」かプロジェクトの記憶に残す"))
  "What each line of `kiai-cli--help' does: (PREFIX ENGLISH JAPANESE).
The first row whose PREFIX a line begins with describes it.")

;;;; HTML

(defun kiai-site--esc (s)
  "S with the characters HTML gives a meaning escaped."
  (replace-regexp-in-string
   "[&<>\"]" (lambda (c) (pcase c ("&" "&amp;") ("<" "&lt;") (">" "&gt;") ("\"" "&quot;")))
   (or s "") t t))

(defun kiai-site--inline (s refs)
  "Markdown inline S as HTML; REFS are the link references of its file."
  (let ((x (kiai-site--esc s)))
    ;; Code first, so that what is inside it stays as it is.
    (let ((codes nil))
      (setq x (replace-regexp-in-string
               "`\\([^`]+\\)`" (lambda (m) (push (match-string 1 m) codes)
                                 (format "\0%d\0" (1- (length codes))))
               x t t))
      (setq x (replace-regexp-in-string "\\*\\*\\([^*]+\\)\\*\\*" "<strong>\\1</strong>" x t))
      (setq x (replace-regexp-in-string "\\(?:^\\|[^*\\w]\\)\\*\\([^* ][^*]*\\)\\*" (lambda (m) (concat (substring m 0 (- (length m) (length (match-string 1 m)) 2)) "<em>" (match-string 1 m) "</em>")) x t t))
      (setq x (replace-regexp-in-string
               "\\[\\([^]]+\\)\\](\\([^)]+\\))"
               (lambda (m) (format "<a href=\"%s\">%s</a>" (kiai-site--href (match-string 2 m)) (match-string 1 m)))
               x t t))
      (setq x (replace-regexp-in-string
               "\\[\\([^]]+\\)\\]\\(?:\\[\\([^]]*\\)\\]\\)?"
               (lambda (m)
                 (let* ((text (match-string 1 m))
                        (ref (cdr (assoc (if (and (match-string 2 m) (not (string-empty-p (match-string 2 m))))
                                             (match-string 2 m) text)
                                         refs))))
                   (if ref (format "<a href=\"%s\">%s</a>" ref text) m)))
               x t t))
      (replace-regexp-in-string
       "\0\\([0-9]+\\)\0" (lambda (m) (format "<code>%s</code>" (nth (- (length codes) 1 (string-to-number (match-string 1 m))) codes)))
       x t t))))

(defvar kiai-site--anchors nil
  "The ids of the page being written that the README's own links may point to.")

(defconst kiai-site--elsewhere
  '(("works" "features" "できること" "how-it-does-it" "それを支えるもの")
    ("measured" "against-vs-code-on-7-real-issues" "vs-code-との比べ実際の-7-件"
     "against-vs-code-on-six-issues" "vs-code-との比べ6-件の課題"
     "compared-with-other-editors" "他のエディタとの比べ" "with-real-agents" "本物のエージェントで"))
  "The page of the site each of these ids of the README is on: (PAGE ID...).")

(defun kiai-site--href (url)
  "URL as a link from the site: the README's own links go to the repository.
But those to a part that is on the page being written, or on another
page of the site."
  (cond ((string-match-p "\\`[a-z]+:" url) url)
        ((member (substring url 1) kiai-site--anchors) url)
        ((and (string-prefix-p "#" url)
              (seq-find (lambda (e) (member (substring url 1) (cdr e))) kiai-site--elsewhere))
         (concat (if (equal kiai-site--lang "en") "" "../")
                 (kiai-site--path (car (seq-find (lambda (e) (member (substring url 1) (cdr e))) kiai-site--elsewhere))
                                  kiai-site--lang)
                 url))
        ((string-prefix-p "#" url) (concat kiai-site-repo url))
        (t (concat kiai-site-repo "/blob/main/" url))))

(defun kiai-site--refs (text)
  "The link references ([name]: url) of the Markdown TEXT."
  (let (refs (start 0))
    (while (string-match "^\\[\\([^]]+\\)\\]: \\(\\S-+\\)$" text start)
      (push (cons (match-string 1 text) (match-string 2 text)) refs)
      (setq start (match-end 0)))
    refs))

(defun kiai-site--md (text refs)
  "The Markdown TEXT as HTML: paragraphs, lists, tables and code.
REFS are its link references."
  (let ((lines (split-string text "\n")) (out nil) (para nil) (items nil) (table nil))
    (cl-labels
        ((flush-para () (when para
                          (push (format "<p>%s</p>" (kiai-site--inline (string-join (nreverse para) " ") refs)) out)
                          (setq para nil)))
         (flush-items () (when items
                           (push (concat "<ul>"
                                         (mapconcat (lambda (it)
                                                      (format "<li>%s%s</li>"
                                                              (kiai-site--inline (car it) refs)
                                                              (if (cdr it)
                                                                  (concat "<ul>" (mapconcat (lambda (s) (format "<li>%s</li>" (kiai-site--inline s refs)))
                                                                                            (reverse (cdr it)) "")
                                                                          "</ul>")
                                                                "")))
                                                    (reverse items) "")
                                         "</ul>")
                                 out)
                           (setq items nil)))
         (flush-table () (when table
                           (let* ((rows (mapcar (lambda (l) (mapcar #'string-trim (split-string (string-trim l "|" "|") "|")))
                                                (seq-remove (lambda (l) (string-match-p "\\`|[-| :]+|\\'" l)) (nreverse table)))))
                             (push (concat "<table><thead><tr>"
                                           (mapconcat (lambda (c) (format "<th>%s</th>" (kiai-site--inline c refs))) (car rows) "")
                                           "</tr></thead><tbody>"
                                           (mapconcat (lambda (r) (concat "<tr>" (mapconcat (lambda (c) (format "<td>%s</td>" (kiai-site--inline c refs))) r "") "</tr>"))
                                                      (cdr rows) "")
                                           "</tbody></table>")
                                   out))
                           (setq table nil)))
         (flush () (flush-para) (flush-items) (flush-table)))
      (while lines
        (let ((l (pop lines)))
          (cond
           ((string-match "\\````\\(\\w*\\)" l)
            (flush)
            (let (code)
              (while (and lines (not (string-prefix-p "```" (car lines))))
                (push (pop lines) code))
              (pop lines)
              (push (format "<pre><code>%s</code></pre>" (kiai-site--esc (string-join (nreverse code) "\n"))) out)))
           ((string-match-p "\\`\\s-*\\'" l) (flush))
           ((string-prefix-p ">" l) (flush))          ; GitHub notes: left out
           ((string-prefix-p "|" l) (flush-para) (flush-items) (push l table))
           ((string-match "\\`[-+] \\(.*\\)" l)
            (flush-para) (flush-table) (push (list (match-string 1 l)) items))
           ((and items (string-match "\\`  +[-+] \\(.*\\)" l))
            (setcdr (car items) (cons (match-string 1 l) (cdar items))))
           ((and items (string-match "\\`  +\\(.*\\)" l))
            (if (cdar items)
                (setcar (cdar items) (concat (cadar items) " " (match-string 1 l)))
              (setcar (car items) (concat (caar items) " " (match-string 1 l)))))
           ((string-match-p "\\`#" l) (flush))        ; headings are the page's
           ((string-match-p "\\`!\\[" l) (flush))     ; pictures are the page's
           ((string-match-p "\\`\\[[^]]+\\]: " l) nil)
           (t (flush-items) (flush-table) (push (string-trim l) para)))))
      (flush)
      (string-join (nreverse out) "\n"))))

(defun kiai-site--read (file)
  "The text of FILE, under the top of the repository."
  (with-temp-buffer
    (insert-file-contents (expand-file-name file kiai-site-root))
    (buffer-string)))

(defun kiai-site--section (text heading &optional own)
  "The part of the Markdown TEXT under HEADING, up to the next heading as high.
With OWN, only the text before the next heading of any level."
  (unless (string-match (format "^\\(#+\\) %s *$" (regexp-quote heading)) text)
    (error "No section %S" heading))
  (let* ((level (if own 6 (length (match-string 1 text))))
         (start (match-end 0))
         (end (and (string-match (format "^#\\{1,%d\\} " level) text start) (match-beginning 0))))
    (substring text start end)))

(defun kiai-site--between (text from to)
  "The part of TEXT after the line FROM and before the line TO."
  (let* ((a (or (string-search from text) (error "No %S" from)))
         (b (or (string-search to text a) (error "No %S" to))))
    (substring text (+ a (length from)) b)))

;;;; Commands

(defun kiai-site--doc (cmd)
  "What CMD does, in the language of the page."
  (if (equal kiai-site--lang "ja")
      (or (cdr (assq cmd kiai-site--ja-commands)) (error "No Japanese for the command %s" cmd))
    (let ((d (car (split-string (or (documentation cmd t) "") "\n"))))
      (replace-regexp-in-string "`\\([^`']+\\)'" "\\1" (replace-regexp-in-string "[‘’]" "'" d)))))

(defun kiai-site--keys (map &optional prefix)
  "The kiAI commands in MAP with their keys: ((COMMAND KEY…) …).
PREFIX goes before each key."
  (let (out)
    (map-keymap (lambda (ev cmd)
                  (let ((k (concat (or prefix "") (key-description (vector ev)))))
                    (cond
                     ;; A prefix key, such as C-c in C-c C-c: the keys under it.
                     ((keymapp cmd)
                      (dolist (sub (kiai-site--keys cmd (concat k " ")))
                        (let ((cell (assq (car sub) out)))
                          (if cell (setcdr cell (append (cdr cell) (cdr sub))) (push sub out)))))
                     ((and (symbolp cmd) (string-prefix-p "kiai" (symbol-name cmd)))
                      (let ((cell (assq cmd out)))
                        (if cell (setcdr cell (append (cdr cell) (list k))) (push (list cmd k) out)))))))
                map)
    (nreverse out)))

(defconst kiai-site--maps
  '((kiai-board-mode-map "On the board")
    (kiai-task-mode-map "In a task")
    (kiai-memory-mode-map "In the memory list")
    (kiai-sidebar-mode-map "In the sidebar")
    (kiai-compare-mode-map "In a comparison")
    (kiai-compose-mode-map "In a compose buffer")
    (kiai-extension-review-mode-map "Reviewing an extension"))
  "The modes whose keys the catalog shows.")

(defun kiai-site--groups ()
  "The groups of the catalog: ((ID TITLE ROWS) …), ROWS being (KEYS COMMAND)."
  (let* ((global (sort (kiai-site--keys kiai-command-map "C-c k ")
                       (lambda (a b) (string< (downcase (cadr a)) (downcase (cadr b))))))
         (by-key (lambda (a b) (string< (downcase (cadr a)) (downcase (cadr b)))))
         (modes (mapcar (lambda (m) (list (car m) (cadr m) (sort (kiai-site--keys (symbol-value (car m))) by-key)))
                        (seq-filter (lambda (m) (boundp (car m))) kiai-site--maps)))
         (bound (append (mapcar #'car global) (mapcan (lambda (m) (mapcar #'car (nth 2 m))) modes)))
         (mx nil))
    (mapatoms (lambda (s)
                (when (and (commandp s) (string-prefix-p "kiai" (symbol-name s))
                           (not (string-search "--" (symbol-name s)))
                           (not (string-suffix-p "-mode" (symbol-name s)))
                           (not (memq s bound))
                           (assq s kiai-site--ja-commands))
                  (push (list s) mx))))
    (append (list (list "keys" "Keys under C-c k" global))
            (mapcar (lambda (m) (list (replace-regexp-in-string "-mode-map\\'" "" (symbol-name (car m)))
                                      (nth 1 m) (nth 2 m)))
                    modes)
            (list (list "mx" "With M-x only" (sort mx (lambda (a b) (string< (car a) (car b)))))))))

(defun kiai-site--cli-rows ()
  "The lines of the command line: ((USAGE ENGLISH JAPANESE) …)."
  (let* ((usage (kiai-site--between kiai-cli--help "USAGE\n" "\n\n"))
         (lines (seq-filter (lambda (l) (string-prefix-p "  kiai " l)) (split-string usage "\n"))))
    (mapcar (lambda (l)
              (let* ((u (string-trim (car (split-string (string-trim l) "  +"))))
                     (row (seq-find (lambda (r) (string-prefix-p (car r) u)) kiai-site--cli)))
                (unless row (error "No description for %S" u))
                (cons u (cdr row))))
            lines)))

(defun kiai-site--settings ()
  "The settings template, in the language of the page."
  (let ((kiai-language (intern kiai-site--lang)))
    (kiai-t kiai-kernel--config-template)))

;;;; Pages

(defconst kiai-site--pages
  '(("index" "Home") ("works" "How it works") ("measured" "Measurements")
    ("download" "Download") ("commands" "Commands") ("news" "News"))
  "The pages, in the order of the tabs.")

(defun kiai-site--path (page lang)
  "The path of PAGE in LANG, from the top of the site."
  (concat (if (equal lang "en") "" "ja/") page ".html"))

(defconst kiai-site--nav
  '(("index" "Home" "index") ("works" "How it works" "works") ("measured" "Measurements" "measured")
    ("download" "Download" "download")
    ("commands" "Commands" "commands") ("cheatsheet" "Cheatsheet" pdf))
  "The links at the top of each page: (ID LABEL PAGE [ANCHOR]), PAGE pdf for the cheatsheet.")

(defun kiai-site--nav-link (n up)
  "The link N of `kiai-site--nav', from a page UP from docs/."
  (let ((lang kiai-site--lang))
    (format "<a href=\"%s\">%s</a>"
            (if (eq (nth 2 n) 'pdf)
                (format "%skiai-emacs-cheatsheet%s.pdf" up (if (equal lang "en") "" "-ja"))
              (concat up (kiai-site--path (nth 2 n) lang) (if (nth 3 n) (concat "#" (nth 3 n)) "")))
            (kiai-site--t (nth 1 n)))))

(defun kiai-site--page (page title body)
  "The whole HTML of PAGE, with TITLE and BODY, in the language of the page.
The page is laid out as the site of GNU Emacs is: a banner of the latest
version, the links, a header, the body in bands, and a dark footer."
  (let* ((lang kiai-site--lang)
         (up (if (equal lang "en") "" "../"))
         (other (if (equal lang "en") "ja" "en")))
    (concat
     "<!DOCTYPE html>\n<html lang=\"" lang "\">\n<head>\n<meta charset=\"utf-8\">\n"
     "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
     (format "<title>%s</title>\n" (kiai-site--esc (if (equal page "index") (concat "kiAI Emacs — " (string-remove-suffix "。" (string-remove-suffix "." (kiai-site--t "A new Emacs for the age of AI."))))
                                                     (concat title " — kiAI Emacs"))))
     (format "<link rel=\"stylesheet\" href=\"%sstyle.css\">\n" up)
     (format "<link rel=\"icon\" type=\"image/png\" href=\"%sfavicon.png\">\n" up)
     (format "<link rel=\"alternate\" hreflang=\"%s\" href=\"%s%s\">\n" other up (kiai-site--path page other))
     "</head>\n<body>\n"
     (format "<div class=\"release-banner\"><div class=\"container\"><p>%s</p></div></div>\n"
             (kiai-site--t "<em>kiAI Emacs %s is out</em>, get it <a href=\"%s\">here</a>!"
                           kiai-version (concat up (kiai-site--path "download" lang))))
     "<div class=\"header\">\n<nav class=\"main\">"
     (mapconcat (lambda (n) (kiai-site--nav-link n up)) kiai-site--nav "")
     (format "<a href=\"%s\">%s</a>" kiai-site-repo (kiai-site--t "Source"))
     (format "<a class=\"lang\" href=\"%s%s\" hreflang=\"%s\">%s</a>" up (kiai-site--path page other) other
             (if (equal lang "en") "日本語" "English"))
     "</nav>\n<div class=\"container\">\n"
     (if (equal page "index")
         (kiai-site--hero up)
       (format "<div class=\"logo\"><a href=\"%s\">kiAI Emacs</a><h1>%s</h1></div>\n"
               (concat up (kiai-site--path "index" lang)) (kiai-site--esc title)))
     "</div>\n</div>\n"
     (if (equal page "index") body
       (format "<div class=\"page\"><div class=\"container\">\n%s\n</div></div>" body))
     "\n<div class=\"footer\"><div class=\"container\">\n"
     (format "<div class=\"left\"><p>Copyright © 2026 Auralune.</p><p>%s</p></div>\n"
             (kiai-site--t "kiAI Emacs is free software: GNU GPL, version 3 or later. It is a distribution of GNU Emacs, not part of the GNU Project."))
     "<div class=\"right\"><nav>"
     (format "<a href=\"%s\">%s</a>" kiai-site-repo (kiai-site--t "Source"))
     (format "<a href=\"%s%s\">%s</a>" up (kiai-site--path "news" lang) (kiai-site--t "News"))
     (format "<a href=\"%skiai-emacs-commands%s.pdf\">%s</a>" up (if (equal lang "en") "" "-ja") (kiai-site--t "Command catalog (PDF)"))
     "</nav>"
     (format "<p>%s</p></div>\n" (kiai-site--t "This site is written by site/build.el, in Emacs Lisp."))
     "</div></div>\n</body>\n</html>\n")))

(defun kiai-site--hero (up)
  "The header of the home page, as on the site of GNU Emacs; UP leads to docs/."
  (let ((dl (concat up (kiai-site--path "download" kiai-site--lang))))
    (concat
     (format "<div class=\"logo\"><img class=\"app-icon\" src=\"%skiai-icon.png\" alt=\"\" width=\"128\" height=\"128\"><h1>kiAI Emacs</h1></div>\n" up)
     (format "<h2>%s</h2>\n" (kiai-site--t "A new Emacs for the age of AI."))
     (format "<p class=\"position\">%s</p>\n"
             (kiai-site--t "Between the operating system and the text editor: it runs your agents as a system runs programs, and you work in it as in an editor."))
     (format "<p>%s</p>\n" (kiai-site--t "Hand it your open issues: you get back merged pull requests, each tested by kiAI and checked by another AI first."))
     "<div class=\"download-btns\">"
     (mapconcat (lambda (os) (format "<a href=\"%s#%s\">&darr; %s</a>" dl (car os) (cdr os)))
                '(("macos" . "macOS") ("gnu-linux" . "GNU/Linux") ("ms-windows" . "MS-Windows")) "")
     "</div>\n"
     (format "<p class=\"needs\">%s · %s</p>\n" (kiai-site--t "Version %s" kiai-version)
             (kiai-site--t "With GNU Emacs 30 and Git."))
     (format "<p class=\"watch\"><a href=\"#demo\">%s</a></p>\n" (kiai-site--t "Watch it run (88 seconds)"))
     (format "<img class=\"teaser\" src=\"%sscreenshot.png\" alt=\"%s\">\n" up
             (kiai-site--esc (kiai-site--t "kiAI Emacs: the board of a project, and Claude and Codex compared on the same task"))))))

(defun kiai-site--releases (n)
  "The N latest released versions in etc/NEWS, newest first: ((VERSION TITLE...)...)."
  (let* ((news (kiai-site--read "etc/NEWS"))
         (stop (or (string-match "^-----" news) (length news)))
         (pos 0) out)
    (while (and (string-match "^\\* Changes in kiAI Emacs \\([0-9.]+\\)\\(.*\\)$" news pos) (< (match-beginning 0) stop))
      (let* ((v (match-string 1 news)) (rest (match-string 2 news)) (start (match-end 0))
             (end (min stop (or (string-match "^\\* " news start) stop)))
             (body (substring news start end)) (p 0) titles)
        (setq pos end)
        (unless (string-match-p "not released" rest)
          (while (string-match "^\\*\\*\\* \\(.*\\)$" body p)
            (push (match-string 1 body) titles)
            (setq p (match-end 0)))
          (push (cons v (nreverse titles)) out))))
    (seq-take (nreverse out) n)))

(defun kiai-site--news-title (s)
  "S, a heading of etc/NEWS, as HTML: 'quoted' names become code."
  (replace-regexp-in-string "'\\([^' ]+\\)'" "<code>\\1</code>"
                            (kiai-site--esc (string-remove-suffix "." s)) t))

(defun kiai-site--sheet-pictures (up)
  "The two pages of the cheatsheet, each a link to its PDF; UP leads to docs/."
  (let ((name (if (equal kiai-site--lang "en") "kiai-emacs-cheatsheet" "kiai-emacs-cheatsheet-ja")))
    (concat "<div class=\"pages\">"
            (mapconcat (lambda (n)
                         (format "<a href=\"%s%s.pdf\"><img src=\"%s%s-%d.png\" alt=\"%s\" loading=\"lazy\"></a>"
                                 up name up name n (kiai-site--esc (kiai-site--t "The kiAI Emacs cheatsheet, page %d" n))))
                       '(1 2) "")
            "</div>")))

;; The recording is scripts/demo/demo.cast, and docs/demo.mp4 is drawn
;; from it by scripts/demo/render.py: the times below are read from it.
(defun kiai-site--demo (up)
  "The band of the demo video, with what it shows; UP leads to docs/."
  (concat
   "<div class=\"demo\" id=\"demo\"><div class=\"container\">\n"
   (format "<h2>%s</h2>\n<p>%s</p>\n" (kiai-site--t "See it run")
           (kiai-site--t "A recording of a terminal. A small Python program has three tests and two open issues; one command, <code>kiai auto</code>, takes both issues on, and both come back merged. A script typed the commands; what the terminal shows is as it came, with nothing added and nothing cut."))
   (format "<video controls muted playsinline preload=\"metadata\" width=\"1348\" height=\"936\" poster=\"%sdemo.png\" aria-label=\"%s\"><source src=\"%sdemo.mp4\" type=\"video/mp4\"></video>\n"
           up (kiai-site--esc (kiai-site--t "A recording of a terminal: kiai auto takes on two open issues, and both are merged")) up)
   (format "<p class=\"clock\">%s</p>\n"
           (kiai-site--t "The waits are shortened: the clock at the lower right shows the real time. The recording is 20 min 55 s long, and the video 88 s."))
   (format "<h3>%s</h3>\n<ol>%s</ol>\n" (kiai-site--t "What you see")
           (mapconcat (lambda (s) (format "<li>%s</li>" (kiai-site--t s)))
                      '("<strong>The project.</strong> Three tests pass, and two issues are open."
                        "<strong><code>kiai auto --wait</code>.</strong> Codex works on the two issues at the same time. kiAI runs the tests, and the model on this computer checks the work and judges it. The second issue is merged 6 min 19 s after the command."
                        "<strong>A failure nobody had to see.</strong> Joined with what was just merged, the tests of the first issue fail. kiAI has it fixed: the tests pass after one round of fixes, the check passes again, and the issue is merged 19 min 5 s after the command. The model on this computer fixed a copy at the same time (plan B); it was not kept."
                        "<strong><code>kiai auto log a1</code>.</strong> Every step of that run, with its time."
                        "<strong>The result.</strong> Two new commits on main, and 11 tests pass."
                        "<strong><code>kiai stats</code>.</strong> The time and the tokens of each agent, by role. The checks and the judging ran on this computer."
                        "<strong><code>kiai sh</code>.</strong> The agent shell: <code>+TEXT</code> teaches a lesson, <code>@claude TEXT</code> starts a task, <code>ls</code> lists the tasks.")
                      ""))
   (format "<p class=\"note\">%s</p>\n"
           (kiai-site--t "This run took 19 min for two small issues, with one round of fixes. A run of the same two issues just before the recording took 5 min, with none. The files that made the recording are in <a href=\"%s\">scripts/demo</a>."
                         "https://github.com/Rhizobium-gits/KiAI-Emacs/tree/main/scripts/demo"))
   (format "<h3 id=\"terminal\">%s</h3>\n<p>%s</p>\n" (kiai-site--t "In a terminal, or as an editor")
           (kiai-site--t "kiAI Emacs runs in a terminal and in a window of its own, and both are the same Emacs with the same keys. <code>kiai board</code> opens the board in the terminal it is typed in (below), <code>kiai sh</code> the agent shell and <code>kiai edit -t</code> a file; the app, <code>kiai board -g</code> and <code>kiai edit</code> open a window."))
   (format "<img class=\"term\" src=\"%sboard-terminal.png\" width=\"1300\" height=\"764\" loading=\"lazy\" alt=\"%s\">\n" up
           (kiai-site--esc (kiai-site--t "kiai board in a terminal: the agents, the roles, the memory and two tasks, with the keys in the line above")))
   "</div></div>\n"))

(defun kiai-site--home ()
  "The body of the home page: what kiAI is good at, the cheatsheet, the
command and the latest release.  The longer text is on pages of its own."
  (let* ((en (equal kiai-site--lang "en"))
         (readme (kiai-site--read (if en "README.md" "README.ja.md")))
         (refs (kiai-site--refs readme))
         (up (if en "" "../"))
         (command (kiai-site--section readme (if en "The kiai command" "kiai コマンド") t))
         (new (kiai-site--section readme (if en "What is new" "何が新しいか") t))
         (command-id (if en "the-kiai-command" "kiai-コマンド"))
         (kiai-site--anchors (list command-id)))
    (concat
     (kiai-site--demo up)
     (format "<div class=\"features\" id=\"what-is-new\"><div class=\"container\">\n<h2>%s</h2>\n%s\n</div></div>\n"
             (kiai-site--t "Why kiAI") (kiai-site--md new refs))
     (format "<div class=\"tour-banner\"><div class=\"container\">%s <a href=\"%skiai-emacs-cheatsheet%s.pdf\">%s</a></div></div>\n"
             (kiai-site--t "New to kiAI?") up (if en "" "-ja") (kiai-site--t "→ Read the cheatsheet!"))
     (format "<div class=\"videos\" id=\"cheatsheet\"><div class=\"container\">\n<h2>%s</h2>\n<p>%s</p>\n%s\n</div></div>\n"
             (kiai-site--t "Cheatsheet")
             (kiai-site--t "Two pages to print: the keys and commands, with pictures of how kiAI works.")
             (kiai-site--sheet-pictures up))
     "<div class=\"content\"><div class=\"container\">\n"
     (format "<section id=\"%s\">\n<h2>%s</h2>\n%s\n</section>\n" command-id (kiai-site--t "The kiai command") (kiai-site--md command refs))
     (format "<p class=\"more\"><a href=\"%s%s\">%s</a> · <a href=\"%s%s\">%s</a></p>\n"
             up (kiai-site--path "works" kiai-site--lang) (kiai-site--t "How it does it, part by part")
             up (kiai-site--path "measured" kiai-site--lang) (kiai-site--t "Every number, and how it was measured"))
     "</div></div>\n"
     "<div class=\"releases\" id=\"releases\"><div class=\"container\">\n"
     (mapconcat (lambda (r)
                  (format "<h2>kiAI Emacs %s</h2>\n<p>%s</p>\n<ul>%s</ul>\n" (car r)
                          (kiai-site--t "kiAI Emacs %s has these new features, among others:" (car r))
                          (mapconcat (lambda (h) (format "<li>%s</li>" (kiai-site--news-title h)))
                                     (seq-take (cdr r) 8) "")))
                (kiai-site--releases 1) "")
     (format "<p><a href=\"%s%s\">%s</a></p>\n" up (kiai-site--path "news" kiai-site--lang)
             (kiai-site--t "Every change, in etc/NEWS"))
     "</div></div>")))

(defun kiai-site--parts (parts)
  "The body of a page of PARTS of the README: ((ID TITLE HEADING [LIST])...).
ID is the part's id on the page, TITLE its heading there, and HEADING
the heading of the README it is under; with LIST, its items are laid
out as a list of features."
  (let* ((readme (kiai-site--read (if (equal kiai-site--lang "en") "README.md" "README.ja.md")))
         (refs (kiai-site--refs readme))
         (kiai-site--anchors (mapcar #'car parts)))
    (mapconcat (lambda (p)
                 (format "<section id=\"%s\"%s>\n<h2>%s</h2>\n%s\n</section>\n" (nth 0 p)
                         (if (nth 3 p) " class=\"list\"" "")
                         (nth 1 p) (kiai-site--md (kiai-site--section readme (nth 2 p)) refs)))
               parts "")))

(defun kiai-site--works ()
  "The body of the page of how kiAI works."
  (let ((en (equal kiai-site--lang "en")))
    (kiai-site--parts
     (list (list (if en "how-it-does-it" "それを支えるもの") (kiai-site--t "How it does it")
                 (if en "How it does it" "それを支えるもの") t)
           (list "introduction" (kiai-site--t "Introduction") (if en "Introduction" "kiAI Emacs について"))
           (list (if en "features" "できること") (kiai-site--t "Features") (if en "Features" "できること") t)))))

(defun kiai-site--measured ()
  "The body of the page of what was measured."
  (let ((en (equal kiai-site--lang "en")))
    (kiai-site--parts
     (list (list (if en "against-vs-code-on-7-real-issues" "vs-code-との比べ実際の-7-件")
                 (kiai-site--t "Against VS Code, on 7 real issues")
                 (if en "Against VS Code, on 7 real issues" "VS Code との比べ（実際の 7 件）"))
           (list (if en "against-vs-code-on-six-issues" "vs-code-との比べ6-件の課題")
                 (kiai-site--t "Against VS Code, on six issues")
                 (if en "Against VS Code, on six issues" "VS Code との比べ（6 件の課題）"))
           (list (if en "compared-with-other-editors" "他のエディタとの比べ")
                 (kiai-site--t "Compared with other editors")
                 (if en "Compared with other editors" "他のエディタとの比べ"))
           (list (if en "with-real-agents" "本物のエージェントで")
                 (kiai-site--t "With real agents")
                 (if en "With real agents" "本物のエージェントで"))))))

(defun kiai-site--id (s)
  "An id for the heading S: macOS is macos, GNU/Linux gnu-linux."
  (replace-regexp-in-string "[^a-z0-9]+" "-" (downcase s)))

(defun kiai-site--download ()
  "The body of the download page."
  (let* ((en (equal kiai-site--lang "en"))
         (readme (kiai-site--read (if en "README.md" "README.ja.md")))
         (refs (kiai-site--refs readme))
         ;; Steps: (TITLE (SUBTITLE MARKDOWN)...), SUBTITLE nil for none.
         (systems (mapcar (lambda (h) (list (car h) (kiai-site--section readme (cdr h) t)))
                          (if en '(("macOS" . "macOS") ("GNU/Linux" . "GNU/Linux") ("MS-Windows" . "MS-Windows")
                                   ("What differs between systems" . "What differs between systems"))
                            '(("macOS" . "入れ方（macOS）") ("GNU/Linux" . "入れ方（GNU/Linux）")
                              ("MS-Windows" . "入れ方（MS-Windows）") ("What differs between systems" . "OS による違い")))))
         (steps (if en
                    (list (list "What you need" (list nil (kiai-site--section readme "Prerequisites" t)))
                          (cons "Install kiAI Emacs" systems))
                  (list (cons "Install kiAI Emacs" systems)
                        (list "Get the agents ready" (list nil (kiai-site--section readme "エージェントの準備" t))))))
         ;; Other ways to run it: (ID HEADING), from the README's own headings.
         (others (and en '(("try-it-without-installing" "Try it without installing")
                           ("only-the-agents-in-your-own-emacs" "Only the agents, in your own Emacs"))))
         (kiai-site--anchors (mapcar #'car others)))
    (concat
     (let ((n 0))
       (mapconcat (lambda (s)
                    (setq n (1+ n))
                    (format "<section class=\"step\">\n<h2><span class=\"n\">%s</span> %s</h2>\n%s\n</section>"
                            (kiai-site--t "Step %d" n) (kiai-site--t (car s))
                            (mapconcat (lambda (part)
                                         (concat (if (car part) (format "<h3 id=\"%s\">%s</h3>\n" (kiai-site--id (car part)) (kiai-site--t (car part))) "")
                                                 (kiai-site--md (cadr part) refs)))
                                       (cdr s) "\n")))
                  steps "\n"))
     (when others
       (format "\n<section class=\"other\">\n<h2>%s</h2>\n%s</section>" (kiai-site--t "Other ways")
               (mapconcat (lambda (o)
                            (format "<h3 id=\"%s\">%s</h3>\n%s\n" (car o) (cadr o)
                                    (kiai-site--md (kiai-site--section readme (cadr o) t) refs)))
                          others ""))))))

(defun kiai-site--table (rows)
  "A table of the catalog for ROWS: (COMMAND KEY…) or (COMMAND)."
  (concat "<table class=\"keys\"><thead><tr>"
          (format "<th>%s</th><th>%s</th><th>%s</th>" (kiai-site--t "Key") (kiai-site--t "Command") (kiai-site--t "What it does"))
          "</tr></thead><tbody>"
          (mapconcat (lambda (r)
                       (format "<tr><td>%s</td><td><code>%s</code></td><td>%s</td></tr>"
                               (if (cdr r)
                                   (mapconcat (lambda (k) (format "<kbd>%s</kbd>" (kiai-site--esc k))) (cdr r) " ")
                                 "<kbd>M-x</kbd>")
                               (car r) (kiai-site--esc (kiai-site--doc (car r)))))
                     rows "")
          "</tbody></table>"))

(defun kiai-site--cli-table ()
  "The table of the command line."
  (concat "<table class=\"cli\"><thead><tr>"
          (format "<th>%s</th><th>%s</th>" (kiai-site--t "Command") (kiai-site--t "What it does"))
          "</tr></thead><tbody>"
          (mapconcat (lambda (r)
                       (format "<tr><td><code>%s</code></td><td>%s</td></tr>"
                               (kiai-site--esc (car r))
                               (kiai-site--esc (if (equal kiai-site--lang "ja") (nth 2 r) (nth 1 r)))))
                     (kiai-site--cli-rows) "")
          "</tbody></table>"))

(defun kiai-site--commands ()
  "The body of the commands page."
  (let ((groups (kiai-site--groups)))
    (concat
     (format "<p>%s</p>\n" (kiai-site--t "Every key and command of kiAI Emacs, read from its Emacs Lisp."))
     (format "<section class=\"sheet\">\n<p>%s</p>\n%s\n</section>\n"
             (kiai-site--t "The ones used most are also on two pages to print, with pictures of how kiAI works.")
             (kiai-site--sheet-pictures (if (equal kiai-site--lang "en") "" "../")))
     "<p class=\"toc\">"
     (mapconcat (lambda (g) (format "<a href=\"#%s\">%s</a>" (car g) (kiai-site--t (nth 1 g)))) groups "")
     (format "<a href=\"#cli\">%s</a><a href=\"#settings\">%s</a>" (kiai-site--t "Command line") (kiai-site--t "Settings"))
     "</p>\n"
     (mapconcat (lambda (g) (format "<section id=\"%s\">\n<h2>%s</h2>\n%s\n</section>"
                                    (car g) (kiai-site--t (nth 1 g)) (kiai-site--table (nth 2 g))))
                groups "\n")
     (format "\n<section id=\"cli\">\n<h2>%s</h2>\n%s\n</section>\n" (kiai-site--t "Command line") (kiai-site--cli-table))
     (format "<section id=\"settings\">\n<h2>%s</h2>\n<p>%s</p>\n<pre><code>%s</code></pre>\n</section>"
             (kiai-site--t "Settings")
             (kiai-site--t "In %s or ~/.kiai/config.eld. The settings of the model on this computer (:local) are in the README."
                           "<code>.kiai/config.eld</code>")
             (kiai-site--esc (kiai-site--settings))))))

(defun kiai-site--news ()
  "The body of the news page."
  (let ((news (kiai-site--read "etc/NEWS")))
    (concat (format "<p>%s</p>\n" (kiai-site--t "The history of user-visible changes, in English, as in GNU Emacs."))
            (format "<pre class=\"news\">%s</pre>"
                    (kiai-site--esc (substring news 0 (string-search "\n------" news)))))))

(defun kiai-site--catalog-group (g)
  "The box of the catalog for the group G."
  (format "<section><h2>%s</h2><table>%s</table></section>"
          (kiai-site--t (nth 1 g))
          (mapconcat (lambda (r)
                       (if (cdr r)
                           (format "<tr><td class=\"k\">%s</td><td>%s</td></tr>"
                                   (kiai-site--esc (string-join (cdr r) " ")) (kiai-site--esc (kiai-site--doc (car r))))
                         (format "<tr><td colspan=\"2\"><span class=\"c\">%s</span> %s</td></tr>"
                                 (car r) (kiai-site--esc (kiai-site--doc (car r))))))
                     (nth 2 g) "")))

(defun kiai-site--catalog ()
  "The page of the command catalog that is printed to PDF."
  (let ((groups (kiai-site--groups)))
    (concat
     "<!DOCTYPE html>\n<html lang=\"" kiai-site--lang "\">\n<head>\n<meta charset=\"utf-8\">\n"
     (format "<title>%s</title>\n" (kiai-site--t "Commands of kiAI Emacs"))
     "<link rel=\"stylesheet\" href=\"catalog.css\">\n</head>\n<body>\n"
     "<header><h1>kiAI Emacs</h1>"
     (format "<p>%s · %s · %s</p></header>\n" (kiai-site--t "Commands of kiAI Emacs") (kiai-site--t "Version %s" kiai-version)
             kiai-site-repo)
     "<div class=\"cols\">\n"
     (mapconcat #'kiai-site--catalog-group (seq-remove (lambda (g) (equal (car g) "mx")) groups) "\n")
     "\n</div>\n<div class=\"cols two\">\n"
     (format "<section><h2>%s</h2><table>%s</table></section>"
             (kiai-site--t "Command line")
             (mapconcat (lambda (r) (format "<tr><td><span class=\"u\">%s</span><br>%s</td></tr>"
                                            (kiai-site--esc (car r))
                                            (kiai-site--esc (if (equal kiai-site--lang "ja") (nth 2 r) (nth 1 r)))))
                        (kiai-site--cli-rows) ""))
     (kiai-site--catalog-group (assoc "mx" groups))
     "\n</div>\n"
     (format "<section class=\"settings\"><h2>%s</h2><pre>%s</pre></section>\n" (kiai-site--t "Settings")
             (kiai-site--esc (kiai-site--settings)))
     (format "<footer>Copyright © 2026 Auralune. %s</footer>\n"
             (kiai-site--t "kiAI Emacs is free software: GNU GPL, version 3 or later. It is a distribution of GNU Emacs, not part of the GNU Project."))
     "</body>\n</html>\n")))

(defun kiai-site--write (file text)
  "Write TEXT to FILE under the site's folder."
  (let ((f (expand-file-name file kiai-site-out)))
    (make-directory (file-name-directory f) t)
    (with-temp-file f
      (set-buffer-file-coding-system 'utf-8-unix)
      (insert text))
    (message "wrote %s" (file-relative-name f kiai-site-root))))

(defun kiai-site-build ()
  "Write every page of the site, in each language."
  (dolist (lang '("en" "ja"))
    (let ((kiai-site--lang lang))
      (dolist (p kiai-site--pages)
        (kiai-site--write (kiai-site--path (car p) lang)
                          (kiai-site--page (car p) (kiai-site--t (cadr p))
                                           (funcall (intern (concat "kiai-site--" (if (equal (car p) "index") "home" (car p))))))))
      (kiai-site--write (format "catalog%s.html" (if (equal lang "en") "" "-ja")) (kiai-site--catalog))))
  (kiai-sheet-write)
  (dolist (f '("style.css" "catalog.css" "sheet.css"))
    (copy-file (expand-file-name (concat "site/" f) kiai-site-root) (expand-file-name f kiai-site-out) t)
    (message "wrote docs/%s" f))
  ;; Fira Sans and Fira Mono, as on the site of GNU Emacs (SIL OFL 1.1).
  (let ((from (expand-file-name "site/fonts" kiai-site-root))
        (to (expand-file-name "fonts" kiai-site-out)))
    (make-directory to t)
    (dolist (f (directory-files from nil "\\.\\(woff2\\|txt\\)\\'"))
      (copy-file (expand-file-name f from) (expand-file-name f to) t))
    (message "wrote docs/fonts/")))

(load (expand-file-name "site/sheet.el" kiai-site-root) nil t)
(kiai-site-build)

;;; build.el ends here
