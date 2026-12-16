import 'package:dartforge/src/logic.dart';
import 'package:test/test.dart';

void main() {
  test('parseStatus handles renames and untracked', () {
    expect(parseStatus('M  a.dart\n?? new.txt\nR  old.dart -> new.dart\n'),
        [('M', ' ', 'a.dart'), ('?', '?', 'new.txt'), ('R', ' ', 'new.dart')]);
  });

  test('firstHunkPatch keeps header and only the first hunk', () {
    const diff = 'diff --git a/x b/x\nindex 1..2 100644\n--- a/x\n+++ b/x\n'
        '@@ -1 +1 @@\n-a\n+b\n@@ -9 +9 @@\n-c\n+d\n';
    final p = firstHunkPatch(diff)!;
    expect(p, contains('+b'));
    expect(p, isNot(contains('+d')));
    expect(p, startsWith('diff --git'));
    expect(firstHunkPatch(''), isNull);
  });

  test('compareVersions orders semver-ish strings', () {
    final v = ['1.10.0', '1.2.0', '2.0.0-dev.1', '1.2.10']..sort(compareVersions);
    expect(v, ['1.2.0', '1.2.10', '1.10.0', '2.0.0-dev.1']);
  });

  test('draftChangelog groups conventional commits and flags breaking', () {
    final md = draftChangelog('1.1.0', ['feat(git): hunk staging', 'fix: crash', 'feat!: new API', 'tidy up'],
        date: DateTime(2026, 11, 25));
    expect(md, startsWith('## 1.1.0 - 2026-11-25'));
    expect(md, contains('### Features\n- **git:** hunk staging\n- new API'));
    expect(md, contains('### BREAKING CHANGES\n- new API'));
    expect(md, contains('### Bug Fixes\n- crash'));
    expect(md, contains('### Other\n- tidy up'));
  });

  test('cronNext steps, ranges, weekdays', () {
    final from = DateTime(2026, 11, 25, 10, 7); // a Wednesday
    expect(cronNext('*/15 * * * *', from, 2), [DateTime(2026, 11, 25, 10, 15), DateTime(2026, 11, 25, 10, 30)]);
    expect(cronNext('0 9 * * 1-5', from, 1), [DateTime(2026, 11, 26, 9)]);
    expect(cronNext('30 2 1 * *', from, 1), [DateTime(2026, 12, 1, 2, 30)]);
    expect(cronNext('0 0 * * 0', from, 1), [DateTime(2026, 11, 29)]); // Sunday
    expect(() => cronNext('61 * * * *', from, 1), throwsFormatException);
    expect(() => cronNext('* * *', from, 1), throwsFormatException);
  });

  test('renamePlan substitutes groups and detects collisions', () {
    final plan = renamePlan(['a/IMG_1.PNG', 'a/IMG_2.PNG', 'a/photo_2.png'], RegExp(r'^IMG_(\d+)\.PNG$'), r'photo_$1.png');
    expect(plan, {'a/IMG_1.PNG': 'a/photo_1.png', 'a/IMG_2.PNG': null});
  });

  test('prompt templates', () {
    const t = 'Hi {{name}}, diff: {{ diff }} {{name}}';
    expect(templateVars(t), ['name', 'diff']);
    expect(injectVars(t, {'name': 'Ann'}), 'Hi Ann, diff: {{ diff }} Ann');
    expect(parseAssignments('a=1; b = two words'), {'a': '1', 'b': 'two words'});
  });

  test('rebaseTodo turns rewords into exec amend', () {
    final plan = [PlanStep('abc', 'one'), PlanStep('def', 'two')..action = 'squash', PlanStep('fed', 'three')..reword = 'new'];
    expect(rebaseTodo(plan, (i) => 'm$i.txt'),
        'pick abc one\nsquash def two\npick fed three\nexec git commit --amend -q -F "m2.txt"\n');
  });

  test('pyDeclared reads pyproject and requirements', () {
    expect(
        pyDeclared(
            pyproject: '[project]\ndependencies=["Requests>=2","numpy[x]==1"]\n[tool.poetry.dependencies]\npython="^3"\nFlask_Cors="^3"\n',
            requirements: '# c\n-r other.txt\nPyYAML==6\n'),
        {'requests', 'numpy', 'flask-cors', 'pyyaml'});
  });
}
