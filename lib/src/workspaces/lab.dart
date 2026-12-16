import 'dart:convert';
import 'dart:io';

import '../ai.dart';
import '../core.dart';
import '../logic.dart';

Workspace aiLab(Project proj, Ai ai) => Workspace('AI & Sandbox Lab', [
      _reviewer(proj, ai),
      _qa(proj, ai),
      _tracer(ai),
      _prompts(proj, ai),
      _tutor(),
    ]);

Future<String> _stagedDiff(Project proj) async => (await proj.git(['diff', '--cached'])).out;

Future<String> _branchDiff(Project proj) async {
  for (final base in ['main', 'master', 'origin/main', 'origin/master']) {
    final r = await proj.git(['diff', '$base...HEAD']);
    if (r.ok) return '${(await proj.git(['log', '--oneline', '$base..HEAD'])).out}\n${r.out}';
  }
  return '';
}

Tool _reviewer(Project proj, Ai ai) {
  final results = <int, String>{};
  const tasks = [
    ('Commit message from staged diff', 'Write a conventional-commit message (subject ≤ 72 chars, blank line, short body) for this staged diff. Output only the message.'),
    ('PR description from branch diff', 'Write a pull request title and description (Summary, Changes, Testing) for this branch diff. Output Markdown only.'),
    ('Review staged diff', 'Review this staged diff for bugs, security issues and missing tests. List concrete findings with file:line, most severe first. Say "No issues found" if none.'),
  ];
  return Tool(
    'Commit & PR Reviewer',
    help: 'Press g to generate with local model ${Ai.model}. Uses the same staged diff as Git › Staging.',
    load: () async => [for (final (i, t) in tasks.indexed) Item(t.$1, data: i, color: results.containsKey(i) ? green : fg)],
    inspect: (it) async => results[it.data] ?? 'Not generated yet — press g.',
    actions: [
      ToolAction('g', 'generate', (c) async {
        final i = c.item!.data as int;
        final diff = i == 1 ? await _branchDiff(proj) : await _stagedDiff(proj);
        if (diff.trim().isEmpty) return i == 1 ? 'No branch diff against main/master.' : 'Nothing staged.';
        results[i] = await ai.ask(tasks[i].$1, '${tasks[i].$2}\n\n<diff>\n$diff\n</diff>');
        return 'Generated.';
      }),
      ToolAction('e', 'edit subject', prompt: 'commit subject',
          initial: (it) => (results[it?.data] ?? '').split('\n').first, (c) async {
        final lines = (results[c.item!.data] ?? '').split('\n');
        results[c.item!.data as int] = [c.input, ...lines.skip(1)].join('\n');
        return null;
      }),
      ToolAction('c', 'commit with message', confirm: true, (c) async {
        final msg = results[0];
        if (msg == null || msg.startsWith('AI ')) return 'Generate a commit message first (first row).';
        return (await proj.git(['commit', '-F', '-'], stdin: msg)).text;
      }),
    ],
  );
}

Tool _qa(Project proj, Ai ai) {
  final selected = <String>{};
  const binary = {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico', '.ttf', '.otf', '.woff', '.woff2', '.zip', '.gz', '.pdf', '.mp3', '.mp4', '.exe', '.dll', '.so', '.jar', '.lock'};
  return Tool(
    'Codebase Q&A',
    help: 'Space toggles files into context; a asks a question about the selected files.',
    load: () async => [
      for (final f in proj.files())
        if (!binary.any(f.path.toLowerCase().endsWith) && f.lengthSync() < 200000)
          () {
            final rel = proj.rel(f.path);
            return Item('[${selected.contains(rel) ? 'x' : ' '}] $rel', data: rel, color: selected.contains(rel) ? green : fg);
          }()
    ]..sort((a, b) => (a.data as String).compareTo(b.data as String)),
    inspect: (it) async {
      final chars = selected.fold<int>(0, (s, r) => s + proj.file(r).lengthSync());
      final f = proj.file(it.data as String);
      final head = f.readAsLinesSync().take(40).join('\n');
      return 'Context: ${selected.length} file(s), ~${chars ~/ 4} tokens (estimate)\n\n── ${it.data} ──\n$head';
    },
    actions: [
      ToolAction(' ', 'toggle', (c) async {
        final r = c.item!.data as String;
        selected.contains(r) ? selected.remove(r) : selected.add(r);
        c.select(c.index + 1);
        return null;
      }),
      ToolAction('a', 'ask', needsItem: false, prompt: 'question about the selected files', (c) async {
        if (selected.isEmpty) return 'Select files with space first.';
        final ctx = [for (final r in selected) '<file path="$r">\n${proj.file(r).readAsStringSync()}\n</file>'].join('\n');
        return ai.ask('codebase-qa', '$ctx\n\nAnswer using only these files; cite paths.\n\nQuestion: ${c.input}');
      }),
    ],
  );
}

Tool _tracer(Ai ai) {
  List<Map<String, dynamic>> traces() => ai.traceFile.existsSync()
      ? [
          for (final l in ai.traceFile.readAsLinesSync())
            if (l.trim().isNotEmpty) jsonDecode(l) as Map<String, dynamic>
        ].reversed.toList()
      : [];
  return Tool(
    'Tool-Call Tracer',
    help: 'Every AI call DartForge makes, from .dartforge/traces.jsonl. Other agents can append the same JSONL shape.',
    load: () async {
      final t = traces();
      if (t.isEmpty) return const [Item('No traces yet — AI calls show up here.', color: dim)];
      return [
        for (final e in t)
          Item('${'${e['ts']}'.substring(11, 19)}  ${'${e['name']}'.padRight(32)} ${'${e['ms']}ms'.padLeft(8)}  '
              '${e['input_tokens'] ?? '-'}→${e['output_tokens'] ?? '-'} tok  ${e['status']}',
              data: e, color: e['status'] == 'ok' ? fg : red)
      ];
    },
    inspect: (it) async => it.data == null ? it.label : const JsonEncoder.withIndent('  ').convert(it.data),
    actions: [
      ToolAction('x', 'clear traces', confirm: true, needsItem: false, (c) async {
        if (ai.traceFile.existsSync()) ai.traceFile.deleteSync();
        return 'Traces cleared.';
      }),
    ],
  );
}

Tool _prompts(Project proj, Ai ai) {
  final values = <String, String>{};
  Directory dir() {
    final d = Directory('${proj.dataDir.path}/prompts');
    if (!d.existsSync()) {
      d.createSync(recursive: true);
      File('${d.path}/explain-diff.md').writeAsStringSync(
          'Explain the following staged changes in {{project}} (branch {{branch}}) for a {{audience}} reader:\n\n{{diff}}\n');
      File('${d.path}/write-tests.md')
          .writeAsStringSync('Write {{framework}} tests covering edge cases for this diff in {{project}}:\n\n{{diff}}\n');
    }
    return d;
  }

  Future<String> render(File f) async => injectVars(f.readAsStringSync(), {
        'project': proj.name,
        'branch': await proj.branch(),
        'diff': await _stagedDiff(proj),
        ...values,
      });

  return Tool(
    'Prompt Library',
    help: 'Templates in .dartforge/prompts/*.md with {{variables}}. Built-ins: project, branch, diff (staged).',
    load: () async => [
      for (final f in dir().listSync().whereType<File>().where((f) => f.path.endsWith('.md')))
        Item(proj.rel(f.path).split('/').last, data: f)
    ],
    inspect: (it) async {
      final f = it.data as File;
      final vars = templateVars(f.readAsStringSync());
      final missing = vars.where((v) => !const {'project', 'branch', 'diff'}.contains(v) && !values.containsKey(v));
      return 'Variables: ${vars.join(', ')}\n${missing.isEmpty ? '✓ all set' : '⚠ unset: ${missing.join(', ')} — press i'}\n\n── preview ──\n${await render(f)}';
    },
    actions: [
      ToolAction('i', 'set variables', needsItem: false, prompt: 'name=value; other=value', (c) async {
        values.addAll(parseAssignments(c.input));
        return null;
      }),
      ToolAction('s', 'send to AI', (c) async => ai.ask('prompt:${c.item!.label}', await render(c.item!.data as File))),
      ToolAction('n', 'new template', needsItem: false, prompt: 'template name', (c) async {
        final f = File('${dir().path}/${c.input.replaceAll(RegExp(r'[^\w-]'), '_')}.md');
        if (f.existsSync()) return 'Already exists.';
        f.writeAsStringSync('Describe the task here. Use {{diff}}, {{branch}}, {{project}} or your own {{vars}}.\n');
        return 'Created ${f.path} — edit it in your editor.';
      }),
    ],
  );
}

class _Lesson {
  const _Lesson(this.title, this.task, this.hint, this.check);
  final String title, task, hint;
  final Future<bool> Function(Directory sandbox, String cmd, String output) check;
}

Future<String> _sh(Directory d, String cmd) async {
  final p = Project(d.path);
  final r = await p.run('bash', ['-c', cmd]);
  return r.code == 127 ? (await p.run('sh', ['-c', cmd])).text : r.text;
}

final _lessons = [
  _Lesson('Create a file', 'Create hello.txt containing the text: hi', 'echo hi > hello.txt',
      (d, _, _) async => File('${d.path}/hello.txt').existsSync() && File('${d.path}/hello.txt').readAsStringSync().trim() == 'hi'),
  _Lesson('Stage & commit', 'Commit hello.txt to the repository.', 'git add hello.txt && git commit -m "add hello"',
      (d, _, _) async => (await _sh(d, 'git log --oneline -- hello.txt')).isNotEmpty),
  _Lesson('Branch', 'Create and switch to a branch named feature.', 'git switch -c feature',
      (d, _, _) async => (await _sh(d, 'git branch --show-current')) == 'feature'),
  _Lesson('Hidden files', 'List every file in the directory, including hidden ones.', 'ls -a',
      (_, cmd, out) async => RegExp(r'^ls\s+.*-\w*a').hasMatch(cmd.trim()) && out.contains('.git')),
  _Lesson('Search text', 'Print only the lines of notes.txt that contain TODO.', 'grep TODO notes.txt',
      (_, cmd, out) async => cmd.trim().startsWith('grep') && out.contains('TODO') && !out.contains('done')),
  _Lesson('Undo a commit', 'Undo the last commit but keep its changes staged.', 'git reset --soft HEAD~1',
      (d, _, _) async => (await _sh(d, 'git rev-list --count HEAD')) == '1' && (await _sh(d, 'git diff --cached --name-only')).isNotEmpty),
];

Tool _tutor() {
  Directory? sandbox;
  final done = <int>{};
  final history = <String>[];

  Future<Directory> box() async {
    if (sandbox != null) return sandbox!;
    final d = await Directory.systemTemp.createTemp('dartforge-sandbox-');
    File('${d.path}/notes.txt').writeAsStringSync('TODO: write docs\ndone: setup\nTODO: add tests\n');
    await _sh(d, 'git init -q && git config user.email tutor@example.invalid && git config user.name Tutor '
        '&& git add notes.txt && git commit -q -m "initial"');
    return sandbox = d;
  }

  return Tool(
    'Git/Linux Tutor',
    help: 'Commands run in a throwaway temp directory (a scratch folder, not a security jail).',
    load: () async => [
      for (final (i, l) in _lessons.indexed) Item('${done.contains(i) ? '✓' : '·'} ${i + 1}. ${l.title}', data: i, color: done.contains(i) ? green : fg)
    ],
    inspect: (it) async {
      final l = _lessons[it.data as int];
      return 'Task: ${l.task}\n\nSandbox: ${(await box()).path}\nPress t to type a command, ? for a hint.\n\n'
          '── history ──\n${history.reversed.take(12).join('\n')}';
    },
    actions: [
      ToolAction('t', 'type command', prompt: r'$', (c) async {
        final d = await box();
        final out = await _sh(d, c.input);
        history.add('\$ ${c.input}\n$out');
        final i = c.item!.data as int;
        if (await _lessons[i].check(d, c.input, out)) {
          done.add(i);
          return '$out\n\n✓ Lesson complete!';
        }
        return out;
      }),
      ToolAction('?', 'hint', (c) async => 'Hint: ${_lessons[c.item!.data as int].hint}'),
      ToolAction('z', 'reset sandbox', confirm: true, needsItem: false, (c) async {
        await sandbox?.delete(recursive: true);
        sandbox = null;
        done.clear();
        history.clear();
        return 'Sandbox reset.';
      }),
    ],
  );
}
