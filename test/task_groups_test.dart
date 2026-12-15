import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_groups.dart';

List<String?> idsOf(List<TaskBean> items) {
  return items.map((TaskBean e) => e.sId).toList();
}

void main() {
  group('taskMatchesSearch', () {
    final TaskBean item = TaskBean(
      sId: "t1",
      name: "每日签到",
      command: "node signIn.js",
      schedule: "0 8 * * *",
    );

    test('空搜索全部命中', () {
      expect(taskMatchesSearch(item, ""), isTrue);
    });

    test('按名称匹配', () {
      expect(taskMatchesSearch(item, "签到"), isTrue);
      expect(taskMatchesSearch(item, "不存在"), isFalse);
    });

    test('按命令匹配且忽略大小写', () {
      expect(taskMatchesSearch(item, "signin"), isTrue);
      expect(taskMatchesSearch(item, "SIGNIN"), isTrue);
      expect(taskMatchesSearch(item, "node"), isTrue);
    });

    test('按日程匹配', () {
      expect(taskMatchesSearch(item, "0 8"), isTrue);
      expect(taskMatchesSearch(item, "* *"), isTrue);
      expect(taskMatchesSearch(item, "0 9"), isFalse);
    });

    test('字段为空时不抛异常且不命中', () {
      final TaskBean empty = TaskBean(sId: "empty");
      expect(taskMatchesSearch(empty, ""), isTrue);
      expect(taskMatchesSearch(empty, "x"), isFalse);
    });
  });

  group('filterTasksBySearch', () {
    test('保持原顺序', () {
      final TaskBean a = TaskBean(sId: "a", name: "alpha");
      final TaskBean b = TaskBean(sId: "b", name: "beta");
      final TaskBean c = TaskBean(sId: "c", name: "Alpha2");
      final List<TaskBean> items = <TaskBean>[a, b, c];

      expect(idsOf(filterTasksBySearch(items, "")), <String?>["a", "b", "c"]);
      expect(
        idsOf(filterTasksBySearch(items, "alpha")),
        <String?>["a", "c"],
      );
      expect(filterTasksBySearch(items, "zzz"), isEmpty);
    });
  });

  group('splitTaskGroups', () {
    test('拆分且两组保持原顺序', () {
      final TaskBean a = TaskBean(sId: "a");
      final TaskBean b = TaskBean(sId: "b", isDisabled: 1);
      final TaskBean c = TaskBean(sId: "c", isDisabled: 0);
      final TaskBean d = TaskBean(sId: "d", isDisabled: 1);

      final TaskGroups groups = splitTaskGroups(<TaskBean>[a, b, c, d]);
      expect(idsOf(groups.enabled), <String?>["a", "c"]);
      expect(idsOf(groups.disabled), <String?>["b", "d"]);
    });

    test('全启用时禁用组为空', () {
      final TaskGroups groups = splitTaskGroups(<TaskBean>[
        TaskBean(sId: "a"),
        TaskBean(sId: "b", isDisabled: 0),
      ]);
      expect(idsOf(groups.enabled), <String?>["a", "b"]);
      expect(groups.disabled, isEmpty);
    });

    test('全禁用时启用组为空', () {
      final TaskGroups groups = splitTaskGroups(<TaskBean>[
        TaskBean(sId: "a", isDisabled: 1),
        TaskBean(sId: "b", isDisabled: 1),
      ]);
      expect(groups.enabled, isEmpty);
      expect(idsOf(groups.disabled), <String?>["a", "b"]);
    });

    test('空列表返回两个空组', () {
      final TaskGroups groups = splitTaskGroups(<TaskBean>[]);
      expect(groups.enabled, isEmpty);
      expect(groups.disabled, isEmpty);
    });
  });
}
