<div align="center">

# kiAI Emacs

**GNU Emacs, unchanged, for working with AI agents.**

[What is new](#what-is-new) • [Cheatsheet](#cheatsheet) • [Install](#install) • [Getting started](#getting-started) • [Configuration](#configuration) • [日本語](README.ja.md)

![Version 0.6.0](https://img.shields.io/badge/version-0.6.0-58839b.svg?style=flat-square)
[![License GPL 3](https://img.shields.io/badge/license-GPL_3-blue.svg?style=flat-square)](COPYING)
![GNU Emacs 30](https://img.shields.io/badge/GNU_Emacs-30-blueviolet.svg?style=flat-square&logo=GNU%20Emacs&logoColor=white)
![Written in Emacs Lisp](https://img.shields.io/badge/written_in-Emacs_Lisp-7f5ab6.svg?style=flat-square)
![macOS](https://img.shields.io/badge/app-macOS-lightgrey.svg?style=flat-square&logo=apple&logoColor=white)

![kiAI Emacs: the board of a project, and Claude and Codex compared on the same task](docs/screenshot.png)

</div>

---

### Table of Contents
- [Introduction](#introduction)
- [What is new](#what-is-new)
- [Cheatsheet](#cheatsheet)
- [Features](#features)
- [Prerequisites](#prerequisites)
- [Install](#install)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [How it works](#how-it-works)
- [Compared with other editors](#compared-with-other-editors)
- [With real agents](#with-real-agents)
- [Command line](#command-line)
- [Upgrading from 0.3](#upgrading-from-03)
- [Known issues](#known-issues)
- [Roadmap](#roadmap)
- [License](#license)


# Introduction

kiAI Emacs is a distribution of [GNU Emacs] for a human and several AI coding
agents working on the same project: [Claude], [Codex], [Gemini], or any agent
that speaks the [Agent Client Protocol][ACP]. Each task gets its own git
worktree and branch. Decisions, open issues and results are kept as project
memory, in Markdown files inside the repository, so the next agent (and you)
can pick up where the last one stopped.

The name comes from *kiai* (気合い), Japanese for fighting spirit: with enough
kiai, anything can be built.

Its design is guided by these rules:

+ **Emacs, unchanged.** It starts, looks and behaves exactly like GNU Emacs:
  the same splash screen, theme, fonts, toolbar and keys. kiAI adds one prefix
  key (`C-c k`), one menu (Tools → kiAI) and a status mark in the mode line
  while agents are connected. Nothing else.
+ **Emacs Lisp all the way down.** The kernel that runs the agents, the `kiai`
  command and the MCP server for the agents are Emacs Lisp, run by Emacs in
  batch mode. The only other code is a small C launcher for the macOS app.
+ **Buffers, not panels.** Tasks, plans, comparisons and memory are ordinary
  buffers with their own major modes. Every action is an `M-x` command you can
  rebind.
+ **You decide.** Claude, Gemini and the local model ask before they act,
  unless you allow them; Codex works without asking, inside its sandbox. An
  extension an agent proposes is a file you read, and load yourself with
  `C-c C-c`.
+ **Any agent.** Agents connect over ACP. Adding one that speaks it is a few
  lines of settings.

> [!NOTE]
> The interface is in English by default, and also in Japanese, Chinese,
> Korean, Spanish, French and German (see [Language](#language)).


# What is new
kiAI does not add a chat window to Emacs. It gives each project a kernel
that runs a team of AI agents, keeps their work apart and checks it, and it
leaves the editor as GNU Emacs.

+ **A team, in the background.** One kernel per project runs several agents
  at once (Claude, Codex, Gemini, a model on your computer), each on a task of
  its own. The kernel is a separate Emacs in batch mode: close the editor and
  the agents keep working; open it again, or a terminal, and their work is
  there.
+ **With a model on your computer, a second AI checks each change.** When an
  implementing task of another agent ends with changes, the model on your
  computer (a GGUF file run by llama.cpp) checks it in a task of its own while
  the others go on: it runs your tests, reads the diff and puts PASS or FAIL
  on the task. It spends no cloud tokens, so each change can be checked. With
  `:review (:watch t)`, kiAI also looks at GitHub every 10 minutes and reviews
  new pull requests.
+ **Git keeps the work apart.** Each task has its own git worktree and branch
  (`kiai/<id>-…`), so agents edit separate copies, not each other's files or
  yours. Each turn that changes files is a commit, so each step can be read
  and undone, and the work you keep comes into your branch as one squashed
  commit.
+ **From a goal to a merged pull request.** On GitHub, `kiai auto "GOAL"`
  opens an issue, has an agent do the work and another (when there is one)
  check it; what a check finds goes back as an issue, for up to `:rounds`
  fixes. Then it makes one Conventional Commit and a pull request, posts the
  check that passed it and the judge's verdict on it as reviews, and
  squash-merges it when the judge agrees, or leaves the merge to you. kiAI
  picks the agent for the work, each check and the judge among those that can
  run, by the role it fits and how busy it is, and it takes the path of your
  home folder out of the text it writes on GitHub. Without GitHub, issues go
  to the memory and the merge is a squash in your checkout.
+ **Memory in the repository.** Decisions with their reasons, issues,
  experiments and research are Markdown files in `.kiai/memory/`, which you
  commit with the code. Every agent starts from a brief of them, and agents
  record what they find. Claims (`.kiai/claims.md`) tell agents and you what
  is taken, so the same work is not started twice by mistake.
+ **Your notes, for the model on your computer.** With `:brain`, kiAI gives
  the tools that search and read your own notes only to the agents you name;
  by default, only to the model on your computer. It does not stop an agent
  that opens the files by other means.
+ **Light.** kiAI 0.5.0 added about 3 MB of memory to GNU Emacs, and a
  project's kernel takes 18 MB. kiAI's own share of a task is 0.23–0.35 s; the
  rest is the agent's. Eight tasks of a pretend agent that answers in 4.1 s,
  started at once and run four at a time (the default), were all done in
  9.3–9.7 s (see [Compared with other editors](#compared-with-other-editors)
  and [With real agents](#with-real-agents)).
+ **Emacs Lisp all the way down.** The kernel, the `kiai` command and the
  tools the agents call are Emacs Lisp. Tasks, plans and memory are buffers,
  and the everyday actions are `M-x` commands: you change kiAI as you change
  the rest of Emacs.

kiAI does not watch your own typing. Agents work only on tasks: the ones you
give, the ones the autopilot, checks and reviews start, and follow-ups that
other agents add. Each task starts in its own worktree. Claude, Gemini and the
local model ask before they act unless you allow them; Codex works without
asking, inside its sandbox. Gemini is supported but has not yet been run with
a real login (see [Known issues](#known-issues)).

# Cheatsheet
Two pages to print: the keys and commands, with pictures of how kiAI works.
[PDF](docs/kiai-emacs-cheatsheet.pdf) • [In Japanese](docs/kiai-emacs-cheatsheet-ja.pdf) •
[Every command](docs/kiai-emacs-commands.pdf)

[![The kiAI Emacs cheatsheet, page 1](docs/kiai-emacs-cheatsheet-1.png)](docs/kiai-emacs-cheatsheet.pdf)
[![The kiAI Emacs cheatsheet, page 2](docs/kiai-emacs-cheatsheet-2.png)](docs/kiai-emacs-cheatsheet.pdf)


# Features
- **Tasks.** Give one job to one agent. It works in its own worktree on a
  branch `kiai/<id>-…`, every turn is committed (without the new files tests
  and builds leave, such as `__pycache__/` or `node_modules/`; set them with
  `:artifacts`), and the result is adopted into your branch as one squashed
  commit.
- **Plans.** Turn a goal into *design → implement → review* tasks, run in order;
  each task gets the previous branch and final report. Or let a lead agent
  split the work.
- **Comparisons.** Send the same prompt to several agents, run your test
  command in each worktree, and read the results side by side: tests, time,
  diff, tokens and final report. The outcome is recorded as an experiment.
- **Project memory.** Decisions (with rationale), issues, experiments, research
  and notes, one Markdown file each under `.kiai/memory/`. You commit them
  with the code; agents search and record them as they work.
- **What needs you.** A sidebar of every project and task with its state, a
  key that jumps to the next thing that needs you, and system notifications
  when an agent asks for permission or finishes (after [herdr] and [Ghostty]).
- **A quick question.** A window drops down with a question about where you
  are (file, line, region, errors), then shows the agent's answer.
- **Extensions in Emacs Lisp.** `.kiai/ext/*.el` in a project, with hooks for
  tasks, memory and comparisons. Agents can propose new ones.
- **A command line.** The same operations from a shell, and `kiai wait` for
  scripts.
- **A model on your computer.** The `local` agent runs a GGUF model through
  llama.cpp, with no network: same tasks, worktrees, permissions and memory as
  the other agents.
- **Checks without cloud tokens.** When an agent's task ends with changes, the
  local model is asked, in a task of its own, to run the tests and read the
  diff, and it leaves its verdict on the task.
- **Claims.** Agents, people and AIs outside kiAI say what they are doing in
  `.kiai/claims.md`, so the same work is not started twice by mistake.
- **Autopilot.** `kiai auto "GOAL"` takes a goal to a merged pull request:
  issue, work, checks and fixes, one Conventional Commit, a pull request, and
  a squash merge if a judge agrees. Each step goes to the agent that is free
  and fits it.
- **Reviews of pull requests.** `kiai review N` has an agent review any pull
  request and post the review on it; the autopilot posts its checks and its
  judge there too. Optionally, new pull requests are reviewed as they come.
- **Your notes.** With `:brain`, agents can search and read your own notes (an
  Obsidian vault, or any folder of Markdown), read only. By default only the
  model on your computer may, so the notes do not leave it.


# Prerequisites
+ macOS, GNU/Linux or MS-Windows. kiAI is used day to day on macOS; on
  GNU/Linux and MS-Windows its tests pass in GitHub Actions, with stand-ins
  for the agents (see [Known issues](#known-issues)).
+ GNU Emacs 30 (tested with 30.1 and 30.2):
  + macOS: from [emacsformacosx.com], in `/Applications/Emacs.app`
  + GNU/Linux: your distribution's, if it is 30, or one you build
  + MS-Windows: from [ftp.gnu.org/gnu/emacs/windows](https://ftp.gnu.org/gnu/emacs/windows/), with `emacs`
    on your `PATH`
+ Git
+ curl, for the local model (MS-Windows 10 and later have it)
+ At least one agent:
  + **Claude:** Node.js, and the ACP adapter installed with
    `npm install --prefix ~/.kiai/adapters @agentclientprotocol/claude-agent-acp`.
    It uses your Claude Code login.
  + **Codex:** the Codex CLI, logged in (the one bundled with ChatGPT.app, or
    `npm i -g @openai/codex`).
  + **Gemini:** the Gemini CLI; run `gemini` once in a terminal to log in.
  + **Local:** llama.cpp (`brew install llama.cpp`; `winget install llama.cpp` on MS-Windows; a release or your package manager on GNU/Linux) and a GGUF model in
    `~/.kiai/models/` (see [Local model](#local-model)).


# Install
### macOS
```sh
git clone https://github.com/Rhizobium-gits/KiAI-Emacs ~/kiai-emacs
cd ~/kiai-emacs
scripts/make-app.sh --install
```

This builds `kiAI Emacs.app` from your `/Applications/Emacs.app` and puts it in
`/Applications` (or `~/Applications` if `/Applications` is not writable). Emacs
itself is not modified, and keeps its icon.

The app is signed for this Mac only and is not notarized. If macOS will not
open it, choose *Open Anyway* in System Settings → Privacy & Security.

To use the `kiai` command from a terminal, link it into a directory on your
`PATH`:

```sh
ln -s "/Applications/kiAI Emacs.app/Contents/MacOS/bin/kiai" /opt/homebrew/bin/kiai
kiai doctor      # checks git, the editor and each agent
```

`scripts/make-app.sh --dev` builds an app that reads the Emacs Lisp from your
checkout instead of a copy, so edits show on the next start.

### GNU/Linux
```sh
git clone https://github.com/Rhizobium-gits/KiAI-Emacs ~/kiai-emacs
ln -s ~/kiai-emacs/bin/kiai ~/.local/bin/kiai   # or another directory on PATH
kiai doctor
kiai edit FILE       # kiAI Emacs in a window of its own
kiai edit -t FILE    # in this terminal
```

There is no app: `kiai edit` starts your Emacs with
`--init-directory ~/kiai-emacs/emacs`.

### MS-Windows
In PowerShell:
```powershell
git clone https://github.com/Rhizobium-gits/KiAI-Emacs $HOME\kiai-emacs
$env:Path += ";$HOME\kiai-emacs\bin"   # add it in the system settings to keep it
kiai doctor
kiai edit FILE
```

`bin\kiai.cmd` runs the `emacs` on your `PATH`, or the one `KIAI_EMACS`
names. As on GNU/Linux, `kiai edit` starts it with kiAI's init directory.

### What differs between systems
- **Reaching a kernel.** On macOS and GNU/Linux, a kernel listens on a
  Unix-domain socket under `~/.kiai/run/`. Emacs on MS-Windows has none, so
  there a kernel listens on a port of 127.0.0.1 that the system picks, and
  writes the port and a secret into that file, which only you can read. A
  connection that does not give the secret first is closed. `KIAI_TCP=1` does
  the same on the other systems.
- **Commands** (`:test`, and those of checks and reviews) run in a login
  shell: zsh on macOS, bash on GNU/Linux. On MS-Windows, in
  `shell-file-name` (cmd).
- **Notifications** go to the Notification Center on macOS, to D-Bus on
  GNU/Linux, and to a balloon in the notification area on MS-Windows.
- **Text.** On MS-Windows, kiAI reads and writes UTF-8 rather than the
  system's code page, and keeps the line ends a file has.

### Try it without installing
```sh
emacs --init-directory ~/kiai-emacs/emacs
```

### Only the agents, in your own Emacs
```elisp
;; ~/.emacs
(add-to-list 'load-path "~/kiai-emacs/emacs")
(autoload 'kiai "kiai" nil t)
(autoload 'kiai-command-map "kiai" nil t 'keymap)
(keymap-global-set "C-c k" 'kiai-command-map)
```


# Getting started
Open the app (or `kiai edit FILE`, or `kiai edit -t FILE` to stay in the
terminal). It opens on the GNU Emacs splash screen.

Opening a file in a project with a `.kiai` folder connects to its kernel in the
background. Everything else starts from `C-c k`:

| Key | Command | |
|---|---|---|
| `C-c k k` | `kiai` | The board of the current git repository |
| `C-c k t` | `kiai-new-task` | Give a task to an agent |
| `C-c k a` | `kiai-ask` | A task about the region (or the current file) |
| `C-c k p` | `kiai-plan` | Split a goal into design → implement → review |
| `C-c k c` | `kiai-compare` | The same prompt to several agents |
| `C-c k A` | `kiai-autopilot` | A goal to a merged pull request, without you |
| `C-c k R` | `kiai-review-pull-request` | Review a pull request and comment on it |
| `C-c k B` | `kiai-brain-search` | Search your own notes |
| `C-c k b` | `kiai-sidebar-toggle` | Every project and task, most urgent first |
| `C-c k j` | `kiai-next-attention` | Go to what needs you next (repeat with `j`) |
| `C-c k i` | `kiai-quick` | Ask about where you are |
| `C-c k y` | `kiai-answer` | Answer an agent's request for permission |
| `C-c k m` | `kiai-memory` | Project memory (`/` searches, `r` records) |
| `C-c k d` | `kiai-doctor` | Check the setup |
| `C-c k C-h` | | All the keys under `C-c k` |

In the board and task buffers, single keys act on the task at point: `RET`
open, `s` send more, `k` stop, `a` adopt, `=` diff, `y` answer. `C-h m` lists
them.

The same marks are used in the sidebar, the board and the mode line:

| Mark | State |
|---|---|
| `●` | waits for you (a request for permission) |
| `◐` | working |
| `◌` | queued |
| `◉` | done, not seen yet |
| `✕` | failed, not seen yet |
| `○` | nothing to do |


# Configuration
kiAI Emacs keeps away from your usual Emacs setup:

| | kiAI Emacs | GNU Emacs |
|---|---|---|
| Init file | `~/.kiai/init.el` (`C-c k ,` opens it) | `~/.emacs`, `~/.emacs.d/init.el` |
| `M-x customize` saves to | `~/.kiai/custom.el` | the init file |
| History, auto-saves, packages | `~/.kiai/emacs/` | `~/.emacs.d/` |

`~/.kiai/init.el` is written on the first start, with every example commented
out. It is ordinary Emacs Lisp:

```elisp
(setq kiai-auto-connect nil)      ; connect only when you open the board
(setq kiai-notify t)              ; notify even while Emacs is in front
(setq kiai-sidebar-side 'right)
(kiai-setup-keys)                 ; also bind Command-key chords (s-j, s-b, s-i)
```

### Language
kiAI speaks English unless you choose another language. Its buffers, messages
and menu come in English, Japanese, Simplified Chinese, Korean, Spanish,
French and German:

```elisp
(setopt kiai-language 'ja)        ; en ja zh ko es fr de, or auto
```

`auto` follows the language environment of Emacs (`M-x
set-language-environment`). `M-x customize-option RET kiai-language` changes
it at once. A project can set `:language` in its `.kiai/config.eld` for the
notes its kernel writes. What kiAI sends to the agents stays in English; the
field names of the compose buffers (`Title:`, `Agent:`, `After:` ...) do too.

The messages live in `emacs/i18n/kiai-i18n-LANG.el`: each English text and its
translation, nothing else. A missing text is shown in English, and
`kiai-i18n-tests.el` checks that every catalog has every text with the same
`%s` specs.

### Agents and roles
Agents, roles and the test command go in `~/.kiai/config.eld`, or in
`.kiai/config.eld` in a repository, as a plist. What you write is merged over
the defaults, key by key:

```elisp
(:test "python3 -m unittest -q"     ; the tests: comparisons, checks, reviews, kiai auto
 :max-parallel 4                     ; tasks running at once
 :roles (:architect "claude" :implementer "codex"
         :researcher "gemini" :reviewer "claude")
 :agents (:claude (:permissions "ask"        ; ask: you decide / allow: always
                   :mode "acceptEdits")      ; ACP session mode (optional)
          :myagent (:command "/path/to/agent"  ; any agent that speaks ACP
                    :args ("--acp"))))
```

### Local model
The `local` agent works offline. kiAI runs the agent loop itself, against a
llama.cpp server on your computer: it streams the model's answer into the task
buffer and carries out its tool calls (read, list, search, write, edit, run,
and kiAI's memory and task tools) in the task's worktree. Edits need no
permission, as they stay on the task's branch; commands ask, unless the
agent's `:permissions` is `"allow"`, except the project's `:test` command and
git commands that only read (`diff`, `log`, `show`, `status`).

The server is shared by every project. kiAI starts it the first time a local
task needs it and stops it after 15 minutes without use; `M-x
kiai-local-stop` stops it at once. Give a role to it, or pick it in a task's
`Agent:` field:

```elisp
(:roles (:implementer "local")
 :local (:model "~/.kiai/models/NAME.gguf"   ; default: the first .gguf there
         :ctx 65536 :slots 2                 ; context per task, tasks at once
         :thinking nil                       ; t: let the model reason first
         :steps 60 :check-steps 30           ; steps of a turn, of a check or judgment
         :max-tokens 8192                    ; tokens of one reply, at most
         :start-wait 15                      ; minutes to wait while it loads the model
         :idle 15))                          ; minutes before the server stops
```

A reply stops at `:max-tokens`. A model that runs on to it, going over the
same ground again, is asked once to give its answer in a few lines, with no
more tools; when that reply is cut off too, the turn ends.

A big model on a busy computer can take minutes to load. kiAI waits as
long as the server runs, up to `:start-wait`, and says if the computer is
busy. If the server stops while it starts and nothing else answers on its
port, the task fails within seconds, with the end of the server's log; a
server that answers is still loading, perhaps one you started, and kiAI
waits for it. One server serves every project: while a project's kernel
waits on it, the kernels of other projects do not stop it as idle, and if
one stops it anyway, the task fails within half a minute. A check whose
model cannot run still runs
the project's tests (`:test`): failing tests fail the check, passing
tests give no verdict, since no one read the code.

When a task's conversation fills three quarters of `:ctx`, the model is
asked for its answer with no tools, as when its steps run out. If the
server still says the request does not fit, kiAI removes the older tool
results (the model keeps its own messages) and asks once more. A new turn
in a full conversation starts without the tool results of the turns
before.

Measured on an Apple M4 with 24 GB of memory, with
[Nemotron-Labs Cascade-3-30B-A3B](https://huggingface.co/nvidia/Nemotron-Labs-Cascade-3-30B-A3B)
quantized to 13.8 GB (the LayerFit Q2_0_M file from
`netprojects/Nemotron-Labs-Cascade-3-30B-A3B-GGUF`), llama.cpp 1.2.0:

| | |
|---|---|
| Loading the model | 27 s |
| Reading a new prompt | 349 tokens/s (4,355 tokens in 12.5 s) |
| Writing | 33 tokens/s |
| The same prompt again | 4 tokens read, the rest from the cache |
| Valid tool calls | 5 of 5, a median of 1.3 s each |
| A real task (find a bug, fix it, run the tests) | 98 s from a cold start (10 steps); 52 s with the model loaded (12 steps) |

Reading a long new prompt is the slow part, so the local agent keeps its
instructions short and reuses the server's cache from step to step. A model
this size needs most of a 24 GB Mac's memory.

In one of the three runs of that task the model searched the empty project
memory over and over until it ran out of steps. kiAI now says when the memory
is empty, warns a model that calls one tool with the same result three times,
and takes the tool away after five.

### Checks and claims
When a task of Claude, Codex or Gemini ends with changes, kiAI starts a check
of it: a `verifier` task for the local agent, on top of the task's branch. The
verifier runs the project's `:test` command and reads the diff (neither asks:
you wrote the one, and git commands that only read are safe), judges only the
code and the tests, and changes nothing: it cannot write files or record
anything, and any other command is refused at once, so a check never waits for
you. When its steps (`:check-steps`, 30) run out, it is asked for its verdict
with no tools. Its verdict shows in the task's `Check:` field; when it found
problems, kiAI records them as one `issue` in the memory and tells you. Checking on your computer spends no cloud
tokens; who fixes what it found is up to you.

```elisp
(:test "make check"
 :verify "auto")   ; auto: the local agent, when it can run; an agent's name; or "off"
```

Only `implementer` and `general` tasks are checked, once for each state of
their work: a later turn that changes it is checked again.

Measured with the model and Mac of the table above, on the same bug-fixing
task: the local agent fixed the bug in each of 5 runs (50 to 127 s). The
first four checks of that work showed what the rules above now handle: two
waited for permission (to read the diff, and to run the tests on one file)
and two recorded notes until they ran out of steps. The fifth, with those
rules, read the diff, ran the tests and passed the work with the right
reasons in 102 s (11 steps). That is one run, not yet a rate.

A claim says who is doing what. Every queued or running task is a claim of its
agent. Agents add more with the `claim` tool, and people and AIs outside kiAI
with `kiai claim`. Claims are listed at the top of `project_brief`, in each
task's first prompt, on the board, and in `.kiai/claims.md` (kept out of git)
for anyone who reads the project's files. A claim made by a task ends with it.

```sh
kiai claim "update the README" --who claude-code
kiai claims
kiai release c3
```

For Claude Code, Codex or another AI that works in the same repository
outside kiAI, a line in the project's `AGENTS.md` or `CLAUDE.md` is enough:
*Before you start, read `.kiai/claims.md` and leave claimed work alone; claim
what you take on with `kiai claim "WHAT" --who NAME`.*

### Autopilot
`kiai auto "GOAL"` (in Emacs `C-c k A`, or `M-x kiai-autopilot`) takes one
goal to a merged pull request without you:

| Step | What happens |
|---|---|
| Issue | An issue for the goal: on GitHub when `origin` is there and `gh` is logged in, otherwise in the project memory |
| Work | An `implementer` task, by the agent `:roles` names or the least busy one that can run |
| Check | A `verifier` task by another agent, the model on this computer first. When it fails, what it found becomes an issue and the work goes back for a fix, up to `:rounds` times. When the implementer answers that nothing needs to change and changes nothing, the check (or the judge) is asked once more, with that answer |
| Remix | When the checks keep finding problems (from round `:remix-after`, 2), another agent that is not a model on this computer (Codex, when Claude did the work) gets a copy of the work and the problems, and fixes its copy while the implementer fixes its own, as in a Scratch remix. Both are checked, each against the issue. An attempt that answers the problems without changing anything is checked again with its answer, once in a run. The one that passes is kept; when both pass, a `picker` task compares them and answers `PICK: A` or `PICK: B`; when neither passes, each gets its own problems back, while rounds are left |
| Commit | One Conventional Commit (`feat: …`, `fix: …`) on a branch named after the issue (`feature/12-…`, `fix/12-…`), from the default branch |
| Pull request | Pushed and opened, with Summary, Background, Changes, How to test, and Related issues that close the issue and every problem found. The check that let it through is posted on it as a review comment, and so is every later check |
| Judge | A `judge` task, an agent in its own session, answers `MERGE: YES` or `MERGE: NO`, posted on the pull request too. A no becomes an issue and another round of fixes |
| Merge | A squash merge; the branch is deleted |
| Catch up | When other work reached the base branch first and conflicts with this work, at the commit or at the merge, kiAI merges the base branch into the work, in its worktree; the implementer resolves the conflicts, and the merge is checked (by the agent whose check passed the work, when it can run), judged and merged, 3 times at most. Your checkout is never left half merged |

```elisp
(:auto (:merge "ai"      ; "human": stop at the pull request, for you to merge
        :rounds 3        ; rounds of fixes before it waits for you
        :remix "auto"    ; who remixes work that keeps failing: an agent, "auto" or "off"
        :remix-after 2   ; the round of fixes the remix starts with
        :github "auto"   ; t; or nil: issues in the memory, a local squash merge
        :agents nil))    ; the agents it may use; nil: every one that can run
```

Who does each step is chosen when the step starts: an agent that can run now
and is not full; for the work, the one `:roles` names; for checking and
judging, the model on this computer, which spends no cloud tokens; and, when there
is another, not the agent whose work is judged. `kiai auto log ID` says who
did what and why. When a step cannot go on (no agent can run, the work does
not merge cleanly, the rounds are used up, a check gives no verdict), the run
waits for you and says why.

```sh
kiai auto "Add a --stopwords option to the CLI"
kiai auto list
kiai auto log a1
kiai auto stop a1
```

Commits and pull requests are made with your git identity and your `gh`
login. GitHub does not let you approve your own pull request, so the checks and
the judge post plain review comments (or, where a review is refused, comments).

### Reviews of pull requests
`kiai review N` (in Emacs `C-c k R`, or `M-x kiai-review-pull-request`) has an
agent review pull request N, whoever opened it, and posts the review on it as a
comment. The agent works on the pull request's head in a worktree of its own,
reviews the diff from where the branch left its base, and changes nothing.
When it is done, kiAI itself runs the project's `:test` in that worktree and
posts the result above the review (passed, or failed with the end of the
output), so the review's word about the tests is never the only one. The diff is in its request, whole files up to 24,000
characters; the files past that are named, for it to read with `git diff`. It
looks for bugs, missing tests, security problems, changes the description does
not mention, and anything that does not do what it says; then gives at most
three suggestions to make the code easier to read. The review starts with
`Review: looks good` or `Review: changes suggested`. A local model whose answer
has no verdict (a plan, say) is asked once more; a review that still ends
without one is not posted, and you are told. What came before the verdict is
not posted. Who reviews is chosen as for a check: the model on this computer when
it is free.

```elisp
(:review (:watch nil     ; t: review new and updated pull requests by themselves
          :every 10      ; minutes between looks at the open pull requests
          :agent ""))    ; who reviews; "": chosen as for a check
```

With `:watch t` the kernel looks at the open pull requests every `:every`
minutes and reviews each new head, one at a time; drafts and the autopilot's
own pull requests are left out. It is off by default, because it comments on
other people's pull requests.

```sh
kiai review 42
kiai review list
```

What kiAI posts on GitHub never names your home folder: paths under it are
written with `~`.

### Your notes
Point `:brain` at the folders where you keep your own notes, and the agents you
name can use what you know outside the project: what you decided, what you
prefer, what you tried before. kiAI reads Markdown files only (`*.md`, in any
subfolder) and never writes to them. Folders whose names start with a dot, such
as `.obsidian` and `.trash`, are left out.

```elisp
(:brain (:paths ("~/Documents/Obsidian Vault" "~/.mnemo/brain")
         :agents ("local")   ; who may read them; "all" for every agent
         :limit 5))          ; notes in an answer to a search
```

The agents named get two tools: `brain_search` finds the notes that match some
words, best first, with the line that matched; `brain_read` reads one, by the
name the search gave or by the name of an Obsidian link (`[[Note]]`). An agent
that is not named does not get them, and is refused if it calls them. `:agents`
is `("local")` by default: only the model on your computer reads your notes, so they
are not sent to a model in the cloud until you add its name, such as
`"claude"`. A custom agent with `:builtin "local"` counts as local.

The search needs no index: it reads the notes each time. A word counts in the
title and in the text, in any case. Japanese, which has no spaces between
words, also counts by the pairs of characters a word shares with a note, so
`発酵温度` finds a note that says `発酵の温度`. On the Mac it was written on, a
search of 5,000 notes (20 MB) takes about half a second.

`C-c k B` (`M-x kiai-brain-search`) searches them yourself: the notes are listed
as `grep` lists what it finds, and RET opens one at the line that matched.

```sh
kiai brain "sourdough temperature"
```

### Extensions
`.kiai/ext/*.el` in a project are loaded when you connect to it, if you say
yes. You are asked once a session, and never for projects in
`kiai-trusted-projects`.

```elisp
;; Record every failed task as an open issue.
(add-hook 'kiai-task-failed-functions
          (lambda (event)
            (let ((task (plist-get event :task)))
              (kiai-memory-add "issue" (concat "Failed: " (plist-get task :title))
                               (or (plist-get task :error) "")))))
```

Hooks: `kiai-task-created-functions`, `kiai-task-done-functions`,
`kiai-task-failed-functions`, `kiai-task-stopped-functions`,
`kiai-memory-added-functions`, `kiai-compare-done-functions`,
`kiai-permission-functions`. Functions: `kiai-root`, `kiai-tasks`,
`kiai-create-task`, `kiai-memory-add`, `kiai-memory-update`, `kiai-call`.

An agent can propose an extension with the MCP tool `extension_write`. It is
saved under `.kiai/ext/` and opened in Emacs; `C-c C-c` loads it, `C-c C-k`
declines it. Nothing runs until you accept.


# How it works
```
  kiAI Emacs (kiai.el)      kiai command (kiai-cli.el)      agents' MCP (kiai-mcp.el)
          \                          |                            /
           └──────── Unix socket, JSON-RPC, one object a line ───┘
                                     |
               kernel: Emacs in batch mode, running kiai-kernel.el
          ┌──────────────┬───────────┴────────┬──────────────┐
     tasks, plans     ACP client          git worktrees     memory
                       |        |        |
          claude-agent-acp   codex exec --json   gemini --acp
```

- There is one kernel per repository. It keeps running when you close Emacs, so
  agents keep working; `kiai stop` stops it.
- Codex does not speak ACP, so the kernel drives the Codex CLI
  (`codex exec --json`) and turns its events into ACP updates. Your Codex login
  and model are used as they are.
- Agents get an MCP server named `kiai` with these tools: `project_brief`,
  `memory_search`, `memory_get`, `memory_add`, `memory_update`, `task_list`,
  `task_get`, `task_create`, `claim`, `release`, `extension_list`,
  `extension_write`, `notify_human`; and, for the agents `:brain` names,
  `brain_search` and `brain_read`.
- Run-time state (tasks, conversations, worktrees, sockets) lives in
  `~/.kiai/`. What the project knows (memory, extensions, settings) lives in the
  repository's `.kiai/`.

| Path | |
|---|---|
| `emacs/early-init.el`, `emacs/init.el` | Starting kiAI Emacs |
| `emacs/kiai.el` | The buffers: board, tasks, comparisons, memory, compose, extensions. Also works as a package on its own |
| `emacs/kiai-flow.el` | The sidebar, what needs you, the quick window |
| `emacs/kiai-kernel.el` | The kernel: tasks, plans, comparisons, permissions, ACP, Codex, memory, git |
| `emacs/kiai-mcp.el` | The MCP server for agents |
| `emacs/kiai-cli.el`, `bin/kiai` | The `kiai` command |
| `emacs/kiai-base.el` | Shared by all of the above |
| `emacs/kiai-i18n.el`, `emacs/i18n/` | `kiai-t` and one message catalog per language |
| `emacs/kiai-local.el` | The local agent: the llama.cpp server, the agent loop and its tools |
| `emacs/kiai-team.el` | Claims, and the checks of finished work |
| `emacs/kiai-autopilot.el` | The autopilot: from a goal to a merged pull request |
| `emacs/kiai-review.el` | Reviews of pull requests, on demand or as they come |
| `emacs/lisp/` | `C-c k` and the menu (`kiai-editor.el`), the setup check (`kiai-doctor.el`) |
| `emacs/test/` | ERT tests |
| `macos/` | The app's launcher (`launcher.c`) and About text |
| `scripts/make-app.sh` | Builds kiAI Emacs.app |
| `scripts/fake-agent.py` | A test agent that speaks ACP without any AI |
| `scripts/fake-llama.py` | A test stand-in for llama-server, without any model |
| `scripts/fake-gh.py` | A test stand-in for the GitHub CLI |

Running the tests:

```sh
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

The last kernel test starts a real kernel on a temporary repository and runs a
task and a request for permission against `scripts/fake-agent.py`.


# Compared with other editors
Measured on one Mac (Apple M4, 24 GB, macOS 27.2.1) on 22 December 2026, with
`scripts/bench-editors.swift`. Each editor opened the same file
(`emacs/kiai-kernel.el`, 120 KB) five times, after one run that was not
counted, as the Dock opens an app, each time with an empty home folder: no
settings and no extensions. Other programs were running (a load average of
about 14), so the times vary from run to run.

| Editor | First window: median (range) | Memory 10 s later: median (range) | App on disk |
|---|---|---|---|
| kiAI Emacs 0.5.0 | 480 ms (462–1,321) | 55 MB (54–55) | 184 MB |
| GNU Emacs 30.2 | 549 ms (480–1,159) | 52 MB (51–53) | 275 MB |
| Visual Studio Code 1.147.0 | 727 ms (634–1,046) | 1,082 MB (1,012–1,143) | 1,617 MB |

- The time runs from asking macOS to open the editor to its first window.
  The ranges overlap: on this Mac, none of the three is clearly quicker to
  open.
- Memory is the sum, over the editor and every process it started, of what
  Activity Monitor shows in its Memory column. For Visual Studio Code that
  includes its helper processes (the window, the GPU, the extension host),
  with no extension installed. kiAI adds about 3 MB to GNU Emacs.
- kiAI Emacs.app is smaller than the Emacs.app it is made from because it
  keeps only the build for Apple silicon.
- A project kiAI is connected to has a kernel of its own: 18 MB. A `kiai`
  command, as an agent in a terminal runs it, answers in 166 ms (the median
  of 10; 129–227 ms).

This does not measure how quick an editor is to work in, or an editor with
your own settings and extensions. Cursor and Zed were not on this Mac, so
they are not in the table. To measure on your Mac:

```sh
swiftc -O -o /tmp/bench-editors scripts/bench-editors.swift
/tmp/bench-editors 5
```


# With real agents
Measured on the Mac above on 22 December 2026, while other programs kept it
busy. `kiai compare` gave one task to Claude and Codex at once: to add a
command line to a small Python program (`wordfreq.py`), with tests. The load
average was about 300.

| | Claude | Codex |
|---|---|---|
| First event after the task was made | 9 s | 13 s |
| Task made to done | 121 s | 102 s |
| Tokens | 436,721 | 134,310 |
| Cost the agent reported | $0.60 | none reported |
| Tests afterwards (`python3 -m unittest`) | 29 pass, 18 of them new | 19 pass, 8 of them new |
| Changes | 2 files, +241 −1 | 2 files, +120 |

The local model (Nemotron-Labs Cascade-3-30B-A3B, as measured under
Configuration) then checked each piece of work, the two checks at once. It ran the tests and the program by hand, and
passed both (`VERDICT: PASS`):

| | Check of Claude's work | Check of Codex's work |
|---|---|---|
| Task made to done | 301 s | 287 s |
| Tool calls | 33 | 33 |
| Context used | 12,941 tokens | 11,836 tokens |
| Cost | none: it ran on this computer | none |

The first minute of the checks was the model loading; the load average was
25–30. The first time, the server was stopped as it loaded by the kernel
of another project ([#63]); that is fixed.

kiAI's own share was measured with `scripts/bench-kernel.el`, which uses
`scripts/fake-agent.py` as the agent: no AI. The pretend agent takes 4.1 s
to answer by itself. Each figure is the range over three runs, at load
averages of 28 to 48 on 10 cores:

| | |
|---|---|
| A kernel starts | 0.24–0.25 s |
| A call to the kernel, from Emacs | 0.1–0.2 ms (median of 200; 90% within 0.7–1.4 ms) |
| `kiai status`, from a terminal | 0.23–0.33 s (median of 7) |
| Task made to its first event | 110–171 ms (median of 10) |
| Task made to done, less the agent's 4.1 s | 0.23–0.35 s (median of 10): the worktree, the agent's start, ACP |
| 8 tasks made at once, to all done | 9.3–9.7 s |

Nearly all the time of a task is the agent's own. To measure on your
computer:

```sh
emacs -Q --batch -L emacs -L emacs/lisp -l scripts/bench-kernel.el
```

Gemini has not been measured: its CLI was not logged in on this Mac.

[#63]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/63


# Command line
```
kiai edit [PATH...] [-t]            open in kiAI Emacs, the app on macOS (-t: in this terminal)
kiai doctor [--json]                check git, the editor and each agent
kiai up / stop / status             the kernel of the current repository
kiai task "PROMPT" [--agent A] [--role R]
kiai plan "GOAL" [--template design-implement-review|research|lead]
kiai compare "PROMPT" --agents claude,codex [--test "CMD"]
kiai send ID "TEXT" | start ID | cancel ID | rm ID
kiai log ID | diff ID | adopt ID
kiai wait ID [--until finished|done|blocked] [--timeout SECS]
kiai mem add KIND "TITLE" ["BODY"] | mem search "Q" | mem brief | mem list [KIND]
kiai claims | claim "WHAT" [--who NAME] | release ID
kiai auto "GOAL" [--agent A] [--merge ai|human] [--rounds N]
kiai auto list | auto log ID | auto stop ID
kiai review N [--agent A] | review list
kiai brain "QUERY" [--limit N]      search your own notes, read only
kiai watch                          stream the kernel's events
```

`kiai help` lists everything. `kiai wait` exits 0 when the state is reached, 1
if the task ended some other way, and 2 on timeout.

Every key and command is also in a two-page sheet to print,
[docs/kiai-emacs-commands.pdf](docs/kiai-emacs-commands.pdf) (in Japanese:
[docs/kiai-emacs-commands-ja.pdf](docs/kiai-emacs-commands-ja.pdf)), and the
ones used most are in the [Cheatsheet](#cheatsheet). The sheets and the web
pages in `docs/` are written by `site/build.el` and `site/sheet.el` from the
Emacs Lisp, the README and `etc/NEWS`; run `site/build.sh` after changing a
command.


# Upgrading from 0.3
- Settings moved from `config.toml` to `config.eld` (an Emacs Lisp plist).
  `kiai doctor` tells you when an old `config.toml` is still there.
- The Rust kernel was rewritten in Emacs Lisp. Tasks, conversations, worktrees
  and memory carry over.
- kiAI's own theme, fonts, splash screen and icon are gone: it looks like GNU
  Emacs.
- Command-key chords are bound only if you call `(kiai-setup-keys)`.


# Known issues
- The app is not notarized, so macOS may refuse to open it the first time.
- On GNU/Linux and MS-Windows, kiAI has been run only in GitHub Actions, with
  the stand-ins for the agents, not with real agents. There is no app there:
  `kiai edit` starts Emacs with kiAI's init directory.
- Claude and Codex have been used for real on macOS, on one task each
  (see [With real agents](#with-real-agents)); Gemini not yet. The tests use
  stand-ins (`scripts/fake-agent.py`, `scripts/fake-llama.py` and one for the
  Codex CLI).
- A review by the local model can name problems that are not there: check
  what it found before you act on it.
- A conversation is not resumed after the kernel restarts; a new session starts
  with the previous final report.


# Roadmap
- [ ] Notarization (a Developer ID signature)
- [ ] Apps for Linux and Windows
- [ ] Resuming conversations across kernel restarts
- [ ] `kiai.el` on MELPA


# License
kiAI Emacs is free software, like GNU Emacs: you can redistribute it and/or
modify it under the terms of the GNU General Public License as published by the
Free Software Foundation, either version 3 of the License, or (at your option)
any later version. See [COPYING](COPYING).

Copyright (C) 2026 Auralune.

kiAI Emacs.app contains GNU Emacs itself (Copyright (C) Free Software
Foundation, Inc., also under the GPL version 3 or later). Giving the app to
someone else means distributing GNU Emacs, so its source must be made available
as the GPL requires. The app's About window names GNU Emacs and
emacsformacosx.com.

The site in `docs/` uses the typefaces Fira Sans and Fira Mono (Copyright (c)
2012-2015, The Mozilla Foundation and Telefonica S.A.), under the SIL Open Font
License 1.1: see [site/fonts/OFL.txt](site/fonts/OFL.txt).


[GNU Emacs]: https://www.gnu.org/software/emacs/
[emacsformacosx.com]: https://emacsformacosx.com
[ACP]: https://agentclientprotocol.com
[Claude]: https://claude.com/claude-code
[Codex]: https://github.com/openai/codex
[Gemini]: https://github.com/google-gemini/gemini-cli
[herdr]: https://herdr.dev
[Ghostty]: https://ghostty.org
