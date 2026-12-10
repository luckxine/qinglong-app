import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_next_run.dart';

/// 上海时间对应的 UTC 时刻（避免断言受本机时区影响）
DateTime shanghaiUtc(int month, int day, int hour, int minute) {
  return DateTime.utc(2026, month, day, hour - 8, minute);
}

void main() {
  group('normalizeCronSchedule', () {
    test('展开常用短语', () {
      expect(normalizeCronSchedule("@daily"), "0 0 * * *");
      expect(normalizeCronSchedule("@hourly"), "0 * * * *");
      expect(normalizeCronSchedule("@weekly"), "0 0 * * 0");
      expect(normalizeCronSchedule("@monthly"), "0 0 1 * *");
      expect(normalizeCronSchedule("@yearly"), "0 0 1 1 *");
    });

    test('一次性触发与非法输入返回 null', () {
      expect(normalizeCronSchedule("@once"), isNull);
      expect(normalizeCronSchedule("@boot"), isNull);
      expect(normalizeCronSchedule("@reboot"), isNull);
      expect(normalizeCronSchedule("abc"), isNull);
      expect(normalizeCronSchedule(""), isNull);
      expect(normalizeCronSchedule(null), isNull);
    });

    test('六段 cron 忽略秒段', () {
      expect(normalizeCronSchedule("*/10 * * * * *"), "* * * * *");
      expect(normalizeCronSchedule("0 */5 * * * *"), "*/5 * * * *");
    });
  });

  group('nextRunOfSchedule', () {
    test('*/5 从 10:02 推到 10:05', () {
      final DateTime? next = nextRunOfSchedule(
        "*/5 * * * *",
        timezone: "Asia/Shanghai",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 1, 10, 5));
    });

    test('每天 0 点推到次日 00:00', () {
      final DateTime? next = nextRunOfSchedule(
        "0 0 * * *",
        timezone: "Asia/Shanghai",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 2, 0, 0));
    });

    test('六段 cron 忽略秒段，从 10:02 推到 10:03', () {
      final DateTime? next = nextRunOfSchedule(
        "*/10 * * * * *",
        timezone: "Asia/Shanghai",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 1, 10, 3));
    });

    test('@daily 推到次日 00:00', () {
      final DateTime? next = nextRunOfSchedule(
        "@daily",
        timezone: "Asia/Shanghai",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 2, 0, 0));
    });

    test('@once / @boot 没有下一次', () {
      expect(
        nextRunOfSchedule("@once", timezone: "Asia/Shanghai"),
        isNull,
      );
      expect(
        nextRunOfSchedule("@boot", timezone: "Asia/Shanghai"),
        isNull,
      );
    });

    test('非法表达式返回 null', () {
      expect(nextRunOfSchedule("abc", timezone: "Asia/Shanghai"), isNull);
      expect(nextRunOfSchedule(null, timezone: "Asia/Shanghai"), isNull);
    });

    test('时区非法时回退 Asia/Shanghai 且不抛异常', () {
      final DateTime? next = nextRunOfSchedule(
        "*/5 * * * *",
        timezone: "Mars/Olympus",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 1, 10, 5));
    });

    test('时区为空时按 Asia/Shanghai 计算', () {
      final DateTime? next = nextRunOfSchedule(
        "0 0 * * *",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 2, 0, 0));
    });
  });

  group('nextRunOf', () {
    test('主 schedule 与额外 schedule 取最早', () {
      final TaskBean bean = TaskBean(schedule: "0 0 * * *")
        ..extraSchedules = <String>["*/5 * * * *"];

      final DateTime? next = nextRunOf(
        bean,
        timezone: "Asia/Shanghai",
        from: shanghaiUtc(1, 1, 10, 2),
      );
      expect(next, isNotNull);
      expect(next!.toUtc(), shanghaiUtc(1, 1, 10, 5));
    });

    test('全部 schedule 都无法推算时返回 null', () {
      final TaskBean bean = TaskBean(schedule: "@once")
        ..extraSchedules = <String>["@boot"];

      expect(
        nextRunOf(
          bean,
          timezone: "Asia/Shanghai",
          from: shanghaiUtc(1, 1, 10, 2),
        ),
        isNull,
      );
    });
  });
}
