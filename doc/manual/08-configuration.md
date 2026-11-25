All configuration is done with environment variables. If a tool's program is missing, that tool shows a message saying so, and the rest of the app keeps working.

## External programs

| Program | Used by | If missing |
| --- | --- | --- |
| `git` | Git & History, Changelog Drafter, AI reviewer, Tutor | Git tools show *Not a git repository* or an error |
| `dart` / `flutter` | pubspec Manager | The list shows the `pub` error |
| [`fvm`](https://fvm.app) | FVM Switcher | The list shows install instructions |
| [`gh`](https://cli.github.com) | GitHub Actions | The list shows the `gh` error |
| [Ollama](https://ollama.com) | All AI tools | The output reads *AI unavailable: … Start it with `ollama serve`* |
| `bash` (or `sh`) | Git/Linux Tutor | The command output shows the error |

## Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `DARTFORGE_MODEL` | `gemma4:latest` | The Ollama model the AI tools use |
| `OLLAMA_HOST` | `http://localhost:11434` | The Ollama server address. A bare `host:port` also works. |
| `FVM_CACHE_PATH` | see [Dependencies & SDK](../topics/Dependencies%20&%20SDK-topic.html) | Where FVM keeps its SDKs |
| `PUB_CACHE` | platform default | The pub cache that Pub Cache Cleaner scans |

Example (PowerShell):

```powershell
$env:DARTFORGE_MODEL = "gemma:latest"
dart run bin/dartforge.dart C:/code/my_app
```

Example (bash):

```bash
DARTFORGE_MODEL=gemma:latest dart run bin/dartforge.dart ~/code/my_app
```

## Setting up the local model

```bash
ollama pull gemma4:latest   # or any chat model
ollama serve                # skip this if Ollama already runs in the background
```

If the model you set hasn't been downloaded, the output reads *AI error 404 … Pull the model first: ollama pull &lt;model&gt;*.

The app requests a 32k-token context window and turns the model's "thinking" mode off, so short answers come back faster. A model with a smaller window (for example `gemma:latest`, 8k) cuts off long inputs without warning.

## Files the app writes

Everything the app stores lives in `.dartforge/` inside the project you opened:

| Path | Contents |
| --- | --- |
| `.dartforge/time.json` | Time-tracking entries |
| `.dartforge/invoice-*.md` | Generated invoices |
| `.dartforge/prompts/*.md` | Prompt Library templates |
| `.dartforge/traces.jsonl` | The AI call log (full prompts and answers) |
| `.dartforge/rebase-todo`, `reword-*.txt` | Temporary rebase files. They are removed after a successful rebase and kept while a rebase is stopped, because `git rebase --continue` still needs them. |

Add `.dartforge/` to the project's `.gitignore` unless you want to share these files. In particular, `traces.jsonl` holds the full text of every diff and file you sent to the model.

The app also changes these project files, only when you run the action that does it:

- `pubspec.yaml` / `pubspec.lock` (add, upgrade, remove)
- `.fvmrc` (FVM use)
- `CHANGELOG.md` (Changelog Drafter `w`)
- Git history (commit, rebase)
- Files deleted or renamed in the Repo & Assets tools

Tutor sandboxes are created in the system temp folder as `dartforge-sandbox-*`. Press `z` in the Tutor to delete the current one. Sandboxes from earlier sessions stay until your OS cleans the temp folder.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| Keys do nothing | Run the app in a real terminal, not an IDE debug console. |
| A list is out of date | Press `r`. Lists don't update on their own when files change outside the app. |
| AI answers are slow | The first call loads the model, so later calls are faster. Try a smaller model with `DARTFORGE_MODEL`. |
| An AI answer ignores part of a file | The input was larger than the context window. Select fewer files in Codebase Q&A. |
| A rebase stopped | Resolve the conflict and run `git rebase --continue`, or press `X` to abort. |
| A schedule's times look wrong | GitHub cron runs in UTC; the preview shows local time. |
