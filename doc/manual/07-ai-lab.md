Workspace **5** holds the AI tools and a practice sandbox.

All AI features run on a **local model served by [Ollama](https://ollama.com)**. Nothing is sent to a cloud service and no API key is needed. To change the model, see [Configuration & Data](../topics/Configuration%20&%20Data-topic.html).

On a typical machine an answer takes 10–30 seconds, longer the first time while the model loads into memory. The status line shows the action's name while it runs.

## Commit & PR Reviewer

Three rows, each a task for the model. The inspector shows the last result; a row turns green once it has a result.

| Row | Input | Output |
| --- | --- | --- |
| Commit message from staged diff | `git diff --cached` | A Conventional Commit message |
| PR description from branch diff | The diff and log against `main` (or `master`, `origin/main`, `origin/master`) | A PR title plus Summary / Changes / Testing |
| Review staged diff | `git diff --cached` | Findings with `file:line`, most serious first |

| Key | Action |
| --- | --- |
| `g` | Generate the selected row. |
| `e` | Edit the first line (the subject) of a result. |
| `c` | Commit the staged changes using the generated commit message (row 1). Confirm. |

The commit flow is: stage in **Git › Staging & Diff**, generate here with `g`, adjust the subject with `e` if needed, then press `c` twice.

## Codebase Q&A

Lists the project's `.dart`, `.md`, `.yaml`, `.yml`, `.json` and `.txt` files (not `pubspec.lock`), each with a `[ ]` checkbox. The inspector shows how many files are selected and a rough token count (characters ÷ 4), followed by the first 40 lines of the highlighted file.

| Key | Action |
| --- | --- |
| `Space` | Select or deselect the file and move down one row. |
| `a` | Ask a question. The selected files are sent in full, with the instruction to answer only from them and to cite paths. |

Keep the selection under about **30,000 tokens**. The local model reads 32k tokens at most, and anything beyond that is cut off without warning.

## Tool-Call Tracer

Lists every AI call the app has made, newest first, read from `.dartforge/traces.jsonl`:

```text
16:29:07  Commit message from staged diff   19876ms  153→11 tok  ok
```

Each row shows the time, task name, how long it took, input→output tokens and the status. Failed calls are red. The inspector shows the full record, including the exact prompt and the answer, which helps when a result looks wrong.

| Key | Action |
| --- | --- |
| `x` | Delete all traces. Confirm. |

Other tools or agents can append lines to the same file to show up here. Each line is a JSON object with the fields `ts`, `name`, `model`, `ms`, `status`, `input_tokens`, `output_tokens`, `prompt` and `output`.

## Prompt Library

Reusable prompt templates, stored as Markdown files in `.dartforge/prompts/`. Two templates are created the first time you open the tool: `explain-diff.md` and `write-tests.md`.

Put variables in a template as `{{name}}`. Three of them are always filled in for you:

| Variable | Value |
| --- | --- |
| `{{project}}` | The project folder name |
| `{{branch}}` | The current Git branch |
| `{{diff}}` | The staged diff |

The inspector lists the template's variables, warns about any that are still unset, and shows a preview of the filled-in prompt.

| Key | Action |
| --- | --- |
| `i` | Set variables. Type `name=value; other=value`, for example `audience=junior; framework=package:test`. Values are kept until you quit and apply to every template. |
| `s` | Send the filled-in prompt to the model. The answer appears in the output. |
| `n` | Create a new template. Type a name, then edit the file in your editor and press `r`. |

## Git/Linux Tutor

Six short exercises, run in a throwaway Git repository created in your system temp folder. The repository starts with one commit and a `notes.txt` file.

1. Create a file
2. Stage & commit
3. Branch
4. Hidden files
5. Search text
6. Undo a commit

Select an exercise to read its task in the inspector, along with the sandbox path and your recent commands. Finished exercises get a green `✓`.

| Key | Action |
| --- | --- |
| `t` | Type a shell command. It runs in the sandbox with `bash` (Git Bash on Windows) and its output appears. If it completes the task, you see `✓ Lesson complete!` |
| `?` | Show a hint (one command that solves the exercise). |
| `z` | Delete the sandbox and start over. Confirm. |

The exercises build on each other, so do them in order.

> **Warning:** commands start in the sandbox folder, but they are not contained. `cd` and absolute paths can reach the rest of your computer, so treat the input line like a real terminal.
