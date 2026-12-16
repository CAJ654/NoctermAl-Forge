import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core.dart';
import '../logic.dart';

String get _home => Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '.';
String get _localAppData => Platform.environment['LOCALAPPDATA'] ?? _home;

Workspace dependencies(Project proj) {
  final dart = proj.file('pubspec.yaml').existsSync();
  final tools = [
    if (dart) _pubspec(proj),
    if (proj.file('package.json').existsSync()) _npm(proj),
    if (_pyManifests(proj).isNotEmpty) _pip(proj),
    if (dart || proj.file('.fvmrc').existsSync()) _fvm(proj),
    if (dart) _pubCache(proj),
  ];
  if (tools.isEmpty) {
    tools.add(Tool('Dependencies',
        help: 'Supported manifests: pubspec.yaml (Dart/Flutter), package.json (npm), pyproject.toml / requirements.txt (pip).',
        load: () async => const [Item('No supported manifest (pubspec.yaml, package.json, pyproject.toml, requirements.txt) here.', color: dim)],
        inspect: (it) async => it.label));
  }
  return Workspace('Dependencies & SDK', tools);
}

List<File> _pyManifests(Project proj) =>
    [for (final n in ['pyproject.toml', 'requirements.txt']) if (proj.file(n).existsSync()) proj.file(n)];

Tool _pip(Project proj) => Tool(
      'pip Manager',
      help: 'Outdated packages from `pip list --outdated`, limited to dependencies declared in pyproject.toml / requirements.txt.\n'
          'Uses the active Python environment (activate your venv before launching).',
      load: () async {
        final r = await proj.run('python', ['-m', 'pip', 'list', '--outdated', '--format=json']);
        if (!r.ok) return [Item('pip failed: ${r.text}', color: red)];
        String read(String n) => proj.file(n).existsSync() ? proj.file(n).readAsStringSync() : '';
        final Set<String> declared;
        try {
          declared = pyDeclared(pyproject: read('pyproject.toml'), requirements: read('requirements.txt'));
        } on Object catch (e) {
          return [Item('Could not parse manifest: $e', color: red)];
        }
        final pkgs = [
          for (final m in (jsonDecode(r.out) as List).cast<Map>())
            if (declared.contains(pyNorm(m['name'] as String))) m
        ];
        if (pkgs.isEmpty) return const [Item('All declared dependencies up to date.', color: green)];
        return [
          for (final m in pkgs)
            Item('${(m['name'] as String).padRight(26)} ${(m['version'] as String).padRight(10)} → ${m['latest_version']}',
                data: m, color: yellow)
        ];
      },
      inspect: (it) async {
        final m = it.data as Map?;
        if (m == null) return it.label;
        return '${m['name']}  (${m['latest_filetype'] ?? 'package'})\n\ninstalled  ${m['version']}\nlatest     ${m['latest_version']}';
      },
      actions: [
        ToolAction('a', 'install', needsItem: false, prompt: 'package[==version]',
            (c) async => (await proj.run('python', ['-m', 'pip', 'install', c.input])).text),
        ToolAction('u', 'upgrade', confirm: true,
            (c) async => (await proj.run('python', ['-m', 'pip', 'install', '-U', (c.item!.data as Map)['name']])).text),
        ToolAction('x', 'uninstall', confirm: true,
            (c) async => (await proj.run('python', ['-m', 'pip', 'uninstall', '-y', (c.item!.data as Map)['name']])).text),
      ],
    );

Tool _npm(Project proj) => Tool(
      'npm Manager',
      help: 'Dependencies from `npm outdated`. Only outdated packages are listed; yellow = upgrade available.',
      load: () async {
        // npm exits 1 when anything is outdated, so parse stdout regardless of exit code.
        final r = await proj.run('npm', ['outdated', '--json', '--long']);
        if (r.out.trim().isEmpty) {
          return [r.code <= 1 ? const Item('All dependencies up to date.', color: green) : Item('npm failed: ${r.text}', color: red)];
        }
        final pkgs = jsonDecode(r.out) as Map;
        String v(Map m, String k) => m[k] as String? ?? '-';
        return [
          for (final e in pkgs.entries)
            () {
              final m = e.value as Map;
              return Item('${(e.key as String).padRight(26)} ${v(m, 'current').padRight(10)} → ${v(m, 'latest')}',
                  data: {'package': e.key, ...m}, color: yellow);
            }()
        ];
      },
      inspect: (it) async {
        final m = it.data as Map?;
        if (m == null) return it.label;
        return '${m['package']}  (${m['type'] ?? 'dependency'})\n\n'
            'current  ${m['current'] ?? '-'}\nwanted   ${m['wanted'] ?? '-'}\nlatest   ${m['latest'] ?? '-'}\n\n'
            'wanted = highest version your semver range allows;\nlatest differing from wanted means a major bump.';
      },
      actions: [
        ToolAction('a', 'add', needsItem: false, prompt: 'package[@version]',
            (c) async => (await proj.run('npm', ['install', c.input])).text),
        ToolAction('u', 'upgrade to latest', confirm: true,
            (c) async => (await proj.run('npm', ['install', '${(c.item!.data as Map)['package']}@latest'])).text),
        ToolAction('x', 'remove', confirm: true,
            (c) async => (await proj.run('npm', ['uninstall', (c.item!.data as Map)['package']])).text),
      ],
    );

Tool _pubspec(Project proj) => Tool(
      'pubspec Manager',
      help: 'Direct + dev dependencies from `pub outdated`. Yellow = upgrade available.\n'
          'resolvable < latest means another constraint blocks the upgrade (a version conflict).',
      load: () async {
        if (!proj.file('pubspec.yaml').existsSync()) return const [Item('No pubspec.yaml in this directory.', color: red)];
        final r = await proj.run(proj.pubTool, ['pub', 'outdated', '--json', '--show-all']);
        if (!r.ok) return [Item('pub outdated failed: ${r.text}', color: red)];
        final pkgs = (jsonDecode(r.out) as Map)['packages'] as List;
        String v(Map pkg, String k) => (pkg[k] as Map?)?['version'] as String? ?? '-';
        return [
          for (final pkg in pkgs.cast<Map>())
            if (pkg['kind'] == 'direct' || pkg['kind'] == 'dev')
              Item('${(pkg['package'] as String).padRight(26)} ${v(pkg, 'current').padRight(10)} → ${v(pkg, 'latest')}',
                  data: pkg, color: v(pkg, 'current') == v(pkg, 'latest') ? fg : yellow)
        ];
      },
      inspect: (it) async {
        final pkg = it.data as Map?;
        if (pkg == null) return it.label;
        String v(String k) => (pkg[k] as Map?)?['version'] as String? ?? '-';
        final blocked = v('resolvable') != v('latest');
        return '${pkg['package']}  (${pkg['kind']})\n\n'
            'current     ${v('current')}\nupgradable  ${v('upgradable')}\n'
            'resolvable  ${v('resolvable')}\nlatest      ${v('latest')}\n\n'
            '${blocked ? '⚠ latest is not resolvable — another dependency constrains it.' : '✓ latest is resolvable.'}'
            '${pkg['isDiscontinued'] == true ? '\n⚠ discontinued on pub.dev' : ''}';
      },
      actions: [
        ToolAction('a', 'add', needsItem: false, prompt: 'package[:constraint]',
            (c) async => (await proj.run(proj.pubTool, ['pub', 'add', c.input])).text),
        ToolAction('u', 'upgrade (major)', confirm: true,
            (c) async => (await proj.run(proj.pubTool, ['pub', 'upgrade', '--major-versions', (c.item!.data as Map)['package']])).text),
        ToolAction('x', 'remove', confirm: true,
            (c) async => (await proj.run(proj.pubTool, ['pub', 'remove', (c.item!.data as Map)['package']])).text),
        ToolAction('s', 'search pub.dev', needsItem: false, prompt: 'search pub.dev', (c) async {
          final res = await getJson(Uri.https('pub.dev', '/api/search', {'q': c.input})) as Map;
          final names = [for (final e in res['packages'] as List) e['package']];
          return names.isEmpty ? 'No results.' : 'pub.dev results for "${c.input}":\n${names.take(15).map((n) => '  $n').join('\n')}\n\nPress a to add one.';
        }),
      ],
    );

Tool _fvm(Project proj) {
  Directory? versionsDir() {
    final env = Platform.environment['FVM_CACHE_PATH'];
    for (final d in [
      if (env != null) p.join(env, 'versions'),
      p.join(_localAppData, 'fvm', 'versions'),
      p.join(_home, 'fvm', 'versions'),
    ]) {
      if (Directory(d).existsSync()) return Directory(d);
    }
    return null;
  }

  String? pinned() {
    final rc = proj.file('.fvmrc');
    if (rc.existsSync()) return (jsonDecode(rc.readAsStringSync()) as Map)['flutter'] as String?;
    final legacy = proj.file('.fvm/fvm_config.json');
    if (legacy.existsSync()) return (jsonDecode(legacy.readAsStringSync()) as Map)['flutterSdkVersion'] as String?;
    return null;
  }

  return Tool(
    'FVM Switcher',
    help: 'Installed Flutter SDKs in the FVM cache. ● = pinned for this project (.fvmrc).',
    load: () async {
      final dir = versionsDir();
      if (dir == null) {
        return const [Item('FVM cache not found. Install FVM: dart pub global activate fvm', color: yellow)];
      }
      final pin = pinned();
      final names = dir.listSync().whereType<Directory>().map((d) => p.basename(d.path)).toList()
        ..sort((a, b) => compareVersions(b, a));
      return [for (final n in names) Item('${n == pin ? '●' : ' '} $n', data: p.join(dir.path, n), color: n == pin ? green : fg)];
    },
    inspect: (it) async {
      final path = it.data as String?;
      if (path == null) return it.label;
      String read(String rel) {
        final f = File(p.join(path, rel));
        return f.existsSync() ? f.readAsStringSync().trim() : '?';
      }

      return 'path   $path\nflutter ${read('version')}\ndart   ${read('bin/cache/dart-sdk/version')}';
    },
    actions: [
      ToolAction('u', 'use for project',
          (c) async => (await proj.run('fvm', ['use', p.basename(c.item!.data as String), '--force'])).text),
      ToolAction('i', 'install', needsItem: false, prompt: 'Flutter version or channel',
          (c) async => (await proj.run('fvm', ['install', c.input])).text),
      ToolAction('x', 'remove SDK', confirm: true,
          (c) async => (await proj.run('fvm', ['remove', p.basename(c.item!.data as String)])).text),
    ],
  );
}

Tool _pubCache(Project proj) {
  Directory hosted() => Directory(p.join(
      Platform.environment['PUB_CACHE'] ??
          (Platform.isWindows ? p.join(_localAppData, 'Pub', 'Cache') : p.join(_home, '.pub-cache')),
      'hosted',
      'pub.dev'));
  final nameVer = RegExp(r'^(.+)-(\d[^-]*(?:-.+)?)$');

  /// package → its cached version dirs, newest first; only packages with >1 version.
  Map<String, List<Directory>> scan() {
    final groups = <String, List<(String, Directory)>>{};
    for (final d in hosted().listSync().whereType<Directory>()) {
      final m = nameVer.firstMatch(p.basename(d.path));
      if (m != null) groups.putIfAbsent(m.group(1)!, () => []).add((m.group(2)!, d));
    }
    return {
      for (final e in groups.entries)
        if (e.value.length > 1)
          e.key: [for (final v in e.value..sort((a, b) => compareVersions(b.$1, a.$1))) v.$2]
    };
  }

  /// Old (non-newest) version dirs for one package.
  List<Directory> stale(Item it) => (it.data as List<Directory>).sublist(1);

  Future<String> prune(List<Directory> dirs) async {
    var freed = 0;
    for (final d in dirs) {
      freed += await dirSize(d);
      await d.delete(recursive: true);
    }
    return 'Deleted ${dirs.length} directories, freed ${fmtBytes(freed)}.\nProjects pinned to removed versions re-download them on next `pub get`.';
  }

  return Tool(
    'Pub Cache Cleaner',
    help: 'Packages with more than one cached version. Pruning keeps the newest version.',
    load: () async {
      final dir = hosted();
      if (!dir.existsSync()) return [Item('No pub cache at ${dir.path}', color: yellow)];
      final groups = scan();
      return [
        for (final name in groups.keys.toList()..sort())
          Item('${name.padRight(28)} ${groups[name]!.length} versions  keep ${p.basename(groups[name]!.first.path).substring(name.length + 1)}',
              data: groups[name])
      ];
    },
    inspect: (it) async {
      if (it.data == null) return it.label;
      final lines = [for (final d in stale(it)) '  ${p.basename(d.path).padRight(40)} ${fmtBytes(await dirSize(d))}'];
      return 'DRY RUN — pruning would delete:\n${lines.join('\n')}\n\nkeeps ${p.basename((it.data as List<Directory>).first.path)}';
    },
    actions: [
      ToolAction('p', 'prune selected', confirm: true, (c) => prune(stale(c.item!))),
      ToolAction('P', 'prune ALL', confirm: true, needsItem: false,
          (c) => prune([for (final g in scan().values) ...g.skip(1)])),
    ],
  );
}
