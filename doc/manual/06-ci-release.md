Workspace **4** covers what happens after you commit: CI runs, release notes, scheduled jobs and billing your time.

## GitHub Actions

Lists the 25 most recent workflow runs for the repository, using the [GitHub CLI](https://cli.github.com) (`gh`):

| Icon | Meaning |
| --- | --- |
| `✓` green | Succeeded |
| `✗` red | Failed, timed out or failed to start |
| `○` grey | Cancelled or skipped |
| `●` yellow | Queued or running |

Each row shows the workflow, branch and commit title. The inspector shows `gh run view` for the selected run: its jobs, steps and annotations. The list reloads every 15 seconds while this tool is on screen.

| Key | Action |
| --- | --- |
| `l` | Show the logs of the failed steps in the output. |
| `R` | Re-run only the failed jobs of the selected run. Confirm. |

This needs `gh` installed and signed in (`gh auth login`), and a GitHub remote on the repository. If any of those is missing, the list shows the error from `gh`.

## Changelog Drafter

Lists the commits since the most recent tag (or every commit if there are no tags yet), coloured by [Conventional Commits](https://www.conventionalcommits.org) type: `feat` green, `fix` red, other types blue, non-conventional commits grey.

The inspector shows the draft section that would be written:

```markdown
## 1.2.0 - 2026-11-25

### BREAKING CHANGES
- new config format

### Features
- **git:** hunk staging
- new config format

### Bug Fixes
- crash on empty repo
```

Commit types go under these headings: `feat` under Features, `fix` under Bug Fixes, `perf` under Performance, `refactor` under Refactoring, `docs` under Documentation, and everything else under Other. A scope (`feat(git): …`) is shown in bold, and a `!` after the type also adds the entry to BREAKING CHANGES.

| Key | Action |
| --- | --- |
| `w` | Add the section to the top of `CHANGELOG.md`. Type the version; it starts as `Unreleased`. |

Tag the release afterwards (`git tag v1.2.0`) so the next draft starts from it.

## Cron Visualizer

Lists the `cron:` schedules found in `.github/workflows/*.yml`, plus any expressions you add. Select one to see its five fields and the next 12 times it runs, with weekdays.

| Key | Action |
| --- | --- |
| `n` | Add an expression, for example `*/15 9-17 * * 1-5`. Invalid expressions are rejected with the reason. |

The supported syntax is the standard five fields (minute, hour, day of month, month, day of week), each written as `*`, a value, a list `1,15`, a range `9-17` or a step `*/15` / `0-30/10`. For day of week, both `0` and `7` mean Sunday. If you restrict both day fields, a day matches when either field matches (standard cron behaviour).

> **Note:** run times are shown in your local time, but GitHub Actions runs schedules in **UTC**. Take your offset into account when reading the preview for a workflow file.

Expressions you add with `n` are kept only until you quit.

## Time & Invoices

A simple time tracker for each project. Entries are stored in `.dartforge/time.json`, newest first. A running timer is green and marked `●`. The inspector shows total hours per client.

| Key | Action |
| --- | --- |
| `s` | Start a timer. Type `client: note`, for example `acme: login bug`. Only one timer can run at a time. |
| `t` | Stop the running timer. |
| `x` | Delete the selected entry. Confirm. |
| `i` | Create an invoice. Type `client rate`, for example `acme 95`. |

The invoice is written to `.dartforge/invoice-<client>-<date>.md` as a Markdown table with one row per finished entry, then a total. Hours are rounded to 0.01 h per entry and amounts are calculated in whole cents, so the rows always add up exactly to the total. A timer that is still running is not invoiced.
