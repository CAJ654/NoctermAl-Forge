import 'dart:io';

import '../core.dart';
import '../logic.dart';

Workspace gitHistory(Project proj) => Workspace('Git & History', [
      _staging(proj),
      _branches(proj),
      _rebase(proj),
    ]);

Future<List<Item>?> _notRepo(Project proj) async {
  final r = await proj.git(['rev-parse', '--git-dir']);
  return r.ok ? null : const [Item('Not a git repository.', color: red)];
}

Tool _staging(Project proj) {
  String path(Ctx c) => (c.item!.data as (String, String, String)).$3;
  return Tool(
    'Staging & Diff',
    help: 'Green = staged, red = unstaged, ?? = untracked.',
    load: () async {
      if (await _notRepo(proj) case final e?) return e;
      final st = parseStatus((await proj.git(['status', '--porcelain=v1', '-uall'])).out);
      if (st.isEmpty) return const [Item('Working tree clean.', color: green)];
      return [
        for (final s in st)
          Item('${s.$1}${s.$2} ${s.$3}', data: s, color: s.$1 == '?' ? dim : s.$1 != ' ' && s.$2 == ' ' ? green : red)
      ];
    },
    inspect: (it) async {
      if (it.data case (final String x, _, final String path)) {
        if (x == '?') {
          final f = proj.file(path);
          return '(untracked)\n\n${f.existsSync() && f.lengthSync() < 200000 ? f.readAsStringSync() : ''}';
        }
        final staged = (await proj.git(['diff', '--cached', '--', path])).out;
        final unstaged = (await proj.git(['diff', '--', path])).out;
        return '${staged.isEmpty ? '' : '── staged ──\n$staged\n'}${unstaged.isEmpty ? '' : '── unstaged ──\n$unstaged'}';
      }
      return it.label;
    },
    actions: [
      ToolAction('s', 'stage', (c) async => (await proj.git(['add', '--', path(c)])).text),
      ToolAction('h', 'stage next hunk', (c) async {
        final patch = firstHunkPatch((await proj.git(['diff', '--', path(c)])).out);
        if (patch == null) return 'No unstaged hunks in ${path(c)}.';
        final r = await proj.git(['apply', '--cached', '-'], stdin: patch);
        return r.ok ? 'Staged one hunk of ${path(c)}.' : r.text;
      }),
      ToolAction('u', 'unstage', (c) async => (await proj.git(['restore', '--staged', '--', path(c)])).text),
      ToolAction('A', 'stage all', needsItem: false, (c) async => (await proj.git(['add', '-A'])).text),
      ToolAction('c', 'commit', needsItem: false, prompt: 'commit message',
          (c) async => (await proj.git(['commit', '-F', '-'], stdin: c.input)).text),
    ],
  );
}

Tool _branches(Project proj) {
  String name(Ctx c) => (c.item!.data as (String, String)).$2;
  return Tool(
    'Branches & Worktrees',
    help: '* = current branch. Worktrees are listed under the branches.',
    load: () async {
      if (await _notRepo(proj) case final e?) return e;
      final refs = (await proj.git(['for-each-ref', '--sort=-committerdate',
              '--format=%(HEAD)|%(refname:short)|%(upstream:short)|%(committerdate:relative)', 'refs/heads']))
          .out;
      final wts = (await proj.git(['worktree', 'list', '--porcelain'])).out;
      return [
        for (final l in refs.trim().split('\n').where((l) => l.isNotEmpty))
          () {
            final f = l.split('|');
            return Item('${f[0]} ${f[1].padRight(30)} ${f[2].padRight(20)} ${f[3]}',
                data: ('branch', f[1]), color: f[0] == '*' ? green : fg);
          }(),
        for (final block in wts.trim().split('\n\n').skip(1)) // first block is the main worktree
          () {
            final path = block.split('\n').first.replaceFirst('worktree ', '');
            final br = RegExp(r'branch refs/heads/(.+)').firstMatch(block)?.group(1) ?? '(detached)';
            return Item('⎇ worktree  $path  [$br]', data: ('worktree', path), color: purple);
          }(),
      ];
    },
    inspect: (it) async => switch (it.data) {
          ('branch', final String b) => (await proj.git(['log', '--oneline', '--decorate', '-n', '20', b])).text,
          ('worktree', final String path) => (await proj.run('git', ['status', '-sb'], cwd: path)).text,
          _ => it.label,
        },
    actions: [
      ToolAction('o', 'checkout', (c) async => (await proj.git(['switch', name(c)])).text),
      ToolAction('n', 'new branch', needsItem: false, prompt: 'new branch name',
          (c) async => (await proj.git(['switch', '-c', c.input])).text),
      ToolAction('x', 'delete branch', confirm: true, (c) async => (await proj.git(['branch', '-d', name(c)])).text),
      ToolAction('w', 'add worktree for branch', prompt: 'worktree path (e.g. ../repo-feature)',
          (c) async => (await proj.git(['worktree', 'add', c.input, name(c)])).text),
      ToolAction('W', 'remove worktree', confirm: true, (c) async => (await proj.git(['worktree', 'remove', name(c)])).text),
    ],
  );
}

Tool _rebase(Project proj) {
  var plan = <PlanStep>[];
  var root = false;

  Future<String?> set(Ctx c, String action) async {
    plan[c.index].action = action;
    return null;
  }

  Future<String?> move(Ctx c, int d) async {
    final j = c.index + d;
    if (j < 0 || j >= plan.length) return null;
    plan.insert(j, plan.removeAt(c.index));
    c.select(j);
    return null;
  }

  return Tool(
    'Interactive Rebase',
    help: 'Last 10 commits, oldest first. Edit the plan, then press a to apply.\n'
        'Needs a clean working tree. If a rebase stops on a conflict, resolve it and run `git rebase --continue`, or press X to abort.',
    load: () async {
      if (await _notRepo(proj) case final e?) return e;
      if (plan.isEmpty) {
        final count = int.tryParse((await proj.git(['rev-list', '--count', 'HEAD'])).out.trim()) ?? 0;
        final n = count < 10 ? count : 10;
        root = n == count;
        final log = (await proj.git(['log', '--format=%h|%s', '-n', '$n', '--reverse'])).out;
        plan = [
          for (final l in log.trim().split('\n').where((l) => l.contains('|')))
            PlanStep(l.substring(0, l.indexOf('|')), l.substring(l.indexOf('|') + 1))
        ];
      }
      if (plan.isEmpty) return const [Item('No commits yet.', color: dim)];
      return [
        for (final s in plan)
          Item('${s.action.padRight(6)} ${s.hash}  ${s.reword ?? s.subject}${s.reword != null ? '  (reworded)' : ''}',
              data: s,
              color: switch (s.action) { 'drop' => red, 'squash' || 'fixup' => yellow, _ => s.reword != null ? blue : fg })
      ];
    },
    inspect: (it) async => it.data is PlanStep
        ? (await proj.git(['show', '--stat', '--format=%H%n%an <%ae>%n%ad%n%n%B', (it.data as PlanStep).hash])).text
        : it.label,
    actions: [
      ToolAction('p', 'pick', (c) => set(c, 'pick')),
      ToolAction('s', 'squash', (c) => set(c, 'squash')),
      ToolAction('f', 'fixup', (c) => set(c, 'fixup')),
      ToolAction('x', 'drop', (c) => set(c, 'drop')),
      ToolAction('e', 'reword', prompt: 'new commit message', initial: (it) => (it?.data as PlanStep?)?.subject ?? '', (c) async {
        plan[c.index].reword = c.input;
        return null;
      }),
      ToolAction('K', 'move up', (c) => move(c, -1)),
      ToolAction('J', 'move down', (c) => move(c, 1)),
      ToolAction('z', 'reset plan', needsItem: false, (c) async {
        plan = [];
        return 'Plan reset from git log.';
      }),
      ToolAction('a', 'apply rebase', confirm: true, needsItem: false, (c) async {
        if (plan.isEmpty) return 'Nothing to rebase.';
        if (plan.first.action == 'squash' || plan.first.action == 'fixup') {
          return 'The first commit cannot be squash/fixup — it has nothing to fold into.';
        }
        final dir = proj.dataDir.path.replaceAll('\\', '/');
        for (final (i, s) in plan.indexed) {
          if (s.reword != null) File('$dir/reword-$i.txt').writeAsStringSync(s.reword!);
        }
        File('$dir/rebase-todo').writeAsStringSync(rebaseTodo(plan, (i) => '$dir/reword-$i.txt'));
        final r = await proj.git(['rebase', '-i', if (root) '--root' else 'HEAD~${plan.length}'], env: {
          // git runs the sequence editor via sh as `<editor> <todo-file>`: overwrite its todo with ours.
          'GIT_SEQUENCE_EDITOR': 'cp "$dir/rebase-todo"',
          'GIT_EDITOR': 'true', // keep the combined message for squashes
        });
        plan = [];
        if (!r.ok) return 'Rebase stopped:\n${r.text}'; // reword files stay: `--continue` still runs their exec lines
        for (final f in Directory(dir).listSync().whereType<File>()) {
          if (f.path.contains('reword-') || f.path.endsWith('rebase-todo')) f.deleteSync();
        }
        return 'Rebase complete.\n${r.text}';
      }),
      ToolAction('X', 'abort rebase', needsItem: false, (c) async => (await proj.git(['rebase', '--abort'])).text),
    ],
  );
}
