/// NoctermAl-Forge (DartForge): a terminal workspace for Dart and Flutter projects.
///
/// This is the user manual for the TUI. Read the topics in order:
///
/// 1. **Getting Started**: install, launch, the screen layout, a first session.
/// 2. **Navigation & Keys**: global keys, mouse, the command palette, prompts, confirming destructive actions.
/// 3. **Dependencies & SDK** (workspace `1`): pubspec Manager, FVM Switcher, Pub Cache Cleaner.
/// 4. **Repo & Assets** (workspace `2`): Asset & Font Auditor, Batch File Renamer, Duplicate File Finder.
/// 5. **Git & History** (workspace `3`): Staging & Diff, Branches & Worktrees, Interactive Rebase.
/// 6. **CI, Release & Billing** (workspace `4`): GitHub Actions, Changelog Drafter, Cron Visualizer, Time & Invoices.
/// 7. **AI & Sandbox Lab** (workspace `5`): Commit & PR Reviewer, Codebase Q&A, Tool-Call Tracer, Prompt Library, Git/Linux Tutor.
/// 8. **Configuration & Data**: environment variables, the local model, files the app writes, troubleshooting.
///
/// The topics are listed in the sidebar.
///
/// ```bash
/// dart run bin/dartforge.dart [project-dir]
/// ```
///
/// {@category Getting Started}
library;

export 'src/app.dart' show DartForgeApp;
export 'src/core.dart' show Project;
