import 'dart:convert';
import 'dart:io';

import 'package:nocterm/nocterm.dart' show Color;
import 'package:path/path.dart' as p;

class Proc {
  const Proc(this.code, this.out, this.err);
  final int code;
  final String out, err;
  bool get ok => code == 0;
  String get text => '$out$err'.trim();
}

/// Shared project/repo context every workspace reads from: the directory passed on the command line.
///
/// {@category Getting Started}
/// {@category Configuration & Data}
class Project {
  Project(this.root);
  final String root;

  String get name => p.basename(root);
  File file(String rel) => File(p.join(root, rel));
  Directory get dataDir =>
      Directory(p.join(root, '.dartforge'))..createSync(recursive: true);

  /// `dart`/`flutter`/`fvm` are .bat shims on Windows and need a shell;
  /// git/gh are real exes, so skipping the shell keeps arguments unmangled.
  Future<Proc> run(String exe, List<String> args,
      {String? stdin, Map<String, String>? env, String? cwd}) async {
    try {
      final proc = await Process.start(exe, args,
          workingDirectory: cwd ?? root,
          environment: env,
          runInShell: Platform.isWindows && !const {'git', 'gh'}.contains(exe));
      if (stdin != null) proc.stdin.write(stdin);
      await proc.stdin.close();
      final out = proc.stdout.transform(utf8.decoder).join();
      final err = proc.stderr.transform(utf8.decoder).join();
      return Proc(await proc.exitCode, await out, await err);
    } on ProcessException catch (e) {
      return Proc(127, '', '$exe not available: ${e.message}');
    }
  }

  Future<Proc> git(List<String> args, {String? stdin, Map<String, String>? env}) =>
      run('git', args, stdin: stdin, env: env);

  Future<String> branch() async => (await git(['branch', '--show-current'])).out.trim();

  bool get isFlutter =>
      file('pubspec.yaml').existsSync() &&
      file('pubspec.yaml').readAsStringSync().contains('sdk: flutter');
  String get pubTool => isFlutter ? 'flutter' : 'dart';

  static const _skip = {'.git', '.dart_tool', 'build', 'node_modules', '.dartforge', '.fvm', '.idea'};

  /// Project files, skipping tool/build directories. Lazy: callers walk only on demand.
  Iterable<File> files([String? sub]) sync* {
    final start = Directory(sub == null ? root : p.join(root, sub));
    if (!start.existsSync()) return;
    final stack = [start];
    while (stack.isNotEmpty) {
      for (final e in stack.removeLast().listSync(followLinks: false)) {
        if (e is Directory && !_skip.contains(p.basename(e.path))) stack.add(e);
        if (e is File) yield e;
      }
    }
  }

  String rel(String path) => p.relative(path, from: root).replaceAll('\\', '/');
}

Future<Object?> getJson(Uri url) async {
  final client = HttpClient();
  try {
    final res = await (await client.getUrl(url)).close();
    return jsonDecode(await res.transform(utf8.decoder).join());
  } finally {
    client.close();
  }
}

String fmtBytes(int b) => b > 1 << 20
    ? '${(b / (1 << 20)).toStringAsFixed(1)} MB'
    : b > 1024
        ? '${(b / 1024).toStringAsFixed(1)} KB'
        : '$b B';

Future<int> dirSize(Directory d) async {
  var total = 0;
  await for (final e in d.list(recursive: true, followLinks: false)) {
    if (e is File) total += await e.length();
  }
  return total;
}

// ---- The data-driven tool model: every one of the 18 tools is a list + inspector + keyed actions.

class Item {
  const Item(this.label, {this.data, this.color, this.image});
  final String label;
  final Object? data;
  final Color? color;
  final String? image; // file path rendered as a thumbnail in the inspector
}

class Ctx {
  Ctx(this.item, this.index, this.input, this.select);
  final Item? item;
  final int index;
  final String input;
  final void Function(int) select;
}

class ToolAction {
  const ToolAction(this.key, this.label, this.run,
      {this.prompt, this.initial, this.confirm = false, this.needsItem = true});
  final String key; // single character
  final String label;
  final String? prompt; // ask for text input first
  final String Function(Item?)? initial;
  final bool confirm; // dry-run guard: press the key twice
  final bool needsItem;
  final Future<String?> Function(Ctx c) run; // returns output text
}

class Tool {
  Tool(this.name,
      {required this.load,
      required this.inspect,
      this.actions = const [],
      this.help = '',
      this.refreshEvery});
  final String name;
  final Future<List<Item>> Function() load;
  final Future<String> Function(Item item) inspect;
  final List<ToolAction> actions;
  final String help;
  final Duration? refreshEvery;
}

const green = Color(0xFF3fb950), red = Color(0xFFf85149), yellow = Color(0xFFd29922),
    blue = Color(0xFF58a6ff), purple = Color(0xFFa371f7), dim = Color(0xFF8b949e),
    fg = Color(0xFFe6edf3), panel = Color(0xFF161b22), bg = Color(0xFF0d1117), line = Color(0xFF30363d);

class Workspace {
  const Workspace(this.name, this.tools);
  final String name;
  final List<Tool> tools;
}
