<p align="center"><img src="docs/kiai-icon.png" width="128" height="128" alt=""></p>

# kiAI Emacs

[English](README.md) | 日本語

**AI 時代の新しい Emacs。**たくさんの仕事を渡せば、エージェントを動かし、確かめて、マージまで進めます。

![kiAI Emacs：プロジェクトのボードと、同じ依頼に対する Claude と Codex の比較](docs/screenshot.png)

kiAI Emacs は GNU Emacs のディストリビューションです（Doom Emacs や Spacemacs と同じ種類）。人と複数の AI エージェント（Claude・Codex・Gemini など）が、同じプロジェクトを分担して進めるためのものです。

- **足すのはキーとメニューだけです。** kiAI が足すのは `C-c k` の下のコマンドと、メニューバーの Tools → kiAI、エージェントがつながっている間のモード行の印です。ほかは GNU Emacs の見た目・キー・設定です。
- **書かれている言語も Emacs と同じです。** すべて Emacs Lisp で、エージェントを動かすカーネルも Emacs Lisp です。ほかに macOS のアプリを起動するための小さな C のプログラムが 1 つあります。Emacs 本体には手を加えません。

エージェントには ACP（Agent Client Protocol）でつなぎます。タスクごとに専用の git worktree を渡し、決めたことや結果を「記憶」に残して、次のエージェントへ引き継ぎます。

## 何が新しいか

kiAI は、プロジェクトごとに「カーネル」を置き、複数の AI エージェントを同時に、それぞれ別のタスクで動かします。変更はそのたびに別の AI が確かめ、マージまで進めます。同じ 1 つのプロジェクトの 6 件の課題で、作業する AI を同じにして、Visual Studio Code と Claude Code 拡張と比べました（[VS Code との比べ（6 件の課題）](#vs-code-との比べ6-件の課題)）。

- **渡したら、あとで戻ってくればよい。** 6 件に要った開発者の操作は、28 回に対して 6〜10 回でした。作業を始めたあと開発者が呼ばれたのは、VS Code では 5〜6 分で 8〜10 回、kiAI では 0〜2 回です。試験・落ちたものの差し戻し・ぶつかりの解消・マージを kiAI が自分で進めました。
- **できた量は同じ。** どちらの側も見ていない隠しの試験で、両方のすべての回が 6 件とも終えていました。
- **時間とトークンは多くかかる。** 変更ごとに確認と判定を待ちます。Codex が確かめると最後の課題のマージは 14 分後（VS Code は 5〜6 分）、このコンピュータのモデルも確かめると 63〜64 分後でした。このモデルが判定と裏の案を受け持ち、クラウドのエージェントが確かめる形（この版）では 14〜47 分後です。Claude のトークンは 7.8〜10.8 M（VS Code は 6.0〜6.7 M）、ほかに Codex が 0.9〜3.3 M です。

それを支えるもの：

- **チームが裏で動く。** プロジェクトに 1 つのカーネルが、複数のエージェント（Claude・Codex・Gemini・このコンピュータのモデル）を同時に、それぞれ別のタスクで動かします。カーネルはエディタとは別の Emacs（バッチモード）なので、エディタを閉じてもエージェントは働き続け、開き直すか端末から見れば作業がそこにあります。
- **別の AI が変更を確かめる。** 実装のタスクが変更を出して終わると、エージェントが別のタスクで確かめます。確かめるのは、原則として作業したのとは別のエージェントです。試験を走らせ、差分を読み、PASS か FAIL をタスクに付けます。このコンピュータのモデル（llama.cpp で動かす GGUF のファイル）なら、クラウドのトークンを使わずに確かめられますが、遅くなります（上の比べで 1 回 7 分ほど、Codex は 1 分ほど。中央値）。`:review (:watch t)` なら、10 分ごとに GitHub を見て、新しいプルリクエストもレビューします。
- **Git が作業を分ける。** タスクごとに専用の git worktree とブランチ（`kiai/<id>-…`）があるので、エージェントはそれぞれ別の写しを直し、互いのファイルやあなたのファイルとぶつかりません。ファイルが変わった往復はそのたびにコミットされるので、どの段階も読めて戻せます。残す作業は、まとめた 1 つのコミットとして今のブランチに入ります。
- **目標からマージまで。** `kiai auto "GOAL"` は issue を立て、エージェントが作業します。kiAI が自分で試験を走らせ、落ちた作業は確認を使わずにすぐ返します。そのあと、別のエージェントが確かめるのと同時に判定役が変更を読み、両方が認めたときだけマージに進みます。見つかった問題は issue になって、`:rounds` 回まで直しに戻ります。その間にほかの作業がマージされていれば、ぶつかりがあってもなくても作業に取り込み、両方が入った状態で試験を走らせます。ぶつかったときは、そのマージを確かめ直します（判定はやり直しません）。そのあと Conventional Commit 1 つとプルリクエストを作り、確認と判定をレビューとして載せ、squash でマージします（マージを人に任せることもできます）。GitHub がなければ、issue は記憶に入り、マージは手元の squash です。
- **裏の案（プラン B）を、このコンピュータのモデルで。** 作業が試験か確認に落ちると、このコンピュータのモデル（トークンを使わない）が作業の写しと問題を受け取り、問題が本当かを確かめてから、実装役が自分のものを直すのと同時に、写しを自分のやり方で直します。Scratch のリミックスと同じ考え方です。先に確認を通ったほうを残し、もう一方は止めます。両方が同時に通れば、エージェントが比べてよいほうを選びます。2 回目からは、クラウドの別のエージェントが写しを受け持つこともあります。同じモデルが、判定と 2 つの案の比較を、kiAI の渡す変更から 1 回の答えで、トークンを使わずに受け持ちます。
- **記憶はリポジトリの中。** 決めたこと（理由つき）・課題・実験・調べものは `.kiai/memory/` の Markdown ファイルで、コードと一緒にコミットできます。どのエージェントもそのまとめから始め、エージェントは分かったことを書き足します。宣言（`.kiai/claims.md`）で誰が何をしているかが分かるので、同じ仕事を重ねて始めずにすみます。
- **自分のノートは、このコンピュータのモデルに。** `:brain` を書くと、自分のノートを探して読む道具を、名前を書いたエージェントにだけ渡します（既定はこのコンピュータのモデルだけ）。自分でファイルを開くエージェントまでは止めません。
- **軽い。** kiAI Emacs のメモリは 42 MB で、GNU Emacs は 41 MB、Visual Studio Code は 1.1 GB です（[他のエディタとの比べ](#他のエディタとの比べ)）。12 月 22 日の 0.5.0 では、プロジェクトのカーネルは 18 MB、タスクのうち kiAI 自身の分は 0.23〜0.35 秒で、残りはエージェントの時間でした。
- **すべて Emacs Lisp。** カーネルも `kiai` コマンドも、エージェントが呼ぶ道具も Emacs Lisp です。タスク・計画・記憶はバッファで、ふだんの操作は `M-x` のコマンドなので、kiAI は Emacs のほかの部分と同じように変えられます。

kiAI は、あなた自身の入力を見張りません。エージェントが動くのはタスクの中だけです（あなたや自動運転・確認・レビューが出したもの、ほかのエージェントが足した続き）。どのタスクも自分の worktree で始まります。Gemini は対応していますが、まだ本物のログインで動かしていません。

## チートシート

印刷用の 2 ページです。よく使うキーとコマンドを、しくみの図と一緒にまとめました。
[PDF](docs/kiai-emacs-cheatsheet-ja.pdf)・[英語版](docs/kiai-emacs-cheatsheet.pdf)・[すべてのコマンド](docs/kiai-emacs-commands-ja.pdf)

[![kiAI Emacs チートシート 1 ページ目](docs/kiai-emacs-cheatsheet-ja-1.png)](docs/kiai-emacs-cheatsheet-ja.pdf)
[![kiAI Emacs チートシート 2 ページ目](docs/kiai-emacs-cheatsheet-ja-2.png)](docs/kiai-emacs-cheatsheet-ja.pdf)

## 入れ方（macOS）

```
scripts/make-app.sh --install     # /Applications/kiAI Emacs.app ができる
```

| 項目 | 中身 |
|---|---|
| もとにする Emacs | `/Applications/Emacs.app`（[emacsformacosx.com](https://emacsformacosx.com) のもの、Emacs 30 以上）を写して使う。別の場所にあるときは `EMACS_APP=/path/to/Emacs.app` |
| できるもの | その GNU Emacs を kiAI の Emacs Lisp で起動するアプリ。アイコンは Emacs のまま。名前は kiAI Emacs |
| 初回の起動 | この Mac 用の署名だけで、Apple の公証はしていない。macOS が開くのを止めたときは、システム設定 → プライバシーとセキュリティ で「このまま開く」を選ぶ |
| `--dev` | Emacs Lisp を写さず、このリポジトリの `emacs/` を指す。Lisp を直したら、次の起動で反映される |
| 置き場所 | `/Applications`（書き込めないときは `~/Applications`）。`--install=DIR` で別の場所に |
| `kiai` コマンド | `Contents/MacOS/bin/kiai`。端末から使うときは `ln -s "/Applications/kiAI Emacs.app/Contents/MacOS/bin/kiai" /opt/homebrew/bin/kiai` のように PATH の通った場所に置く（リポジトリの `bin/kiai` でもよい） |

開き方:

| やり方 | 中身 |
|---|---|
| kiAI Emacs.app を開く | GNU Emacs の起動画面 |
| `kiai edit FILE…` | ファイルやフォルダを kiAI Emacs.app で開く。起動していればその窓で |
| `kiai edit -t FILE…` | この端末の中で開く（`emacs -nw`） |
| `emacs --init-directory=emacs/` | アプリを作らずに、手元の Emacs で kiAI Emacs として起動する |

自分の Emacs に `kiai.el` だけを足すこともできます。

```elisp
;; ~/.emacs
(add-to-list 'load-path "~/kiai-emacs/emacs")
(autoload 'kiai "kiai" nil t)
(autoload 'kiai-command-map "kiai" nil t 'keymap)
(keymap-global-set "C-c k" 'kiai-command-map)
```

## 入れ方（GNU/Linux）

```
git clone https://github.com/Rhizobium-gits/KiAI-Emacs ~/kiai-emacs
ln -s ~/kiai-emacs/bin/kiai ~/.local/bin/kiai   # PATH の通った場所に
kiai doctor
kiai edit FILE       # kiAI Emacs を窓で開く
kiai edit -t FILE    # この端末の中で開く
```

アプリはありません。`kiai edit` は手元の Emacs を `--init-directory ~/kiai-emacs/emacs` で起動します。GNU Emacs 30 が要ります（ディストリビューションのものが 30 でなければ、自分でビルドしたもの）。

## 入れ方（MS-Windows）

PowerShell で:

```
git clone https://github.com/Rhizobium-gits/KiAI-Emacs $HOME\kiai-emacs
$env:Path += ";$HOME\kiai-emacs\bin"   # 残すにはシステムの設定で足す
kiai doctor
kiai edit FILE
```

GNU Emacs 30 を [ftp.gnu.org/gnu/emacs/windows](https://ftp.gnu.org/gnu/emacs/windows/) から入れ、`emacs` を PATH に通しておきます。`bin\kiai.cmd` は PATH の `emacs`（または `KIAI_EMACS` で指定したもの）を使います。

## OS による違い

| 項目 | macOS・GNU/Linux | MS-Windows |
|---|---|---|
| カーネルとの接続 | `~/.kiai/run/` の Unix ドメインソケット | Emacs に Unix ドメインソケットがないので、127.0.0.1 の空いたポート。ポートと合言葉を本人だけが読めるファイルに書き、合言葉を言わない接続はすぐ切る（ほかの OS でも `KIAI_TCP=1` で同じにできる） |
| コマンド（`:test`、確認やレビューのもの） | ログインシェル（macOS は zsh、GNU/Linux は bash） | `shell-file-name`（cmd） |
| 通知 | macOS は通知センター、GNU/Linux は D-Bus | 通知領域の吹き出し |
| 文字 | — | システムのコードページでなく UTF-8 で読み書きし、ファイルの改行（CRLF・LF）はそのまま |

## GNU Emacs との違い

| 項目 | kiAI Emacs | GNU Emacs |
|---|---|---|
| 設定ファイル | `~/.kiai/init.el`（初回の起動で、例をコメントにした形で作られる。`C-c k ,` で開く） | `~/.emacs` か `~/.emacs.d/init.el` |
| `M-x customize` の保存先 | `~/.kiai/custom.el` | 設定ファイルの中 |
| 履歴・自動保存・パッケージ | `~/.kiai/emacs/` | `~/.emacs.d/` |
| キー | `C-c k` を足すだけ。ほかのキーは変えない | |
| メニュー | Tools → kiAI を足す | |
| モード行 | エージェントにつないでいるとき、右端に状態の印と数（例 `●1 ◉2`） | |
| ほかの全部 | GNU Emacs のまま（テーマ・書体・ツールバー・起動画面・既定の動き） | |

`~/.emacs` と `~/.emacs.d` は読まないので、ふだんの Emacs の設定とは混ざりません。kiAI Emacs で使いたい設定は `~/.kiai/init.el` に書きます（中身はふつうの Emacs Lisp です）。

`.kiai` フォルダのあるプロジェクトのファイルを開くと、裏でカーネルにつなぎます（何も聞きません。止めるには `(setq kiai-auto-connect nil)`）。

## 言語

既定は英語です。バッファ・メッセージ・メニューは英語・日本語・簡体字中国語・韓国語・スペイン語・フランス語・ドイツ語で表示できます。日本語にするには `~/.kiai/init.el` に次を書きます。

```elisp
(setopt kiai-language 'ja)        ; en ja zh ko es fr de、または auto
```

`auto` は Emacs の言語環境（`M-x set-language-environment`）に合わせます。`M-x customize-option RET kiai-language` で変えるとその場で切り替わります。プロジェクトの `.kiai/config.eld` に `:language` を書くと、そのカーネルが残すメモの言語になります。エージェントに送る指示と、依頼を書くバッファの欄の名前（`Title:` `Agent:` `After:` など）は英語のままです。

訳は `emacs/i18n/kiai-i18n-LANG.el` に、英語の文とその訳の組だけで入っています。訳のない文は英語で出ます。`kiai-i18n-tests.el` が、どの言語にも全部の文があり `%s` などの数と順がそろっていることを確かめます。

## キー

`C-c k` の下（`kiai-command-map`。`C-c k C-h` で一覧）:

| キー | コマンド | |
|---|---|---|
| `k` | `kiai` | ボード |
| `b` | `kiai-sidebar-toggle` | サイドバー（全プロジェクトのタスクと状態） |
| `j` | `kiai-next-attention` | 次に自分が見るべきものへ（続けて `j`） |
| `g` | `kiai-goto` | タスクを選んで開く |
| `i` | `kiai-quick` | いまの場所について聞く窓（もう一度押すとしまう） |
| `t` | `kiai-new-task` | 新しいタスク |
| `a` | `kiai-ask` | 選んだ範囲（なければ今のファイル）を添えてタスクにする |
| `p` | `kiai-plan` | 目標を 設計 → 実装 → レビュー のタスクに分ける |
| `c` / `C` | `kiai-compare` / `kiai-show-compare` | 同じ依頼を複数のエージェントへ / その結果 |
| `A` | `kiai-autopilot` | 目標からマージまで、人の手なしで（自動運転） |
| `R` | `kiai-review-pull-request` | プルリクエストをレビューしてコメントする |
| `B` | `kiai-brain-search` | 自分のノートを探す |
| `o` | `kiai-show-task` | タスクを開く |
| `s` | `kiai-send` | 作業中のタスクに続きを送る |
| `y` | `kiai-answer` | エージェントの許可の求めに答える |
| `=` | `kiai-diff` | 差分 |
| `m` / `/` / `r` | `kiai-memory` / `kiai-memory-search` / `kiai-memory-record` | 記憶の一覧・検索・記録 |
| `e` | `kiai-extensions` | このプロジェクトの拡張（`.kiai/ext/`） |
| `d` / `,` | `kiai-doctor` / `kiai-open-user-init` | 点検・自分の設定 |

ボードとタスクのバッファでは 1 文字で操作できます（`RET` 開く、`n`/`p` 移動、`s` 続き、`S` 再開、`k` 止める、`D` 消す、`a` 取り込み、`=` 差分、`f` worktree、`y` 許可、`g` 再読み込み）。どのモードでも `C-h m` で一覧が出ます。

Command キーの組み合わせ（`s-j` `s-b` `s-i` など）も使いたいときは、`~/.kiai/init.el` に `(kiai-setup-keys)` と書きます。書かなければ何も変わりません。

## 状態の印

サイドバー・ボード・モード行で同じ印を使います。

| 印 | 意味 |
|---|---|
| `●` | あなたの答えを待っている（許可の求め） |
| `◐` | 作業中 |
| `◌` | 順番待ち |
| `◉` | 終わった・まだ見ていない |
| `✕` | 失敗した・まだ見ていない |
| `○` | することなし |

エージェントが許可を求めたときや作業を終えたときは、macOS の通知で知らせます（既定では Emacs が前にないときだけ。`kiai-notify` で変える）。

## バッファ

| バッファ | モード | 中身 |
|---|---|---|
| `*kiai: <名前>*` | `kiai-board-mode` | エージェント・役割・記憶の件数、確認待ち、タスク。計画と比較は依存関係の木で表示 |
| `*kiai-sidebar*` | `kiai-sidebar-mode` | つないでいる全プロジェクトのタスクを、急ぐものから順に |
| `*kiai: <ID> <題>*` | `kiai-task-mode` | 依頼・エージェントの発言・道具の使用・計画。作業中は追記されていく。`TAB` で道具の出力や思考を開閉 |
| `*kiai-compose: …*` | `kiai-compose-mode` | 依頼を書く場所（message-mode と同じ形）。`C-c C-c` で送り、`C-c C-k` でやめる |
| `*kiai-compare: <ID>*` | `kiai-compare-mode` | 同じ依頼に対する各エージェントの結果。テスト・時間・差分・トークン・最終報告を並べる |
| `*kiai-memory: <名前>*` | `kiai-memory-mode` | 判断・課題・実験・調査・メモ。`RET` で記録の Markdown ファイルそのものを開く |
| `*kiai-diff: <ID>*` | `diff-mode` | タスクの差分。`RET` でそのファイルへ飛べる |

## できること

| 機能 | 中身 |
|---|---|
| 計画 | 目標から「設計 → 実装 → レビュー」などのタスクを作り、順につなぐ。前のタスクのブランチと最終報告が次へ渡る。分担そのものを統括役（lead）に任せることもできる |
| タスク | 1 つの仕事を 1 体のエージェントへ渡す。タスクごとに worktree とブランチ `kiai/<id>-…` ができ、1 往復ごとに自動でコミットされる（試験やビルドが新しく残す `__pycache__/`・`node_modules/` などは入れない。`:artifacts` で変えられる）。終わったら今のブランチへ squash で取り込める |
| 比較 | 同じ依頼を複数のエージェントへ。各 worktree で確認コマンド（設定の `:test`）を走らせ、結果を並べる。比較の結果は「実験」として記憶に残る |
| 記憶 | 判断（理由つき）・課題・実験・調査・メモを、`.kiai/memory/<種類>/<ID>.md` に 1 件 1 ファイルで保存する。コードと一緒にコミットできる。エージェントは作業中に自分で検索し、記録する |
| 許可 | エージェントが許可を求めると、印 `●` と通知で知らせる。`y` で選択肢（許可・常に許可・拒否）から選ぶ。設定で `:permissions "allow"` にすると自動で許可 |
| 拡張 | `.kiai/ext/*.el`。エージェントも提案できる（下） |
| 確認 | エージェントのタスクが変更を出して終わると、このコンピュータのモデルに別のタスクで試験と差分の確認を頼み、モデルが判定をタスクに付ける。クラウドのトークンを使わない（下） |
| 宣言 | エージェント・人・kiAI の外の AI が「これをやる」を `.kiai/claims.md` に残し、同じ仕事を二重に始めないようにする（下） |
| 自動運転 | `kiai auto "目標"` で、issue・作業・確認と直し・コミット・プルリクエスト・判定・squash マージまで。各段は手のあいた向いているエージェントへ（下） |
| プルリクエストのレビュー | `kiai review 番号` で、誰が出したプルリクエストでもエージェントがレビューし、そこにコメントする。自動運転の確認と判定もプルリクエストに載る。新しいものを裏でレビューすることもできる（下） |
| 自分のノート | `:brain` に Obsidian の保管庫などのフォルダを書くと、指定したエージェントがそのノートを探して読める（読むだけ）。既定ではこのコンピュータのモデルだけで、ノートはこのコンピュータの外に出ない（下） |

## 拡張（Emacs Lisp）

プロジェクトの `.kiai/ext/*.el` は、そのプロジェクトにつないだときに読み込まれます。初回は読み込むかどうか聞かれます。`kiai-trusted-projects` に入れたプロジェクトは聞かれません。

```elisp
;; 失敗したタスクを課題として記憶に残す
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add "issue" (concat "失敗: " (plist-get task :title))
                                (or (plist-get task :error) "")))))

;; M-x で呼べるコマンド
(defun kiai-nightly-review ()
  "Ask the reviewer to look at today's commits."
  (interactive)
  (kiai-create-task "今日のコミットをレビューして" :title "夜のレビュー" :role "reviewer"))
```

| 種類 | 名前 |
|---|---|
| フック（引数はイベントの plist） | `kiai-task-created-functions` `kiai-task-done-functions` `kiai-task-failed-functions` `kiai-task-stopped-functions` `kiai-memory-added-functions` `kiai-compare-done-functions` `kiai-permission-functions` |
| 関数 | `kiai-root` `kiai-tasks` `kiai-create-task` `kiai-memory-add` `kiai-memory-update` `kiai-call`（カーネルの任意のメソッド） |

エージェントは MCP の `extension_write` で拡張を提案できます。提案はファイルとして `.kiai/ext/` に置かれ、Emacs にそのファイルが開きます。中身を読み（直してもよい）、`C-c C-c` で読み込むか、`C-c C-k` で断ります。受け入れるまでは何も動きません。カーネルは拡張を実行しません。

## しくみ

```
  kiAI Emacs（kiai.el）        kiai CLI（kiai-cli.el）     エージェントの MCP（kiai-mcp.el）
           \                          |                          /
            └────── Unix ソケット（JSON-RPC、1 行 1 件）─────────┘
                                      |
                   カーネル（kiai-kernel.el を動かす Emacs、画面なし）
             ┌──────────────┬─────────┴──────┬──────────────┐
          タスクと計画     ACP クライアント    git worktree       記憶
                             |       |       |
             claude-agent-acp   codex exec --json   gemini --acp
```

- カーネルは、画面を持たない Emacs（`emacs --batch`）が `kiai-kernel.el` を動かしたものです。プロジェクトごとに 1 つ立ち上がり、Emacs を閉じても動き続けます（`kiai stop` で止まる）。
- `kiai` コマンドも、エージェントに渡す MCP サーバーも、同じように画面のない Emacs で動きます。
- エージェントとの接続は ACP です。ACP を話すエージェントなら、設定に足すだけで加わります。
- Codex は ACP を話さないため、カーネルが手元の Codex CLI（`codex exec --json`）を動かして ACP の形に直します。ログインとモデルは手元の Codex のままです。
- 実行時のデータ（タスク・会話・worktree・ソケット）は `~/.kiai/` に置きます。プロジェクトの知識（記憶・拡張・設定）はリポジトリの `.kiai/` に置きます。

## エージェントの準備

| エージェント | 必要なもの |
|---|---|
| Claude | `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`。ログインは Claude Code のもの |
| Codex | Codex CLI（ChatGPT.app 同梱のもの、または `npm i -g @openai/codex`）にログイン済みであること。場所は `KIAI_CODEX` でも指定できる |
| Gemini | Gemini CLI を入れ、ターミナルで一度 `gemini` を起動してログイン |
| Local | llama.cpp（macOS は `brew install llama.cpp`、MS-Windows は `winget install llama.cpp`、GNU/Linux は配布物かパッケージ）と、`~/.kiai/models/` に置いた GGUF のモデル。ネットワークは使わない |

### ローカルモデル

`local` エージェントはオフラインで動きます。kiAI 自身がエージェントの手順を回し、このコンピュータの llama.cpp のサーバーにモデルの答えを流してもらって、ツール（読む・一覧・探す・書く・直す・コマンド、kiAI の記憶とタスク）をタスクの worktree で実行します。書き換えはタスクのブランチの中なので許可を聞きません。コマンドは聞きます（エージェントの `:permissions` が `"allow"` なら聞かない。プロジェクトの `:test` のコマンドと、読むだけの git コマンド `diff` `log` `show` `status` は聞かない）。

サーバーは全プロジェクトで 1 つ。最初にローカルのタスクが要るときに kiAI が起こし、15 分使わなければ止めます。すぐ止めるには `M-x kiai-local-stop`。役割に割り当てるか、依頼の `Agent:` 欄で選びます。

```elisp
(:roles (:implementer "local")
 :local (:model "~/.kiai/models/NAME.gguf"   ; 既定は そこにある最初の .gguf
         :ctx 65536 :slots 2                 ; タスクごとの文脈、同時に動くタスク数
         :thinking nil                       ; t: 先に考えさせる
         :steps 60 :check-steps 30           ; 1 往復の手数、確認・判定の手数
         :max-tokens 8192                    ; 1 つの返事のトークンの上限
         :start-wait 15                      ; モデルを読み込むのを待つ分
         :idle 15))                          ; サーバーを止めるまでの分
```

1 つの返事は `:max-tokens` で止まります。同じことを考え直し続けてそこまで書いたモデルには、道具なしで、数行で答えるよう 1 度だけ求めます。その返事も打ち切られたら、その往復は終わりです。

大きなモデルは、忙しいコンピュータでは読み込みに何分もかかります。kiAI はサーバーが動いている間 `:start-wait` まで待ち、コンピュータが忙しければそう言います。起動の途中でサーバーが止まり、そのポートでほかに何も答えなければ、サーバーのログの最後を添えて数秒で失敗します。何かが答えるなら、読み込み中のサーバー（自分で起動したものかもしれない）なので待ちます。サーバーはすべてのプロジェクトで 1 つです。あるプロジェクトのカーネルが待っている間、ほかのプロジェクトのカーネルはそれを使われていないとして止めません。それでもだれかが止めれば、タスクは 30 秒ほどで失敗します。モデルが動かないときも、確認はプロジェクトの試験（`:test`）だけは走らせます。試験が落ちれば確認も落ち、通れば判定はなしです（コードはだれも読んでいないので）。

タスクの会話が `:ctx` の 4 分の 3 に達すると、手数が尽きたときと同じく、道具なしで答えを求めます。それでもサーバーが入らないと言えば、古いツールの結果を消して（モデル自身の発言は残す）もう一度だけ求めます。いっぱいの会話で次の往復を始めるときは、前の往復のツールの結果を消してから始めます。

Apple M4・メモリ 24 GB、[Nemotron-Labs Cascade-3-30B-A3B](https://huggingface.co/nvidia/Nemotron-Labs-Cascade-3-30B-A3B) を 13.8 GB に量子化したもの（`netprojects/Nemotron-Labs-Cascade-3-30B-A3B-GGUF` の LayerFit Q2_0_M）、llama.cpp 1.2.0 での実測:

| | |
|---|---|
| モデルの読み込み | 27 秒 |
| 新しいプロンプトの読み | 349 トークン/秒（4,355 トークンで 12.5 秒） |
| 書き | 33 トークン/秒 |
| 同じプロンプトをもう一度 | 4 トークンだけ読み、残りはキャッシュ |
| 正しいツール呼び出し | 5 回中 5 回、1 回あたり中央値 1.3 秒 |
| 実際のタスク（バグを探して直し、試験を走らせる） | 冷えた状態から 98 秒（10 手）、モデルを読み込み済みなら 52 秒（12 手） |

遅いのは長い新しいプロンプトを読むところなので、指示を短くし、手ごとにサーバーのキャッシュを使い回します。この大きさのモデルは 24 GB の Mac のメモリの大半を使います。

このタスクを 3 回走らせたうち 1 回は、モデルが空の記憶を何度も探し続けて手数の上限に達しました。いまは、記憶が空ならそう答え、同じ結果のツールを 3 回続けて呼んだら注意し、5 回でそのツールを取り上げます。

### 確認と宣言

Claude・Codex・Gemini のタスクが変更を出して終わると、kiAI はその確認を始めます。ローカルエージェントの `verifier`（確認）タスクで、元のタスクのブランチの上で動きます。プロジェクトの `:test` のコマンドを走らせ、差分を読み（どちらも許可を聞かない：前者は人が書いたもの、読むだけの git コマンドは安全）、判定するのはコードと試験だけで、何も変えません（ファイルを書く道具も記録する道具も持たず、ほかのコマンドはすぐ断るので、人を待つことがない）。手数（`:check-steps`、30）を使い切ったら、道具なしで判定だけを求めます。判定はタスクの `Check:` 欄に出ます。問題があれば、kiAI がそれを記憶に 1 件の `issue` として残し、知らせます。確認はこのコンピュータで動くので、クラウドのトークンを使いません。見つかった問題を誰が直すかは人が決めます。

```elisp
(:test "make check"
 :verify "auto")   ; auto: 動けるならローカルエージェント / エージェント名 / "off"
```

確認するのは `implementer`（実装）と `general` のタスクだけで、作業の状態ごとに 1 回です（あとの往復で変われば、もう一度確認する）。

上の表と同じモデルと Mac で、同じバグ直しのタスクを実測しました。ローカルエージェントは 5 回ともバグを直しました（50〜127 秒）。その作業の確認は、最初の 4 回で、いまの決まりが扱っていることが出ました。2 回は許可を待って止まり（差分を読む、1 ファイルだけ試験する）、2 回は手数が尽きるまでメモを書き続けました。それらの決まりを入れた 5 回目は、差分を読み、試験を走らせ、正しい理由で「問題なし」と判定しました（102 秒、11 手）。まだ 1 回で、割合ではありません。

宣言（claim）は「誰が何をやっているか」です。待っているか動いているタスクは、そのエージェントの宣言です。エージェントは `claim` の道具で、人や kiAI の外の AI は `kiai claim` で宣言を足します。宣言は `project_brief` の先頭、各タスクの最初の指示、ボード、そしてプロジェクトのファイルを読む誰にでも見える `.kiai/claims.md`（git には入れない）に並びます。タスクがした宣言は、タスクが終わると消えます。

```sh
kiai claim "README を直す" --who claude-code
kiai claims
kiai release c3
```

kiAI の外で同じリポジトリを触る Claude Code や Codex には、プロジェクトの `AGENTS.md` か `CLAUDE.md` に 1 行書けば足ります: *始める前に `.kiai/claims.md` を読み、宣言済みの仕事には手を出さない。引き受けるものは `kiai claim "内容" --who 名前` で宣言する。*

### 自動運転

`kiai auto "目標"`（Emacs では `C-c k A` か `M-x kiai-autopilot`）は、1 つの目標を人の手なしでマージまで運びます。

| 段 | すること |
|---|---|
| issue | 目標の issue を開く。`origin` が GitHub で `gh` にログインしていれば GitHub に、そうでなければプロジェクトの記憶に |
| 作業 | `implementer`（実装）のタスク。`:roles` が指すエージェントか、動けるうちでいちばん手すきのもの |
| 試験 | kiAI が作業にプロジェクトの試験（`:test`）を自分で走らせる。落ちたら、試験の出力を添えて直しに戻す（直しの 1 回に数える。確認も issue も使わない）。通れば、そのことを確認に伝える |
| 確認 | ほかのエージェント（このコンピュータのモデルでないものが先）の `verifier`（確認）タスク。だめなら見つかったことを issue にして作業に戻す（`:rounds` 回まで）。実装役が「直すものはない」と答えて何も変えなかったら、その答えを添えて確認（または判定）に 1 度だけ聞き直す |
| 判定 | 確認と同時に、`judge`（判定）タスク（このコンピュータのモデルが先）に issue・変更・試験の結果を渡し、`MERGE: YES` か `MERGE: NO` で答えさせる。確認が通り、判定が YES のときだけ先へ進む。NO は、確認で見つかったことと合わせて issue にし、もう一度直す |
| リミックス（裏の案） | 作業が試験か確認に落ちたら、このコンピュータのモデル（手があいていれば。答えるための枠を 1 つ残す）に作業の写しと問題を渡す。直しの `:remix-after` 回目（既定 2）からは、このコンピュータのモデルでない別のエージェントにも渡せる。まず問題が本当かを確かめ、実装役が自分のものを直すのと同時に、写しを自分のやり方で直す。Scratch のリミックスと同じ考え方。どちらの案にも kiAI が試験を走らせ、それぞれ課題に照らして確認する。先に確認を通ったほうを残し、もう一方は止める。そのときもう一方が確認を受けている最中なら、その確認だけを待つ。落ちれば通ったほうを残し、通れば `picker`（比べる）タスクが比べて `PICK: A` か `PICK: B` で答える。直しの回数（`:rounds`）はそれぞれの案にある。残したほうを判定に回す |
| コミット | issue にちなんだブランチ（`feature/12-…`、`fix/12-…`）を既定のブランチから作り、Conventional Commits（`feat: …`、`fix: …`）で 1 つにまとめる |
| プルリクエスト | push して開く。概要・背景・目的・変更内容・テスト方法・関連Issue（issue と見つかった問題を全部閉じる）。通した確認と判定を、レビューコメントとしてプルリクエストに載せる |
| マージ | squash でマージし、ブランチを消す |
| 追いつく | 作業を始めたあとで既定のブランチにほかの作業が入っていたら、コミットやマージの前に、既定のブランチを作業のワークツリーにマージし、両方が入った状態で試験を走らせる。ぶつからずに合わさる 2 つの変更でも、互いを壊すことがあるため。ぶつからずに合わさって試験が通れば先へ進み、落ちれば直しに戻す。ぶつかりは実装役が解消する。`:resolve "local"` なら、まずこのコンピュータのモデルの `resolver`（解消）タスクがぶつかりごとに置き換える行を答え、kiAI が書き込んで試験を走らせる（だめならぶつかりを元に戻して実装役に回す）。ぶつかったマージは確認する（作業を通した確認のエージェントが、動けるなら）。判定はやり直さない。ぶつかりの解消は 3 回まで。人のチェックアウトを半端にマージしたまま残さない |

```elisp
(:auto (:merge "ai"      ; "human": プルリクエストで止め、マージは人が
        :rounds 3        ; 人に回すまでの直しの回数
        :remix "auto"    ; 裏の案を出すもの。"auto"、エージェントの名前、"off"
        :remix-after 2   ; この回から、クラウドのエージェントもリミックスする
        :resolve "implementer" ; "local" なら、ぶつかりをまずローカルモデルが解消
        :github "auto"   ; t / nil: issue は記憶に、マージは手元で squash
        :agents nil))    ; 使ってよいエージェント。nil なら動けるもの全部
```

各段の担当は、その段を始めるときに決めます。いま動けて手がいっぱいでないもの、作業なら `:roles` が指すもの、確認ならこのコンピュータのモデルでないもの（確認は何分も読んだり走らせたりするため）、判定・比較（`:resolve "local"` ならぶつかりの解消も）なら、kiAI の渡すものから 1 回で答え、トークンを使わないこのコンピュータのモデル、そしてほかに選べるなら作業したのとは別のエージェント。誰が何をなぜ選ばれたかは `kiai auto log ID` で読めます。先へ進めないとき（動けるエージェントがない、作業がきれいに合わさらない、直しの回数を使い切った、確認が判定を出さない）は、理由を書いて人を待ちます。

```sh
kiai auto "CLI に --stopwords を足す"
kiai auto list
kiai auto log a1
kiai auto stop a1
```

コミットとプルリクエストは、あなたの git の名前と `gh` のログインで作られます。GitHub では自分のプルリクエストを承認できないので、確認と判定は承認ではなくレビューコメントで載せます（レビューを断られたら、ふつうのコメントで）。

### プルリクエストのレビュー

`kiai review 番号`（Emacs では `C-c k R` か `M-x kiai-review-pull-request`）で、誰が出したプルリクエストでもエージェントがレビューし、そのプルリクエストにコメントとして載せます。エージェントはプルリクエストの先頭のコミットを自分用の worktree に取り出し、ブランチが分かれたところからの差分をレビューし、何も変えません。レビューが終わると、kiAI 自身がその worktree でプロジェクトの `:test` を走らせ、結果（通った、または落ちた・出力の末尾）をレビューの上に載せます。試験についてはレビューの言うことだけに頼りません。差分は依頼の中に、ファイル単位で 24,000 文字まで入れます。入らなかったファイルは名前を挙げ、`git diff` で読ませます。見るのは、バグ・足りない試験・安全の問題・説明に書いていない変更・説明どおりに動かないところ。そのうえで、読みやすく直しやすくする提案を 3 つまで。レビューは「レビュー: 問題なし」か「レビュー: 直したほうがよい点あり」で始まります。ローカルのモデルの答えに判定がなければ（計画だけ、など）一度だけ聞き直し、それでも出せずに終わったレビューは載せず、そのことを人に知らせます。判定より前に書いたことは載せません。担当は確認と同じ選び方で、手があいていればこのコンピュータのモデルです。

```elisp
(:review (:watch nil     ; t: 新しいものと更新されたものを、言われなくてもレビュー
          :every 10      ; 開いているプルリクエストを見に行く間隔（分）
          :agent ""))    ; レビューするエージェント。"" なら確認と同じ選び方
```

`:watch t` にすると、カーネルが `:every` 分ごとに開いているプルリクエストを見て、新しい先頭のコミットを 1 つずつレビューします。下書きと、自動運転が出したプルリクエストは除きます。人のプルリクエストに自動でコメントするので、既定は切ってあります。

```sh
kiai review 42
kiai review list
```

kiAI が GitHub に載せる文には、ホームフォルダのパスを出しません（その下のパスは `~` で書きます）。

### 自分のノート

`:brain` に自分のノートのフォルダを書くと、指定したエージェントが、プロジェクトの外で自分が知っていること（決めたこと・好み・前に試したこと）を使えます。読むのは Markdown のファイル（どの下のフォルダでも `*.md`）だけで、書き込みはしません。`.obsidian` や `.trash` のように名前が点で始まるフォルダは読みません。

```elisp
(:brain (:paths ("~/Documents/Obsidian Vault" "~/.mnemo/brain")
         :agents ("local")   ; 読めるエージェント。"all" ならすべて
         :limit 5))          ; 1 回の検索で返すノートの数
```

指定したエージェントには道具が 2 つ増えます。`brain_search` は言葉に合うノートを合う順に、合った行と一緒に返します。`brain_read` はノートを 1 つ読みます（検索が返した名前か、Obsidian のリンク `[[ノート]]` の名前で）。指定していないエージェントには渡さず、呼んでも断ります。`:agents` の既定は `("local")` で、ノートを読むのはこのコンピュータのモデルだけです。`"claude"` などの名前を足すまで、ノートはクラウドのモデルに送られません。`:builtin "local"` の自作エージェントもローカルとして扱います。

検索は索引を作らず、そのつどノートを読みます。言葉はタイトルと本文で数え、大文字と小文字は区別しません。日本語は言葉の間に空白がないので、2 文字ずつの組でも数えます（`発酵温度` で「発酵の温度」と書いたノートが見つかります）。作ったときの Mac では、5,000 個（20 MB）のノートの検索が約 0.5 秒でした。

自分で探すときは `C-c k B`（`M-x kiai-brain-search`）。合ったノートを `grep` と同じ形で並べ、RET でその行を開きます。

```sh
kiai brain "天然酵母 温度"
```

`M-x kiai-doctor`（`C-c k d`）か `kiai doctor` で、それぞれの準備ができているかを確かめられます。

設定は `~/.kiai/config.eld` か `<repo>/.kiai/config.eld` に、Emacs Lisp の plist で書きます。書いた項目だけが既定の値に重なります（後のファイルが優先）。

```elisp
(:test "python3 -m unittest -q"     ; 試験。比較・確認・レビュー・kiai auto で使う
 :max-parallel 4                     ; 同時に動かすタスクの数
 :roles (:architect "claude" :implementer "codex"
         :researcher "gemini" :reviewer "claude")
 :agents (:claude (:permissions "ask"     ; ask: 人が決める / allow: 自動で許可
                   :mode "acceptEdits")   ; ACP のセッションモード（任意）
          :myagent (:command "/path/to/agent"   ; ACP を話す任意のエージェント
                    :args ("--acp")
                    :env (:MY_TOKEN_FILE "~/.config/myagent"))))
```

## VS Code との比べ（6 件の課題）

下の Mac で、2026 年 12 月 23 日に `scripts/bench-backlog/run.py` で測りました。プロジェクトは小さな Python のプログラム（家計簿、`ledger/`：モジュール 3 つ、試験 10 個）で、人が書くような課題が 6 件あります（CSV への書き出し、区切りと円記号のある金額、月ごとのまとめ、ありえない日付、日付での絞り込み、予算。`scripts/bench-backlog/issues/`）。作業する AI はどちらも同じで、VS Code の Claude Code 拡張の `claude` のプログラム（2.1.353）、モデルは Opus です。どちらの側も 6 件を同時に進めます。

- **VS Code と Claude Code**：課題ごとにセッションを 1 つ、それぞれ専用の git worktree で。セッションが終わると、開発者が試験を走らせて落ちたものを返し（3 回まで）、まとめた 1 つのコミットとしてマージし、ぶつかったら Claude に解消を頼みます。開発者はスクリプトが演じ、すぐ動いてコードは読みません。
- **kiAI**：課題ごとに `kiai auto ISSUE --agent claude`。kiAI が変更ごとに別のエージェントに確認と判定をさせ、見つかったことを返し、マージします。人に回った実行は、開発者がもう一方と同じやり方でマージします。kiAI は、このコンピュータのモデルを使える形で 2 回、Claude と Codex だけで 1 回走らせました。そのあと裏の案（[#92]）の入った版で 3 回走らせました。このコンピュータのモデルは判定とリミックスを受け持ち、確かめるのはクラウドのエージェントが手いっぱいのときだけです（1 回目に 2 回。その後、確認はクラウドをより強く優先するようにしました）。

そのあと、どちらも見ていない 18 個の隠しの試験（`scripts/bench-backlog/hidden/`）で課題ができているかを、40 個のクラッシュの探り（`scripts/bench-backlog/probe.py`）で使う人の間違いに耐えるかを見ました。

| | VS Code と Claude Code（2 回） | kiAI、ローカルモデルあり（2 回） | kiAI、Claude と Codex だけ（1 回） | kiAI、裏の案とローカルモデルあり（3 回） |
|---|---|---|---|---|
| 開発者の操作 | 28 回、28 回 | 10 回、6 回 | 6 回 | 6 回、10 回、9 回 |
| 作業を始めたあと開発者が呼ばれた回数 | 10 回、8 回 | 2 回、0 回 | 0 回 | 0 回、2 回、1 回 |
| できた課題（隠しの試験） | 6 件中 6、6 件中 6 | 6 件中 6、6 件中 6 | 6 件中 6 | 6 件中 5、6 件中 6、6 件中 6 |
| クラッシュ（40 の探りのうち） | 11、11 | 0、10 | 10 | 15、10、10 |
| 最後の課題がマージされるまで | 6.0 分、5.3 分 | 64.2 分、62.8 分 | 14.3 分 | 14.3 分、47.3 分、32.9 分 |
| Claude のトークン | 6.7 M、6.0 M | 8.0 M、7.9 M | 9.6 M | 7.8 M、10.0 M、10.8 M |
| Codex のトークン | なし | 2.7 M、3.1 M | 3.3 M | 0.9 M、3.2 M、1.9 M |
| ローカルモデルのトークン（このコンピュータで） | なし | 3.4 M、5.9 M | なし | 0.6 M、1.7 M、0.04 M |
| エージェントのメモリ（最大） | 0.95 GB、1.2 GB | 2.4 GB、ほかにローカルモデル 10〜11 GB | 2.6 GB | 2.4 GB、ほかにローカルモデル 7.6〜8.0 GB（3 回目は測れず） |

- **操作**：VS Code は、どの回も 依頼 6・試験 12・マージ 6・ぶつかりの解消の依頼 4。kiAI は `kiai auto` 6 つ。kiAI の 1 回目は 1 件（金額）が直しを 3 回使い切って開発者に回り、開発者が試験・マージ・Claude への解消の依頼・試験をしました。ほかの 2 回は、すべて kiAI がマージしました。VS Code の開発者はすぐ動くスクリプトです。人なら 28 の操作のそれぞれに時間がかかるので、VS Code の時間は、作業をずっと見ている人の場合です。
- **クラッシュ**：`probe.py` は、元のプロジェクトと 6 件の課題だけを読み、課題への作業は読まないように言われた別のエージェントが書きました。どんな場面を試すかは最初の回のあとに渡しました（その中の大きすぎる金額は、1 回目の確認がクラッシュを見つけていたものです）。40 の場面（ない・読めない・Shift_JIS のファイル、おかしな金額や日付、値のないオプション）で、Python のトレースバックを数えます。そのうち 3 つは元のプロジェクトでもクラッシュし（家計簿のファイルがない・読めない）、それを直す課題はありません。kiAI はどの回も、確認が「4,301 桁の金額」でのクラッシュを見つけて直しました。11 と 10 の差はこの 1 つです。1 回目は Codex が「予算ファイルがない」も見つけ、直したあとのコードはどの探りでもクラッシュしませんでした。ほかの 2 回は、ない・読めない・Shift_JIS のファイルを尋ねた確認がなく、残った 10 はそれです。
- **時間**：kiAI では変更ごとに確認と判定を待ちます。確認 1 回は Codex で 29〜135 秒（中央値 63 秒）、このコンピュータのモデル（Nemotron Cascade-3 30B-A3B の 2 ビットのファイル、同時に 2 つ）で 155 秒〜40 分（中央値 7 分）でした。ローカルモデルありの 2 回とも、金額の課題で、Codex が作業を通しましたが、その間にほかの作業が main に入っていました。kiAI がそれを取り込むと、ローカルモデルが作業全体を確かめ直し、コードにない問題で落としました（どちらも試して確かめた）。この課題がマージされたのは、その 48 分後と 50 分後です。これは直しました。追いついたあとの確認は、作業を通したエージェントが、動けるならそのマージを見ます（[#83]）。3 回とも [#83] のリミックスと追いつきは入っています。1 回目はローカルモデルの返事の上限（[#81]）も [#83] の確認の直しもない版、2 回目は [#81] と、リミックスの確認に課題を渡す直しが入った版（追いついたあとの確認はなし）、Claude と Codex だけの回は [#83] がすべて入った版です。
- **裏の案の入った 3 回**：どの回も、前の回でわかったことを直してから走らせました。1 回目は、2 つの課題がほぼ同時に main に入り、最後にマージされた日付での絞り込みは、ぶつからずに main に合わさりましたが、その 39 秒前に入った `export` のコマンドを壊しました。隠しの試験で 6 件中 5、クラッシュは 15 です。いまは、base に入ったものを、ぶつかりがあってもなくても作業に取り込み、両方が入った状態で試験を走らせます（[#90]）。2 回目は、ほかのプログラムで Mac がとても忙しいとき（負荷の平均は、読んだときで 169）で、Claude のプログラムがセッションを開くのに 2 回 3 分を超え、2 つのタスクが失敗し、1 件が開発者に回りました。いまは、時間内に起動しなかったエージェントを 1 回だけ起動し直します。3 回目は、5 件が 13.1 分でマージされ、最後の日付での絞り込みが 32.9 分でした。Codex の確認が、試験の試していない場面（`-2026-01-05` と書いた日付、`--since` の繰り返し、省略した `--budget` が効かなくなった、全角数字の日付）で 4 回落とし、直しを 3 回使い切って開発者に回りました。この回も Mac は忙しく、負荷の平均は 17〜336（中央値 28）でした。
- **裏の案とローカルモデル**：3 回で、リミックスは 4 回始まりました。このコンピュータのモデルが 3 回、Codex が 1 回です。Codex の写しは 1 回残りました（Claude のプログラムが起動できなかったとき）。ローカルモデルの写しが先に確認を通ったことはありません。ローカルモデルは 20 回判定し、各回の中央値で 19〜44 秒、1 回の判定に各回の平均で 3,700〜8,300 トークンでした（Codex は 21,500〜22,700）。Codex の確認 1 回は各回の中央値で 75〜112 秒です。ぶつかりの解消を頼むと、最初の 2 回で 10 組中 2 組を解消し、1 回ごとに作業を待たせました（長いときで 2 分近く）。3 回目といまの既定では、実装役が解消します（[#91]）。
- **独立**：kiAI は、作業したのとは別のエージェントに確認させます。ただしそちらがずっと忙しいときは別です。Claude と Codex だけの回で 1 度、Codex が 5 つのタスクを抱えていたので、Claude が自分の作業を、別のセッションで確かめました。
- **メモリ**：VS Code の側は 6 つの `claude` のプログラムで、VS Code 自体（1.1 GB、下）は含みません。kiAI の側はカーネルと、それが起こしたすべてのエージェントで、kiAI Emacs（42 MB）は含みません。

自分のコンピュータで走らせるには（手元の Claude Code と Codex のログインを使います）：

```sh
cd scripts/bench-backlog
python3 run.py setup /tmp/bench
python3 run.py vscode /tmp/bench    # VS Code の Claude Code（上のとおり）
python3 run.py kiai /tmp/bench      # kiAI。BENCH_KIAI_AGENTS=claude,codex でローカルモデルなし
python3 run.py report /tmp/bench
```

[#81]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/81
[#83]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/83
[#90]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/90
[#91]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/91
[#92]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/92

## 他のエディタとの比べ

1 台の Mac（Apple M4、24 GB、macOS 27.2.1）で、2026 年 12 月 23 日に `scripts/bench-editors.swift` で測りました。

- どのエディタも同じファイル（`emacs/kiai-kernel.el`、120 KB）を 5 回開きました。その前の 1 回は数えていません。
- 開き方は Dock から開くのと同じで、毎回まっさらなホームフォルダ（設定なし、拡張は名前を書いたものだけ）で開きました。
- ほかのプログラムも動いていたので、時間は回ごとにばらつきます。

| エディタ | 最初の窓まで：中央値（範囲） | 10 秒後のメモリ：中央値（範囲） | アプリの大きさ |
|---|---|---|---|
| kiAI Emacs 0.6.0 | 307 ms（269〜316） | 42 MB（42〜43） | 184 MB |
| GNU Emacs 30.2 | 315 ms（309〜326） | 41 MB（41〜41） | 275 MB |
| Visual Studio Code 1.147.0 | 384 ms（352〜492） | 1,122 MB（954〜1,180） | 1,617 MB |
| Visual Studio Code 1.147.0 と Claude Code 2.1.353 | 364 ms（345〜389） | 1,064 MB（1,032〜1,172） | 1,617 MB と拡張の 352 MB |

- **時間**：macOS に開くよう頼んでから、最初の窓が出るまで。kiAI Emacs と GNU Emacs はほぼ同じで、どの回も Visual Studio Code より早く開きました。
- **メモリ**：エディタと、それが起こした全部のプロセスについて、アクティビティモニタの「メモリ」の欄を足したもの。
  - Visual Studio Code は、補助のプロセス（窓・GPU・拡張のホスト）を含みます。
  - kiAI が GNU Emacs に足すのは 1 MB ほどです。
  - Claude Code 拡張を入れても、開いて 10 秒後のメモリは増えませんでした。拡張が `claude` のプログラムを起こすのは、セッションを開いたときです。上の比べでは、それが 6 つで、2 回それぞれ最大 0.95 GB と 1.2 GB でした。
- **アプリの大きさ**：kiAI Emacs.app が元の Emacs.app より小さいのは、Apple シリコン用だけを残しているためです。
- **カーネル**：kiAI がつないでいるプロジェクトには、それぞれカーネルが 1 つあります。12 月 22 日の 0.5.0 では 18 MB でした。
- **`kiai` コマンド**：端末のエージェントが打つのと同じように打つと、12 月 22 日の 0.5.0 では 166 ms で答えました（10 回の中央値、129〜227 ms）。

測っていないもの：
- 使っているときの速さ
- 自分の設定や拡張を入れたエディタ
- Cursor と Zed（この Mac に入っていなかったため）

自分の Mac で測るには：

```sh
swiftc -O -o /tmp/bench-editors scripts/bench-editors.swift
/tmp/bench-editors 5
```

## 本物のエージェントで

上の Mac で、2026 年 12 月 22 日に測りました。ほかのプログラムが忙しく動いていて、負荷平均は 300 ほどでした。`kiai compare` で、Claude と Codex に同じタスクを同時に頼みました。小さな Python のプログラム（`wordfreq.py`）にコマンドラインを足し、試験も書くタスクです。

| | Claude | Codex |
|---|---|---|
| タスクを作ってから最初の出来事まで | 9 秒 | 13 秒 |
| タスクを作ってから終わるまで | 121 秒 | 102 秒 |
| トークン | 436,721 | 134,310 |
| エージェントが伝えた費用 | 0.60 ドル | 伝えない |
| 終わったあとの試験（`python3 -m unittest`） | 29 通る（うち 18 が新しい） | 19 通る（うち 8 が新しい） |
| 変更 | 2 ファイル、+241 −1 | 2 ファイル、+120 |

そのあと、ローカルモデル（Nemotron-Labs Cascade-3-30B-A3B。設定の節で測ったもの）がそれぞれの作業を確かめました（2 つ同時に）。試験を走らせ、手でもプログラムを動かして、どちらも通しました（`VERDICT: PASS`）。

| | Claude の作業の確認 | Codex の作業の確認 |
|---|---|---|
| タスクを作ってから終わるまで | 301 秒 | 287 秒 |
| ツールの呼び出し | 33 回 | 33 回 |
| 使った文脈 | 12,941 トークン | 11,836 トークン |
| 費用 | なし（このコンピュータで動く） | なし |

確認の最初の 1 分ほどはモデルの読み込みで、負荷平均は 25〜30 でした。1 回目は、読み込み中のサーバーを別のプロジェクトのカーネルが止めてしまいました（[#63](https://github.com/Rhizobium-gits/KiAI-Emacs/issues/63)）。これは直しました。

kiAI 自身にかかる時間は `scripts/bench-kernel.el` で測りました。
- エージェントには `scripts/fake-agent.py` を使います（AI は使いません）。これは自分だけで答えに 4.1 秒かかります。
- 数字は 3 回の範囲です。負荷平均は 28〜48（10 コア）でした。

| | |
|---|---|
| カーネルの起動 | 0.24〜0.25 秒 |
| Emacs からカーネルへの 1 回の呼び出し | 0.1〜0.2 ms（200 回の中央値。90% は 0.7〜1.4 ms 以内） |
| 端末からの `kiai status` | 0.23〜0.33 秒（7 回の中央値） |
| タスクを作ってから最初の出来事まで | 110〜171 ms（10 回の中央値） |
| タスクを作ってから終わるまで（エージェントの 4.1 秒を除く） | 0.23〜0.35 秒（10 回の中央値）：worktree・エージェントの起動・ACP |
| 8 つ同時に作って、全部終わるまで | 9.3〜9.7 秒 |

タスクの時間のほとんどは、エージェント自身のものです。自分のコンピュータで測るには：

```sh
emacs -Q --batch -L emacs -L emacs/lisp -l scripts/bench-kernel.el
```
Gemini はまだ測っていません。この Mac で CLI にログインしていなかったためです。

## CLI（Emacs の外から）

```
kiai edit FILE / edit -t FILE
kiai doctor                       git・エディタ・各エージェントの準備ができているか
kiai up / stop / status
kiai plan "ストップワードの除外を CLI に足す"
kiai task "README を英訳" --agent gemini --role researcher
kiai compare "wordfreq を 2 倍速く" --agents claude,codex --test "python3 -m unittest"
kiai log ID / diff ID / send ID "続き" / adopt ID
kiai wait ID --until done         成功するまで待つ（0: 成功 1: 失敗か中止 2: 時間切れ）
kiai mem search "タイブレーク" / mem brief
kiai claims / claim "内容" --who 名前 / release ID
kiai auto "目標" [--agent A] [--merge ai|human] [--rounds N]
kiai auto list / auto log ID / auto stop ID
kiai review 番号 [--agent A] / review list
kiai brain "言葉" [--limit N]     自分のノートを探す（読むだけ）
kiai watch
```

`kiai help` で全部の一覧が出ます。

キーとコマンドは、印刷できる 2 ページの一覧にもまとめてあります（[docs/kiai-emacs-commands-ja.pdf](docs/kiai-emacs-commands-ja.pdf)、英語版は [docs/kiai-emacs-commands.pdf](docs/kiai-emacs-commands.pdf)）。この一覧と `docs/` のウェブページは、`site/build.el` が Emacs Lisp・README・`etc/NEWS` から書きます。コマンドを変えたら `site/build.sh` を走らせてください。

## エージェントが使える道具（MCP `kiai`）

`project_brief` `memory_search` `memory_get` `memory_add` `memory_update` `task_list` `task_get` `task_create` `claim` `release` `extension_list` `extension_write` `notify_human`。`:brain` で指定したエージェントには `brain_search` `brain_read` も。

## 構成

| 場所 | 中身 |
|---|---|
| `emacs/early-init.el` `emacs/init.el` | kiAI Emacs の起動（`emacs --init-directory=emacs/` で動く） |
| `emacs/kiai.el` | エージェントの画面（ボード・タスク・比較・記憶・依頼の作成・拡張の受け入れ）。単独のパッケージとしても使える |
| `emacs/kiai-flow.el` | サイドバー・次に見るもの・聞く窓 |
| `emacs/kiai-base.el` | 共通の部品（ソケットの場所・JSON・カーネルの起動） |
| `emacs/kiai-i18n.el`, `emacs/i18n/` | `kiai-t` と言語ごとの訳（英語が既定） |
| `emacs/kiai-local.el` | ローカルエージェント（llama.cpp のサーバー・エージェントの手順・ツール） |
| `emacs/kiai-team.el` | 宣言と、終わった仕事の確認 |
| `emacs/kiai-autopilot.el` | 自動運転（目標からマージまで） |
| `emacs/kiai-review.el` | プルリクエストのレビュー（頼まれたとき、または来たとき） |
| `emacs/kiai-kernel.el` | カーネル（タスク・計画・比較・許可・ACP・Codex・記憶・git） |
| `emacs/kiai-mcp.el` | エージェント向け MCP サーバー |
| `emacs/kiai-cli.el` `bin/kiai` | `kiai` コマンド |
| `emacs/lisp/` | `C-c k` とメニュー（`kiai-editor.el`）、点検（`kiai-doctor.el`） |
| `emacs/test/` | ERT |
| `macos/` | kiAI Emacs.app の起動プログラム（`launcher.c`）と About の文面 |
| `scripts/make-app.sh` | kiAI Emacs.app を作る |
| `scripts/fake-agent.py` | AI を使わずに ACP を話す、試験用のエージェント |
| `scripts/fake-llama.py` | モデルを使わない、試験用の llama-server の代わり |
| `scripts/fake-gh.py` | 試験用の GitHub CLI の代わり |

試験:

```
cd emacs
emacs -Q --batch -L . -l test/kiai-kernel-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-editor-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-flow-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-i18n-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-local-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-team-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-autopilot-tests.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -L . -L lisp -l test/kiai-review-tests.el -f ert-run-tests-batch-and-exit
KIAI_TEST_WS=<repo> emacs -Q --batch -L . -L lisp -l test/kiai-tests.el -f ert-run-tests-batch-and-exit
```

`kiai-kernel-tests.el` の最後の試験は、本物のカーネルを一時的なリポジトリで立ち上げ、`scripts/fake-agent.py` を相手にタスクと許可の流れを通します（AI は使いません）。

## 0.3 からの移行

| 項目 | 0.4 |
|---|---|
| 設定 | `config.toml` は読まない。同じ場所の `config.eld` に書き直す（`kiai doctor` が知らせる） |
| カーネル | Rust から Emacs Lisp へ。タスク・会話・worktree・記憶はそのまま引き継ぐ |
| 見た目 | kiAI のテーマ・書体・起動画面・アイコンはなくした。GNU Emacs のまま |
| キー | Command キーの組み合わせは `(kiai-setup-keys)` と書いたときだけ |

## ライセンス

kiAI Emacs は GNU Emacs と同じくフリーソフトウェアです。Free Software Foundation が公表した GNU 一般公衆利用許諾書（GPL）の第 3 版、または（お好みで）それ以降の版の条件のもとで、再配布や改変ができます。全文は [COPYING](COPYING) にあります。

Copyright (C) 2026 Auralune

kiAI Emacs.app には GNU Emacs（GPL 3.0 以降）がそのまま入っています。kiAI Emacs.app を人に渡すことは GNU Emacs を配布することになるので、GPL に従ってソースコードを入手できるようにする必要があります。kiAI Emacs.app の About には、GNU Emacs と emacsformacosx.com の出どころを書いています。

`docs/` のサイトは、書体 Fira Sans と Fira Mono（Copyright (c) 2012-2015, The Mozilla Foundation and Telefonica S.A.）を SIL Open Font License 1.1 のもとで使っています。全文は [site/fonts/OFL.txt](site/fonts/OFL.txt) にあります。

## まだないもの

- Apple の公証（Developer ID の署名）。いまは macOS が開くのを止めることがある
- GNU/Linux と MS-Windows は、GitHub Actions で試験（代わりのエージェント）を走らせただけで、本物のエージェントでは使っていない。アプリもなく、`kiai edit` で起動する
- 再起動をまたいだ会話の再開（いまは前回の最終報告を添えて、新しいセッションを開く）
- MELPA への登録
- Gemini そのものでの試験（Claude と Codex は macOS で 1 つずつ本物で使いました。[本物のエージェントで](#本物のエージェントで)を参照。試験は代わりのエージェントで走らせています）
- ローカルのモデルのレビューは、無い問題を挙げることがあります。指摘は確かめてから直してください
