import 'dart:async';

// ignore_for_file: experimental_member_use
import 'package:nocterm/nocterm.dart';

import 'ai.dart';
import 'core.dart';
import 'workspaces/deps.dart';
import 'workspaces/git.dart';
import 'workspaces/lab.dart';
import 'workspaces/release.dart';
import 'workspaces/repo.dart';

class _ToolState {
  List<Item>? items; // null = never loaded (tools load lazily on first view)
  int index = 0;
  String detail = '';
  String output = '';
  DateTime loadedAt = DateTime(0);
  final listCtl = ScrollController();
  final detailCtl = ScrollController();
}

enum _Mode { normal, input, palette }

/// The DartForge TUI. Run it with `runApp(DartForgeApp(Project(path)))`, as `bin/dartforge.dart` does.
///
/// {@category Getting Started}
/// {@category Navigation & Keys}
/// {@category Dependencies & SDK}
/// {@category Repo & Assets}
/// {@category Git & History}
/// {@category CI, Release & Billing}
/// {@category AI & Sandbox Lab}
class DartForgeApp extends StatefulComponent {
  const DartForgeApp(this.project, {super.key});
  final Project project;
  @override
  State<DartForgeApp> createState() => _AppState();
}

class _AppState extends State<DartForgeApp> {
  late final List<Workspace> spaces;
  late final List<int> toolIndex;
  final states = <Tool, _ToolState>{};
  var ws = 0;
  var mode = _Mode.normal;
  var status = '';
  var branch = '';
  var paletteIndex = 0;
  ToolAction? pending; // awaiting second press to confirm
  ToolAction? inputFor;
  final input = TextEditingController();
  Timer? ticker;
  var inspectToken = 0;

  Tool get tool => spaces[ws].tools[toolIndex[ws]];
  _ToolState get st => states.putIfAbsent(tool, _ToolState.new);
  Item? get selected => (st.items?.isEmpty ?? true) ? null : st.items![st.index];

  @override
  void initState() {
    super.initState();
    final p = component.project;
    spaces = [dependencies(p), repoAssets(p), gitHistory(p), ciRelease(p), aiLab(p, Ai(p))];
    toolIndex = List.filled(spaces.length, 0);
    // Git workspace first: it is the core vertical slice (staging → AI commit → changelog).
    ws = 2;
    _show();
    ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      final every = tool.refreshEvery;
      if (mounted && every != null && DateTime.now().difference(st.loadedAt) > every) _reload();
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  void _show() {
    if (st.items == null) _reload();
  }

  Future<void> _reload() async {
    final s = st, t = tool;
    setState(() => status = 'Loading ${t.name}…');
    try {
      s.items = await t.load();
    } catch (e) {
      s.items = [Item('Error: $e', color: red)];
    }
    s.loadedAt = DateTime.now();
    s.index = s.index.clamp(0, s.items!.isEmpty ? 0 : s.items!.length - 1);
    branch = await component.project.branch();
    if (!mounted) return;
    setState(() => status = '');
    await _inspect();
  }

  Future<void> _inspect() async {
    final s = st, t = tool, it = selected, token = ++inspectToken;
    String text;
    try {
      text = it == null ? '' : await t.inspect(it);
    } catch (e) {
      text = 'Error: $e';
    }
    if (!mounted || token != inspectToken) return; // a newer selection won
    setState(() => s.detail = text);
  }

  void _select(int i) {
    final n = st.items?.length ?? 0;
    if (n == 0) return;
    setState(() {
      st.index = i.clamp(0, n - 1);
      st.listCtl.ensureIndexVisible(index: st.index);
      st.detailCtl.jumpTo(0);
    });
    _inspect();
  }

  void _switch({int? space, int? toolDelta, int? toolAt}) {
    setState(() {
      pending = null;
      if (space != null) ws = space;
      final n = spaces[ws].tools.length;
      if (toolAt != null) toolIndex[ws] = toolAt;
      if (toolDelta != null) toolIndex[ws] = (toolIndex[ws] + toolDelta) % n;
    });
    _show();
  }

  Future<void> _invoke(ToolAction a) async {
    final it = selected;
    if (a.needsItem && it?.data == null) {
      setState(() => status = 'Select an item first.');
      return;
    }
    if (a.confirm && pending != a) {
      setState(() {
        pending = a;
        status = 'DRY RUN — press ${a.key} again to ${a.label}, any other key cancels.';
      });
      return;
    }
    pending = null;
    if (a.prompt != null) {
      setState(() {
        mode = _Mode.input;
        inputFor = a;
        input.text = a.initial?.call(it) ?? '';
      });
      return;
    }
    await _execute(a, '');
  }

  Future<void> _execute(ToolAction a, String text) async {
    final s = st;
    setState(() => status = '${a.label}…');
    String? out;
    try {
      out = await a.run(Ctx(selected, s.index, text, (i) => s.index = i));
    } catch (e) {
      out = 'Error: $e';
    }
    if (out != null) s.output = out;
    await _reload();
  }

  List<(int, int, String)> get _paletteMatches {
    final q = input.text.toLowerCase();
    bool fuzzy(String s) {
      var i = 0;
      for (final ch in s.toLowerCase().split('')) {
        if (i < q.length && ch == q[i]) i++;
      }
      return i == q.length;
    }

    final all = [
      for (final (w, space) in spaces.indexed)
        for (final (t, tl) in space.tools.indexed)
          if (fuzzy('${space.name} ${tl.name}')) (w, t, '${space.name} › ${tl.name}', fuzzy(tl.name))
    ];
    // Tool-name matches rank above matches that only hit via the workspace name.
    return [for (final first in [true, false]) for (final m in all) if (m.$4 == first) (m.$1, m.$2, m.$3)];
  }

  bool _onKey(KeyboardEvent e) {
    if (mode != _Mode.normal) {
      if (e.logicalKey == LogicalKey.escape) {
        setState(() => mode = _Mode.normal);
        return true;
      }
      if (mode == _Mode.palette && (e.logicalKey == LogicalKey.arrowDown || e.logicalKey == LogicalKey.arrowUp)) {
        setState(() => paletteIndex += e.logicalKey == LogicalKey.arrowDown ? 1 : -1);
        return true;
      }
      return false;
    }
    final ch = e.character;
    if (pending != null && ch != pending!.key) {
      setState(() {
        pending = null;
        status = 'Cancelled.';
      });
      return true;
    }
    if (e.matches(LogicalKey.keyP, ctrl: true) || ch == '/') {
      setState(() {
        mode = _Mode.palette;
        paletteIndex = 0;
        input.text = '';
      });
      return true;
    }
    switch (e.logicalKey) {
      case LogicalKey.tab:
        _switch(toolDelta: e.isShiftPressed ? -1 : 1);
        return true;
      case LogicalKey.arrowUp:
        _select(st.index - 1);
        return true;
      case LogicalKey.arrowDown:
        _select(st.index + 1);
        return true;
      case LogicalKey.pageUp || LogicalKey.pageDown:
        final c = st.detailCtl;
        c.jumpTo((c.offset + (e.logicalKey == LogicalKey.pageDown ? 15 : -15)).clamp(0, c.maxScrollExtent));
        setState(() {});
        return true;
      default:
    }
    switch (ch) {
      case 'q':
        shutdownApp();
      case 'j':
        _select(st.index + 1);
      case 'k':
        _select(st.index - 1);
      case 'r':
        _reload();
      case ']':
        _switch(toolDelta: 1);
      case '[':
        _switch(toolDelta: -1);
      case final c? when RegExp(r'^[1-9]$').hasMatch(c) && int.parse(c) <= spaces.length:
        _switch(space: int.parse(c) - 1);
      default:
        final a = tool.actions.where((a) => a.key == ch).firstOrNull;
        if (a == null) return false;
        _invoke(a);
    }
    return true;
  }

  void _submit(String text) {
    if (mode == _Mode.palette) {
      final m = _paletteMatches;
      setState(() => mode = _Mode.normal);
      if (m.isNotEmpty) {
        final pick = m[paletteIndex.clamp(0, m.length - 1)];
        _switch(space: pick.$1, toolAt: pick.$2);
      }
      return;
    }
    final a = inputFor!;
    setState(() => mode = _Mode.normal);
    if (text.trim().isNotEmpty) _execute(a, text.trim());
  }

  // ---- UI

  Component _tab(String label, bool active, void Function() onTap, {Color accent = blue}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(color: active ? accent : null),
          child: Text(label,
              style: TextStyle(color: active ? bg : dim, fontWeight: active ? FontWeight.bold : null)),
        ),
      );

  Component _panel(String title, Component child) => Container(
        decoration: BoxDecoration(
          color: panel,
          border: BoxBorder.all(color: line),
          title: BorderTitle(text: ' $title ', style: const TextStyle(color: blue)),
        ),
        child: child,
      );

  Component _list() {
    if (mode == _Mode.palette) {
      final m = _paletteMatches;
      final sel = m.isEmpty ? -1 : paletteIndex.clamp(0, m.length - 1);
      return _panel('Command palette', ListView.builder(
        itemCount: m.length,
        itemBuilder: (_, i) => GestureDetector(
          onTap: () {
            setState(() => mode = _Mode.normal);
            _switch(space: m[i].$1, toolAt: m[i].$2);
          },
          child: Text('${i == sel ? '▶ ' : '  '}${m[i].$3}', style: TextStyle(color: i == sel ? blue : fg)),
        ),
      ));
    }
    final items = st.items;
    if (items == null) return _panel(tool.name, const Text('Loading…', style: TextStyle(color: dim)));
    if (items.isEmpty) return _panel(tool.name, const Text('(empty)', style: TextStyle(color: dim)));
    return _panel('${tool.name} (${items.length})', ListView.builder(
      controller: st.listCtl,
      itemCount: items.length,
      itemBuilder: (_, i) {
        final sel = i == st.index;
        return GestureDetector(
          onTap: () => _select(i),
          child: Container(
            decoration: BoxDecoration(color: sel ? line : null),
            child: Text('${sel ? '▶' : ' '} ${items[i].label}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: items[i].color ?? fg)),
          ),
        );
      },
    ));
  }

  Component _inspector() {
    final s = st;
    final lines = [
      if (tool.help.isNotEmpty) ...tool.help.split('\n').map((l) => (l, dim)),
      ('', fg),
      for (final l in s.detail.split('\n'))
        (l, l.startsWith('+') && !l.startsWith('+++') ? green : l.startsWith('-') && !l.startsWith('---') ? red : l.startsWith('@@') ? purple : fg),
      if (s.output.isNotEmpty) ...[('', fg), ('── output ──', yellow), ...s.output.split('\n').map((l) => (l, fg))],
    ];
    // shortcut: very long diffs/logs are capped at 3000 lines; add virtualization if that bites.
    final shown = lines.length > 3000 ? [...lines.take(3000), ('… ${lines.length - 3000} more lines', dim)] : lines;
    final image = selected?.image;
    return _panel('Inspector', SingleChildScrollView(
      controller: s.detailCtl,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (image != null) SizedBox(height: 12, child: Image.file(image)),
        for (final (t, c) in shown) Text(t, style: TextStyle(color: c)),
      ]),
    ));
  }

  Component _footer() {
    if (mode != _Mode.normal) {
      return Container(
        decoration: const BoxDecoration(color: panel),
        child: Row(children: [
          Text(mode == _Mode.palette ? ' ⌕ ' : ' ${inputFor!.prompt} › ', style: const TextStyle(color: yellow)),
          Expanded(
            child: TextField(
              controller: input,
              focused: true,
              onChanged: (_) => setState(() => paletteIndex = 0),
              onSubmitted: _submit,
            ),
          ),
          const Text(' enter ok · esc cancel ', style: TextStyle(color: dim)),
        ]),
      );
    }
    final keys = tool.actions.map((a) => '${a.key == ' ' ? 'space' : a.key} ${a.label}').join('  ');
    return Container(
      decoration: const BoxDecoration(color: panel),
      child: Column(children: [
        Text(' $keys', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: fg)),
        Text(status.isNotEmpty ? ' $status' : ' 1-5 workspace · tab/[ ] tool · ↑↓/jk select · pgup/pgdn scroll · r refresh · / or ctrl+p palette · q quit',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pending != null ? red : status.isNotEmpty ? yellow : dim)),
      ]),
    );
  }

  @override
  Component build(BuildContext context) {
    final p = component.project;
    return Focusable(
      focused: true,
      onKeyEvent: _onKey,
      child: Container(
        decoration: const BoxDecoration(color: bg),
        child: Column(children: [
          Row(children: [
            const Text(' ◆ DartForge ', style: TextStyle(color: blue, fontWeight: FontWeight.bold)),
            for (final (i, s) in spaces.indexed) _tab('${i + 1} ${s.name}', i == ws, () => _switch(space: i)),
            const Spacer(),
            Text(' ${p.name}${branch.isEmpty ? '' : ' ⎇ $branch'} ', style: const TextStyle(color: dim)),
          ]),
          Row(children: [
            const Text('   '),
            for (final (i, t) in spaces[ws].tools.indexed)
              _tab(t.name, i == toolIndex[ws], () => _switch(toolAt: i), accent: purple),
          ]),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 2, child: _list()),
              Expanded(flex: 3, child: _inspector()),
            ]),
          ),
          _footer(),
        ]),
      ),
    );
  }
}
