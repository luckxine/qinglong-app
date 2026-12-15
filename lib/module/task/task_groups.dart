import 'task_bean.dart';

/// 搜索匹配：搜索词为空时全部命中。
/// 语义与列表原有过滤保持一致：名称、命令不区分大小写，日程按原文包含。
bool taskMatchesSearch(TaskBean item, String searchText) {
  if (searchText.isEmpty) return true;
  final String lower = searchText.toLowerCase();
  return (item.name?.toLowerCase().contains(lower) ?? false) ||
      (item.command?.toLowerCase().contains(lower) ?? false) ||
      (item.schedule?.contains(lower) ?? false);
}

/// 按搜索词过滤任务，保持原顺序
List<TaskBean> filterTasksBySearch(List<TaskBean> items, String searchText) {
  if (searchText.isEmpty) {
    return List<TaskBean>.of(items);
  }
  return items
      .where((TaskBean item) => taskMatchesSearch(item, searchText))
      .toList();
}

/// 启用 / 禁用分组结果
class TaskGroups {
  final List<TaskBean> enabled;
  final List<TaskBean> disabled;

  const TaskGroups({required this.enabled, required this.disabled});
}

/// 按 isDisabled 拆分任务，两组均保持原顺序
TaskGroups splitTaskGroups(List<TaskBean> items) {
  final List<TaskBean> enabled = <TaskBean>[];
  final List<TaskBean> disabled = <TaskBean>[];
  for (final TaskBean item in items) {
    if (item.isDisabled == 1) {
      disabled.add(item);
    } else {
      enabled.add(item);
    }
  }
  return TaskGroups(enabled: enabled, disabled: disabled);
}
