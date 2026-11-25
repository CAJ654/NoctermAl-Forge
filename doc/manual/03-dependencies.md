Workspace **1** manages packages and the Flutter SDK version.

If `pubspec.yaml` contains `sdk: flutter`, package commands run through `flutter pub`; otherwise they run through `dart pub`.

## pubspec Manager

Lists your direct and dev dependencies from `pub outdated`, one row each:

```text
nocterm                    0.9.0      → 0.9.0
http                       1.2.0      → 1.4.1
```

A yellow row has a newer version available. The inspector shows four versions for the selected package:

| Field | Meaning |
| --- | --- |
| current | The version in `pubspec.lock` |
| upgradable | The newest version allowed by your constraint |
| resolvable | The newest version that works with all your other dependencies |
| latest | The newest version on pub.dev |

If **resolvable** is lower than **latest**, another dependency is holding the package back (a version conflict). The inspector warns you, and also flags discontinued packages.

| Key | Action |
| --- | --- |
| `s` | Search pub.dev. Type a query; the top 15 package names appear in the output. |
| `a` | Add a package. Type `name` or `name:^1.2.0`. |
| `u` | Upgrade the selected package, allowing major versions (`pub upgrade --major-versions`). Confirm. |
| `x` | Remove the selected package. Confirm. |

## FVM Switcher

Lists the Flutter SDKs installed in the [FVM](https://fvm.app) cache, newest first. The version pinned for this project in `.fvmrc` (or the older `.fvm/fvm_config.json`) is green and marked `●`. The inspector shows the SDK's path and its Flutter and Dart versions.

| Key | Action |
| --- | --- |
| `u` | Pin the selected SDK for this project (`fvm use <version> --force`). |
| `i` | Install an SDK. Type a version or channel, for example `3.44.4` or `stable`. |
| `x` | Remove the selected SDK from the cache. Confirm. |

The FVM cache is found through `FVM_CACHE_PATH`, then `%LOCALAPPDATA%\fvm\versions`, then `~/fvm/versions`. If it isn't found, the list shows how to install FVM.

## Pub Cache Cleaner

Lists packages that have more than one version in your global pub cache (`PUB_CACHE`, `%LOCALAPPDATA%\Pub\Cache` on Windows, `~/.pub-cache` elsewhere), together with the version that would be kept. The newest version is always kept.

The inspector is a dry run: it lists every directory that pruning would delete and its size. Sizes are worked out when you select a row, so large packages may take a moment.

| Key | Action |
| --- | --- |
| `p` | Prune old versions of the selected package. Confirm. |
| `P` | Prune old versions of every package. Confirm. |

> **Note:** the pub cache is shared by all your projects. A project locked to a version you pruned downloads it again on its next `pub get`, so you need a network connection then.
