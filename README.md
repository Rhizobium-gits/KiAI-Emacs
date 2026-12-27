<div align="center">

<img src="docs/kiai-icon.png" width="128" height="128" alt="">

# kiAI Emacs

**Who:** developers who give work to Claude Code or Codex in a git repository. You need not use Emacs.<br>
**You hand over:** your open issues (`kiai auto`), or one goal (`kiai auto "GOAL"`).<br>
**You get back:** merged pull requests, each tested by kiAI and checked by another AI first, and a journal of what happened (`kiai`).

[The kiai command](#the-kiai-command) • [What is new](#what-is-new) • [Cheatsheet](#cheatsheet) • [Install](#install) • [Getting started](#getting-started) • [Configuration](#configuration) • [日本語](README.ja.md)

![Version 0.6.0](https://img.shields.io/badge/version-0.6.0-58839b.svg?style=flat-square)
[![License GPL 3](https://img.shields.io/badge/license-GPL_3-blue.svg?style=flat-square)](COPYING)
![GNU Emacs 30](https://img.shields.io/badge/GNU_Emacs-30-blueviolet.svg?style=flat-square&logo=GNU%20Emacs&logoColor=white)
![Written in Emacs Lisp](https://img.shields.io/badge/written_in-Emacs_Lisp-7f5ab6.svg?style=flat-square)
![macOS](https://img.shields.io/badge/app-macOS-lightgrey.svg?style=flat-square&logo=apple&logoColor=white)

![kiAI Emacs: the board of a project, and Claude and Codex compared on the same task](docs/screenshot.png)

**[Watch it run](https://rhizobium-gits.github.io/KiAI-Emacs/#demo)**: a recording of a terminal, 88 seconds. `kiai auto` takes on two open issues of a small project, and both come back merged.

</div>

---

### Table of Contents
- [The kiai command](#the-kiai-command)
- [Introduction](#introduction)
- [What is new](#what-is-new)
- [Cheatsheet](#cheatsheet)
- [Features](#features)
- [Prerequisites](#prerequisites)
- [Install](#install)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [How it works](#how-it-works)
- [Against VS Code, on 7 real issues](#against-vs-code-on-7-real-issues)
- [Against VS Code, on six issues](#against-vs-code-on-six-issues)
- [Compared with other editors](#compared-with-other-editors)
- [With real agents](#with-real-agents)
- [Command line](#command-line)
- [Upgrading from 0.3](#upgrading-from-03)
- [Known issues](#known-issues)
- [Roadmap](#roadmap)
- [License](#license)


# The kiai command

You need not open an editor to use kiAI: the `kiai` command runs it in
any terminal, in any git repository. kiAI Emacs then runs in the
background, without a window ([Prerequisites](#prerequisites)). Put it on your PATH
([Install](#install)), and in your repository:

```sh
kiai init            # once: find the test command, say which agents are ready
kiai issue "TITLE"   # file an issue (kiai issues lists the open ones)
kiai auto            # take on every open issue, :parallel (4) at a time
kiai auto "GOAL"     # the same, for one goal (kiAI opens its issue)
kiai auto '#12,#15'  # the same, for those open issues and no other
kiai auto wait       # follow the runs until they end
kiai                 # write the journal: what happened since last time
kiai auto list       # how the runs go; kiai auto log: what the latest did
kiai board           # the board, in this terminal (-g: in a window)
kiai sh              # the agent shell: one short line per action
```

kiAI Emacs works in a terminal and as an editor, and both are the same
Emacs. In a terminal: `kiai board` (the board: the tasks, the agents,
every command on a key), `kiai sh` (the agent shell) and `kiai edit -t`
(a file). As an editor, in a window of its own: the app, `kiai board -g`
and `kiai edit`. `kiai help` lists the commands of every day, `kiai help
all` all of them, and `kiai help auto` those of one word; a mistyped
command is answered with the nearest one. Where a task or a run is
named, its ID may be cut short (`tk` for `tkz3dm`, when no other begins
so), and `-` is the latest. `eval "$(kiai completion zsh)"` (or `bash`)
completes the commands.

![kiai board in a terminal: the agents, the roles, the memory and two tasks](docs/board-terminal.png)

What happens to each issue, with no one watching:

| Step | Who | What |
|---|---|---|
| Work | an agent (`--agent`, or `:roles`) | changes the code in a git worktree of its own |
| Tests | kiAI | runs your tests (`:test`); work that fails them goes straight back |
| Check | the model on your computer, by default; never the agent that did the work | reads the changes and runs things; only what should stop the merge sends the work back, and smaller points become an issue for later |
| Judge | the model on your computer, by default | reads the issue and the changes, and says merge or not |
| Merge | kiAI | one Conventional Commit, a pull request with the check and the judgment on it, a squash merge |
| Journal | the model on your computer | when the batch has ended: what was merged, what waits for you, the tokens each agent used, on the issue "kiAI journal" |

Issues with a label such as `question`, `wontfix` or `blocked`
(`:skip-labels`), and those a run has already taken on, are left out.
Without GitHub, the issues are those of the project memory
(`kiai issue "TITLE" "BODY"`), the merge is a squash in your
checkout, and the journal is a note in the memory. `kiai auto --wait`
waits until every run has ended, for scripts.

### In Visual Studio Code

`vscode/` holds an extension that shows a project's runs, tasks, open
issues and agents in Visual Studio Code, and runs the commands above
from there. It is a front end to the `kiai` command, which must be on
`PATH` (on macOS the one in kiAI Emacs.app is found too). It is not on
the Marketplace: build the package and install it.

```sh
cd vscode && npm ci && npx @vscode/vsce package && code --install-extension kiai-*.vsix
```

It has been tested with node against the `kiai` command, and not yet
inside Visual Studio Code. See [vscode/README.md](vscode/README.md).

### The agent shell

`kiai sh` drives the agents with one short line per action. The lines
are the same in a terminal and in Emacs (`M-x kiai-shell`, or `C-c k S`):

```
kiai> @codex fix the parser      a task for that agent (@ alone: the default agent)
kiai> @claude,codex fix it       the same task for each of them, compared
kiai> >t12 also handle tabs      more for the task t12
kiai> #12,#15                    those issues, for the autopilot (I3: without GitHub, one of the memory)
kiai> ?fermentation              search your own notes
kiai> ??parser                   search the project memory
kiai> +keep the old output       a lesson for the agents of this project
kiai> !make test                 a shell command, in the repository
kiai> ls                         the tasks and their state
kiai> diff t12                   most other kiai commands, as they are
kiai> help                       these lines
```

Apart from `!`, each of these is another way to write a `kiai` command;
`kiai serve` and `kiai sh` are not taken here. The text after
`@agent`, `>ID`, `?`, `??`, `+` and `!` runs to the end of the line, with
no quotes. A first word that is no command is an error and starts nothing,
so a slip of the fingers starts no agent. The marks may be typed full
width (＠ ＞ ＃ ？ ＋ ！), as a Japanese input method gives them.

In Emacs the shell is a buffer. A task that finishes, fails, stops or
waits for you says so on a line above the prompt, and so does a run of
the autopilot that ends. `TAB` completes the commands, the agents after
`@`, and the ids of tasks. In a terminal, `kiai sh` opens that buffer
there (on MS-Windows, `kiai sh -t`). For scripts, `kiai sh -c "LINE"`
runs one line and `kiai sh < FILE` each line of a file; the exit status
is 1 if a line was an error, or what it ran failed.

# Introduction

kiAI Emacs, a new Emacs for the age of AI, is a distribution of [GNU Emacs] for a human and several AI coding
agents working on the same project: [Claude], [Codex], [Gemini], or any agent
that speaks the [Agent Client Protocol][ACP]. Each task gets its own git
worktree and branch. Decisions, open issues and results are kept as project
memory, in Markdown files inside the repository, so the next agent (and you)
can pick up where the last one stopped.

The name comes from *kiai* (気合い), Japanese for fighting spirit: with enough
kiai, anything can be built.

Its design is guided by these rules:

+ **One key and one menu.** kiAI adds a prefix key (`C-c k`), a menu
  (Tools → kiAI) and a mark in the mode line while agents are connected. The
  rest is GNU Emacs, with its own look, keys and settings.
+ **Emacs Lisp all the way down.** The kernel that runs the agents, the `kiai`
  command and the MCP server for the agents are Emacs Lisp, run by Emacs in
  batch mode. The only other code is a small C launcher for the macOS app.
+ **Buffers, not panels.** Tasks, plans, comparisons and memory are ordinary
  buffers with their own major modes. Every action is an `M-x` command you can
  rebind.
+ **You decide what agents may do.** Each agent asks before it acts, or works
  in its sandbox, as its settings say (see [Agents and roles](#agents-and-roles)).
  An extension an agent proposes is a file you read, and load yourself with
  `C-c C-c`.
+ **Any agent.** Agents connect over ACP. Adding one that speaks it is a few
  lines of settings.

## Between the operating system and the text editor

kiAI Emacs stands between the operating system and the text editor.
Towards the agents it does what an
operating system does for programs: it starts them, gives each a place
of its own, decides who runs next, asks you before they act, and keeps
what they leave behind. Towards you it is a text editor: buffers, keys
and Lisp. Each row below is a part of kiAI that this README describes.

| An operating system has | In kiAI Emacs |
|---|---|
| a kernel | one kiAI Emacs for each project, in the background, with no window |
| processes | tasks: one agent on one job, started, stopped and resumed (`S`, `k`) |
| a scheduler | who works next and how many at once (`:max-parallel`, `:parallel`, the roles) |
| memory of its own for each process | a git worktree and a branch of its own for each task |
| permissions | an agent asks before it acts, and you answer (`y`), or it works in its sandbox |
| a file system | the project memory: Markdown files in the repository |
| a shell | `kiai sh`, one short line per action, and the `kiai` command in any terminal |
| a list of processes | the board and the sidebar: who works, who waits for you, what each spent |
| programs you write | commands in Emacs Lisp: one form with `kiai-define-request`, files in `.kiai/ext/` |

> [!NOTE]
> The interface is in English by default, and also in Japanese, Chinese,
> Korean, Spanish, French and German (see [Language](#language)).


# What is new
Hand kiAI your open issues and you get back merged pull requests: it
runs several AI agents at once, runs your tests on each change, has
another AI check it, and merges.

+ **Another AI checks each change before the merge.** Every change is
  checked and judged by a model that did not write it, and the check
  and the judgment are on the pull request. Handed changes that pass
  the tests and are wrong on purpose, the check failed 17 of 20, and it
  passed 12 of 14 that are right.
+ **The checks spend no tokens in the cloud.** The model on your
  computer checks each change from its diff and judges it. In the
  three latest runs no check and no judgment used a token in the
  cloud.
+ **Each issue apart, and a record of each.** Every issue is worked on
  in a git worktree of its own and merged as one commit of its own;
  `kiai auto log` shows each step with its time, `kiai stats` the time
  and the tokens of each agent, and the journal what was merged and
  what waits for you. The work goes on in the background when you
  close the terminal.
+ **Your choice of agents.** Claude, Codex, Gemini, a model on your
  computer or any agent that speaks ACP can do the work, and you
  choose which of them checks it (`:verify`).
+ **In a terminal, as an editor, or from Visual Studio Code.** The
  `kiai` command works in any terminal; `kiai board` opens the board
  there, the app opens it in a window, and an extension in `vscode/`
  shows the runs, the tasks and the issues in Visual Studio Code (it
  has not yet been tried inside Visual Studio Code). As an editor with one file
  open, kiAI Emacs takes 42 MB of memory; Visual Studio Code, 1.1 GB.

What kiAI does not win. Claude Code alone, asked once to fix all 7
issues of the suite below, to test and to commit each, was faster and
used fewer tokens than kiAI: 3.0, 3.1 and 3.4 minutes and 0.53 to
0.67 M tokens in three runs, against 22.0, 4.9 and 4.4 minutes and
2.5, 1.9 and 1.7 M tokens in the cloud for kiAI with the same model
doing the work. Both took one action of the developer, except that in
one of kiAI's three runs one issue stopped for the developer after
three rounds of fixes, which took 4 more. The results were as good on
both sides: every run passed the 21 hidden tests and the project's own
tests. So on small issues like these, the check before the merge cost
time and tokens and changed no result that the tests see.

How it was measured: by us, on 7 real issues of
[sqlparse](https://github.com/andialbrecht/sqlparse), on one Mac. The
three runs against Claude Code asked once are from 27 December 2026.
Before that, kiAI was set six times beside seven Claude Code sessions,
one for each issue, with a developer who runs the tests and merges
between them: that way of working took the developer 31 to 34 actions
and 11.8 to 29.7 minutes, and kiAI one action; it is not the way that
takes the fewest actions, which is why the comparison above was made.
The check sees only the diff and cannot run the code: of 20 wrong
changes we handed it, it passed 3. `:verify "codex"` has Codex check.
Every number is in
[Against VS Code, on 7 real issues](#against-vs-code-on-7-real-issues),
and an earlier comparison, where kiAI was slower, in
[Against VS Code, on six issues](#against-vs-code-on-six-issues).

### How it does it

+ **A team, in the background.** One kernel per project runs several agents
  at once (Claude, Codex, Gemini, a model on your computer), each on a task of
  its own. The kernel is a separate Emacs in batch mode: close the editor and
  the agents keep working; open it again, or a terminal, and their work is
  there.
+ **One short line per action.** `kiai sh` in a terminal, and
  `M-x kiai-shell` in Emacs, is a shell for driving the agents:
  `@codex fix the parser` is a task for Codex, `>t12 also handle tabs`
  more for the task t12, `#12` an issue for the autopilot, `?words` a
  search of your notes, `!make test` a shell command. Apart from
  that last, each is another way to write a `kiai` command, and a first
  word that is none starts nothing.
+ **Claude and Codex in front, the model on your computer behind them.**
  The agents in the cloud do the work. The model on your computer (a GGUF
  file run by llama.cpp) checks it, judges it and reviews pull requests,
  and spends no cloud tokens. When an implementing task ends with
  changes, the model checks it in a task of its own: kiAI runs your
  tests and hands it the diff, and it puts PASS or FAIL on the task.
  When the model is busy, a check waits for its turn there. With 7
  issues at once a check took 0.3 to 2.6 minutes
  ([four runs](#with-the-check-handed-the-diff-four-runs)). It sees
  only the diff and cannot run the code;
  `:verify "codex"` has Codex check instead.
  Without such a model, another agent in the cloud checks. With
  `:review (:watch t)`, kiAI also reviews new pull requests on GitHub
  every 10 minutes.
+ **Git keeps the work apart.** Each task has its own git worktree and branch
  (`kiai/<id>-…`), so agents edit separate copies, not each other's files or
  yours. Each turn that changes files is a commit, so each step can be read
  and undone, and the work you keep comes into your branch as one squashed
  commit.
+ **From a goal to a merged pull request.** `kiai auto "GOAL"` opens an
  issue and has an agent do the work. kiAI runs your tests itself; work
  that fails them goes straight back, with no check spent on it. Then
  another agent checks the work while a judge reads the changes, and kiAI
  merges only when both agree; what they find goes back as an issue, for up
  to `:rounds` fixes. When other work was merged meanwhile, the work is
  brought up to date and tested with it, conflict or not. Where both only
  added lines at the same place (a changelog, tests at the end of a file),
  kiAI keeps both, with no agent; the merge of another conflict is checked
  again, not judged again.
  Then kiAI makes one Conventional Commit and a pull request, posts the
  check and the judge's verdict on it, and squash-merges it, or leaves the
  merge to you. Without GitHub, issues go to the memory and the merge is a
  squash in your checkout.
+ **Plan B, in the background, with the model on your computer.** When the
  work fails its tests or a check, the model on your computer (it spends no
  tokens) gets a copy of the work and the problems, sees whether they are
  real, and fixes its copy its own way while the implementer fixes its own:
  a remix, as in Scratch. The attempt that passes its check first is kept
  and the other stops; when both pass together, an agent picks the better.
  No agent in the cloud takes the copy unless `:remix` names it. Once the last 5 such attempts of the model in a project were
  not kept, kiAI starts no more of them there. The same model answers
  the judge's question and compares two attempts, each in one answer
  from the changes kiAI gives it, with no tokens spent.
+ **Memory in the repository.** Decisions with their reasons, issues,
  experiments and research are Markdown files in `.kiai/memory/`, which you
  commit with the code. Every agent starts from a brief of them, and agents
  record what they find. Claims (`.kiai/claims.md`) tell agents and you what
  is taken, so the same work is not started twice by mistake.
+ **Your notes, for the model on your computer.** With `:brain`, kiAI gives
  the tools that search and read your own notes only to the agents you name;
  by default, only to the model on your computer. It does not stop an agent
  that opens the files by other means.
+ **Lessons, kept for the next agent.** `kiai lesson "TEXT"` teaches the
  agents of a project one sentence to follow. When work that a check sent
  back is fixed and merged, the autopilot keeps what the check found as a
  lesson too. The implementer of a later run is told the lessons; checks and
  judges are not, and agents cannot write them. With `:brain (:grow "DIR")`,
  kiAI appends the lessons and its journal to notes of its own in that
  folder.
+ **Its own record, in numbers.** `kiai stats` prints what kiAI measured
  in a project: each agent's finished tasks by role, with the medians of
  their time and tokens, how often a check failed the work, how the runs
  of the autopilot went, and how often plan B was kept. It is read from
  kiAI's own record of the tasks: no agent is asked, and it costs no
  tokens. The autopilot takes two things from it: when to stop starting
  plan B, and, between two agents it would otherwise choose alike, the
  one not measured as slower at that kind of work here.
+ **Light.** kiAI Emacs takes 42 MB, as GNU Emacs takes 41 MB, and Visual
  Studio Code 1.1 GB (see [Compared with other editors](#compared-with-other-editors)).
  On 22 December, with 0.5.0, a project's kernel took 18 MB, and kiAI's own
  share of a task 0.23–0.35 s; the rest is the agent's.
+ **Emacs Lisp all the way down.** The kernel, the `kiai` command and the
  tools the agents call are Emacs Lisp. Tasks, plans and memory are buffers,
  and the everyday actions are `M-x` commands: you change kiAI as you change
  the rest of Emacs.

kiAI does not watch your own typing. Agents work only on tasks: the ones you
give, the ones the autopilot, checks and reviews start, and follow-ups that
other agents add. Each task starts in its own worktree. Gemini is supported
but has not yet been run with a real login (see [Known issues](#known-issues)).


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
  and fits it. Work that keeps failing its checks is remixed by another agent
  at the same time, and the better of the two is kept.
- **Reviews of pull requests.** `kiai review N` has an agent review any pull
  request and post the review on it; the autopilot posts its checks and its
  judge there too. Optionally, new pull requests are reviewed as they come.
- **Your notes.** With `:brain`, agents can search and read your own notes (an
  Obsidian vault, or any folder of Markdown), read only. By default only the
  model on your computer may, so the notes do not leave it.
- **Lessons.** `kiai lesson "TEXT"` teaches the agents of a project a
  sentence to follow, and the autopilot keeps what a check sent back as a
  lesson when the work is merged. Agents read lessons and cannot write them.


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
  shell: zsh on macOS, bash on GNU/Linux. The `PATH` that kiAI was started
  with comes first in it, so a virtual environment you started it in is the
  one the tests use. On MS-Windows, in `shell-file-name` (cmd).
- **Notifications** go to the Notification Center on macOS, to D-Bus on
  GNU/Linux, and to a balloon in the notification area on MS-Windows.
- **Text.** On MS-Windows, kiAI reads and writes UTF-8 rather than the
  system's code page, and keeps the line ends a file has.
- **The agent shell.** On macOS and GNU/Linux, `kiai sh` typed in a
  terminal opens the shell there; on MS-Windows `kiai sh -t` does, as
  the command cannot tell a console from a pipe. `!COMMAND` runs with
  `/bin/sh` (in the app, with a login shell, which has the `PATH` of a
  terminal); on MS-Windows, with `shell-file-name` (cmd).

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
| `C-c k S` | `kiai-shell` | The agent shell: one short line per action |
| `C-c k L` | `kiai-lesson` | Teach the agents of this project a lesson |
| `C-c k M` | `kiai-stats` | What kiAI measured in this project |
| `C-c k b` | `kiai-sidebar-toggle` | Every project and task, most urgent first |
| `C-c k j` | `kiai-next-attention` | Go to what needs you next (repeat with `j`) |
| `C-c k i` | `kiai-quick` | Ask about where you are |
| `C-c k y` | `kiai-answer` | Answer an agent's request for permission |
| `C-c k m` | `kiai-memory` | Project memory (`/` searches, `r` records) |
| `C-c k E` | `kiai-explain` | The model on this computer explains the code at point |
| `C-c k F` | `kiai-find-bugs` | The model on this computer looks for bugs in it |
| `C-c k T` | `kiai-write-tests` | An agent writes tests for it |
| `C-c k d` | `kiai-doctor` | Check the setup |
| `C-c k ?` | `kiai-dispatch` | Every command with its key, in a window at the bottom; type one |
| `C-c k C-h` | | All the keys under `C-c k` |

In the board and task buffers, single keys act on the task at point: `RET`
open, `s` send more, `k` stop, `a` adopt, `=` diff, `y` answer. `C-h m` lists
them, and so does `?` on the board, in groups, waiting for the key.

On the board:

- `TAB` peeks at a task: its branch, the verdict of its check, its tokens
  and the first lines of its report open under its line (of what it was
  asked, while it has no report), and `TAB` closes them. `S-TAB` does it for
  every task.
- With an active region, `S` (start), `k` (stop) and `D` (delete) act on
  every task of the region; `D` asks once.
- The line `Tokens` says what each agent spent in this project, and marks
  the model on this computer, whose tokens cost nothing.
- `A` starts the autopilot, `R` a review of a pull request, `!` the agent
  shell, `$` shows what kiAI measured, and `j`, `b` and `G` go to what
  needs you, the sidebar and any task.

The list of `?` is data, `kiai-dispatch-groups`. A command of your own
joins it with one form in `~/.kiai/init.el` or in an extension:

```elisp
(kiai-dispatch-add "Tasks" "x" "Explain this" #'my-explain)
```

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
 :effort (:verifier "medium")        ; Codex's reasoning effort, by role
 :agents (:claude (:permissions "ask"        ; ask: you decide / allow: always
                   :mode "acceptEdits")      ; ACP session mode (optional)
          :myagent (:command "/path/to/agent"  ; any agent that speaks ACP
                    :args ("--acp"))))
```

A check (the role `verifier`) runs Codex at medium reasoning effort when
`:effort` does not name that role, whatever Codex's own settings say:
`:effort (:verifier "high")` sets another level, and
`:effort (:verifier "")` leaves Codex's own setting. In any other role
Codex runs at its own setting unless `:effort` names the role. Other
agents do not take `:effort`.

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
         :check-reads nil                    ; t: a check reads files with its tools
         :max-tokens 8192                    ; tokens of one reply, at most
         :start-wait 15                      ; minutes to wait while it loads the model
         :idle 15))                          ; minutes before the server stops
```

A check by this model is handed the diff of the work in its request,
each change with the 15 lines around it, and answers at once from it,
with no tools, as a judgment does: it writes what it found, and its
verdict last. It cannot run the code or read the rest of a file. With
`:check-reads t`, or when the diff is longer than 24,000 characters and
does not fit whole, the check reads with its tools, which takes a
minute or so for each step ([the measurements](#with-the-check-handed-the-diff-four-runs)).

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
| Work | An `implementer` task, by an agent in the cloud: the one `:roles` names, or the least busy that can run. A model on this computer implements only when no agent in the cloud can. It is told to change only what the issue asks for: what the code gives for an input the issue does not name must stay as it was, and a result it changes on purpose is to be named in its report, with the reason. With the command of `:test` it is told the program kiAI runs the tests with, on the same condition as a check (next row) |
| Tests | kiAI runs the project's tests (`:test`) on the work itself. When they fail, the work goes back with what they said, as a round of fixes, without a check and without an issue. When they pass, the check is told so, and with which program kiAI ran them (when `:test` begins with the plain name of a program that is in a folder of the `PATH` the kernel started with, the system's own `/usr/bin`, `/bin`, `/usr/sbin` and `/sbin` left out): the shell of an agent may find another `python3`, one that lacks what the tests need |
| Check | A `verifier` task by the agent `:verify` names: by default the model on this computer, where the check waits for its turn when the model is busy. Without such a model, an agent in the cloud checks. It is never the agent that did the work where another can run. When it fails, what it found becomes an issue and the work goes back for a fix, up to `:rounds` times. When the implementer answers that nothing needs to change and changes nothing, the check (or the judge) is asked once more, with that answer |
| Judge | At the same time as the check, a `judge` task, the model on this computer first, is given the issue, the changes and how the tests went, and answers `MERGE: YES` or `MERGE: NO`. kiAI goes on only when the check passes and the judge says yes. A no becomes an issue and another round of fixes, together with what the check found |
| Remix (plan B) | When the work fails its tests or a check, the model on this computer, when it has room (one of its slots is kept for answers), gets a copy of the work and the problems. An agent in the cloud gets one only when `:remix` names it, from round `:remix-after` (2). It first sees whether the problems are real, then fixes its copy its own way while the implementer fixes its own, as in a Scratch remix. kiAI runs the tests on each attempt, and each is checked against the issue. The attempt that passes its check first is kept and the other stops; when the other is being checked at that moment, kiAI waits for that check only: if it fails, the attempt that passed is kept, and if it passes, a `picker` task compares them and answers `PICK: A` or `PICK: B`. Each attempt has `:rounds` fixes of its own. Then the kept attempt is judged. A remix that ends without having changed its copy is left out, with no check. With `:remix "auto"`, the model on this computer is not given a copy once the last 5 plan Bs it made in this project were not kept: the log of the run says so, and `kiai stats` shows the count. `:remix "local"` names the model, which then remixes from round `:remix-after` whatever the record says |
| Commit | One Conventional Commit (`feat: …`, `fix: …`) on a branch named after the issue (`feature/12-…`, `fix/12-…`), from the default branch |
| Pull request | Pushed and opened, with Summary, Background, Changes, How to test, and Related issues that close the issue and every problem found. The check and the judge that let it through are posted on it as review comments |
| Merge | A squash merge; the branch is deleted |
| Catch up | When other work reached the base branch after this work began, kiAI merges the base branch into the work, in its worktree, before the commit or the merge, and runs the tests on the two together: two changes that join without a conflict can still break each other. When they join without a conflict and the tests pass, the work goes on; when the tests fail, it goes back for a fix. Where in every conflict both sides only added lines at the same place, as in a changelog or at the end of a file of tests, kiAI keeps the lines of both (this work's first) and goes on as after a clean merge; a file both sides created is not joined so. Another conflict is resolved by the implementer, or, with `:resolve "local"` or when the implementer is the model on this computer, first by that model in a `resolver` task, which answers with the lines that take each conflict's place (kiAI writes them in and runs the tests; when that fails, the conflicts are put back for the implementer). The merge of a conflict is checked (by the agent whose check passed the work, when it can run). The work is not judged again; a conflict is resolved 3 times at most. Your checkout is never left half merged |
| Limits | When a check or a judge fails to run, kiAI tries again with an agent that can run, twice in a run at most. An agent whose error says that it hit the usage limit of its plan rests until the time the error names ("try again at 7:05 PM", "resets 3am"), or for an hour, and is not chosen meanwhile |

```elisp
(:auto (:merge "ai"      ; "human": stop at the pull request, for you to merge
        :parallel 4      ; `kiai auto' with no goal: runs at a time
        :skip-labels ("question" "discussion" "duplicate" "invalid"
                      "wontfix" "blocked" "human" "kiai-skip")
        :lean t          ; the agents of a run: a short agreement, the tools that read
        :rounds 3        ; rounds of fixes before it waits for you
        :remix "auto"    ; who tries plan B: "auto", an agent, or "off"
        :remix-after 2   ; from this round, the agent :remix names remixes
        :resolve "implementer" ; or "local": the local model tries conflicts first
        :github "auto"   ; t; or nil: issues in the memory, a local squash merge
        :agents nil)     ; the agents it may use; nil: every one that can run
 :follow-ups t           ; :false: a check fails work for any problem, as before
 :journal (:writer "local"      ; "off": the journal is the facts alone
           :after-auto t))      ; write it when a batch of `kiai auto' ends
```

A check fails the work only for a problem that should stop the merge:
it does not do what was asked, a test fails, or a bug, a crash, data
loss or a security hole that a user would meet. It lists smaller points
(style, naming, more tests it would like) after `FOLLOW-UP:`, and kiAI
opens one issue of them, which does not hold up the merge and which a
later `kiai auto` takes on. The judge, too, does not say no for them.
A check of work that was sent back is told what for, and fails it only
if one of those problems is still there, a test fails, or the work
crashes, loses data or opens a security hole: any other wrong result
it finds becomes a follow-up, so that each round finds less ([#108]).

The agents of a run get a short working agreement and only the tools of
kiAI that read (`project_brief`, `memory_search`, `memory_get`,
`task_get`): kiAI records the problems, commits and opens the pull
request itself, and what an agent is told is read again with each step it
takes.

Who does each step is chosen when the step starts: an agent that can run now
and is not full; for the work, the one `:roles` names; for checking, an agent
that is not a model on this computer, as a check reads and runs things for
minutes; for judging and comparing (and resolving conflicts, with
`:resolve "local"`), the model on this computer, which answers at once from
what kiAI gives it and spends no tokens;
and, when there is another, not the agent whose work is judged. Between
agents that all this leaves equal, the one measured as slower at that kind
of work in this project comes after
(see [What kiAI measured](#what-kiai-measured)). `kiai auto log ID` says who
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

### What kiAI measured
`kiai stats` (in Emacs `C-c k M`, or `M-x kiai-stats`; `stats` in the agent
shell) prints what kiAI measured in the project, from its own record of
the tasks and of the runs of the autopilot. No agent is asked, so it costs
no tokens. Part of what `kiai stats` of this version prints from the
record that the last run below left
([After the comparison](#after-the-comparison-three-more-runs-of-kiai);
the command was not yet in the kiAI of that run):

```
Runs of the autopilot: 7.  Done (merged, or ready for you to merge): 7.
  Done with no round of fixes: 6 of 7.  From start to end: 3.4 min (median).
  Plan B (the remix): kept 0 of 1.

Agent      Role         Tasks  Median time  Median tokens
claude     implementer      7      1.9 min           259k
codex      verifier         8      1.0 min           102k  failed the work 1 of 8 times
codex      judge            1      0.9 min           101k
local      judge            7      0.4 min             2k
```

Only tasks that are done are counted, and the tokens are what each agent
reported. The numbers are those of one project on one computer, and the
agents did different work: they say what happened, not which agent is
better. A task removed with `kiai rm` is no longer counted.
`kiai stats --json` prints the same as JSON.

The autopilot takes two things from this record:

- **When to stop plan B.** With `:remix "auto"`, once the last 5 plan Bs
  that a model on this computer made in the project were decided and none
  was kept, kiAI gives that model no more copies: checking an attempt that
  is not kept spends an agent's tokens for nothing. `kiai stats` then says
  so beside the count.
- **A tie between agents.** An agent with 3 or more finished tasks in a
  role (the work, a check, or a judgment) whose median time is over 1.5
  times that of the fastest agent so measured counts as slower in that
  role. It weighs half a point, where one task an agent is busy with
  weighs 10: it decides only between agents the autopilot would otherwise
  choose alike. An agent not yet measured, or measured alone, is never
  called slower.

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
it can run.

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
subfolder), and no agent can write to them; kiAI itself writes notes only
where `:grow` says (see [Lessons](#lessons)), and not at all unless you set
it. Folders whose names start with a dot, such as `.obsidian` and `.trash`,
are left out.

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

### Lessons
A lesson is one sentence that whoever works on the project next should
follow. kiAI keeps three sorts of them:

| Sort | Where it is kept | Ids |
|---|---|---|
| Your own, for all your projects | `~/.kiai/lessons.md`, one a line, as `- lesson`. You may edit the file by hand | `Y1`, `Y2`, … by their order in the file |
| Taught to this project | A record of the project memory, of the kind lesson (`.kiai/memory/lesson/L1.md`), which you commit with the code | `L1`, `L2`, … |
| Learned by kiAI | The same kind of record, with the autopilot run as its author | `L1`, `L2`, … |

```sh
kiai lesson "Keep the output of --json as it is"     # for this project
kiai lesson "Write commit messages in English" --all # for all your projects
kiai lesson list                                     # yours, then the project's
kiai lesson drop L2
```

In Emacs, `C-c k L` (`M-x kiai-lesson`) asks for the lesson; with a prefix
argument (`C-u C-c k L`) it is for all your projects. In the agent shell,
`+TEXT` teaches one to this project. A lesson is kept on one line, 200
characters at most, and one that is there already is not added again.
`kiai lesson drop` retires a lesson of the project: its record stays, with
the status `retired`, and it is given to no one. For one of your own, it
removes the line from the file, and the ones after it get new numbers.
`C-c k m` lists the lessons of the project with the other records.

The autopilot learns a lesson when a check or a judge sent the work of a run
back and the work was then merged. kiAI records the first line of what was
sent back that names a problem, with the report and the changed files in the
record. Then the model on your computer, when it is ready, is asked to word
it as a rule in one sentence; the check's words stay in the record. This
spends no tokens of an agent in the cloud. Tests that failed are not a
lesson, and nothing is learned when the implementer answered that nothing
needs to change, changed nothing, and the check then passed.

Who is told:

- The implementer of an autopilot run, in its prompt (and an agent that
  remixes its work): your own lessons, the newest five; those taught to the
  project, the newest five; and those kiAI learned that share words with the
  issue, `:give` at most.
- Every task that gets the brief of the project memory, at its start:
  eight lessons at most, with a line that says how many more there are.
- Tasks that check or judge other work (the check and the judge of the
  autopilot, the one that picks between two attempts, the one that resolves
  a conflict, reviews of pull requests) get the brief without the lessons:
  they look at the work as it is.

Agents can read lessons, with `memory_search` and `memory_get`. They cannot
write them: `memory_add` and `memory_update` refuse a record of the kind
lesson, so that what one agent says is not handed to the next as a rule.

```elisp
(:lessons (:learn t          ; :false: learn nothing from what checks sent back
           :give 3           ; learned lessons an implementer gets; 0: none
           :writer "local")) ; who words a learned lesson; "off": the check's words
```

`:writer` is used only if it names an agent on your computer that is
ready; otherwise the check's words are kept.

With `:grow` in `:brain`, kiAI also writes what it learned as notes:

```elisp
(:brain (:paths ("~/Documents/Notes")
         :grow "~/Documents/Notes/kiAI"))
```

Each project gets a folder of its own there, named after the project's
folder, with two notes. `lessons.md` gets a line for each lesson taught to
the project or learned in it: the date, the id and the lesson.
`journal.md` gets each entry of the journal that was recorded: its date and
the sentences written, or, with no writer, the first lines of the facts.
kiAI only appends to these two notes. It never deletes or rewrites a note,
so the line of a lesson you dropped stays, and it writes nothing when
`:grow` is not set. Your own lessons (`--all`) are not written there. When
the folder is inside one of `:paths`, as above, `kiai brain` and
`brain_search` find these notes from every project.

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
`kiai-create-task`, `kiai-request`, `kiai-pipeline`, `kiai-dispatch-add`,
`kiai-local-agent`, `kiai-memory-add`, `kiai-memory-update`, `kiai-call`.

A request of your own is one form. `kiai-define-request` makes a command
that asks an agent about where you are, and can put it into the list of
`?`. `kiai-explain`, `kiai-find-bugs` and `kiai-write-tests` are written
this way, in `emacs/kiai.el`:

```elisp
(kiai-define-request my-rename-ideas
  "Ask for better names in the code at point."
  :prompt "Suggest better names for what this code defines. Change no file."
  :agent local          ; the model on this computer; or "claude", or leave it out
  :key "N")             ; C-c k ? N, and M-x my-rename-ideas
```

What goes with the question is `kiai-context`: the file and line, the
region if there is one, and otherwise the text of the function around
point, when it has at most `kiai-context-defun-lines` lines (80). So the
agent has the function in its request, and need not read the file to see
it.

`kiai-pipeline` puts tasks in a row. Each starts when the one before it
ends, and is given its report:

```elisp
(kiai-pipeline
 '("Add a --json flag to the report" :role "implementer")
 '("Review the change" :agent "local" :role "reviewer"))
```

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
| `emacs/kiai-journal.el` | The journal: what happened in the project, gathered by kiAI and written by the model on your computer |
| `emacs/kiai-lesson.el` | Lessons: what you taught and what the autopilot learned, given to the next agent |
| `emacs/kiai-review.el` | Reviews of pull requests, on demand or as they come |
| `emacs/lisp/` | `C-c k` and the menu (`kiai-editor.el`), the setup check (`kiai-doctor.el`) |
| `emacs/test/` | ERT tests |
| `macos/` | The app's launcher (`launcher.c`) and About text |
| `scripts/make-app.sh` | Builds kiAI Emacs.app |
| `scripts/fake-agent.py` | A test agent that speaks ACP without any AI |
| `scripts/fake-llama.py` | A test stand-in for llama-server, without any model |
| `scripts/fake-gh.py` | A test stand-in for the GitHub CLI |
| `scripts/demo/` | The demo video of the site: the project, the session typed, the recording and the program that draws it |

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


# Against VS Code, on 7 real issues
Measured on the Mac below on 23 December 2026, with
`scripts/bench-real/run.py`. The project is
[sqlparse](https://github.com/andialbrecht/sqlparse) 0.5.5, an SQL parser
for Python in wide use (4,146 lines in 21 files, and 482 tests), with 7
issues of its tracker that its maintainers fixed after that release, word
for word (`scripts/bench-real/`). Four of the fixes change the same file.
Both sides use the same AI for the work: the `claude` program of the
Claude Code extension for VS Code (2.1.353), with the Opus model, on all
7 issues at once.

- **VS Code with Claude Code**: a session for each issue, each in a git
  worktree of its own, as in the six issues below: the developer runs the
  tests, sends the failures back (3 rounds at most), merges, and asks
  Claude to resolve conflicts. A script plays the developer: it acts at
  once and does not read the code.
- **kiAI**: the issues are in the project memory, and the developer runs
  `kiai auto --agent claude` once. Codex (0.171.0) checks each change,
  the model on this computer judges it, and kiAI merges. Codex ran at
  the reasoning effort of its user's settings, the highest, in runs 6, 8
  and 9, and at medium (`:effort (:verifier "medium")`) in runs 10, 11
  and 12.

The two sides of a run ran at the same time on this Mac, which other
programs kept busy: its load average over one minute had a median of 38
to 70 on each side of each run, and peaks of 303 to 826. Set a time
beside the other side of the same run, not beside another run.
Afterwards, 21 hidden
tests taken from the maintainers' fixes, which neither side saw, say
which issues are done, and `regress.py` runs each merged tree on 1,020
SQL inputs (the project's own, and 563 written for the issues by an
agent that saw no side's work), against the base and against the base
with the maintainers' 7 fixes.

| | VS Code (runs 6, 8, 9) | kiAI, checks at the highest effort (runs 6, 8, 9) | VS Code (runs 10, 11, 12) | kiAI, checks at medium effort (runs 10, 11, 12) |
|---|---|---|---|---|
| The developer's actions | 31, 34, 31 | 1, 1, 1 | 32, 31, 32 | 1, 1, 1 |
| Times the developer was needed after starting the work | 19, 18, 21 | 0, 0, 0 | 19, 19, 19 | 0, 0, 0 |
| Hidden tests passed, of 21 | 21, 21, 21 | 21, 21, 21 | 21, 21, 21 | 21, 21, 21 |
| The project's own tests that fail on the merged code | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 |
| New crashes, of 1,020 inputs | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 | 0, 0, 0 |
| Inputs, of 1,020, whose result differs where the base and the maintainers' fixes agree | 2, 3, 2 | 2, 2, 2 | 2, 2, 2 | 4, 4, 2 |
| Times a check sent work back | no checks | 1, 2, 2 | no checks | 1, 0, 0 |
| Time until 6 of 7 issues were merged, minutes | 9.8, 20.5, 18.0 | 8.8, 26.1, 29.1 | 24.8, 13.6, 13.2 | 20.8, 15.0, 10.0 |
| Time until the last issue was merged, minutes | 11.8, 27.7, 27.6 | 53.9, 77.1, 33.8 | 29.7, 22.4, 14.9 | 30.0, 19.7, 13.4 |
| Claude's tokens | 9.2 M, 12.9 M, 9.8 M | 8.9 M, 10.0 M, 9.1 M | 12.6 M, 8.8 M, 9.4 M | 8.4 M, 6.8 M, 7.1 M |
| Codex's tokens | none | 2.3 M, 3.1 M, 2.3 M | none | 1.2 M, 0.8 M, 0.9 M |
| The local model's tokens, on this computer | none | 1.14 M, 0.02 M, 0.03 M | none | 0.02 M, 0.02 M, 0.02 M |
| Memory of the agents, at most, GB | 1.1, 1.0, 1.1 | 2.7, 3.0, 2.4 | 1.2, 1.2, 1.3 | 2.6, 2.1, 2.8 |
| Memory of the local model, at most, GB | none | 4.8, 5.3, 3.2 | none | 4.2, 2.7, 2.6 |

- **Hand it over.** In VS Code, the developer acted 31 to 34 times in
  each run: 7 prompts, 14 test runs, 7 merges and 3 to 6 requests to
  resolve conflicts, and was needed 18 to 21 times after starting the
  work. In kiAI: one `kiai auto`, and no run stopped for the developer.
- **The same on every test, and no better.** Every run of both sides
  passed the 21 hidden tests and the project's own tests, and the
  merged code raised an error on none of the 1,020 inputs that the code
  with the maintainers' fixes handles. One agent with only the issue texts
  also passes every hidden test: this suite cannot show one way of
  working doing better, only worse. On the 1,020 inputs, the results
  changed where the base and the maintainers' fixes agree on 5 inputs
  in these runs, and each was read
  ([`scripts/bench-real`](scripts/bench-real/README.md)): two
  `REPEAT … END REPEAT` blocks that every tree of both sides now keeps
  whole; one name whose parent changed, in VS Code's run 8; and
  `BEGIN TRAN; …; COMMIT TRAN;` and its `DISTRIBUTED TRANSACTION` form,
  split in three in kiAI's runs 10 and 11, as the base's code means to
  and does not, by a change that also splits a block that calls a
  routine named `work`.
- **What the checks found, and what they missed.** Codex's checks sent
  work back 6 times: 1, 2 and 2 times at the highest effort, and 1, 0
  and 0 times at medium. Each time it named a result that the base and
  the maintainers' fixes agree on and the work changed, though every
  test passed: a block that calls a routine named `work` split in three
  (`BEGIN work(); NULL; END;`), `get_parent_name()` of `db1.table1.a1`
  answering `table1` where it answered `db1`. (Of the 9 results the 6
  checks named, 3 are ones that the maintainers' fixes change too.)
  Each was fixed in one round, and the smaller points went to 5 issues
  for later. The 6 results of that kind were then tried on every merged
  tree: they were still there in 3 of kiAI's 6 trees (1 of 3 at the
  highest effort, 2 of 3 at medium), in runs whose checks did not find
  them, and in 1 of VS Code's 6. The cases come from checks of kiAI's
  work, so this says little about VS Code's trees. What it shows is
  that a check finds some of what the tests do not try, not all of it.
  Since these runs the implementer is told to change only what the
  issue asks for, and a check which program ran the tests: in the
  three runs made with the two texts, none of the 6 results was changed
  ([three more runs of kiAI](#after-the-comparison-three-more-runs-of-kiai)).
- **Conflicts.** Every conflict in these runs was of one kind: both
  sides had added lines at the same place, in the changelog or near the
  end of a file of tests. kiAI joined them itself (23 times in the six
  runs), ran the tests on the result, and went on with no new check
  ([#103]). In VS Code, the developer asked Claude each time.
- **Tokens.** Claude used fewer tokens on the kiAI side in each of the
  six runs. Over the six, 9.9 M of the 12.3 M difference is the
  conflicts: the developer in VS Code asked Claude to resolve them 3 to
  6 times a run, for 1.2 to 2.3 M tokens, and kiAI joined them without
  an agent. The work itself took 7.5 to 10.6 M for VS Code's 7
  sessions, and 6.8 to 9.9 M for kiAI's, with the fixes that the checks
  asked for. Codex made 48 of the 49 checks, and Claude one: 232,000
  to 289,000 tokens a check by Codex at the highest effort and
  97,000 to 131,000 at medium (the median of each run). With Codex's
  added, kiAI used 7.7 to 9.6 M tokens in the cloud at medium, against
  8.8 to 12.6 M in VS Code, and 11.3 to 13.1 M at the highest effort,
  against 9.2 to 12.9 M. The model on this computer made 42 of the 48
  judgments, with no tokens in the cloud (1,938 to 2,419 tokens a
  judgment, in 24 to 80 s; the median of each run); Codex made 5 of
  the others and Claude 1. The model's tokens in the table leave out
  three remixes of runs 8 and 10 that were stopped before they ended,
  which record none.
- **Time.** kiAI adds the checks, and the fixes they ask for. The last
  merge, with VS Code's in the same run in brackets: at the highest
  effort after 53.9 (11.8), 77.1 (27.7) and 33.8 (27.6) minutes; at
  medium after 30.0 (29.7), 19.7 (22.4) and 13.4 (14.9). When a check
  sent work back, it was each time the issue that takes longest to
  implement (in runs 8 and 9 one more as well), and that issue was the
  last to be merged, after its fix (Claude, 3.6 to 28.3 minutes) and a
  second check. In runs 11 and 12 no check sent work back. A check took 247
  to 414 s at the highest effort and 133 to 313 s at medium (the median
  of each run), on a Mac this busy. In these runs Codex ran at the
  effort of its own settings unless `:effort (:verifier "medium")` set
  it for the checks ([#107]). Since then a check runs Codex at medium
  unless `:effort` says otherwise ([#115]).
- **Earlier versions.** kiAI ran 6 more times while this version was
  made, and what a run showed was fixed before the next version ran
  (runs 1 and 2 are of one version). The last merge is given with VS
  Code's in the run of the same number in brackets; in runs 1, 2 and 4
  the two sides did not run at the same time.
  - Runs 1 and 2, 51.5 (17.2) and 18.2 (13.9) minutes: every conflict
    went to an agent, 5 and 7 times, and each merge was checked again.
    Since then kiAI joins lines that both sides added ([#103]).
  - Run 3, 24.2 (20.4) minutes: 6 joins; one wrote a line that two new
    tests began with only once, and cost a round. Since then only lines
    up to a blank line are written once.
  - Run 4, 17.1 (12.6) minutes: Codex hit the usage limit of its plan,
    and 5 issues waited for the developer, who acted 19 times. Since
    then a check or a judge whose agent hits its limit is tried again
    with another ([#104]).
  - Run 7, kiAI only, with Codex still at its limit, 66.7 minutes: no
    issue waited for a person. Claude and the model on this computer
    checked instead, and Claude used 17.2 M tokens.
  - Run 5, 45.3 (21.0) minutes: a one-line fix was sent back twice,
    each time for a rarer case (`user .1table`, then `user .1$col`),
    both of them results that the maintainers' own fix gives too. Since
    then a check after a fix fails the work only for what it was sent
    back for, a failing test or a crash ([#108]): in the six runs
    above, no issue took a second round.
- **Limits.** One project of about 4,000 lines, 7 issues, 3 runs at
  each effort, on one Mac that was busy; the developer in VS Code is a
  script that acts at once, so its times are those of someone who
  watches the work all the time; and the makers of kiAI ran it.

To run it on your computer (it uses your Claude Code and Codex logins):

```sh
cd scripts/bench-real
sh make_base.sh
python3 run.py setup /tmp/real
python3 run.py vscode /tmp/real & python3 run.py kiai /tmp/real; wait
python3 run.py report /tmp/real
python3 regress.py report /tmp/real
```

### After the comparison: three more runs of kiAI
Measured on the same Mac on 24 December 2026, the kiAI side only. VS
Code was not run again, so nothing here sets kiAI beside it. Runs 13, 14
and 15 are the kiAI of runs 10, 11 and 12 with one change ([#115]): the
implementer is told to change only what the issue asks for, and a check
is told which program ran the tests. The checks ran at medium effort,
set by hand as in runs 10 to 12. The Mac was as busy (a load average
with a median of 42 to 75 in each run, and peaks of 322 to 830).

| kiAI only | Runs 10, 11, 12 | Runs 13, 14, 15, with the two texts (implementers told to change only what was asked; checks told which program ran the tests) |
|---|---|---|
| Hidden tests passed, of 21 | 21, 21, 21 | 21, 21, 21 |
| The project's own tests that fail on the merged code | 0, 0, 0 | 0, 0, 0 |
| New crashes, of 1,020 inputs | 0, 0, 0 | 0, 0, 0 |
| Inputs, of 1,020, whose result differs where the base and the maintainers' fixes agree | 4, 4, 2 | 0, 0, 0 |
| Merged trees, of 3, that changed one of the 6 results that checks had named | 2 | 0 |
| Times a check sent work back | 1, 0, 0 | 1, 2, 1 |
| Time until 6 of 7 issues were merged, minutes | 20.8, 15.0, 10.0 | 20.0, 22.4, 10.0 |
| Time until the last issue was merged, minutes | 30.0, 19.7, 13.4 | 45.8, 23.1, 22.0 |
| Claude's tokens | 8.4 M, 6.8 M, 7.1 M | 9.7 M, 2.5 M, 2.0 M |
| Codex's tokens | 1.2 M, 0.8 M, 0.9 M | 1.0 M, 1.1 M, 1.0 M |
| Claude Code | 2.1.353 | 2.1.353, 2.1.357, 2.1.357 |

- **Fewer results changed that no one asked to change.** In the three
  runs, no input of the 1,020 gave another result where the base and
  the maintainers' fixes agree, against 4, 4 and 2 in the three runs
  before; and the 6 results that checks had named in earlier runs were
  as in the base in all three trees, where run 10 had changed 2 of
  them, run 11 4, and run 12 none. Of the 4, 4 and 2 inputs, 2 in each
  run are the two `REPEAT … END REPEAT` inputs, and the other 2 of
  runs 10 and 11 are the `BEGIN TRAN` inputs. A count of 0 also means that the two
  `REPEAT … END REPEAT` blocks, which every tree of the six runs above
  kept whole, are split again as the base splits them. The hidden tests,
  the project's tests and the crashes are as before.
- **Not faster.** The last merge came after 45.8, 23.1 and 22.0
  minutes, against 30.0, 19.7 and 13.4. The checks sent work back 1, 2
  and 1 times, against 1, 0 and 0, and the issues sent back were the
  last to be merged in each run.
- **Only run 13 is like for like with runs 10 to 12.** Claude Code
  went from 2.1.353 to 2.1.357 between runs 13 and 14, and Claude's
  tokens fell from 9.7 M in run 13 to 2.5 M and 2.0 M, with no change
  in kiAI. So the results of runs 14 and 15, and not only their times
  and tokens, are those of kiAI's change and of another Claude Code
  together: only run 13 isolates kiAI's change (0 inputs against 4, 4
  and 2; none of the 6 results changed against 2, 4 and 0). What the
  change in Claude Code does to the results was not measured.
- **The checks found the tests' program.** In runs 10 to 12, the
  transcripts of 19 of the 22 checks by Codex have the error
  `No module named pytest`, from a `python3` that is not the one of
  the tests' virtual environment. In runs 13 to 15, 1 of 25 has it.
- **Plan B, over all 15 runs.** In the records of the 15 runs, the
  model on this computer started 11 remixes, and 1 was kept, in run 1. Six checks of them, by agents in
  the cloud, took 5.3 M tokens; in run 13, Claude checked a remix that
  had changed nothing in its copy, for 332,000 tokens. So kiAI now
  leaves such a remix out, and starts no plan B on this computer once
  the last 5 of a project were not kept. Neither was in these runs,
  and no run's record had more than 2 remixes, so the rule of 5 would
  not have applied in any of them.
- **Limits.** Three runs each way, one project, one Mac, run by the
  makers of kiAI. The two texts were added together, so the runs do
  not say what each does alone. `kiai stats`, the end of plan B after
  5 not kept, the tie between agents and the default of medium for
  checks were not in these runs: nothing was measured of them.

[#103]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/103
[#104]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/104
[#107]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/107
[#108]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/108
[#115]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/115
[#121]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/121
[#123]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/123
[#133]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/133


### With the model on this computer checking: two runs
Measured on the same Mac on 24 December 2026, the kiAI side only, with
the division of work that is now the default ([#121]): Claude
implements, and the model on this computer checks and judges. Codex was
not among the agents. Run 17 has one change more ([#123]): a check that
goes round in circles is asked for its answer. Beside them are runs 14
and 15 above, the two runs with the same Claude Code (2.1.357), where
Codex checked at medium effort. VS Code was not run again, and the load
of the Mac was not recorded in runs 16 and 17.

| kiAI only | Runs 14, 15: Codex checks | Run 16: the model on this computer checks | Run 17: the same, and a check that goes round in circles must answer |
|---|---|---|---|
| Hidden tests passed, of 21 | 21, 21 | 21 | 21 |
| The project's own tests that fail on the merged code | 0, 0 | 0 | 0 |
| New crashes, of 1,020 inputs | 0, 0 | 0 | 0 |
| Inputs, of 1,020, whose result differs where the base and the maintainers' fixes agree | 0, 0 | 0 | 0 |
| Times work was sent back | 2, 1 (by checks) | 0 | 1 (by the judge) |
| Time until the first issue was merged, minutes | not in the table above | 49.4 | 23.6 |
| Time until the last issue was merged, minutes | 23.1, 22.0 | 58.4 | 39.1 |
| A check, minutes | not in the table above | 47.5 to 56.0 | 20.7 to 37.9 |
| Steps of a check, of 30 | does not apply | 30 in all 7 | 6 to 24 |
| Claude's tokens | 2.5 M, 2.0 M | 1.7 M | 1.8 M |
| Codex's tokens | 1.1 M, 1.0 M | none | none |
| The local model's tokens, on this computer | not in the table above | 4.1 M | 1.4 M |
| Memory of the local model, at most, GB | not in the table above | 10.5 | 11.1 |

- **Fewer tokens in the cloud, and more time.** With Codex out of the
  checks, kiAI used 1.7 and 1.8 M tokens in the cloud, against 3.0 and
  3.6 M (Claude's and Codex's, added from the rounded numbers of the
  table). The last issue was merged after 39.1 minutes in run 17,
  against 22.0 and 23.1: 1.7 to 1.8 times as long. In both runs one
  `kiai auto` started the work and no run stopped for the developer.
- **Why it takes longer.** The 7 implementers were done and tested
  within 4.5 minutes in run 16 and 8.1 in run 17, and each check began
  when its work had passed the tests. The 7 checks and the judgments
  then share a model that answers 2 at a time, and wrote about 6
  tokens a second in run 16.
- **Run 16 showed checks going round in circles.** All 7 checks ran to
  the limit of their steps (30) and were then asked for their answer.
  After their first steps they repeated themselves: one had 28
  commands refused, 27 of them the same one (5 of the 7 had 15 to 28
  commands refused), and one read the same file 30 times. So the 47.5
  to 56.0 minutes are what 30 steps
  cost, not what a check needs. Since [#123], a check that had 8
  commands refused, or made one call 6 times, is asked for its answer
  with no tools: in run 17 the checks ended after 6 to 24 steps.
- **What the checks found.** In run 16 the 7 checks passed the work and
  sent nothing back. In run 17 they passed it too, and the judge sent
  one issue back, saying the change did not reach the place of the
  error; the implementer answered that this was mistaken and changed
  nothing, and the judge, asked again, said merge. Each run left smaller points in 6
  issues for later. In runs 14 and 15, Codex's checks sent work back 2
  and 1 times. A check on this computer may not run commands of its
  own, only the tests and git commands that read, so it cannot try an
  input as Codex's checks did. Two runs cannot say how much less it
  finds.
- **Limits.** Two runs, of two versions of kiAI, on one project, on one
  Mac, by the makers of kiAI; the time is for 7 issues at once on a
  model that answers 2 at a time, and says little about fewer issues.
  In run 16, the person measuring started an eighth run by mistake and
  stopped it after 71 s; the 116,310 tokens of Claude's task for it are
  left out of the table.

### With the check handed the diff: four runs
Measured on the same Mac on 25 December 2026, the kiAI side only, with
the same division of work: Claude implements (Claude Code 2.1.358), and
the model on this computer checks and judges. What changed is how it
checks ([#133]). In run 18 kiAI put the diff into the check's request,
and the check kept its tools. In runs 19 to 21 a check whose whole diff
fits answers at once from it, with no tools, as a judgment does; it
writes what it found first and its verdict last. Run 21 is the code as
it was merged; runs 19 and 20 had one sentence less in the check's
instructions, and one line more that told it what to run. VS Code and
Codex were not run again, the load of the Mac was not recorded, and the
memory of the model was not sampled.

| kiAI only | Run 18: the diff in the request, tools kept | Runs 19, 20, 21: the check answers from the diff |
|---|---|---|
| Hidden tests passed, of 21 | 21 | 21, 21, 21 |
| The project's own tests that fail on the merged code | 0 | 0, 0, 0 |
| New crashes, of 1,020 inputs | 0 | 0, 0, 0 |
| Inputs, of 1,020, whose result differs where the base and the maintainers' fixes agree | 0 | 0, 0, 0 |
| Times the developer was needed after the start | 1 | 0, 0, 0 |
| Times work was sent back | 2 (by the check, by the judge) | 0, 1 (by the check), 0 |
| Time until the first issue was merged, minutes | 6.8 | 2.6, 2.4, 2.7 |
| Time until the last issue was merged, minutes | 43.7 | 5.8, 11.4, 6.2 |
| A check by the model on this computer, minutes | 2.8 to 21.0 | 0.3 to 2.6 |
| Claude's tokens | 2.2 M (2.0 M the implementers) | 1.7 M, 1.8 M, 1.7 M |
| The local model's tokens, on this computer | 2.7 M (1.0 M the checks and judgments) | 43 k, 46 k, 40 k |

- **Minutes, not tens of minutes.** In runs 19 to 21 the last of the 7
  issues was merged after 5.8, 11.4 and 6.2 minutes, against 39.1 in
  run 17, and against 22.0 and 23.1 with Codex checking (runs 14 and
  15, with Claude Code 2.1.357). A check took 0.3 to 2.6 minutes, where
  it took 20.7 to 37.9 in run 17. In run 20, 6 issues were merged
  within 7.1 minutes; the seventh waited for its implementer, which
  took 10.0 minutes.
- **The tokens in the cloud stay at 1.7 to 1.8 M.** Only the
  implementers use the cloud; with Codex checking it was 3.0 and 3.6 M.
  The model on this computer read and wrote 40 to 46 k tokens in a run,
  where it used 1.4 M in run 17.
- **Why run 18 was not enough.** With the diff in its request and its
  tools kept, 6 issues were merged within 19.1 minutes, but the checks
  still read files again and again (up to 21.0 minutes). On the
  seventh issue the check wrote `VERDICT: FAIL` first and then took its
  objections back, naming no input that fails; that verdict stood. The
  implementer changed nothing, and the second check failed it again.
  Meanwhile kiAI had the local model implement a copy of its own;
  Claude checked that copy and passed
  it, kiAI kept it, and Claude, as judge, said not to merge it. Asked
  to fix it, the local model stopped with an error, and the run
  stopped for the developer after 43.6 minutes, who ran the tests and
  merged the work, as the rules of the comparison say. So in run 18
  one implementer was the local model, and one check and one judgment
  were Claude's. So the
  check now writes what it found before its verdict, a problem counts
  only with the input or the test that goes wrong, and the last verdict
  in the answer is the one kiAI reads.
- **Does a check that only reads the diff find anything?** We handed
  it 5 changes that pass the project's tests and fail the hidden ones,
  wrong on purpose, 4 times each: the fix of another issue (two of
  them), a test marked as expected to fail with no fix, and two fixes
  that compare with the very input of the report. It failed 17 of the
  20; the 3 it passed are one of the fixes that compare with the
  reported input. Handed the 7 fixes run 19 merged, twice each, it
  passed 12 of the 14, and failed 2 that are right. In 4 of the 20
  answers the verdict was missing and came with the second request.
  In the three runs the checks sent work back once (run 20): the
  implementer answered and changed nothing, and the next check passed
  it.
- **Limits.** One run of the first form and three of the second, on
  one project, on one Mac, by the makers of kiAI, with a newer Claude
  Code (2.1.358) than runs 14 to 17 (2.1.357). The check sees the diff
  and 15 lines around each change, and nothing else: it cannot run the
  code or read the rest of a file. The 20 wrong changes are 5 kinds we
  wrote ourselves, small and plain; they say little about a subtle
  bug. A diff longer than 24,000 characters is not handed over whole,
  and such a check reads with its tools as before, which no run here
  measured.

### Against Claude Code asked once: three runs
Measured on the same Mac on 27 December 2026, to answer a fair
objection to the comparison above: Claude Code can be asked once, too.

- **Claude Code alone, asked once** (`run.py solo`): one session of
  the `claude` program (Claude Code 2.1.358, the Opus model), given
  the 7 issues, told to fix each, to run the tests and to commit each
  on main, and told that nobody will answer. It may edit files and run
  commands without asking, and may start subagents. What it committed
  is what is scored.
- **kiAI**: `kiai auto --agent claude` once, with the same program
  and model doing the work, and the model on this computer checking
  and judging, as it is by default.

The two sides of a run ran one after the other, Claude Code alone
first each time. Neither saw the hidden
tests, and both were told not to look the project up online.

| | Claude Code asked once (runs 22, 23, 24) | kiAI (runs 22, 23, 24) |
|---|---|---|
| The developer's actions | 1, 1, 1 | 5, 1, 1 |
| Issues done, of 7 | 7, 7, 7 | 7, 7, 7 |
| Hidden tests passed, of 21 | 21, 21, 21 | 21, 21, 21 |
| The project's own tests that fail at the end | 0, 0, 0 | 0, 0, 0 |
| New crashes, of 1,020 inputs | 0, 0, 0 | 0, 0, 0 |
| Inputs, of 1,020, whose result differs where the base and the maintainers' fixes agree | 2, 1, 0 | 0, 0, 0 |
| Time until the last issue was committed or merged, minutes | 2.5, 2.6, 2.4 | 22.0, 4.9, 4.4 |
| Time until the session ended, or kiAI's last run ended or stopped, minutes | 3.0, 3.1, 3.4 | 21.2, 4.9, 4.4 |
| Claude's tokens | 0.53 M, 0.67 M, 0.64 M | 2.5 M, 1.9 M, 1.7 M |
| The local model's tokens, on this computer | none | 1.61 M, 0.04 M, 0.04 M |
| Rounds of fixes after a check | no checks | 4, 0, 0 |

- **Claude Code alone was faster and used fewer tokens, in every
  run.** One session reads the project once and fixes the 7 issues one
  after another in about 3 minutes. kiAI starts 7 sessions, each of
  which reads the project, and then waits for the checks: 2.7 to 4.8
  times the tokens, and 1.3 to 7 times the time (the last row of times).
- **The results were the same on every test.** All six sides passed
  the 21 hidden tests and the project's own. The 3 inputs whose result
  changed on Claude Code's side are two `REPEAT … END REPEAT` blocks,
  which earlier runs of both sides changed in the same way, and one
  input of the project's own tests; none was a crash. This suite
  cannot show one way of working doing better, only worse.
- **One of kiAI's runs stopped for the developer.** In run 22 the
  check failed the work on one issue three times; twice the
  implementer answered that nothing was to fix. The run stopped for a
  person after 3 rounds, and the developer ran the tests twice, had a
  conflict resolved (0.17 M of that run's 2.5 M tokens of Claude) and
  merged: 4 more actions, and 22.0 minutes. About half of that time
  was plan B: from the third failed check the model on this computer
  fixed a copy of the work, for 10.7 minutes and 1.55 M of its own
  tokens, and ended having changed nothing. The other 6 issues of that
  run were merged within 9.6 minutes.
- **What the check did.** In the 21 changes of the three runs the
  check sent work back 4 times, on 2 issues of run 22, and recorded
  smaller points as 16 issues for later. One of the 4 led to a change
  of the code, which the implementer called partly right. To the other
  3 the implementer answered, with reasons, that the check was
  mistaken, and changed nothing; after one of those answers the next
  check passed. No hidden test and none of the 1,020 inputs shows
  that a check improved a result.
- **Limits.** Three runs, one project, one Mac, measured by the
  makers. The 7 issues are small, and four of them touch one file: a
  single session holds all of that at once. Larger issues, more of
  them, or work that does not fit one session were not measured, and
  nothing here says kiAI does better there.

# Against VS Code, on six issues
Measured on the Mac below on 23 December 2026, with
`scripts/bench-backlog/run.py`. The project is a small Python program, a
household ledger (`ledger/`: 3 modules, 10 tests), with six issues written
as a person files them: export to CSV, amounts with separators and a yen
sign, a monthly summary, dates that do not exist, filters by date, and a
budget (`scripts/bench-backlog/issues/`). Both sides use the same AI for the
work: the `claude` program of the Claude Code extension for VS Code
(2.1.353), with the Opus model. On both sides the six issues are worked on
at once.

- **VS Code with Claude Code**: a session for each issue, each in a git
  worktree of its own. When a session ends, the developer runs the tests and
  sends the failures back (3 rounds at most), merges the change as one
  squashed commit, and asks Claude to resolve conflicts. A script plays the
  developer: it acts at once and does not read the code.
- **kiAI**: `kiai auto ISSUE --agent claude` for each issue. kiAI has each
  change checked and judged by another agent, sends back what a check
  finds, and merges. When a run stops for a person, the developer merges it
  as on the other side. kiAI ran twice with the model on this computer
  among its agents, and once with Claude and Codex only; then three times
  with plan B ([#92]), with the model on this computer judging and
  remixing, and checking only when the agents in the cloud were busy
  (twice, in the first run; since then a check prefers them more).

Afterwards, 18 hidden tests (`scripts/bench-backlog/hidden/`), which neither
side saw, say which issues are done, and 40 crash probes
(`scripts/bench-backlog/probe.py`) try what a user could do wrong.

| | VS Code + Claude Code (2 runs) | kiAI, with the local model (2 runs) | kiAI, Claude and Codex only (1 run) | kiAI with plan B, with the local model (3 runs) |
|---|---|---|---|---|
| The developer's actions | 28, 28 | 10, 6 | 6 | 6, 10, 9 |
| Times the developer was needed after starting the work | 10, 8 | 2, 0 | 0 | 0, 2, 1 |
| Issues done, by the hidden tests | 6 of 6, 6 of 6 | 6 of 6, 6 of 6 | 6 of 6 | 5 of 6, 6 of 6, 6 of 6 |
| Crashes, of 40 probes | 11, 11 | 0, 10 | 10 | 15, 10, 10 |
| Time until the last issue was merged | 6.0, 5.3 min | 64.2, 62.8 min | 14.3 min | 14.3, 47.3, 32.9 min |
| Claude's tokens | 6.7 M, 6.0 M | 8.0 M, 7.9 M | 9.6 M | 7.8 M, 10.0 M, 10.8 M |
| Codex's tokens | none | 2.7 M, 3.1 M | 3.3 M | 0.9 M, 3.2 M, 1.9 M |
| The local model's tokens, on this computer | none | 3.4 M, 5.9 M | none | 0.6 M, 1.7 M, 0.04 M |
| Memory of the agents, at most | 0.95 GB, 1.2 GB | 2.4 GB, and 10–11 GB for the local model | 2.6 GB | 2.4 GB, and 7.6–8.0 GB for the local model (not measured in the third run) |

- **Actions.** In VS Code: 6 prompts, 12 test runs, 6 merges and 4 requests
  to resolve conflicts, in each run. In kiAI: 6 `kiai auto` commands. In
  its first run, one issue (amounts) used up its 3 rounds and went to the
  developer, who ran the tests, merged it, asked Claude to resolve a
  conflict and ran the tests again; in the other two runs, every issue was
  merged by kiAI. The developer in VS Code is a script that acts at once: a
  person takes longer for each of the 28 actions, so the VS Code times are
  those of someone who watches the work all the time.
- **Crashes.** `probe.py` was written by another agent, which was told to
  read only the starting project and the six issues, not the work on them.
  The kinds of case it should try were given to it after the first runs,
  among them huge amounts, which a check had found crashing in the first
  run. Its 40 cases
  (missing, unreadable or Shift_JIS files, odd amounts and dates, missing
  option values) count Python tracebacks. 3 of them crash the starting
  project already (a missing or unreadable ledger file), and no issue asks
  to fix that. In every kiAI run, a check found that an amount of 4,301
  digits crashed the program, and it was fixed: that is the one crash
  between 11 and 10. In the first run, Codex also found a missing budget
  file, and after the fixes no probe crashed the merged code; in the other
  two, no check asked about missing, unreadable or Shift_JIS files, which
  are the 10 crashes left.
- **Time.** On kiAI each change waits for a check and a judgment. A check by
  Codex took 29–135 s (63 s, the median), by the model on this computer
  (Nemotron Cascade-3 30B-A3B in a 2-bit file, 2 at a time) 155 s to 40
  minutes (7 minutes). On the amounts issue, in both runs with the local
  model, Codex passed the work, but other work had reached main meanwhile;
  after kiAI merged it in, the local model checked the whole work again and
  failed it for a problem the code does not have (both were tried). The
  issue was merged 48 and 50 minutes after that. It is fixed: after
  catching up, the check is of the merge, by the agent that passed the
  work when it can run ([#83]). All three runs had the remix and the
  catching up of [#83]. The first had neither the reply limit of the local
  model ([#81]) nor the fixes of [#83] to the checks; the second had [#81]
  and the fix that gives a remix's check the issue, not the check after
  catching up; the run with Claude and Codex only had all of [#83].
- **The runs with plan B.** Each was made after fixing what the one before
  it showed. In the first, two issues reached main at almost the same
  time, and the last merge, filters by date, joined main without a
  conflict, but broke the `export` command merged 39 seconds before it:
  5 of 6 by the hidden tests, and 15 crashes. kiAI now brings what reached the base into the
  work and runs the tests on the two together, conflict or not ([#90]).
  The second ran while other programs kept the Mac very busy (a load
  average of 169 at one reading): Claude's program twice took over 3
  minutes to open a session, two tasks failed, and one issue went to the
  developer. An agent that does not start in time is now started again,
  once. In the third, five issues were merged after 13.1 minutes, and the
  last, filters by date, after 32.9: Codex's checks failed it four times,
  for cases the tests did not try (a date given as `-2026-01-05`, a
  repeated `--since`, an abbreviated `--budget` that no longer worked,
  dates in full-width digits), and with its 3 rounds used up it went to
  the developer.
  The Mac was busy in that run too (load average 17 to 336, median 28).
- **Plan B and the local model.** In the three runs, a remix started 4
  times: 3 times by the model on this computer, once by Codex. Codex's
  copy was kept once, when Claude's program could not start; no copy of
  the local model passed its check first. The local model judged 20
  times, in 19 to 44 s (the median of each run), with 3,700 to 8,300
  tokens a judgment (the average of each run), against 21,500 to 22,700
  for Codex; a check by Codex took 75 to 112 s (the median of each run).
  Asked to resolve conflicts, it resolved 2 of 10 sets in the first two
  runs, and each try kept the work waiting, for up to nearly 2 minutes:
  in the third, and by default now, the implementer resolves them
  ([#91]).
- **Independence.** kiAI gives a check to an agent other than the one that
  did the work, unless that one is much busier: once, in the run with
  Claude and Codex only, Claude checked its own work, in a session of its
  own, while Codex had 5 tasks at work.
- **Memory.** The VS Code side counts the six `claude` programs, not VS Code
  itself (1.1 GB, below); the kiAI side counts the kernel and every agent it
  started, not kiAI Emacs (42 MB).

To run it on your computer (it uses your Claude Code and Codex logins):

```sh
cd scripts/bench-backlog
python3 run.py setup /tmp/bench
python3 run.py vscode /tmp/bench    # VS Code's Claude Code, as above
python3 run.py kiai /tmp/bench      # kiAI; BENCH_KIAI_AGENTS=claude,codex for no local model
python3 run.py report /tmp/bench
```

[#81]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/81
[#83]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/83
[#90]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/90
[#91]: https://github.com/Rhizobium-gits/KiAI-Emacs/issues/91
[#92]: https://github.com/Rhizobium-gits/KiAI-Emacs/pull/92


# Compared with other editors
Measured on one Mac (Apple M4, 24 GB, macOS 27.2.1) on 23 December 2026, with
`scripts/bench-editors.swift`. Each editor opened the same file
(`emacs/kiai-kernel.el`, 120 KB) five times, after one run that was not
counted, as the Dock opens an app, each time with an empty home folder: no
settings, and no extensions but the one named. Other programs were running,
so the times vary from run to run.

| Editor | First window: median (range) | Memory 10 s later: median (range) | App on disk |
|---|---|---|---|
| kiAI Emacs 0.6.0 | 307 ms (269–316) | 42 MB (42–43) | 184 MB |
| GNU Emacs 30.2 | 315 ms (309–326) | 41 MB (41–41) | 275 MB |
| Visual Studio Code 1.147.0 | 384 ms (352–492) | 1,122 MB (954–1,180) | 1,617 MB |
| Visual Studio Code 1.147.0 with Claude Code 2.1.353 | 364 ms (345–389) | 1,064 MB (1,032–1,172) | 1,617 MB, and 352 MB for the extension |

- The time runs from asking macOS to open the editor to its first window.
  kiAI Emacs and GNU Emacs took about the same time, and less than Visual
  Studio Code in every run.
- Memory is the sum, over the editor and every process it started, of what
  Activity Monitor shows in its Memory column. For Visual Studio Code that
  includes its helper processes (the window, the GPU, the extension host).
  kiAI adds about 1 MB to GNU Emacs.
- With the Claude Code extension, Visual Studio Code took no more memory 10 s
  after it opened: the extension starts its `claude` program when you open a
  session. Six of those programs took 0.95 GB and 1.2 GB at most, in the
  two runs above.
- kiAI Emacs.app is smaller than the Emacs.app it is made from because it
  keeps only the build for Apple silicon.
- A project kiAI is connected to has a kernel of its own. On 22 December,
  with 0.5.0, it took 18 MB, and a `kiai` command, as an agent in a
  terminal runs it, answered in 166 ms (the median of 10; 129–227 ms).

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
kiai board [-g]                     the board, in this terminal (-g: in a window of its own)
kiai init                           find the test command, write it to .kiai/config.eld
kiai doctor [--json]                check git, the editor and each agent
kiai up / stop / status             the kernel of the current repository (status is also: kiai ls)
kiai task "PROMPT" [--agent A] [--role R]
kiai plan "GOAL" [--template design-implement-review|research|lead]
kiai compare "PROMPT" --agents claude,codex [--test "CMD"]
kiai send ID "TEXT" | start ID | cancel ID | rm ID
kiai log ID | diff ID | adopt ID    an ID may be cut short; - is the latest
kiai wait ID [--until finished|done|blocked] [--timeout SECS]
kiai mem add KIND "TITLE" ["BODY"] | mem search "Q" | mem brief | mem list [KIND]
kiai lesson "TEXT" [--all]          teach the agents of this project a lesson (--all: of all your projects)
kiai lesson list | lesson drop ID
kiai claims | claim "WHAT" [--who NAME] | release ID
kiai                                write the journal of what happened, and record it
kiai journal [--dry-run] | journal list
kiai issue "TITLE" ["BODY"]         file an issue where kiai auto reads them
kiai issues                         the open issues, and which of them kiai auto leaves out
kiai auto [--wait]                  take on every open issue
kiai auto "GOAL" [--agent A] [--merge ai|human] [--rounds N] [--wait]
kiai auto '#12,#15' [--wait]        the same, for those open issues and no other
kiai auto list | auto log [ID] | auto stop ID
kiai auto wait [ID...]              follow the runs at work, or those named, until they end
kiai stats [--json]                 what kiAI measured in this project, from its own record
kiai sh [-t]                        the agent shell: one short line per action
kiai sh -c "LINE" | sh < FILE       run one such line, or each line of a file
kiai review N [--agent A] | review list
kiai brain "QUERY" [--limit N]      search your own notes, read only
kiai watch [--json]                 stream the kernel's events (--json: one JSON object a line)
kiai completion zsh|bash            completion for your shell
kiai help [all|WORD]                the commands of every day; all of them; those of one WORD
```

`kiai help all` lists everything; `kiai help` (and `kiai` with nothing
after it, outside a git repository) the commands of every day. `kiai wait` exits 0 when the state is reached, 1 if the
task ended some other way, and 2 on timeout; `kiai auto --wait` exits 0 when
every run was merged, and 1 if not. In `kiai auto '#12,#15'` the quotes
keep `#` from your shell, which reads it as the start of a comment; an
issue named that is not open, that a run has taken on already, that has
a label in `:skip-labels`, or that is a record kiAI keeps (its journal)
is an error that names it, and then no run starts. An issue whose run
was stopped is the exception: named, it is taken on again in a new run
(`kiai auto` with no issue named still leaves it out). If that run had
committed, its branch stays, and the new run ships on a branch with its
own id at the end. An issue whose run waits for you is refused until you
stop that run (`kiai auto stop ID`).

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
