These keys work in every tool. Each tool's own action keys are listed on the action line at the bottom of the screen and in its workspace page of this manual.

## Global keys

| Key | What it does |
| --- | --- |
| `1` `2` `3` `4` `5` | Switch workspace |
| `Tab` / `Shift+Tab` | Next / previous tool in the workspace |
| `]` / `[` | Next / previous tool (same as above) |
| `↓` `↑` or `j` `k` | Move the selection in the list |
| `PgDn` / `PgUp` | Scroll the inspector |
| `r` | Reload the current tool |
| `/` or `Ctrl+P` | Open the command palette |
| `q` | Quit |

The keys `j`, `k`, `r`, `q`, `/`, `[`, `]` and the digits are reserved, so no tool uses them as action keys.

## Mouse

- Click a workspace or tool name in the top bars to switch to it.
- Click a row in the list to select it.
- Scroll with the wheel over the list or the inspector.

## Command palette

Press `/` or `Ctrl+P` to jump to any tool by name.

1. Type a few letters, for example `cron`, `dup` or `reb`. Matching is fuzzy: the letters must appear in order, but not next to each other. Tools whose own name matches are listed first.
2. Press `↑` / `↓` to choose a match, or click it.
3. Press `Enter` to jump to it, or `Esc` to close the palette.

## Text prompts

Some actions need text, such as a commit message, a package name or a cron expression. These open an input line at the bottom of the screen, showing what is being asked:

```text
 commit message › feat: add settings page_                    enter ok · esc cancel
```

Press `Enter` to run the action, or `Esc` to cancel. Submitting an empty prompt does nothing. Some prompts start pre-filled, for example a reword prompt starts with the current commit subject.

## Confirming destructive actions (dry run first)

Any action that deletes, renames, rewrites history or runs something remote needs two presses:

1. On the **first press**, nothing happens. The status line turns red and reads `DRY RUN — press x again to …`. Where the tool can show one, the inspector shows exactly what would change, for example the files a prune would delete.
2. Press the **same key again** to carry it out.
3. Press **any other key** to cancel. The status line reads `Cancelled.`

Actions that need a selected row say `Select an item first.` when the list is empty or the selected row is only a message.

## Loading and refreshing

A tool loads the first time you open it, not at startup. That keeps scans such as hashing every file for duplicates or calling `pub outdated` from slowing down launch. After that, its data stays as it was until you:

- press `r`,
- run one of its actions (the tool reloads itself afterwards), or
- open **GitHub Actions**, which reloads every 15 seconds while it is on screen.

If you change files outside the TUI, press `r` to see the changes.
