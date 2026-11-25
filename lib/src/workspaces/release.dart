import 'dart:convert';
import 'dart:io';

import '../core.dart';
import '../logic.dart';

Workspace ciRelease(Project proj) => Workspace('CI, Release & Billing', [
      _actions(proj),
      _changelog(proj),
      _cron(proj),
      _time(proj),
    ]);

Tool _actions(Project proj) => Tool(
      'GitHub Actions',
      help: 'Recent workflow runs via the gh CLI. Auto-refreshes every 15s while open.',
      refreshEvery: const Duration(seconds: 15),
      load: () async {
        final r = await proj.run('gh', ['run', 'list', '-L', '25', '--json',
            'databaseId,displayTitle,status,conclusion,workflowName,headBranch,createdAt']);
        if (!r.ok) return [Item('gh unavailable or no GitHub remote: ${r.text}', color: yellow)];
        final runs = (jsonDecode(r.out) as List).cast<Map>();
        if (runs.isEmpty) return const [Item('No workflow runs.', color: dim)];
        return [
          for (final run in runs)
            () {
              final (icon, color) = switch (run['conclusion']) {
                'success' => ('✓', green),
                'failure' || 'timed_out' || 'startup_failure' => ('✗', red),
                'cancelled' || 'skipped' => ('○', dim),
                _ => ('●', yellow), // queued / in progress
              };
              return Item('$icon ${'${run['workflowName']}'.padRight(18)} ${'${run['headBranch']}'.padRight(16)} ${run['displayTitle']}',
                  data: run, color: color);
            }()
        ];
      },
      inspect: (it) async {
        final run = it.data as Map?;
        if (run == null) return it.label;
        return (await proj.run('gh', ['run', 'view', '${run['databaseId']}'])).text;
      },
      actions: [
        ToolAction('R', 're-run failed jobs', confirm: true,
            (c) async => (await proj.run('gh', ['run', 'rerun', '${(c.item!.data as Map)['databaseId']}', '--failed'])).text),
        ToolAction('l', 'failed log', (c) async {
          final r = await proj.run('gh', ['run', 'view', '${(c.item!.data as Map)['databaseId']}', '--log-failed']);
          return r.text.isEmpty ? 'No failed-step logs.' : r.text;
        }),
      ],
    );

Tool _changelog(Project proj) {
  var subjects = <String>[];
  var since = '';
  return Tool(
    'Changelog Drafter',
    help: 'Conventional commits since the last tag, grouped into a changelog section.',
    load: () async {
      final tag = await proj.git(['describe', '--tags', '--abbrev=0']);
      since = tag.ok ? tag.out.trim() : '';
      final log = await proj.git(['log', '--format=%h\x1f%s', if (since.isNotEmpty) '$since..HEAD']);
      if (!log.ok) return [Item(log.text, color: red)];
      final lines = log.out.trim().split('\n').where((l) => l.contains('\x1f')).toList();
      subjects = [for (final l in lines) l.split('\x1f')[1]];
      if (lines.isEmpty) return [Item('No commits since ${since.isEmpty ? 'start' : since}.', color: dim)];
      return [
        for (final l in lines)
          Item('${l.split('\x1f')[0]}  ${l.split('\x1f')[1]}', color: switch (commitType(l.split('\x1f')[1])) {
            'feat' => green,
            'fix' => red,
            'other' => dim,
            _ => blue,
          })
      ];
    },
    inspect: (_) async => '${since.isEmpty ? '(no tags yet)' : 'since $since'} — preview:\n\n${draftChangelog('Unreleased', subjects)}',
    actions: [
      ToolAction('w', 'write CHANGELOG.md', needsItem: false, prompt: 'version for this release', initial: (_) => 'Unreleased', (c) async {
        final f = proj.file('CHANGELOG.md');
        final old = f.existsSync() ? f.readAsStringSync() : '';
        f.writeAsStringSync('${draftChangelog(c.input, subjects)}\n$old');
        return 'Prepended ${c.input} section to CHANGELOG.md.';
      }),
    ],
  );
}

Tool _cron(Project proj) {
  final custom = <String>[];
  return Tool(
    'Cron Visualizer',
    help: 'Schedules found in .github/workflows plus your own (press n). Times are local; GitHub runs cron in UTC.',
    load: () async {
      final found = <Item>[];
      final dir = Directory('${proj.root}/.github/workflows');
      if (dir.existsSync()) {
        for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'))) {
          for (final m in RegExp(r'''cron:\s*['"]([^'"]+)['"]''').allMatches(f.readAsStringSync())) {
            found.add(Item('${m.group(1)!.padRight(20)} ${proj.rel(f.path)}', data: m.group(1)));
          }
        }
      }
      return [...found, for (final e in custom) Item('${e.padRight(20)} (custom)', data: e, color: blue)];
    },
    inspect: (it) async {
      final expr = it.data as String;
      try {
        final next = cronNext(expr, DateTime.now(), 12);
        final f = expr.split(RegExp(r'\s+'));
        return 'minute ${f[0]}  hour ${f[1]}  day ${f[2]}  month ${f[3]}  weekday ${f[4]}\n\nNext runs:\n'
            '${next.map((t) => '  ${t.toIso8601String().substring(0, 16).replaceFirst('T', '  ')}  ${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday - 1]}').join('\n')}';
      } on FormatException catch (e) {
        return 'Invalid cron expression: ${e.message}';
      }
    },
    actions: [
      ToolAction('n', 'new expression', needsItem: false, prompt: 'cron (min hour dom mon dow)', (c) async {
        try {
          cronNext(c.input, DateTime.now(), 1);
        } on FormatException catch (e) {
          return 'Invalid: ${e.message}';
        }
        custom.add(c.input.trim());
        return null;
      }),
    ],
  );
}

Tool _time(Project proj) {
  File store() => File('${proj.dataDir.path}/time.json');
  List<Map<String, dynamic>> entries() => store().existsSync()
      ? (jsonDecode(store().readAsStringSync()) as List).cast<Map<String, dynamic>>()
      : [];
  void save(List<Map<String, dynamic>> e) => store().writeAsStringSync(const JsonEncoder.withIndent('  ').convert(e));
  double hours(Map e) =>
      (DateTime.parse(e['end'] ?? DateTime.now().toIso8601String()).difference(DateTime.parse(e['start'])).inSeconds) / 3600;

  return Tool(
    'Time & Invoices',
    help: 'Stored in .dartforge/time.json. s = start timer, t = stop, i = invoice a client.',
    load: () async => [
      for (final (i, e) in entries().indexed.toList().reversed)
        Item('${e['end'] == null ? '●' : ' '} ${(e['start'] as String).substring(0, 16).replaceFirst('T', ' ')}  '
            '${hours(e).toStringAsFixed(2).padLeft(6)}h  ${'${e['client']}'.padRight(14)} ${e['note'] ?? ''}',
            data: i, color: e['end'] == null ? green : fg)
    ],
    inspect: (it) async {
      final totals = <String, double>{};
      for (final e in entries()) {
        totals[e['client']] = (totals[e['client']] ?? 0) + hours(e);
      }
      return 'Totals by client:\n${totals.entries.map((e) => '  ${e.key.padRight(16)} ${e.value.toStringAsFixed(2)} h').join('\n')}';
    },
    actions: [
      ToolAction('s', 'start timer', needsItem: false, prompt: 'client: note', (c) async {
        final e = entries();
        if (e.any((x) => x['end'] == null)) return 'A timer is already running — press t to stop it.';
        final i = c.input.indexOf(':');
        e.add({
          'client': (i < 0 ? c.input : c.input.substring(0, i)).trim(),
          'note': i < 0 ? '' : c.input.substring(i + 1).trim(),
          'start': DateTime.now().toIso8601String(),
          'end': null,
        });
        save(e);
        return 'Timer started.';
      }),
      ToolAction('t', 'stop timer', needsItem: false, (c) async {
        final e = entries();
        final running = e.where((x) => x['end'] == null);
        if (running.isEmpty) return 'No timer running.';
        running.first['end'] = DateTime.now().toIso8601String();
        save(e);
        return 'Stopped: ${hours(running.first).toStringAsFixed(2)} h.';
      }),
      ToolAction('x', 'delete entry', confirm: true, (c) async {
        save(entries()..removeAt(c.item!.data as int));
        return 'Entry deleted.';
      }),
      ToolAction('i', 'invoice', needsItem: false, prompt: 'client hourly-rate (e.g. acme 95)', (c) async {
        final parts = c.input.trim().split(RegExp(r'\s+'));
        final rate = parts.length == 2 ? double.tryParse(parts[1]) : null;
        if (rate == null) return 'Expected `client rate`.';
        final rows = entries().where((e) => e['client'] == parts[0] && e['end'] != null).toList();
        if (rows.isEmpty) return 'No finished entries for ${parts[0]}.';
        // Integer cents per row (hours rounded to 0.01) so the printed rows sum exactly to the total.
        int rowCents(Map e) => (hours(e) * 100).round() * (rate * 100).round() ~/ 100;
        final cents = rows.fold<int>(0, (s, e) => s + rowCents(e));
        final date = DateTime.now().toIso8601String().substring(0, 10);
        final out = File('${proj.dataDir.path}/invoice-${parts[0]}-$date.md')
          ..writeAsStringSync('# Invoice — ${parts[0]}\n\nDate: $date  \nProject: ${proj.name}  \nRate: ${rate.toStringAsFixed(2)}/h\n\n'
              '| Date | Hours | Note | Amount |\n|---|---:|---|---:|\n'
              '${rows.map((e) => '| ${(e['start'] as String).substring(0, 10)} | ${hours(e).toStringAsFixed(2)} | ${e['note']} | ${(rowCents(e) / 100).toStringAsFixed(2)} |').join('\n')}\n\n'
              '**Total: ${(cents / 100).toStringAsFixed(2)}**\n');
        return 'Wrote ${proj.rel(out.path)} — total ${(cents / 100).toStringAsFixed(2)}.';
      }),
    ],
  );
}
