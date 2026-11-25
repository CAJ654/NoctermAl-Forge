NoctermAl-Forge is a terminal workspace for Dart and Flutter projects. Its header bar reads **◆ DartForge**. It opens one project directory and gives you 18 tools for dependencies, assets, Git, CI, releases, billing and local AI. The tools are grouped into five workspaces, and every tool works the same way.

## Requirements

- Dart SDK 3.12 or newer.
- A terminal that supports colour and mouse input, such as Windows Terminal, the VS Code integrated terminal, iTerm2 or WezTerm. The VS Code *Debug Console* does not work because it can't send keypresses.
- Some tools need other programs. See [Configuration & Data](../topics/Configuration%20&%20Data-topic.html). Tools whose program is missing show a message, and everything else keeps working.

## Starting the TUI

From the repository folder:

```bash
dart pub get
dart run bin/dartforge.dart                  # open the current directory
dart run bin/dartforge.dart C:/code/my_app   # open another project
```

If you use it often, build a native executable:

```bash
dart compile exe bin/dartforge.dart -o dartforge.exe
./dartforge.exe C:/code/my_app
```

If the directory doesn't exist, the program prints `dartforge: directory not found` and exits with code 64.

## The screen

```text
 ◆ DartForge  1 Dependencies & SDK  2 Repo & Assets  [3 Git & History] ...   my_app ⎇ main
    [Staging & Diff]  Branches & Worktrees  Interactive Rebase
┌─ Staging & Diff (4) ──────────┐┌─ Inspector ──────────────────────────────┐
│▶ M  lib/main.dart             ││Green = staged, red = unstaged, ...       │
│   ?? lib/new_widget.dart       ││                                          │
│                               ││── unstaged ──                            │
│                               ││@@ -1,4 +1,5 @@                           │
│                               ││+import 'package:flutter/material.dart';  │
└───────────────────────────────┘└──────────────────────────────────────────┘
 s stage  h stage next hunk  u unstage  A stage all  c commit
 1-5 workspace · tab/[ ] tool · ↑↓/jk select · pgup/pgdn scroll · r refresh · / or ctrl+p palette · q quit
```

From top to bottom:

1. **Workspace bar.** Shows the five workspaces, with the active one highlighted. The project name and current Git branch are on the right.
2. **Tool bar.** Shows the tools in the current workspace.
3. **List pane (left).** Shows the rows the current tool works on: files, branches, packages, runs, and so on. The selected row is marked `▶`.
4. **Inspector (right).** Shows the tool's help text in grey, then details for the selected row, then an **output** section with the result of the last action. In diffs, added lines are green, removed lines red and hunk headers purple.
5. **Action line.** Lists the current tool's action keys.
6. **Status line.** Shows navigation hints, or what is happening right now. It turns yellow while something runs and red while waiting for you to confirm.

The app opens on **Git & History › Staging & Diff**.

## A first session

1. Edit a file in your project, then start the TUI. The file appears in **Staging & Diff** in red.
2. Press `h` to stage the first hunk of its diff, or `s` to stage the whole file.
3. Press `5` to open **AI & Sandbox Lab**. On **Commit & PR Reviewer**, select *Commit message from staged diff* and press `g`. The local model writes a message.
4. Press `c`, then `c` again to confirm. The commit is created with that message.
5. Press `4`, then `Tab` to open **Changelog Drafter** and see your commit in the draft release notes.

Next: [Navigation & Keys](../topics/Navigation%20&%20Keys-topic.html).
