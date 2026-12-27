# kiAI for Visual Studio Code

Visual Studio Code から [kiAI](https://github.com/Rhizobium-gits/KiAI-Emacs) を使うための拡張機能です。
kiAI は 1 つの git リポジトリの上で複数の AI エージェント（Claude Code、Codex、このコンピュータのモデル）を動かします。
issue を渡すと、それぞれを git の作業ツリーで実装し、テストを走らせ、別のエージェントに確認させて、マージします。

この拡張機能は `kiai` コマンドの画面です。kiAI そのものは入っていないので、kiAI Emacs を入れておく必要があります。

[English](README.md)

## できること

- アクティビティバーの **kiAI** に 4 つのビュー：
  - **自動運転**：実行ごとの状態・段階・回数・issue。実行の下に、ログの行が時刻つきで並びます。
  - **タスク**：すべてのタスクと、その状態・エージェント・役割。
  - **Issue**：`kiai auto` が見るとおりの未解決の issue（`issue.list`）。プロジェクトが GitHub を使うときは GitHub の issue、
    そうでなければプロジェクトメモリの issue です。自動運転が引き受けない issue には印が付き、カーソルを合わせると理由が出ます。
  - **エージェント**：エージェントごとに、使えるか、あと何が要るか。
- 仕事を渡す・追う・止めるためのコマンド（下の一覧）。
- ステータスバーに、実行中のタスクと実行の数、あなたを待っているものの数。
- エージェントが許可を求めたときの通知。エージェントが出した選択肢がボタンになります。
- ログ・差分・統計・日誌は読み取り専用の文書として開きます。タスクや実行のログは、動いている間は読み直されます。
- 英語と日本語。

フォルダーを開いただけでは kiAI に何も尋ねません。リポジトリのカーネルが始まるのは、kiAI のビューを開いたとき、
または kiAI のコマンドを実行したときです（`kiai` コマンドと同じです）。

## 必要なもの

- Visual Studio Code 1.90 以降。
- `kiai issue` のある `kiai` コマンドを持つ kiAI Emacs（0.7）。古いものでは、ビューに kiAI の更新が必要と表示します。
  macOS では、`kiai` が `PATH` に無いとき `/Applications/kiAI Emacs.app` の中のものを使います。
- git リポジトリであるフォルダー。

## 入れ方

Marketplace にはありません。パッケージを作って入れます。

```sh
cd vscode
npm ci
npx @vscode/vsce package
code --install-extension kiai-0.6.0.vsix
```

## 設定

| 設定 | 既定 | 意味 |
| --- | --- | --- |
| `kiai.path` | `kiai` | `kiai` プログラム。名前だけのときは `PATH` から、macOS では kiAI Emacs.app の中からも探します。 |
| `kiai.pollInterval` | `3` | kiAI のビューが見えていて `kiai watch --json` が使えないときに、状態を読み直す間隔（秒）。 |

## コマンド

| コマンド | 実行するもの |
| --- | --- |
| kiAI: 未解決の issue をすべて引き受ける | `auto.issues` |
| kiAI: 目標を引き受ける… | `auto.start` |
| kiAI: この issue を引き受ける | その issue だけの `auto.issues` |
| kiAI: 実行を止める | `auto.stop` |
| kiAI: 新しいタスク… | エージェントを選び、頼むことを入力して `task.create` |
| kiAI: タスクに追加で送る… | `task.send` |
| kiAI: タスクを中止 | `task.cancel` |
| kiAI: タスクを削除 | `task.delete` |
| kiAI: ログを表示 | タスクの記録、または実行のログ |
| kiAI: 差分を表示 | タスクの成果の差分 |
| kiAI: タスクの成果を取り込む | `task.adopt` |
| kiAI: 新しい issue… | `issue.add`。自動運転が読む場所（GitHub またはプロジェクトメモリ）に kiAI が登録します |
| kiAI: 教訓を教える… | `lesson.add` |
| kiAI: 教訓を表示 | `lesson.list` |
| kiAI: 統計を表示 | `kiai stats` |
| kiAI: 日誌を書く | `kiai journal` |
| kiAI: エージェントシェルを開く | `kiai sh` を動かすターミナル |
| kiAI: ボードをターミナルで開く | `kiai board` を動かすターミナル。この `kiai` に `board` が無いときは `kiai edit -t` |
| kiAI: 診断 | `kiai doctor` |
| kiAI: 許可の求めに答える… | `permission.respond` |
| kiAI: 更新 | 状態を読み直します |
| kiAI: カーネルを止める | `kiai stop` |

`kiai` のエラーは、エラーメッセージとして表示されます。

## kiAI の追い方

読むことも行うことも、ワークスペースのフォルダーで `kiai call METHOD JSON` を実行して行います。
変化は `kiai watch --json` で受け取り、イベントのあとに状態を読み直します。その `kiai` がイベントを文章で出すときは、
kiAI のビューが見えている間、`kiai.pollInterval` 秒ごとに状態を読みます。
watch が終わったときはカーネルが止まっています。ビューにそう表示し、更新するまで何も尋ねません。

node で `kiai` コマンドを相手に試験してあり、Visual Studio Code の中ではまだ試していません。

ワークスペースのフォルダーが複数あるときは、最初のものを使います。

## 開発

```sh
npm ci
npm run compile
npm test            # node --test。Visual Studio Code は要りません
npm run test:vscode # ダウンロードした Visual Studio Code の中で動きます。ウィンドウが開きます
```

## ライセンス

kiAI Emacs と同じ GPL-3.0-or-later です。
