import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_sort.dart';

List<String?> idsOf(List<TaskBean> items) {
  return items.map((TaskBean e) => e.sId).toList();
}

void main() {
  group('applyTaskSort 置顶', () {
    test('升序与降序置顶任务都排最前', () {
      final TaskBean a = TaskBean(
        sId: "a",
        lastExecutionTime: 100,
        created: 1,
      );
      final TaskBean pinned = TaskBean(
        sId: "p",
        lastExecutionTime: 1,
        created: 2,
        isPinned: 1,
      );
      final TaskBean b = TaskBean(
        sId: "b",
        lastExecutionTime: 50,
        created: 3,
      );

      final List<TaskBean> ascItems = <TaskBean>[a, b, pinned];
      applyTaskSort(
        ascItems,
        field: TaskSortField.lastExecution,
        asc: true,
      );
      expect(idsOf(ascItems), <String?>["p", "b", "a"]);

      final List<TaskBean> descItems = <TaskBean>[a, b, pinned];
      applyTaskSort(
        descItems,
        field: TaskSortField.lastExecution,
        asc: false,
      );
      expect(idsOf(descItems), <String?>["p", "a", "b"]);
    });
  });

  group('applyTaskSort 最近执行', () {
    test('升序与降序正确，null 与 0 都沉底', () {
      final TaskBean older = TaskBean(
        sId: "older",
        lastExecutionTime: 100,
        created: 1,
      );
      final TaskBean newer = TaskBean(
        sId: "newer",
        lastExecutionTime: 200,
        created: 2,
      );
      final TaskBean none = TaskBean(sId: "none", created: 3);
      final TaskBean zero = TaskBean(
        sId: "zero",
        lastExecutionTime: 0,
        created: 4,
      );

      final List<TaskBean> ascItems = <TaskBean>[none, newer, zero, older];
      applyTaskSort(
        ascItems,
        field: TaskSortField.lastExecution,
        asc: true,
      );
      // 非空值升序，空值按平局兜底（created 降序）沉底
      expect(idsOf(ascItems), <String?>["older", "newer", "zero", "none"]);

      final List<TaskBean> descItems = <TaskBean>[none, older, zero, newer];
      applyTaskSort(
        descItems,
        field: TaskSortField.lastExecution,
        asc: false,
      );
      expect(idsOf(descItems), <String?>["newer", "older", "zero", "none"]);
    });

    test('上次开始同样支持排序', () {
      final TaskBean a = TaskBean(sId: "a", lastRunningTime: 10, created: 1);
      final TaskBean b = TaskBean(sId: "b", lastRunningTime: 20, created: 2);

      final List<TaskBean> items = <TaskBean>[a, b];
      applyTaskSort(items, field: TaskSortField.lastStart, asc: false);
      expect(idsOf(items), <String?>["b", "a"]);
    });
  });

  group('applyTaskSort 任务名称', () {
    test('升序忽略大小写', () {
      final TaskBean cherry = TaskBean(sId: "3", name: "cherry", created: 1);
      final TaskBean banana = TaskBean(sId: "2", name: "Banana", created: 2);
      final TaskBean apple = TaskBean(sId: "1", name: "Apple", created: 3);

      final List<TaskBean> items = <TaskBean>[cherry, banana, apple];
      applyTaskSort(items, field: TaskSortField.name, asc: true);
      expect(idsOf(items), <String?>["1", "2", "3"]);
    });

    test('名称为空时沉底', () {
      final TaskBean named = TaskBean(sId: "named", name: "x", created: 1);
      final TaskBean empty = TaskBean(sId: "empty", name: "  ", created: 2);
      final TaskBean none = TaskBean(sId: "none", created: 3);

      final List<TaskBean> items = <TaskBean>[empty, none, named];
      applyTaskSort(items, field: TaskSortField.name, asc: true);
      expect(idsOf(items), <String?>["named", "none", "empty"]);
    });
  });

  group('applyTaskSort 下次运行', () {
    final DateTime now = DateTime.utc(2026, 1, 1, 2, 2); // 上海 10:02

    test('按固定 now 升序排列，无法推算的沉底', () {
      final TaskBean soon = TaskBean(
        sId: "soon",
        schedule: "*/5 * * * *",
        created: 1,
      );
      final TaskBean later = TaskBean(
        sId: "later",
        schedule: "0 0 * * *",
        created: 2,
      );
      final TaskBean never = TaskBean(
        sId: "never",
        schedule: "@once",
        created: 3,
      );

      final List<TaskBean> items = <TaskBean>[never, later, soon];
      applyTaskSort(
        items,
        field: TaskSortField.nextRun,
        asc: true,
        timezone: "Asia/Shanghai",
        now: now,
      );
      expect(idsOf(items), <String?>["soon", "later", "never"]);
    });

    test('缺少 sId 时按对象区分，不会共用缓存', () {
      final TaskBean soon = TaskBean(
        name: "soon",
        schedule: "*/5 * * * *",
        created: 1,
      );
      final TaskBean later = TaskBean(
        name: "later",
        schedule: "0 0 * * *",
        created: 2,
      );

      final List<TaskBean> items = <TaskBean>[later, soon];
      applyTaskSort(
        items,
        field: TaskSortField.nextRun,
        asc: true,
        timezone: "Asia/Shanghai",
        now: now,
      );
      expect(
        items.map((TaskBean e) => e.name).toList(),
        <String?>["soon", "later"],
      );
    });

    test('降序时空值依然沉底', () {
      final TaskBean soon = TaskBean(
        sId: "soon",
        schedule: "*/5 * * * *",
        created: 1,
      );
      final TaskBean later = TaskBean(
        sId: "later",
        schedule: "0 0 * * *",
        created: 2,
      );
      final TaskBean never = TaskBean(
        sId: "never",
        schedule: "@once",
        created: 3,
      );

      final List<TaskBean> items = <TaskBean>[never, soon, later];
      applyTaskSort(
        items,
        field: TaskSortField.nextRun,
        asc: false,
        timezone: "Asia/Shanghai",
        now: now,
      );
      expect(idsOf(items), <String?>["later", "soon", "never"]);
    });
  });

  group('applyTaskSort 兜底', () {
    test('平局时按 created 降序', () {
      final TaskBean older = TaskBean(
        sId: "older",
        name: "same",
        created: 100,
      );
      final TaskBean newer = TaskBean(
        sId: "newer",
        name: "same",
        created: 200,
      );

      final List<TaskBean> items = <TaskBean>[older, newer];
      applyTaskSort(items, field: TaskSortField.name, asc: true);
      expect(idsOf(items), <String?>["newer", "older"]);
    });

    test('默认顺序保持原样', () {
      final TaskBean a = TaskBean(sId: "a", lastExecutionTime: 1, created: 1);
      final TaskBean b = TaskBean(sId: "b", lastExecutionTime: 2, created: 2);

      final List<TaskBean> items = <TaskBean>[a, b];
      applyTaskSort(items, field: TaskSortField.none, asc: true);
      expect(idsOf(items), <String?>["a", "b"]);
    });

    test('创建时间字段支持升降序', () {
      final TaskBean a = TaskBean(sId: "a", created: 100);
      final TaskBean b = TaskBean(sId: "b", created: 200);

      final List<TaskBean> ascItems = <TaskBean>[b, a];
      applyTaskSort(ascItems, field: TaskSortField.created, asc: true);
      expect(idsOf(ascItems), <String?>["a", "b"]);

      final List<TaskBean> descItems = <TaskBean>[a, b];
      applyTaskSort(descItems, field: TaskSortField.created, asc: false);
      expect(idsOf(descItems), <String?>["b", "a"]);
    });
  });

  group('applyTaskSort 禁用沉底', () {
    test('禁用任务最近执行最新仍排在启用任务之后', () {
      final TaskBean enabledOld = TaskBean(
        sId: "enabledOld",
        lastExecutionTime: 100,
        created: 1,
      );
      final TaskBean enabledNew = TaskBean(
        sId: "enabledNew",
        lastExecutionTime: 200,
        created: 2,
      );
      final TaskBean disabledNewest = TaskBean(
        sId: "disabledNewest",
        lastExecutionTime: 999,
        created: 3,
        isDisabled: 1,
      );
      final TaskBean disabledOlder = TaskBean(
        sId: "disabledOlder",
        lastExecutionTime: 500,
        created: 4,
        isDisabled: 1,
      );

      final List<TaskBean> ascItems = <TaskBean>[
        disabledNewest,
        enabledOld,
        disabledOlder,
        enabledNew,
      ];
      applyTaskSort(
        ascItems,
        field: TaskSortField.lastExecution,
        asc: true,
      );
      expect(
        idsOf(ascItems),
        <String?>["enabledOld", "enabledNew", "disabledOlder", "disabledNewest"],
      );

      final List<TaskBean> descItems = <TaskBean>[
        disabledNewest,
        enabledOld,
        disabledOlder,
        enabledNew,
      ];
      applyTaskSort(
        descItems,
        field: TaskSortField.lastExecution,
        asc: false,
      );
      expect(
        idsOf(descItems),
        <String?>["enabledNew", "enabledOld", "disabledNewest", "disabledOlder"],
      );
    });

    test('置顶且禁用排在禁用组最前，但在所有启用任务之后', () {
      final TaskBean enabled = TaskBean(
        sId: "enabled",
        lastExecutionTime: 10,
        created: 1,
      );
      final TaskBean pinnedDisabled = TaskBean(
        sId: "pinnedDisabled",
        lastExecutionTime: 1,
        created: 2,
        isPinned: 1,
        isDisabled: 1,
      );
      final TaskBean normalDisabled = TaskBean(
        sId: "normalDisabled",
        lastExecutionTime: 500,
        created: 3,
        isDisabled: 1,
      );

      final List<TaskBean> items = <TaskBean>[
        normalDisabled,
        enabled,
        pinnedDisabled,
      ];
      applyTaskSort(
        items,
        field: TaskSortField.lastExecution,
        asc: false,
      );
      expect(
        idsOf(items),
        <String?>["enabled", "pinnedDisabled", "normalDisabled"],
      );
    });

    test('启用且从未执行仍排在禁用任务之前', () {
      final TaskBean enabledEmpty = TaskBean(sId: "enabledEmpty", created: 1);
      final TaskBean disabledHasValue = TaskBean(
        sId: "disabledHasValue",
        lastExecutionTime: 999,
        created: 2,
        isDisabled: 1,
      );

      final List<TaskBean> ascItems = <TaskBean>[
        disabledHasValue,
        enabledEmpty,
      ];
      applyTaskSort(
        ascItems,
        field: TaskSortField.lastExecution,
        asc: true,
      );
      expect(
        idsOf(ascItems),
        <String?>["enabledEmpty", "disabledHasValue"],
      );

      final List<TaskBean> descItems = <TaskBean>[
        disabledHasValue,
        enabledEmpty,
      ];
      applyTaskSort(
        descItems,
        field: TaskSortField.lastExecution,
        asc: false,
      );
      expect(
        idsOf(descItems),
        <String?>["enabledEmpty", "disabledHasValue"],
      );
    });

    test('全禁用列表内仍按字段排序', () {
      final TaskBean b = TaskBean(sId: "b", name: "Beta", isDisabled: 1);
      final TaskBean a = TaskBean(sId: "a", name: "alpha", isDisabled: 1);
      final TaskBean c = TaskBean(sId: "c", name: "gamma", isDisabled: 1);

      final List<TaskBean> ascItems = <TaskBean>[b, c, a];
      applyTaskSort(ascItems, field: TaskSortField.name, asc: true);
      expect(idsOf(ascItems), <String?>["a", "b", "c"]);

      final List<TaskBean> descItems = <TaskBean>[b, c, a];
      applyTaskSort(descItems, field: TaskSortField.name, asc: false);
      expect(idsOf(descItems), <String?>["c", "b", "a"]);
    });

    test('默认顺序不改变原列表', () {
      final TaskBean disabled = TaskBean(
        sId: "disabled",
        lastExecutionTime: 999,
        created: 2,
        isDisabled: 1,
      );
      final TaskBean enabled = TaskBean(
        sId: "enabled",
        lastExecutionTime: 1,
        created: 1,
      );

      final List<TaskBean> items = <TaskBean>[disabled, enabled];
      applyTaskSort(items, field: TaskSortField.none, asc: true);
      expect(idsOf(items), <String?>["disabled", "enabled"]);
    });
  });
}
