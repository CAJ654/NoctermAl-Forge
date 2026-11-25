import 'dart:io';

import 'package:dartforge/dartforge.dart';
import 'package:nocterm/nocterm.dart';
import 'package:test/test.dart';

void main() {
  test('shell: workspaces, palette jump, dry-run confirm', () async {
    await testNocterm('smoke', (tester) async {
      Future<void> type(String ch, LogicalKey key) => tester.sendKeyEvent(KeyboardEvent(logicalKey: key, character: ch));
      Future<void> settle() async {
        await Future<void>.delayed(const Duration(seconds: 1));
        await tester.pump();
      }

      await tester.pumpComponent(DartForgeApp(Project(Directory.current.path)));
      await settle();
      expect(tester.terminalState, containsText('DartForge'));
      expect(tester.terminalState, containsText('Staging & Diff'));

      await type('4', LogicalKey.digit4);
      expect(tester.terminalState, containsText('Changelog Drafter'));

      await type('/', LogicalKey.slash);
      expect(tester.terminalState, containsText('Command palette'));
      for (final c in 'cron'.split('')) {
        await type(c, LogicalKey.keyC); // TextField reads the character
      }
      await tester.sendEnter();
      await settle();
      expect(tester.terminalState, containsText('Schedules found in .github/workflows'));

      // Destructive actions need a second press: Time & Invoices › delete (x) on an empty list is
      // guarded by needsItem, so use Tracer › clear traces which needs no item.
      await type('5', LogicalKey.digit5);
      await tester.sendTab();
      await tester.sendTab();
      await settle();
      await type('x', LogicalKey.keyX);
      expect(tester.terminalState, containsText('DRY RUN'));
      await type('k', LogicalKey.keyK); // any other key cancels
      expect(tester.terminalState, containsText('Cancelled.'));
    }, size: const Size(160, 40));
  });
}
