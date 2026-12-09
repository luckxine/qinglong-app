import 'task_bean.dart';

/// 把服务端最新数据合并进当前已加载列表：
/// - 按 sId 原地替换匹配条目，保持原顺序（滚动位置不跳）
/// - 服务端新增、当前列表没有的条目追加到末尾
/// - sId 为空的条目无法匹配，原样保留/追加
///
/// 不删除 current 中服务端已不存在的条目，避免列表变短导致滚动跳动。
List<TaskBean> mergeLoadedTasks(
  List<TaskBean> current,
  List<TaskBean> fresh,
) {
  final Map<String, TaskBean> index = <String, TaskBean>{};
  for (final TaskBean item in fresh) {
    final String? id = item.sId;
    if (id != null && id.isNotEmpty) {
      index[id] = item;
    }
  }

  final List<TaskBean> merged = <TaskBean>[];
  for (final TaskBean item in current) {
    final String? id = item.sId;
    final TaskBean? replacement =
        (id == null || id.isEmpty) ? null : index.remove(id);
    merged.add(replacement ?? item);
  }

  // 剩余索引条目按 fresh 顺序追加，Set 防止同一 sId 重复追加
  final Set<String> appended = <String>{};
  for (final TaskBean item in fresh) {
    final String? id = item.sId;
    if (id == null || id.isEmpty) {
      merged.add(item);
    } else if (index.containsKey(id) && appended.add(id)) {
      merged.add(item);
    }
  }

  return merged;
}
