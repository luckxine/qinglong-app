import 'task_bean.dart';
import 'task_next_run.dart';

/// 任务列表排序字段
enum TaskSortField { none, lastExecution, lastStart, nextRun, name, created }

/// 排序字段的中文标签
String taskSortFieldLabel(TaskSortField f) {
  switch (f) {
    case TaskSortField.none:
      return "默认顺序";
    case TaskSortField.lastExecution:
      return "最近执行";
    case TaskSortField.lastStart:
      return "上次开始";
    case TaskSortField.nextRun:
      return "下次运行";
    case TaskSortField.name:
      return "任务名称";
    case TaskSortField.created:
      return "创建时间";
  }
}

/// 字段首次选中时的默认方向：下次运行、任务名称用升序，其余用降序
bool taskSortDefaultAsc(TaskSortField f) {
  return f == TaskSortField.nextRun || f == TaskSortField.name;
}

/// 对任务列表原地排序。
///
/// - [TaskSortField.none] 不排序，保持服务端顺序；
/// - 禁用任务整体沉底，不参与方向翻转；
/// - 启用段内、禁用段内各自置顶最前，置顶不参与方向翻转；
/// - 空值永远沉底，不随升/降翻转；
/// - [timezone] 仅用于「下次运行」推算；
/// - [now] 用于固定「下次运行」的起算时间，便于测试。
void applyTaskSort(
  List<TaskBean> items, {
  required TaskSortField field,
  required bool asc,
  String? timezone,
  DateTime? now,
}) {
  if (field == TaskSortField.none) return;

  // 下次运行需要解析 cron，先按任务算一次，避免比较器里重复推算。
  // 直接以对象为 key：TaskBean 未重写 ==/hashCode，Map 走身份比较，
  // 即使 hashCode 相同也能通过 == 区分，不会出现 sId 缺失时撞槽。
  final Map<TaskBean, DateTime?> nextRunCache = <TaskBean, DateTime?>{};
  if (field == TaskSortField.nextRun) {
    final DateTime start = now ?? DateTime.now();
    for (final TaskBean item in items) {
      nextRunCache[item] = nextRunOf(
        item,
        timezone: timezone,
        from: start,
      );
    }
  }

  items.sort((a, b) {
    // 已禁用整体沉底：启用在前，禁用在后
    final int disabled =
        (a.isDisabled == 1 ? 1 : 0) - (b.isDisabled == 1 ? 1 : 0);
    if (disabled != 0) return disabled;

    // 启用段内、禁用段内各自置顶最前
    final int pinned = (b.isPinned == 1 ? 1 : 0) - (a.isPinned == 1 ? 1 : 0);
    if (pinned != 0) return pinned;

    final int compared = _compareByField(field, a, b, asc, nextRunCache);
    if (compared != 0) return compared;

    // 平局兜底：创建时间降序，再按 sId 升序，保证顺序稳定
    final int createdA = a.created ?? 0;
    final int createdB = b.created ?? 0;
    if (createdA != createdB) return createdB.compareTo(createdA);
    return (a.sId ?? "").compareTo(b.sId ?? "");
  });
}

int _compareByField(
  TaskSortField field,
  TaskBean a,
  TaskBean b,
  bool asc,
  Map<TaskBean, DateTime?> nextRunCache,
) {
  switch (field) {
    case TaskSortField.lastExecution:
      return _compareInt(a.lastExecutionTime, b.lastExecutionTime, asc);
    case TaskSortField.lastStart:
      return _compareInt(a.lastRunningTime, b.lastRunningTime, asc);
    case TaskSortField.nextRun:
      return _compareTime(nextRunCache[a], nextRunCache[b], asc);
    case TaskSortField.name:
      return _compareName(a.name, b.name, asc);
    case TaskSortField.created:
      return _compareInt(a.created, b.created, asc);
    case TaskSortField.none:
      return 0;
  }
}

/// 空值沉底比较：两边都空算平局；只在两边都有值时应用方向
int _compareEmpty(bool aEmpty, bool bEmpty, int Function() compare) {
  if (aEmpty && bEmpty) return 0;
  if (aEmpty) return 1;
  if (bEmpty) return -1;
  return compare();
}

int _compareInt(int? a, int? b, bool asc) {
  final bool aEmpty = a == null || a <= 0;
  final bool bEmpty = b == null || b <= 0;
  return _compareEmpty(aEmpty, bEmpty, () {
    final int result = a!.compareTo(b!);
    return asc ? result : -result;
  });
}

int _compareTime(DateTime? a, DateTime? b, bool asc) {
  return _compareEmpty(a == null, b == null, () {
    final int result = a!.compareTo(b!);
    return asc ? result : -result;
  });
}

int _compareName(String? a, String? b, bool asc) {
  final String nameA = (a ?? "").trim();
  final String nameB = (b ?? "").trim();
  return _compareEmpty(nameA.isEmpty, nameB.isEmpty, () {
    final int result = nameA.toLowerCase().compareTo(nameB.toLowerCase());
    return asc ? result : -result;
  });
}
