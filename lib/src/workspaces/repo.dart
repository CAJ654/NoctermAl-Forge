import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../core.dart';
import '../logic.dart';

Workspace repoAssets(Project proj) => Workspace('Repo & Assets', [
      _assets(proj),
      _renamer(proj),
      _duplicates(proj),
    ]);

const _assetDirs = ['assets', 'fonts', 'images', 'public', 'static'];
const _binaryExt = {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp', '.ico', '.ttf', '.otf', '.woff', '.woff2',
    '.zip', '.gz', '.pdf', '.mp3', '.mp4', '.mov', '.exe', '.dll', '.so', '.jar', '.lock'};

/// Text source files outside the asset directories (<1 MB), so any language's references are found.
Iterable<File> _sources(Project proj) sync* {
  for (final f in proj.files()) {
    final rel = proj.rel(f.path);
    if (_assetDirs.any((d) => rel.startsWith('$d/'))) continue;
    final dot = rel.lastIndexOf('.');
    if (dot >= 0 && _binaryExt.contains(rel.substring(dot).toLowerCase())) continue;
    if (f.lengthSync() < 1000000) yield f;
  }
}

String _read(File f) => utf8.decode(f.readAsBytesSync(), allowMalformed: true);

const _imageExt = {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp'};

Tool _assets(Project proj) {
  var source = ''; // concatenated project text, rebuilt on load
  return Tool(
    'Asset & Font Auditor',
    help: 'Files under assets/, fonts/, images/, public/, static/ — largest first. UNUSED = filename never referenced in any other text file.',
    load: () async {
      source = [for (final f in _sources(proj)) _read(f)].join('\n');
      final files = [for (final d in _assetDirs) ...proj.files(d)]
        ..sort((a, b) => b.lengthSync().compareTo(a.lengthSync()));
      if (files.isEmpty) return const [Item('No assets/, fonts/, images/, public/ or static/ directory.', color: dim)];
      return [
        for (final f in files)
          () {
            final rel = proj.rel(f.path);
            final used = source.contains(rel) || source.contains(rel.split('/').last);
            final ext = rel.contains('.') ? rel.substring(rel.lastIndexOf('.')).toLowerCase() : '';
            return Item('${used ? 'used  ' : 'UNUSED'} ${fmtBytes(f.lengthSync()).padLeft(9)}  $rel',
                data: f, color: used ? fg : yellow, image: _imageExt.contains(ext) ? f.path : null);
          }()
      ];
    },
    inspect: (it) async {
      final f = it.data as File?;
      if (f == null) return it.label;
      final name = proj.rel(f.path).split('/').last;
      final refs = [
        for (final src in _sources(proj))
          for (final (i, l) in _read(src).split('\n').indexed)
              if (l.contains(name)) '  ${proj.rel(src.path)}:${i + 1}  ${l.trim()}'
      ];
      return '${proj.rel(f.path)}\n${fmtBytes(f.lengthSync())}\n\n'
          '${refs.isEmpty ? 'No references found.' : 'References:\n${refs.take(10).join('\n')}'}';
    },
    actions: [
      ToolAction('x', 'delete file', confirm: true, (c) async {
        final f = c.item!.data as File;
        await f.delete();
        return 'Deleted ${proj.rel(f.path)}';
      }),
    ],
  );
}

Tool _renamer(Project proj) {
  RegExp? re;
  var replacement = '';
  Map<String, String?> plan() => re == null
      ? {}
      : renamePlan([for (final f in proj.files()) proj.rel(f.path)], re!, replacement);

  return Tool(
    'Batch File Renamer',
    help: 'Press p and enter `regex => replacement` (matched against file names; \$1 = group).\n'
        'Example: `^IMG_(\\d+)\\.PNG\$ => photo_\$1.png`.  Red rows collide and are skipped.\n'
        'Renaming .dart files does not rewrite imports.',
    load: () async => [
      for (final e in plan().entries)
        Item('${e.key}  →  ${e.value ?? '(collision, skipped)'}', data: e, color: e.value == null ? red : fg)
    ],
    inspect: (it) async => it.data == null ? it.label : 'before  ${(it.data as MapEntry).key}\nafter   ${(it.data as MapEntry).value ?? '(collision)'}',
    actions: [
      ToolAction('p', 'set pattern', needsItem: false, prompt: 'regex => replacement', (c) async {
        final parts = c.input.split('=>');
        if (parts.length != 2) return 'Expected `regex => replacement`.';
        re = RegExp(parts[0].trim());
        replacement = parts[1].trim();
        return 'Preview: ${plan().length} file(s) would be renamed.';
      }),
      ToolAction('a', 'apply renames', confirm: true, needsItem: false, (c) async {
        var n = 0;
        for (final e in plan().entries) {
          if (e.value == null) continue;
          await proj.file(e.key).rename(proj.file(e.value!).path);
          n++;
        }
        re = null;
        return 'Renamed $n file(s).';
      }),
    ],
  );
}

Tool _duplicates(Project proj) => Tool(
      'Duplicate File Finder',
      help: 'Identical files by SHA-1 (size-bucketed first, so only same-size files are hashed).',
      load: () async {
        final bySize = <int, List<File>>{};
        for (final f in proj.files()) {
          final len = f.lengthSync();
          if (len > 0) bySize.putIfAbsent(len, () => []).add(f);
        }
        final byHash = <String, List<File>>{};
        for (final group in bySize.values.where((g) => g.length > 1)) {
          for (final f in group) {
            byHash.putIfAbsent('${sha1.convert(await f.readAsBytes())}', () => []).add(f);
          }
        }
        final dups = byHash.values.where((g) => g.length > 1).toList()
          ..sort((a, b) => (b.first.lengthSync() * b.length).compareTo(a.first.lengthSync() * a.length));
        if (dups.isEmpty) return const [Item('No duplicate files.', color: green)];
        return [
          for (final g in dups)
            Item('${g.length} copies  ${fmtBytes(g.first.lengthSync()).padLeft(9)}  ${proj.rel(g.first.path)}', data: g)
        ];
      },
      inspect: (it) async {
        final g = it.data as List<File>?;
        if (g == null) return it.label;
        return 'DRY RUN — delete would keep the first copy:\n'
            '  keep    ${proj.rel(g.first.path)}\n${g.skip(1).map((f) => '  delete  ${proj.rel(f.path)}').join('\n')}';
      },
      actions: [
        ToolAction('d', 'delete extra copies', confirm: true, (c) async {
          final g = c.item!.data as List<File>;
          for (final f in g.skip(1)) {
            await f.delete();
          }
          return 'Deleted ${g.length - 1} file(s); kept ${proj.rel(g.first.path)}.';
        }),
      ],
    );
