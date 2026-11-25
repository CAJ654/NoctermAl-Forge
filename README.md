# NoctermAl-Forge

A terminal project, Git & AI release cockpit for Dart/Flutter developers, built on [Nocterm](https://pub.dev/packages/nocterm).

NoctermAl-Forge points at one project directory and gathers 18 tools into five workspaces. Every tool works the same way: a list on the left, an inspector on the right and keyed actions in the footer.

Run Command

```bash
dart pub get
dart run bin/dartforge.dart [project-dir]     # defaults to the current directory
dart compile exe bin/dartforge.dart -o dartforge   # optional native binary
```

## Workspaces

| Key | Workspace | Tools |
| --- | --- | --- |
| `1` | Dependencies & SDK | pubspec Manager (`pub outdated`, add/upgrade/remove, pub.dev search) · FVM Switcher · Pub Cache Cleaner |
| `2` | Repo & Assets | Asset & Font Auditor (unused files, image thumbnails) · Batch File Renamer (regex, live preview) · Duplicate File Finder (SHA-1) |
| `3` | Git & History | Staging & Diff (file or hunk) · Branches & Worktrees · Interactive Rebase (pick/squash/fixup/drop/reword/reorder) |
| `4` | CI, Release & Billing | GitHub Actions (`gh`, auto-refresh, re-run failed) · Changelog Drafter (conventional commits) · Cron Visualizer · Time & Invoices |
| `5` | AI & Sandbox Lab | Commit & PR Reviewer · Codebase Q&A · Tool-Call Tracer · Prompt Library (`{{vars}}`) · Git/Linux Tutor |

## Keys

| Key | Action |
| --- | --- |
| `1`–`5` | switch workspace |
| `Tab` / `Shift+Tab`, `]` / `[` | next / previous tool |
| `↑↓` / `j k` | select |
| `PgUp` / `PgDn` | scroll the inspector |
| `/` or `Ctrl+P` | command palette (fuzzy jump to any tool) |
| `r` | refresh the current tool |
| `q` | quit |

The footer lists each tool's own action keys. Mouse clicks work on the tabs and list rows.

**Dry-run first:** a destructive action (delete, prune, rename, rebase, re-run, commit-from-AI) only shows its preview on the first press. Press the same key again to apply it; any other key cancels.

## Optional integrations

If a tool or key is missing, that part says so and the rest of the app keeps working.

- **AI** runs a local transformer model through [Ollama](https://ollama.com), so no API key is needed and no code leaves the machine. The default model is `gemma4:latest`; set `DARTFORGE_MODEL` to use any other pulled model (`ollama pull <model>`), and `OLLAMA_HOST` if the server isn't on `localhost:11434`. Every call is logged to `.dartforge/traces.jsonl`, which the Tool-Call Tracer reads.
- **FVM** needs `fvm` on PATH.
- **GitHub Actions** needs the `gh` CLI, authenticated, with a GitHub remote.
- **Tutor** runs commands with `bash` (Git Bash on Windows) in a throwaway temp directory. That directory is a scratch folder, not a security sandbox.

## Local state

DartForge keeps its state in `<project>/.dartforge/`:

- `time.json`: time-tracking entries
- `invoice-*.md`: generated invoices
- `prompts/*.md`: the prompt library
- `traces.jsonl`: the AI call log

Add `.dartforge/` to the project's `.gitignore` unless you want to commit them.

## Manual

The full user manual is written as dartdoc topics in [`doc/manual/`](doc/manual/). It covers every key, tool, setting and troubleshooting step. To build and browse it:

```bash
dart doc                       # writes doc/api/
dart pub global activate dhttpd && dart pub global run dhttpd --path doc/api
# open http://localhost:8080 → the "Topics" section in the sidebar
```

The Markdown files in `doc/manual/` also read fine on GitHub.

## Development

```bash
dart analyze
dart test        # pure logic (cron, changelog, rename, rebase todo, hunks) + a Nocterm UI smoke test
```

Layout:

- `lib/src/core.dart`: shared project context and the `Tool` model
- `lib/src/logic.dart`: pure functions
- `lib/src/ai.dart`: local model client (Ollama)
- `lib/src/workspaces/*.dart`: one file per workspace
- `lib/src/app.dart`: the shell
