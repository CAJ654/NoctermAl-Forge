import 'dart:io';

import 'package:dartforge/dartforge.dart';
import 'package:nocterm/nocterm.dart';

Future<void> main(List<String> args) async {
  final root = Directory(args.isNotEmpty ? args.first : Directory.current.path).absolute;
  if (!root.existsSync()) {
    stderr.writeln('dartforge: directory not found: ${root.path}');
    exit(64);
  }
  await runApp(DartForgeApp(Project(root.path)));
}
