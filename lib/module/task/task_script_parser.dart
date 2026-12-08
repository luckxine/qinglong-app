/// 任务命令里「脚本」引用的解析结果。
///
/// 单独抽出来便于单测：任务列表与详情页都依赖同一套规则判断命令是否指向
/// 一个可打开的脚本，避免两处各自实现、行为漂移。
class TaskScriptRef {
  /// 文件名，如 `x.py`。
  final String title;

  /// 父目录，根目录为空字符串；多级目录如 `a/b`。
  final String path;

  const TaskScriptRef(this.title, this.path);
}

/// 匹配 `task` 加若干空白（空格或制表符）后的第一个 token。
final RegExp _taskScriptRegExp = RegExp(r'^task\s+(\S+)');

/// 从任务命令中解析脚本引用，无法安全打开时返回 null。
///
/// 规则：
/// - 命令为 null 或 trim 后为空 → null；
/// - 必须匹配 `^task\s+(\S+)`，因此 `ql repo ...`、`node x.js` 等返回 null；
/// - 只取第一个 token，天然剥离其后的 `--arg` 参数；
/// - 绝对路径（以 `/` 或 `\` 开头）、含 `..`、以 `/` 结尾均不支持 → null；
/// - 用最后一个 `/` 拆分：最后一段为 [TaskScriptRef.title]，其余为
///   [TaskScriptRef.path]；无 `/` 时 path 为空字符串。
TaskScriptRef? resolveTaskScript(String? command) {
  if (command == null) return null;
  final String trimmed = command.trim();
  if (trimmed.isEmpty) return null;

  final Match? match = _taskScriptRegExp.firstMatch(trimmed);
  if (match == null) return null;

  final String token = match.group(1)!;
  if (token.isEmpty) return null;
  if (token.startsWith("/") || token.startsWith("\\")) return null;
  if (token.contains("..")) return null;
  if (token.endsWith("/")) return null;

  final int lastSlash = token.lastIndexOf("/");
  if (lastSlash < 0) {
    return TaskScriptRef(token, "");
  }
  return TaskScriptRef(
    token.substring(lastSlash + 1),
    token.substring(0, lastSlash),
  );
}
