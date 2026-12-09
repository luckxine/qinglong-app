import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_merge.dart';

TaskBean bean(String? id) => TaskBean(sId: id, name: id);

void main() {
  group('mergeLoadedTasks', () {
    test('按 sId 原地替换并保持原顺序', () {
      final TaskBean a = bean('a');
      final TaskBean b = bean('b');
      final TaskBean c = bean('c');
      final TaskBean freshA = TaskBean(sId: 'a', name: 'a2');
      final TaskBean freshB = TaskBean(sId: 'b', name: 'b2');

      final List<TaskBean> merged = mergeLoadedTasks(
        <TaskBean>[a, b, c],
        <TaskBean>[freshB, freshA],
      );

      expect(merged.length, 3);
      expect(merged[0].name, 'a2');
      expect(merged[1].name, 'b2');
      expect(identical(merged[0], freshA), isTrue);
      expect(identical(merged[1], freshB), isTrue);
      expect(identical(merged[2], c), isTrue);
    });

    test('服务端新增条目按 fresh 顺序追加到末尾', () {
      final TaskBean a = bean('a');
      final TaskBean freshB = bean('b');
      final TaskBean freshC = bean('c');

      final List<TaskBean> merged = mergeLoadedTasks(
        <TaskBean>[a],
        <TaskBean>[freshB, freshC],
      );

      expect(merged.map((e) => e.sId).toList(), <String?>['a', 'b', 'c']);
      expect(identical(merged[1], freshB), isTrue);
      expect(identical(merged[2], freshC), isTrue);
    });

    test('已存在条目不会被重复追加', () {
      final TaskBean freshA = bean('a');
      final TaskBean freshB = bean('b');

      final List<TaskBean> merged = mergeLoadedTasks(
        <TaskBean>[bean('a'), bean('b')],
        <TaskBean>[freshA, freshB],
      );

      expect(merged.length, 2);
      expect(identical(merged[0], freshA), isTrue);
      expect(identical(merged[1], freshB), isTrue);
    });

    test('sId 为 null 的条目保留原样并追加新条目', () {
      final TaskBean orphan = bean(null);
      final TaskBean freshOrphan = bean(null);
      final TaskBean freshA = bean('a');

      final List<TaskBean> merged = mergeLoadedTasks(
        <TaskBean>[orphan],
        <TaskBean>[freshOrphan, freshA],
      );

      expect(merged.length, 3);
      expect(identical(merged[0], orphan), isTrue);
      expect(identical(merged[1], freshOrphan), isTrue);
      expect(identical(merged[2], freshA), isTrue);
    });
  });
}
