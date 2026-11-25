Workspace **2** works on the files in your project.

Every scan in this workspace skips `.git`, `.dart_tool`, `build`, `node_modules`, `.dartforge`, `.fvm` and `.idea`.

## Asset & Font Auditor

Lists every file under `assets/`, `fonts/` and `images/`, largest first:

```text
UNUSED   1.2 MB  assets/images/old_banner.png
used    88.0 KB  fonts/Inter-Regular.ttf
```

A file is marked **UNUSED** (yellow) when neither its path nor its file name appears in any `.dart` file under `lib/` or in `pubspec.yaml`.

When you select an image (`.png`, `.jpg`, `.jpeg`, `.gif`, `.webp` or `.bmp`), the inspector shows a thumbnail. Depending on your terminal it is drawn with an image protocol or with Unicode blocks. Below that, the inspector lists up to 10 `file:line` references in `lib/`.

| Key | Action |
| --- | --- |
| `x` | Delete the selected file. Confirm. |

> **Note:** assets loaded through a computed path, such as `'assets/icons/$name.png'`, contain no literal file name and so show as UNUSED. Check the inspector's reference list before you delete anything.

## Batch File Renamer

Renames many files at once using a regular expression on the **file name** (directories are never changed).

1. Press `p` and enter `regex => replacement`. Use `$1`, `$2`, … in the replacement to insert capture groups:

   ```text
   ^IMG_(\d+)\.PNG$ => photo_$1.png
   ```

2. The list fills with a live preview, `old → new`. A red row would collide with an existing file (or with another rename) and will be skipped.
3. Press `a` twice to apply. The pattern is then cleared.

| Key | Action |
| --- | --- |
| `p` | Set the pattern and show the preview. |
| `a` | Apply all renames that don't collide. Confirm. |

> **Note:** the pattern matches every file in the project, including `.dart` files, and renaming a Dart file does not update the imports that point to it. Anchor the pattern with `^`…`$` to keep it narrow.

## Duplicate File Finder

Finds files with identical contents. Files are first grouped by size, and only files that share a size are hashed (SHA-1), so the scan stays fast on large projects. Empty files are ignored.

Each row is a group, ordered by wasted space:

```text
3 copies   240.0 KB  assets/logo.png
```

The inspector is a dry run: it shows which copy is kept (the first one found) and which would be deleted.

| Key | Action |
| --- | --- |
| `d` | Delete every copy in the group except the first. Confirm. |
