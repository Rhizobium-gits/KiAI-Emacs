# kiAI for Visual Studio Code

Use [kiAI](https://github.com/Rhizobium-gits/KiAI-Emacs) from Visual Studio Code.
kiAI runs several AI agents (Claude Code, Codex, a model on this computer) on
one git repository: you hand it issues, it works on each in a git worktree,
runs the tests, has another agent check the work, and merges it.

This extension is a front end to the `kiai` command. It does not contain kiAI:
kiAI Emacs must be installed.

[日本語](README.ja.md)

## What it does

- A **kiAI** container in the activity bar, with four views:
  - **Autopilot**: the runs, with their status, step, round and issue; under
    each run, the lines of its log with their times.
  - **Tasks**: every task with its status, agent and role.
  - **Issues**: the open issues the autopilot would take on: those of GitHub
    when the repository is on GitHub and `gh` runs, else those of the project
    memory (`.kiai/memory`).
  - **Agents**: each agent, and whether it is ready or what it still needs.
- Commands to hand work over, follow it and end it (listed below).
- A status bar item with the number of running tasks and runs, and the number
  of things that wait for you.
- A notification when an agent asks for a permission, with the answers the
  agent offers as buttons.
- Logs, diffs, stats and the journal open as read-only documents. The log of a
  task or a run is read again while it goes on.
- English and Japanese.

Opening a folder asks nothing of kiAI. The kernel of the repository is started
when you open the kiAI view or run a kiAI command, as `kiai` itself does.

## Requirements

- Visual Studio Code 1.90 or later.
- kiAI Emacs 0.6.0 or later, with its `kiai` command. On macOS the command in
  `/Applications/kiAI Emacs.app` is found when `kiai` is not on `PATH`.
- A folder that is a git repository.
- Optional: the GitHub CLI `gh`, for the issues of GitHub.

## Install

Build the package and install it:

```sh
cd vscode
npm ci
npx @vscode/vsce package
code --install-extension kiai-0.6.0.vsix
```

## Settings

| Setting | Default | Meaning |
| --- | --- | --- |
| `kiai.path` | `kiai` | The `kiai` program. A bare name is looked up on `PATH`, and on macOS in kiAI Emacs.app. |
| `kiai.pollInterval` | `3` | Seconds between two readings of the state, while a kiAI view is visible and `kiai watch --json` is not available. |
| `kiai.issues.source` | `auto` | Where the Issues view reads the open issues: `auto`, `memory` or `github`. |

## Commands

| Command | What it runs |
| --- | --- |
| kiAI: Take on every open issue | `auto.issues` |
| kiAI: Take on a goal… | `auto.start` |
| kiAI: Take on this issue | `auto.issues` with that issue only |
| kiAI: Stop run | `auto.stop` |
| kiAI: New task… | `task.create`, after you pick an agent and type the prompt |
| kiAI: Send more to task… | `task.send` |
| kiAI: Cancel task | `task.cancel` |
| kiAI: Delete task | `task.delete` |
| kiAI: Show log | the transcript of a task, or the log of a run |
| kiAI: Show diff | the diff of a task's work |
| kiAI: Adopt task's work | `task.adopt` |
| kiAI: New issue… | `memory.add` with kind `issue`; on a GitHub project you may choose `gh issue create` |
| kiAI: Teach a lesson… | `lesson.add` |
| kiAI: Show lessons | `lesson.list` |
| kiAI: Show stats | `kiai stats` |
| kiAI: Write the journal | `kiai journal` |
| kiAI: Open agent shell | a terminal running `kiai sh` |
| kiAI: Open board in terminal | a terminal running `kiai board`, or `kiai edit -t` when this `kiai` has no `board` |
| kiAI: Doctor | `kiai doctor` |
| kiAI: Answer a permission request… | `permission.respond` |
| kiAI: Refresh | reads the state again |
| kiAI: Stop kernel | `kiai stop` |

Errors of `kiai` are shown as error messages.

## How it follows kiAI

The extension runs `kiai call METHOD JSON` in the workspace folder for
everything it reads or does. For changes it runs `kiai watch --json` and reads
the state again after an event. When that `kiai` prints its events as text, it
reads the state every `kiai.pollInterval` seconds while a kiAI view is visible.
When the watch ends, the kernel has stopped; the views say so and nothing is
asked until you refresh.

With several workspace folders, the first one is used.

## Development

```sh
npm ci
npm run compile
npm test            # node --test, no Visual Studio Code needed
npm run test:vscode # runs inside a downloaded Visual Studio Code; opens a window
```

## License

GPL-3.0-or-later, as kiAI Emacs.
