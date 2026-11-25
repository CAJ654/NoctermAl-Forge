Workspace **3** covers day-to-day Git work. The app opens here. If the directory is not a Git repository, each tool says so.

## Staging & Diff

Lists the output of `git status`, one file per row, showing its two-letter status code:

| Colour | Meaning |
| --- | --- |
| green | Fully staged |
| red | Has unstaged changes |
| grey `??` | Untracked |

The inspector shows the staged diff and the unstaged diff under separate headings. For an untracked file it shows the file's contents instead.

| Key | Action |
| --- | --- |
| `s` | Stage the whole file. |
| `h` | Stage only the **next hunk** of the file's unstaged diff. Press it again for the following hunk. |
| `u` | Unstage the file (`git restore --staged`). Your changes in the working tree are kept. |
| `A` | Stage everything (`git add -A`). |
| `c` | Commit what is staged. Type the commit message. |

**Splitting a change into several commits:** press `h` until the inspector's *staged* section holds the first logical change, then press `c` to commit it. Repeat for the next change.

## Branches & Worktrees

Lists local branches, most recently committed first. The current branch is green and marked `*`. Each row shows the upstream branch and the age of the last commit. Linked worktrees appear below the branches in purple (`⎇ worktree`).

For a branch, the inspector shows its last 20 commits. For a worktree, it shows that worktree's `git status`.

| Key | Action |
| --- | --- |
| `o` | Check out the selected branch. |
| `n` | Create a new branch from `HEAD` and switch to it. Type the name. |
| `x` | Delete the selected branch (`git branch -d`, which refuses to delete unmerged branches). Confirm. |
| `w` | Add a worktree for the selected branch. Type a path, for example `../my_app-feature`. |
| `W` | Remove the selected worktree. Confirm. |

## Interactive Rebase

A visual replacement for `git rebase -i`. The list shows the last 10 commits (or fewer if the repository is younger), **oldest first**, each with its planned action:

```text
pick   334ce80  feat: commit 1
drop   266ec33  feat: commit 2
pick   29bda2d  feat: commit 3
squash 4d65bd0  feat: commit 4
pick   c641b69  fix: big file reworded  (reworded)
```

The colours show the plan: red is dropped, yellow is squashed or fixed up, blue is reworded. The inspector shows the selected commit's message and changed files.

Editing the plan changes nothing in Git:

| Key | Action |
| --- | --- |
| `p` | **pick**: keep the commit as it is. |
| `s` | **squash**: merge into the commit above it, combining their messages. |
| `f` | **fixup**: merge into the commit above it, keeping only that commit's message. |
| `x` | **drop**: delete the commit. |
| `e` | **reword**: type a new commit message. |
| `K` / `J` | Move the commit up / down. |
| `z` | Throw the plan away and reload it from `git log`. |

Running it:

| Key | Action |
| --- | --- |
| `a` | Apply the plan. Confirm. |
| `X` | Abort a rebase that stopped part-way (`git rebase --abort`). |

Before applying, note the following:

- Your working tree must be clean. Commit or stash your changes first; otherwise Git refuses and the output says why.
- The first commit in the list can't be squash or fixup because there is nothing above it to merge into. The app blocks this.
- If a commit conflicts, the rebase stops and the output shows Git's message. Resolve the conflict in your editor, then run `git rebase --continue` in a shell, or press `X` to go back to where you started.
- The rebase rewrites commit hashes. Don't rebase commits you have already pushed to a shared branch.
