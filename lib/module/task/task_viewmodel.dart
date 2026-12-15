import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:qinglong_app/base/base_viewmodel.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/module/home/system_bean.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_merge.dart';
import 'package:qinglong_app/module/task/task_sort.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/utils/sp_utils.dart';

import '../../main.dart';

Map<int, int> sort = {0: 0, 5: 1, 3: 2, 1: 3, 4: 4};

class TaskViewModel extends BaseViewModel {
  static const String allStr = "全部";
  static const String runningStr = "运行中";
  static const String idleStr = "空闲中";
  static const String notScriptStr = "拉库";
  static const String disableStr = "已禁用";

  List<TaskBean> list = [];
  List<TaskBean> running = [];
  List<TaskBean> idle = [];
  List<TaskBean> notScripts = [];
  List<TaskBean> disabled = [];

  @override
  void retry(BuildContext context, {bool showLoading = true}) {
    loadData(context, showLoading);
  }

  bool runAllTasked = false;

  /// 分页与视图筛选（对齐官方 GET /crons?page&size&searchValue&filters）
  static const int pageSize = 20;
  int page = 1;
  int total = 0;
  bool hasMore = true;
  bool loadingMore = false;

  /// 翻页失败标记：保留已加载数据，footer 展示重试入口，不把整页换成错误页
  bool loadMoreFailed = false;
  String lastSearch = "";

  /// 当前 Tab：0 全部 / 1 运行中 / 2 空闲中 / 3 已禁用
  int currentTab = 0;

  /// Tab 切换时仅列表区显示 loading，保持搜索框与状态栏可交互
  bool tabLoading = false;

  /// 排序字段：默认顺序时不分页、不做本地排序
  TaskSortField sortField = TaskSortField.none;
  bool sortAsc = false;

  /// 服务端任务数超过单次拉取上限时，只对已拉取部分排序
  bool sortTruncated = false;

  /// 面板时区，用于推算「下次运行」；为空时回退 Asia/Shanghai
  String? panelTimezone;

  /// 排序时一次拉取的条数上限
  static const int sortMaxSize = 2000;

  bool get sorting => sortField != TaskSortField.none;

  /// 排序偏好按账号隔离
  int _accountIndex = 0;
  bool _sortPrefLoaded = false;

  /// 是否已尝试拉取面板时区，避免每次切换排序都请求
  bool _tzTried = false;

  /// 请求令牌：快速切换状态/搜索时丢弃过期响应
  int _requestSeq = 0;

  Map<String, dynamic>? _tabFilters() {
    if (currentTab == 1) {
      // 运行中（status 0）；面板会自动排除 isDisabled
      return {
        "status": [0],
      };
    }
    if (currentTab == 2) {
      // 空闲中（status 1）
      return {
        "status": [1],
      };
    }
    if (currentTab == 3) {
      // 已禁用（status 2，面板联动 isDisabled=1）
      return {
        "status": [2],
      };
    }
    return null;
  }

  List<TaskBean> get _currentList {
    switch (currentTab) {
      case 1:
        return running;
      case 2:
        return idle;
      case 3:
        return disabled;
      default:
        return list;
    }
  }

  Future<void> loadData(
    BuildContext context, [
    isLoading = true,
    String? search,
    int? tab,
  ]) async {
    // 排序偏好按账号隔离，首次加载时读取一次
    _accountIndex = SingleAccountPageState.of(context)?.index ?? 0;
    if (!_sortPrefLoaded) {
      _sortPrefLoaded = true;
      sortField = _parseSortField(
        SpUtil.getString("taskSortField_$_accountIndex"),
      );
      sortAsc = SpUtil.getBool("taskSortAsc_$_accountIndex");
    }
    // 重新拉取第一页意味着此前翻页失败状态失效
    loadMoreFailed = false;
    if (search != null) {
      lastSearch = search;
    }
    if (tab != null) {
      currentTab = tab;
    }
    // 生命周期回调可能在注册表未就绪时到达（测试 teardown、登出瞬间等）
    final int accountIndex = SingleAccountPageState.of(context)?.index ?? 0;
    if (!getIt.isRegistered<SystemBean>(
      instanceName: accountIndex.toString(),
    )) {
      tabLoading = false;
      // 切 Tab 后注册表失效时也要结束局部 loading，避免一直转圈
      if (currentState == PageState.content) {
        success();
      }
      return;
    }
    if (isLoading && list.isEmpty) {
      loading(notify: true);
    }
    final int requestSeq = ++_requestSeq;

    if (getIt<SystemBean>(
      instanceName: (SingleAccountPageState.of(context)?.index ?? 0).toString(),
    ).isUpperVersion2_13_9()) {
      var temp = await SingleAccountPageState.ofApi(context).crons2_13_09(
        page: 1,
        size: sorting ? sortMaxSize : pageSize,
        search: lastSearch,
        filters: _tabFilters(),
      );
      if (requestSeq != _requestSeq) {
        return;
      }
      if (temp.success && temp.bean != null) {
        final List<TaskBean> data = temp.bean?.data ?? [];
        list.clear();
        list.addAll(data);
        page = 1;
        final int? serverTotal = temp.bean?.total;
        total = serverTotal ?? data.length;
        // 任务数超过单次拉取上限时，只能对已拉取的前若干条排序
        sortTruncated =
            sorting && serverTotal != null && data.length < serverTotal;
        hasMore = sorting
            ? false
            : (serverTotal != null
                  ? data.length < serverTotal
                  : data.length >= pageSize);
        if (currentTab == 1) {
          running.clear();
          running.addAll(data);
        } else if (currentTab == 2) {
          idle.clear();
          idle.addAll(data);
        } else if (currentTab == 3) {
          disabled.clear();
          disabled.addAll(data);
        } else if (context.mounted && !sorting) {
          sortList(context);
        }
        if (sorting) {
          applySort();
        }
        tabLoading = false;
        // 列表为空也保持 content：状态栏常驻，空态由列表区展示
        success();
        if (MultiAccountPageState.actionRunAll ==
                MultiAccountPageState.useAction() &&
            !runAllTasked) {
          runAllTasked = true;
          if (context.mounted) {
            runAllTasks(context);
          }
        }
      } else {
        list.clear();
        tabLoading = false;
        if (currentTab == 0) {
          failed(temp.message, notify: true);
        } else {
          // 切 Tab 失败时保留状态栏，仅提示错误
          failToast(temp.message, notify: true);
        }
      }
    } else {
      HttpResponse<List<TaskBean>> result = await SingleAccountPageState.ofApi(
        context,
      ).crons();
      if (requestSeq != _requestSeq) {
        return;
      }
      if (result.success && result.bean != null) {
        list.clear();
        list.addAll(result.bean!);
        hasMore = false;
        // 低版本面板返回全量数据，不存在截断
        sortTruncated = false;
        if (sorting) {
          applySort();
        } else if (context.mounted) {
          sortList(context);
        }
        tabLoading = false;
        success();
        if (MultiAccountPageState.actionRunAll ==
                MultiAccountPageState.useAction() &&
            !runAllTasked) {
          runAllTasked = true;
          if (context.mounted) {
            runAllTasks(context);
          }
        }
      } else {
        list.clear();
        tabLoading = false;
        if (currentTab == 0) {
          failed(result.message, notify: true);
        } else {
          failToast(result.message, notify: true);
        }
      }
    }
  }

  /// 对已拉取的全量数据按当前设置本地排序（不发起请求）
  void applySort() {
    if (!sorting) return;
    // list 与当前 Tab 子列表共用同一份「下次运行」起算时间，
    // 避免两次 DateTime.now() 跨分钟导致两边排序键不一致
    final DateTime now = DateTime.now();
    applyTaskSort(
      list,
      field: sortField,
      asc: sortAsc,
      timezone: panelTimezone,
      now: now,
    );
    if (!identical(_currentList, list)) {
      applyTaskSort(
        _currentList,
        field: sortField,
        asc: sortAsc,
        timezone: panelTimezone,
        now: now,
      );
    }
    notifyListeners();
  }

  /// 切换排序字段与方向，重新拉取第一页后本地排序
  Future<void> setSort(
    BuildContext context,
    TaskSortField field,
    bool asc,
  ) async {
    sortField = field;
    sortAsc = asc;
    SpUtil.putString("taskSortField_$_accountIndex", field.name);
    SpUtil.putBool("taskSortAsc_$_accountIndex", asc);

    page = 1;
    hasMore = true;
    loadMoreFailed = false;
    sortTruncated = false;

    // 首次按「下次运行」排序时补拉面板时区，失败按默认时区兜底
    if (field == TaskSortField.nextRun &&
        panelTimezone == null &&
        !_tzTried) {
      _tzTried = true;
      await _loadPanelTimezone(context);
    }

    if (!context.mounted) return;
    tabLoading = true;
    notifyListeners();
    await loadData(context, false);
  }

  /// 读取面板时区（GET /system/config 的 info.timezone），失败静默
  Future<void> _loadPanelTimezone(BuildContext context) async {
    try {
      final HttpResponse<String> response = await SingleAccountPageState.ofApi(
        context,
      ).systemConfig();
      if (!response.success) return;
      final dynamic decoded = jsonDecode(response.bean ?? "{}");
      if (decoded is! Map) return;
      final dynamic info = decoded["info"];
      final Map data = info is Map ? info : decoded;
      final dynamic timezone = data["timezone"];
      if (timezone == null) return;
      final String value = timezone.toString().trim();
      if (value.isEmpty) return;
      panelTimezone = value;
    } catch (_) {
      // 时区获取失败不影响排序
    }
  }

  TaskSortField _parseSortField(String value) {
    for (final TaskSortField field in TaskSortField.values) {
      if (field.name == value) return field;
    }
    return TaskSortField.none;
  }

  /// 返回页面/恢复前台时的软刷新：只重拉已加载区间，保持 page 与滚动位置。
  Future<void> refreshLoaded(BuildContext context) async {
    // 排序模式下不做增量合并，直接重拉全量并重新排序
    if (sorting) {
      await loadData(context, false);
      return;
    }
    // 生命周期回调可能在注册表未就绪时到达（测试 teardown、登出瞬间等）
    final int accountIndex = SingleAccountPageState.of(context)?.index ?? 0;
    if (!getIt.isRegistered<SystemBean>(
      instanceName: accountIndex.toString(),
    )) {
      return;
    }
    // 低版本面板无分页能力，超长列表也不值得整段重拉，退回全量刷新
    if (!getIt<SystemBean>(
          instanceName: accountIndex.toString(),
        ).isUpperVersion2_13_9() ||
        page > 10) {
      await loadData(context, false);
      return;
    }

    // 使在途 loadMore 失效
    final int seq = ++_requestSeq;
    final int tabAtRequest = currentTab;
    final int pageAtRequest = page;
    try {
      final temp = await SingleAccountPageState.ofApi(context).crons2_13_09(
        page: 1,
        size: pageAtRequest * pageSize,
        search: lastSearch,
        filters: _tabFilters(),
      );
      if (seq != _requestSeq ||
          tabAtRequest != currentTab ||
          pageAtRequest != page) {
        return;
      }
      // 软刷新失败保持现有数据，不 toast、不动列表
      if (!temp.success || temp.bean == null) {
        return;
      }
      final List<TaskBean> data = temp.bean?.data ?? [];
      final int? serverTotal = temp.bean?.total;
      if (serverTotal != null) {
        total = serverTotal;
      }
      if (currentTab == 0) {
        final List<TaskBean> merged = mergeLoadedTasks(list, data);
        list
          ..clear()
          ..addAll(merged);
        if (context.mounted) {
          sortList(context);
        }
        hasMore = serverTotal != null
            ? list.length < serverTotal
            : data.length >= pageAtRequest * pageSize;
      } else {
        // 过滤 Tab 的成员可能随状态变化，直接以服务端结果替换
        final List<TaskBean> replaced = <TaskBean>[];
        final Set<String> seen = <String>{};
        for (final TaskBean item in data) {
          final String? id = item.sId;
          if (id == null || seen.add(id)) {
            replaced.add(item);
          }
        }
        _currentList
          ..clear()
          ..addAll(replaced);
        if (!identical(_currentList, list)) {
          list
            ..clear()
            ..addAll(replaced);
        }
        final int newPage = (replaced.length / pageSize).ceil();
        page = newPage < 1
            ? 1
            : (newPage > pageAtRequest ? pageAtRequest : newPage);
        hasMore = serverTotal != null
            ? replaced.length < serverTotal
            : replaced.length >= page * pageSize;
      }
      loadMoreFailed = false;
      success();
    } catch (_) {
      // 软刷新失败保持现有数据
    }
  }

  /// 切换 Tab：清空旧数据并立即进入 loading，避免弱网下继续展示上一个 Tab
  Future<void> switchTab(BuildContext context, int index, String search) async {
    if (currentTab == index) {
      return;
    }
    currentTab = index;
    list.clear();
    running.clear();
    idle.clear();
    disabled.clear();
    lastSearch = search;
    page = 1;
    hasMore = true;
    // 旧 Tab 的在途翻页结果由 _requestSeq 丢弃，这里同步复位翻页状态
    loadingMore = false;
    loadMoreFailed = false;
    // 仅列表区 loading，避免整页（含状态栏）被替换导致无法继续切换
    tabLoading = true;
    success();
    await loadData(context, false, search, index);
  }

  /// 加载下一页（列表滚动到底部时触发）
  Future<void> loadMore(BuildContext context) async {
    // 排序模式下已一次性拉取全量数据，不再翻页
    if (sorting) return;
    if (tabLoading || loadingMore || !hasMore || loadMoreFailed) {
      return;
    }
    // 先让 footer 立刻显示「加载中」，再发请求
    loadingMore = true;
    loadMoreFailed = false;
    notifyListeners();
    // 捕获当前请求令牌：loadData 会自增 _requestSeq，使在途旧请求失效
    final int seq = _requestSeq;
    final int tabAtRequest = currentTab;
    final int pageAtRequest = page;
    try {
      final temp = await SingleAccountPageState.ofApi(context).crons2_13_09(
        page: page + 1,
        size: pageSize,
        search: lastSearch,
        filters: _tabFilters(),
      );
      // Tab 已切换或列表已重载时丢弃过期分页结果，避免拼进新结果
      if (seq != _requestSeq ||
          tabAtRequest != currentTab ||
          pageAtRequest != page) {
        return;
      }
      if (temp.success && temp.bean != null) {
        final List<TaskBean> items = temp.bean?.data ?? [];
        final int? serverTotal = temp.bean?.total;
        if (serverTotal != null) {
          total = serverTotal;
        }
        if (items.isEmpty) {
          // 空页也标记到底，避免反复请求同一页
          hasMore = false;
          success();
        } else {
          page++;
          // 按 sId 去重后再合并，避免失败重试导致同一页数据重复
          final Set<String> ids = _currentList
              .map((e) => e.sId)
              .whereType<String>()
              .toSet();
          final List<TaskBean> fresh = items
              .where((e) => e.sId == null || !ids.contains(e.sId))
              .toList();
          _currentList.addAll(fresh);
          if (!identical(_currentList, list)) {
            list.addAll(fresh);
          }
          hasMore = serverTotal != null
              ? _currentList.length < serverTotal
              : items.length >= pageSize;
          if (currentTab == 0 && context.mounted) {
            sortList(context);
          }
          success();
        }
      } else {
        // 保留已加载数据，仅标记失败供 footer 重试；不改变 hasMore
        loadMoreFailed = true;
        failToast(temp.message ?? "加载失败，请稍后重试", notify: true);
      }
    } catch (_) {
      // http.dart 只捕获 DioException，其他异常也要复位状态避免永久卡死
      loadMoreFailed = true;
      failToast("加载失败，请稍后重试", notify: true);
    } finally {
      loadingMore = false;
    }
  }

  void sortList(BuildContext context) {
    //2.14.0之后就不需要排序
    if (!getIt<SystemBean>(
      instanceName: (SingleAccountPageState.of(context)?.index ?? 0).toString(),
    ).isUpperVersion2_14_0()) {
      List<TaskBean> p = [];
      List<TaskBean> r = [];
      List<TaskBean> d = [];
      for (int i = 0; i < list.length; i++) {
        if (list[i].isPinned == 1) {
          p.add(list.removeAt(i));
          i--;
          continue;
        }

        if (list[i].status == 0) {
          r.add(list.removeAt(i));
          i--;
          continue;
        }
        if (list[i].isDisabled == 1) {
          d.add(list.removeAt(i));
          i--;
          continue;
        }
      }

      p.sort((TaskBean a, TaskBean b) {
        bool c = DateTime.fromMillisecondsSinceEpoch(a.created ?? 0)
            .isBefore(DateTime.fromMillisecondsSinceEpoch(b.created ?? 0));
        if (c == true) {
          return 1;
        }
        return -1;
      });

      p.sort((a, b) {
        return (a.isDisabled ?? 0) - (b.isDisabled ?? 0);
      });

      p.sort((a, b) {
        if (a.status == 0 && b.status == 0) {
          bool c = DateTime.fromMillisecondsSinceEpoch(a.created ?? 0)
              .isBefore(DateTime.fromMillisecondsSinceEpoch(b.created ?? 0));
          if (c == true) {
            return 1;
          }
          return -1;
        } else {
          return (a.status ?? 0) - (b.status ?? 0);
        }
      });

      r.sort((a, b) {
        bool c = DateTime.fromMillisecondsSinceEpoch(a.created ?? 0)
            .isBefore(DateTime.fromMillisecondsSinceEpoch(b.created ?? 0));
        if (c == true) {
          return 1;
        }
        return -1;
      });

      d.sort((a, b) {
        bool c = DateTime.fromMillisecondsSinceEpoch(a.created ?? 0)
            .isBefore(DateTime.fromMillisecondsSinceEpoch(b.created ?? 0));
        if (c == true) {
          return 1;
        }
        return -1;
      });

      list.sort((a, b) {
        bool c = DateTime.fromMillisecondsSinceEpoch(a.created ?? 0)
            .isBefore(DateTime.fromMillisecondsSinceEpoch(b.created ?? 0));
        if (c == true) {
          return 1;
        }
        return -1;
      });

      list.insertAll(0, r);
      list.insertAll(0, p);
      list.addAll(d);
    }
    running.clear();
    running.addAll(list.where((element) => element.status == 0));
    idle.clear();
    idle.addAll(list.where((element) => element.status == 1));
    notScripts.clear();
    notScripts.addAll(
      list.where(
        (element) =>
            (element.command != null &&
            (element.command!.startsWith("ql repo") ||
                element.command!.startsWith("ql raw"))),
      ),
    );

    disabled.clear();
    disabled.addAll(list.where((element) => element.isDisabled == 1));
  }

  Future<void> runCrons(BuildContext context, List<String> crons) async {
    HttpResponse<NullResponse> result = await SingleAccountPageState.ofApi(
      context,
    ).startTasks(crons);
    if (result.success) {
      if (context.mounted) {
        refreshLoaded(context);
      }
    } else {
      failToast(result.message, notify: true);
    }
  }

  Future<void> stopCrons(BuildContext context, List<String> crons) async {
    HttpResponse<NullResponse> result = await SingleAccountPageState.ofApi(
      context,
    ).stopTasks(crons);
    if (result.success) {
      if (context.mounted) {
        refreshLoaded(context);
      }
    } else {
      failToast(result.message, notify: true);
    }
  }

  Future<void> delCron(BuildContext context, List<String> id) async {
    HttpResponse<NullResponse> result = await SingleAccountPageState.ofApi(
      context,
    ).delTask(id);
    if (result.success) {
      "删除成功".toast();
      if (context.mounted) {
        loadData(context, false);
      }
    } else {
      failToast(result.message, notify: true);
    }
  }

  void updateBean(BuildContext context, TaskBean result) {
    loadData(context, false);
  }

  Future<void> pinTask(
    BuildContext context,
    List<String> sId,
    int isPinned,
  ) async {
    if (isPinned == 1) {
      HttpResponse<NullResponse> response = await SingleAccountPageState.ofApi(
        context,
      ).unpinTask(sId);

      if (response.success) {
        "取消置顶成功".toast();
        if (context.mounted) {
          loadData(context, false);
        }
      } else {
        failToast(response.message, notify: true);
      }
    } else {
      HttpResponse<NullResponse> response = await SingleAccountPageState.ofApi(
        context,
      ).pinTask(sId);

      if (response.success) {
        "置顶成功".toast();
        if (context.mounted) {
          loadData(context, false);
        }
      } else {
        failToast(response.message, notify: true);
      }
    }
  }

  Future<void> enableTask(
    BuildContext context,
    List<String> sId,
    int isDisabled,
  ) async {
    if (isDisabled == 0) {
      HttpResponse<NullResponse> response = await SingleAccountPageState.ofApi(
        context,
      ).disableTask(sId);

      if (response.success) {
        if (currentTab == 0) {
          "已禁用，已移至下方「已禁用」分组".toast();
        } else {
          "禁用成功".toast();
        }
        if (context.mounted) {
          loadData(context, false);
        }
      } else {
        failToast(response.message, notify: true);
      }
    } else {
      HttpResponse<NullResponse> response = await SingleAccountPageState.ofApi(
        context,
      ).enableTask(sId);

      if (response.success) {
        "启用成功".toast();
        if (context.mounted) {
          loadData(context, false);
        }
      } else {
        failToast(response.message, notify: true);
      }
    }
  }

  void runAllTasks(BuildContext context) {
    // 与 loadData 同理：注册表未就绪时跳过（生命周期回调路径）
    final int accountIndex = SingleAccountPageState.of(context)?.index ?? 0;
    if (!getIt.isRegistered<SystemBean>(
      instanceName: accountIndex.toString(),
    )) {
      return;
    }
    runAllTasked = true;
    List<String> ids = list
        .where((element) => element.isDisabled != 1)
        .map((e) => e.sId ?? "")
        .toList();
    "已运行${ids.length}个任务".toast();
    runCrons(context, ids);
  }
}
