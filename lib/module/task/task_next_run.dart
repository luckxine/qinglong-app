import 'package:qinglong_app/base/cron_parse.dart';
import 'package:timezone/timezone.dart';

import 'task_bean.dart';

/// 面板时区缺失或非法时的兜底时区
const String _defaultTimezone = "Asia/Shanghai";

/// 复用同一个 Cron 实例：工厂内部会初始化时区数据库，
/// 排序时逐条调用也不至于重复初始化。
Cron? _sharedCron;

Cron get _cronInstance => _sharedCron ??= Cron();

/// 把面板的 schedule 规整成 5 段标准 cron，供下次运行时间推算使用。
///
/// - 空串返回 null；
/// - @yearly、@daily 等短语展开成对应 cron；
/// - @once、@boot、@reboot 属于一次性触发，没有「下一次」，返回 null；
/// - 字段数大于等于 6 时视为带秒段，取最后 5 段；
/// - 其余字段数不是 5 的返回 null。
String? normalizeCronSchedule(String? raw) {
  if (raw == null) return null;
  final String text = raw.trim();
  if (text.isEmpty) return null;
  switch (text) {
    case "@yearly":
    case "@annually":
      return "0 0 1 1 *";
    case "@monthly":
      return "0 0 1 * *";
    case "@weekly":
      return "0 0 * * 0";
    case "@daily":
    case "@midnight":
      return "0 0 * * *";
    case "@hourly":
      return "0 * * * *";
    case "@once":
    case "@boot":
    case "@reboot":
      return null;
  }

  final List<String> fields = text.split(RegExp(r"\s+"));
  if (fields.length >= 6) {
    // 首位是秒段，推算下次运行时忽略
    return fields.sublist(fields.length - 5).join(" ");
  }
  if (fields.length != 5) return null;
  return fields.join(" ");
}

/// 推算单条 schedule 的下次运行时间；无法推算时返回 null。
///
/// [timezone] 为空或非法时回退 [Asia/Shanghai]；[from] 默认当前时间。
DateTime? nextRunOfSchedule(
  String? schedule, {
  String? timezone,
  DateTime? from,
}) {
  try {
    final String? normalized = normalizeCronSchedule(schedule);
    if (normalized == null) return null;

    // Cron 工厂内部会 initializeTimeZones，这里取共享实例让时区库可用
    final Cron cron = _cronInstance;
    Location location;
    final String tzName = (timezone == null || timezone.trim().isEmpty)
        ? _defaultTimezone
        : timezone.trim();
    try {
      location = getLocation(tzName);
    } catch (_) {
      // 时区名非法时回退默认时区
      location = getLocation(_defaultTimezone);
    }

    final DateTime start = from ?? DateTime.now();
    final TZDateTime startTime = TZDateTime.from(start, location);
    final TZDateTime next = cron
        .parse(normalized, location.name, startTime)
        .next();
    return next.toLocal();
  } catch (_) {
    // 非法 cron 表达式、越界日期等一律视为无法推算
    return null;
  }
}

/// 推算任务的下次运行时间：主 schedule 与额外 schedule 全部计算后取最早值。
DateTime? nextRunOf(TaskBean bean, {String? timezone, DateTime? from}) {
  try {
    final DateTime start = from ?? DateTime.now();
    DateTime? earliest;
    final List<String?> schedules = <String?>[
      bean.schedule,
      ...bean.extraSchedules,
    ];
    for (final String? item in schedules) {
      final DateTime? next = nextRunOfSchedule(
        item,
        timezone: timezone,
        from: start,
      );
      if (next == null) continue;
      if (earliest == null || next.isBefore(earliest)) {
        earliest = next;
      }
    }
    return earliest;
  } catch (_) {
    return null;
  }
}
