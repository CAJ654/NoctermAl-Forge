/// Pure, UI-free logic shared by the workspaces (unit-tested in test/logic_test.dart).
library;

import 'package:toml/toml.dart';

/// `git status --porcelain` → (x, y, path).
List<(String, String, String)> parseStatus(String porcelain) => [
      for (final l in porcelain.split('\n'))
        if (l.length > 3) (l[0], l[1], l.substring(3).split(' -> ').last.replaceAll('"', ''))
    ];

/// File header + first hunk of a single-file diff, suitable for `git apply --cached`.
String? firstHunkPatch(String diff) {
  final lines = diff.split('\n');
  final start = lines.indexWhere((l) => l.startsWith('@@'));
  if (start < 0) return null;
  var end = lines.indexWhere((l) => l.startsWith('@@') || l.startsWith('diff --git'), start + 1);
  if (end < 0) end = lines.length;
  return '${[...lines.sublist(0, start), ...lines.sublist(start, end)].join('\n').trimRight()}\n';
}

int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      v.split(RegExp(r'[.+-]')).map((s) => int.tryParse(s) ?? -1).toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

// ---- Conventional commits → changelog

final _cc = RegExp(r'^(\w+)(\([^)]*\))?(!)?:\s*(.+)$');
const _sections = {
  'feat': 'Features',
  'fix': 'Bug Fixes',
  'perf': 'Performance',
  'refactor': 'Refactoring',
  'docs': 'Documentation',
};

String commitType(String subject) => _cc.firstMatch(subject)?.group(1) ?? 'other';

String draftChangelog(String version, List<String> subjects, {DateTime? date}) {
  final d = (date ?? DateTime.now()).toIso8601String().substring(0, 10);
  final groups = <String, List<String>>{};
  final breaking = <String>[];
  for (final s in subjects) {
    final m = _cc.firstMatch(s);
    final type = m?.group(1);
    final text = m == null ? s : '${m.group(2) != null ? '**${m.group(2)!.replaceAll(RegExp(r'[()]'), '')}:** ' : ''}${m.group(4)}';
    if (m?.group(3) != null) breaking.add(text);
    groups.putIfAbsent(_sections[type] ?? 'Other', () => []).add(text);
  }
  final b = StringBuffer('## $version - $d\n');
  if (breaking.isNotEmpty) b.write('\n### BREAKING CHANGES\n${breaking.map((e) => '- $e').join('\n')}\n');
  for (final name in [..._sections.values, 'Other']) {
    final items = groups[name];
    if (items != null) b.write('\n### $name\n${items.map((e) => '- $e').join('\n')}\n');
  }
  return b.toString();
}

// ---- Cron (5-field: minute hour day-of-month month day-of-week)

Set<int> _field(String f, int min, int max) {
  final out = <int>{};
  for (final part in f.split(',')) {
    final sp = part.split('/');
    final step = sp.length > 1 ? int.parse(sp[1]) : 1;
    var lo = min, hi = max;
    if (sp[0] != '*') {
      final r = sp[0].split('-');
      lo = int.parse(r[0]);
      hi = r.length > 1 ? int.parse(r[1]) : (sp.length > 1 ? max : lo);
    }
    if (lo < min || hi > max || lo > hi || step < 1) throw FormatException('out of range: $part');
    for (var v = lo; v <= hi; v += step) {
      out.add(v);
    }
  }
  return out;
}

/// Next [n] firings after [from]. Throws FormatException on a bad expression.
List<DateTime> cronNext(String expr, DateTime from, int n) {
  final f = expr.trim().split(RegExp(r'\s+'));
  if (f.length != 5) throw const FormatException('expected 5 fields');
  final mins = _field(f[0], 0, 59), hours = _field(f[1], 0, 23);
  final dom = _field(f[2], 1, 31), months = _field(f[3], 1, 12);
  final dow = _field(f[4], 0, 7).map((d) => d % 7).toSet();
  // Standard cron: when both day fields are restricted, either may match.
  final domStar = f[2] == '*', dowStar = f[4] == '*';
  final out = <DateTime>[];
  var t = DateTime(from.year, from.month, from.day, from.hour, from.minute).add(const Duration(minutes: 1));
  final limit = t.add(const Duration(days: 366 * 4));
  while (out.length < n && t.isBefore(limit)) {
    final dayOk = domStar && dowStar
        ? true
        : domStar
            ? dow.contains(t.weekday % 7)
            : dowStar
                ? dom.contains(t.day)
                : dom.contains(t.day) || dow.contains(t.weekday % 7);
    if (!months.contains(t.month) || !dayOk) {
      t = DateTime(t.year, t.month, t.day + 1);
    } else if (!hours.contains(t.hour)) {
      t = DateTime(t.year, t.month, t.day, t.hour + 1);
    } else if (!mins.contains(t.minute)) {
      t = t.add(const Duration(minutes: 1));
    } else {
      out.add(t);
      t = t.add(const Duration(minutes: 1));
    }
  }
  return out;
}

// ---- Batch rename

/// old → new basenames; `null` value means the new name collides.
Map<String, String?> renamePlan(List<String> paths, RegExp re, String replacement) {
  final plan = <String, String?>{};
  final taken = paths.toSet();
  for (final path in paths) {
    final slash = path.lastIndexOf('/');
    final dir = path.substring(0, slash + 1), base = path.substring(slash + 1);
    if (!re.hasMatch(base)) continue;
    final next = dir +
        base.replaceAllMapped(re, (m) => replacement.replaceAllMapped(
            RegExp(r'\$(\d)'), (g) => m.group(int.parse(g.group(1)!)) ?? ''));
    if (next == path) continue;
    plan[path] = taken.contains(next) ? null : next;
    taken.add(next);
  }
  return plan;
}

// ---- Prompt templates

final _var = RegExp(r'\{\{\s*(\w+)\s*\}\}');
List<String> templateVars(String t) => {for (final m in _var.allMatches(t)) m.group(1)!}.toList();
String injectVars(String t, Map<String, String> vars) =>
    t.replaceAllMapped(_var, (m) => vars[m.group(1)] ?? m.group(0)!);

/// "a=1; b=two words" → {a: 1, b: two words}
Map<String, String> parseAssignments(String s) => {
      for (final part in s.split(';'))
        if (part.contains('=')) part.substring(0, part.indexOf('=')).trim(): part.substring(part.indexOf('=') + 1).trim()
    };

// ---- Rebase plan

class PlanStep {
  PlanStep(this.hash, this.subject);
  final String hash, subject;
  String action = 'pick'; // pick | squash | fixup | drop
  String? reword;
}

/// Rewords become `pick` + `exec git commit --amend` so no interactive editor is needed.
String rebaseTodo(List<PlanStep> plan, String Function(int i) rewordFile) {
  final b = StringBuffer();
  for (var i = 0; i < plan.length; i++) {
    final s = plan[i];
    b.writeln('${s.action} ${s.hash} ${s.subject}');
    if (s.reword != null && s.action == 'pick') b.writeln('exec git commit --amend -q -F "${rewordFile(i)}"');
  }
  return b.toString();
}

String pyNorm(String s) => s.toLowerCase().replaceAll(RegExp(r'[-_.]+'), '-');

final _pyReq = RegExp(r'^\s*([A-Za-z0-9][A-Za-z0-9._-]*)');

/// Normalized package names declared in a pyproject.toml (PEP 621, dependency groups, Poetry) and/or requirements.txt.
Set<String> pyDeclared({String pyproject = '', String requirements = ''}) {
  final names = <String>{};
  void req(Object? s) {
    final m = s is String ? _pyReq.firstMatch(s) : null;
    if (m != null) names.add(pyNorm(m.group(1)!));
  }

  void walk(Object? v) {
    if (v is List) v.forEach(req);
    if (v is Map) v.forEach((k, x) => k == 'python' || k == 'include-group' ? null : names.add(pyNorm('$k')));
  }

  if (pyproject.trim().isNotEmpty) {
    final doc = TomlDocument.parse(pyproject).toMap();
    final project = doc['project'] as Map? ?? const {};
    walk(project['dependencies']);
    for (final g in (project['optional-dependencies'] as Map? ?? const {}).values) {
      walk(g);
    }
    for (final g in (doc['dependency-groups'] as Map? ?? const {}).values) {
      walk(g);
    }
    final poetry = (doc['tool'] as Map?)?['poetry'] as Map? ?? const {};
    walk(poetry['dependencies']);
    walk(poetry['dev-dependencies']);
    for (final g in (poetry['group'] as Map? ?? const {}).values) {
      walk((g as Map)['dependencies']);
    }
  }
  for (final l in requirements.split('\n')) {
    if (!l.trimLeft().startsWith('-') && !l.trimLeft().startsWith('#')) req(l);
  }
  return names;
}
