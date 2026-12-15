import 'dart:async';

import 'package:custom_sliding_segmented_control/custom_sliding_segmented_control.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:qinglong_app/base/base_state_widget.dart';
import 'package:qinglong_app/base/cupertino_sheet.dart';
import 'package:qinglong_app/base/ql_app_bar.dart';
import 'package:qinglong_app/base/routes.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/base/sp_const.dart';
import 'package:qinglong_app/base/theme.dart';
import 'package:qinglong_app/base/ui/app_logo.dart';
import 'package:qinglong_app/base/ui/loading_widget.dart';
import 'package:qinglong_app/base/ui/search_cell.dart';
import 'package:qinglong_app/module/task/add_task_page.dart';
import 'package:qinglong_app/module/task/intime_log/intime_log_page.dart';
import 'package:qinglong_app/module/task/task_bean.dart';
import 'package:qinglong_app/module/task/task_script_parser.dart';
import 'package:qinglong_app/module/task/task_sort.dart';
import 'package:qinglong_app/module/task/task_viewmodel.dart';
import 'package:qinglong_app/utils/extension.dart';
import 'package:qinglong_app/utils/sp_utils.dart';
import 'package:qinglong_app/utils/utils.dart';

import '../../base/ui/enable_widget.dart';
import '../../base/ui/notify.dart';
import '../../base/ui/running_widget.dart';
import '../../main.dart';

class TaskPage extends ConsumerStatefulWidget {
  final bool loading;
  final bool onlyShowPullRepo;

  const TaskPage({
    super.key,
    this.loading = false,
    this.onlyShowPullRepo = false,
  });

  @override
  TaskPageState createState() => TaskPageState();
}

class TaskPageState extends ConsumerState<TaskPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  TextEditingController searchText = TextEditingController();

  TabController? _tabController;
  final ScrollController _scrollController = ScrollController();

  bool editMode = false;
  Set<String> checkedIds = <String>{};

  GlobalKey<RefreshIndicatorState> refreshKey = GlobalKey();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      ref
          .read(
            SingleAccountPageState.ofTaskProvider(context)(
              getProviderName(context),
            ).notifier,
          )
          .refreshLoaded(context);
      if (MultiAccountPageState.actionRunAll ==
          MultiAccountPageState.useAction()) {
        ref
                .read(
                  SingleAccountPageState.ofTaskProvider(context)(
                    getProviderName(context),
                  ).notifier,
                )
                .runAllTasked =
            false;
        ref
            .read(
              SingleAccountPageState.ofTaskProvider(context)(
                getProviderName(context),
              ).notifier,
            )
            .runAllTasks(context);
      }
    } else if (state == AppLifecycleState.inactive) {}
  }

  Future<void> scrollToTop() async {
    // 空态下没有滚动视图，控制器未挂载
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
  }

  Future<void> move2Top() async {
    if (!_scrollController.hasClients) {
      if (refreshKey.currentState?.mounted ?? false) {
        await refreshKey.currentState?.show();
      }
      return;
    }
    if (_scrollController.offset !=
        _scrollController.position.minScrollExtent) {
      await scrollToTop();
    } else {
      if (refreshKey.currentState?.mounted ?? false) {
        await refreshKey.currentState?.show();
      }
    }
  }

  @override
  void initState() {
    _tabController = TabController(length: 4, vsync: this);
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController!.addListener(_onTabChanged);
    searchText.addListener(() {
      setState(() {});

      /// 官方支持 searchValue 服务端过滤，输入停止后 350ms 重新拉取
      _searchTimer?.cancel();
      _searchTimer = Timer(const Duration(milliseconds: 350), () {
        if (!mounted) {
          return;
        }
        ref
            .read(
              SingleAccountPageState.ofTaskProvider(context)(
                getProviderName(context),
              ).notifier,
            )
            .loadData(context, false, searchText.text);
      });
    });
  }

  Timer? _searchTimer;

  /// 切换 Tab 时按服务端筛选重新拉取
  /// 全部=无筛选、运行中=status[0]、空闲中=status[1]、已禁用=status[2]
  void _onTabChanged() {
    final TabController? controller = _tabController;
    if (controller == null || controller.indexIsChanging) {
      return;
    }
    final int index = controller.index;
    final model = ref.read(
      SingleAccountPageState.ofTaskProvider(context)(getProviderName(context))
          .notifier,
    );
    if (model.currentTab == index) {
      return;
    }
    model.switchTab(context, index, searchText.text);
  }

  double searchCellHeight = 55;

  SliverAppBar _buildAppBar(WidgetRef ref, TaskViewModel model) {
    return SliverAppBar(
      pinned: false,
      floating: false,
      elevation: 0,
      automaticallyImplyLeading: false,
      snap: false,
      primary: false,
      toolbarHeight: searchCellHeight,
      flexibleSpace: searchCell(ref, model),
    );
  }

  List<TaskBean> getListByType(int index) {
    var model = ref.read(
      SingleAccountPageState.ofTaskProvider(context)(getProviderName(context))
          .notifier,
    );
    if (index == 0) {
      return model.list;
    } else if (index == 1) {
      return model.running;
    } else if (index == 2) {
      return model.idle;
    } else if (index == 3) {
      return model.disabled;
    }
    return model.list;
  }

  List<String> lastRunningTaskIds = [];
  List<String> runningTaskIds = [];

  @override
  Widget build(BuildContext context) {
    if (widget.onlyShowPullRepo) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (_) {
          FocusScope.of(context).requestFocus(FocusNode());
        },
        child: Scaffold(
          appBar: QlAppBar(
            title: "拉库管理",
            canClick2Vip: !editMode,
            actions: [
              CupertinoButton(
                color: Colors.transparent,
                padding: EdgeInsets.zero,
                onPressed: () {
                  Navigator.of(context)
                      .push(
                        CupertinoPageRoute(
                          builder: (context) =>
                              const AddTaskPage(hideUploadFile: false),
                        ),
                      )
                      .then((value) {
                        if (context.mounted) {
                          ref
                              .read(
                                SingleAccountPageState.ofTaskProvider(context)(
                                  getProviderName(context),
                                ).notifier,
                              )
                              .loadData(context, false);
                        }
                      });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  child: Center(
                    child: editMode
                        ? Text(
                            checkedIds.length ==
                                    getListByType(
                                      _tabController?.index ?? 0,
                                    ).where((item) {
                                      if (searchText.text.isEmpty ||
                                          (item.name?.toLowerCase().contains(
                                                searchText.text.toLowerCase(),
                                              ) ??
                                              false) ||
                                          (item.command?.toLowerCase().contains(
                                                searchText.text.toLowerCase(),
                                              ) ??
                                              false) ||
                                          (item.schedule?.contains(
                                                searchText.text.toLowerCase(),
                                              ) ??
                                              false)) {
                                        return true;
                                      }
                                      return false;
                                    }).length
                                ? "全不选"
                                : "全选",
                            style: TextStyle(
                              fontSize: 16,
                              color: Theme.of(context)
                                  .appBarTheme
                                  .iconTheme
                                  ?.color,
                            ),
                          )
                        : Icon(
                            CupertinoIcons.add,
                            size: 24,
                            color: Theme.of(context)
                                .appBarTheme
                                .iconTheme
                                ?.color,
                          ),
                  ),
                ),
              ),
            ],
          ),
          body: BaseStateWidget<TaskViewModel>(
            builder: (ref, model, child) {
              return IconTheme(
                data: const IconThemeData(size: 25),
                child: NestedScrollView(
                  controller: _scrollController,
                  headerSliverBuilder:
                      (BuildContext context, bool innerBoxIsScrolled) {
                        return [_buildAppBar(ref, model)];
                      },
                  body: RefreshIndicator(
                    key: refreshKey,
                    color: Theme.of(context).primaryColor,
                    notificationPredicate: (_) => true,
                    onRefresh: () async {
                      return await model.loadData(context, false);
                    },
                    child: SlidableAutoCloseBehavior(
                      child: body(model, model.notScripts, ref, true),
                    ),
                  ),
                ),
              );
            },
            model: SingleAccountPageState.ofTaskProvider(context)(
              getProviderName(context),
            ),
            onReady: (viewModel) {
              viewModel.loadData(context);
            },
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanDown: (_) {
        FocusScope.of(context).requestFocus(FocusNode());
      },
      child: Scaffold(
        appBar: QlAppBar(
          title: (editMode && checkedIds.isNotEmpty)
              ? "当前选中 ${checkedIds.length} 个任务"
              : "定时任务",
          canClick2Vip: !editMode,
          backWidget: Builder(
            builder: (context) {
              return CupertinoButton(
                color: Colors.transparent,
                padding: EdgeInsets.zero,
                onPressed: () {
                  checkedIds.clear();
                  WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
                    if (editMode) {
                      showOverlay(context);
                    } else {
                      removeOverlay();
                    }
                  });
                  editMode = !editMode;
                  // if (editMode) {
                  //   searchText.text = "";
                  // }
                  setState(() {});
                },
                child: Center(
                  child: Text(
                    editMode == true ? "完成" : "编辑",
                    style: TextStyle(
                      fontSize: 16,
                      color: Theme.of(context).appBarTheme.iconTheme?.color,
                    ),
                  ),
                ),
              );
            },
          ),
          actions: [
            // 排序入口：编辑模式下隐藏，避免与多选操作抢位置
            if (!editMode)
              Consumer(
                builder: (context, ref, _) {
                  final TaskViewModel sortModel = ref.watch(
                    SingleAccountPageState.ofTaskProvider(context)(
                      getProviderName(context),
                    ),
                  );
                  return CupertinoButton(
                    color: Colors.transparent,
                    padding: EdgeInsets.zero,
                    onPressed: () => showTaskSortSheet(context),
                    child: Icon(
                      CupertinoIcons.arrow_up_arrow_down,
                      // 双箭头字形几乎占满方框，视觉上比旁边的更多图标大，
                      // 缩小到 20 与 AppBar 其他图标对齐；点击热区由按钮 minSize 保证
                      size: 20,
                      color: sortModel.sorting
                          ? Theme.of(context).primaryColor
                          : Theme.of(context).appBarTheme.iconTheme?.color,
                    ),
                  );
                },
              ),
            CupertinoButton(
              color: Colors.transparent,
              padding: EdgeInsets.zero,
              onPressed: () {
                showMoreOperate(context, [
                  CupertinoSheer(
                    title: "从系统 crontab 导入",
                    icon: CupertinoIcons.tray_arrow_down,
                    onTap: () async {
                      final bool? ok = await showCupertinoDialog<bool>(
                        context: context,
                        useRootNavigator: false,
                        builder: (childContext) => CupertinoAlertDialog(
                          title: const Text("导入系统 crontab"),
                          content: const Text(
                            "将读取服务器 crontab 并增量导入为任务；"
                            "重复导入可能产生重复任务，确定继续吗？",
                          ),
                          actions: [
                            CupertinoDialogAction(
                              child: const Text("取消"),
                              onPressed: () =>
                                  Navigator.of(childContext).pop(false),
                            ),
                            CupertinoDialogAction(
                              isDefaultAction: true,
                              child: const Text("导入"),
                              onPressed: () =>
                                  Navigator.of(childContext).pop(true),
                            ),
                          ],
                        ),
                      );
                      if (ok != true || !context.mounted) {
                        return;
                      }
                      final response = await SingleAccountPageState.ofApi(
                        context,
                      ).importCrons();
                      if (!context.mounted) {
                        return;
                      }
                      if (response.success) {
                        "已触发导入，请稍后刷新".toast();
                        ref
                            .read(
                              SingleAccountPageState.ofTaskProvider(context)(
                                getProviderName(context),
                              ).notifier,
                            )
                            .loadData(context, false);
                      } else {
                        (response.message ?? "导入失败").toast();
                      }
                    },
                  ),
                ]);
              },
              child: Icon(
                Icons.more_horiz,
                size: 24,
                color: Theme.of(context).appBarTheme.iconTheme?.color,
              ),
            ),
            CupertinoButton(
              color: Colors.transparent,
              padding: EdgeInsets.zero,
              onPressed: () {
                if (editMode) {
                  if (checkedIds.length ==
                      getListByType(_tabController?.index ?? 0).where((item) {
                        if (searchText.text.isEmpty ||
                            (item.name?.toLowerCase().contains(
                                  searchText.text.toLowerCase(),
                                ) ??
                                false) ||
                            (item.command?.toLowerCase().contains(
                                  searchText.text.toLowerCase(),
                                ) ??
                                false) ||
                            (item.schedule?.contains(
                                  searchText.text.toLowerCase(),
                                ) ??
                                false)) {
                          return true;
                        }
                        return false;
                      }).length) {
                    //全不选
                    checkedIds.clear();
                    setState(() {});
                  } else {
                    //全选
                    checkedIds.clear();
                    checkedIds.addAll(
                      getListByType(_tabController?.index ?? 0)
                          .where((item) {
                            if (searchText.text.isEmpty ||
                                (item.name?.toLowerCase().contains(
                                      searchText.text.toLowerCase(),
                                    ) ??
                                    false) ||
                                (item.command?.toLowerCase().contains(
                                      searchText.text.toLowerCase(),
                                    ) ??
                                    false) ||
                                (item.schedule?.contains(
                                      searchText.text.toLowerCase(),
                                    ) ??
                                    false)) {
                              return true;
                            }
                            return false;
                          })
                          .map((e) => e.sId ?? "")
                          .toList(),
                    );
                    setState(() {});
                  }
                  return;
                }

                Navigator.of(context)
                    .push(
                      CupertinoPageRoute(
                        builder: (context) =>
                            const AddTaskPage(hideUploadFile: false),
                      ),
                    )
                    .then((value) {
                      if (context.mounted) {
                        ref
                            .read(
                              SingleAccountPageState.ofTaskProvider(context)(
                                getProviderName(context),
                              ).notifier,
                            )
                            .loadData(context, false);
                      }
                    });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 15),
                child: Center(
                  child: editMode
                      ? Text(
                          checkedIds.length ==
                                  getListByType(
                                    _tabController?.index ?? 0,
                                  ).where((item) {
                                    if (searchText.text.isEmpty ||
                                        (item.name?.toLowerCase().contains(
                                              searchText.text.toLowerCase(),
                                            ) ??
                                            false) ||
                                        (item.command?.toLowerCase().contains(
                                              searchText.text.toLowerCase(),
                                            ) ??
                                            false) ||
                                        (item.schedule?.contains(
                                              searchText.text.toLowerCase(),
                                            ) ??
                                            false)) {
                                      return true;
                                    }
                                    return false;
                                  }).length
                              ? "全不选"
                              : "全选",
                          style: TextStyle(
                            fontSize: 16,
                            color: Theme.of(context)
                                .appBarTheme
                                .iconTheme
                                ?.color,
                          ),
                        )
                      : Icon(
                          CupertinoIcons.add,
                          size: 24,
                          color: Theme.of(context).appBarTheme.iconTheme?.color,
                        ),
                ),
              ),
            ),
          ],
        ),
        body: widget.loading
            ? const Center(child: LoadingWidget())
            : BaseStateWidget<TaskViewModel>(
                builder: (ref, model, child) {
                  return IconTheme(
                    data: const IconThemeData(size: 25),
                    child: NestedScrollView(
                      controller: _scrollController,
                      headerSliverBuilder:
                          (BuildContext context, bool innerBoxIsScrolled) {
                            return [
                              _buildAppBar(ref, model),
                              SliverOverlapAbsorber(
                                handle:
                                    NestedScrollView.sliverOverlapAbsorberHandleFor(
                                      context,
                                    ),
                                sliver: SliverPersistentHeader(
                                  pinned: true,
                                  floating: false,
                                  delegate: SliverTabBarDelegate(
                                    _tabController!,
                                    ref,
                                    editMode,
                                  ),
                                ),
                              ),
                            ];
                          },
                      body: RefreshIndicator(
                        key: refreshKey,
                        edgeOffset: 15,
                        color: Theme.of(context).primaryColor,
                        notificationPredicate: (_) => true,
                        onRefresh: () async {
                          return await model.loadData(context, false);
                        },
                        child: SlidableAutoCloseBehavior(
                          child: TabBarView(
                            controller: _tabController,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              body(model, model.list, ref, true),
                              body(model, model.running, ref, false),
                              body(model, model.idle, ref, false),
                              body(model, model.disabled, ref, false),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
                model: SingleAccountPageState.ofTaskProvider(context)(
                  getProviderName(context),
                ),
                onReady: (viewModel) {
                  viewModel.loadData(context);
                },
              ),
      ),
    );
  }

  Widget body(
    TaskViewModel model,
    List<TaskBean> list,
    WidgetRef ref,
    bool needController,
  ) {
    return LayoutBuilder(
      builder: (context, c) {
        // 切 Tab 时只替换列表区，搜索框与状态栏保持可见可点
        if (model.tabLoading) {
          return SizedBox(
            height: c.maxHeight,
            child: const Center(child: LoadingWidget()),
          );
        }
        // 该状态无数据时保持列表区空态，状态栏仍可切换
        if (list.isEmpty) {
          return SizedBox(
            height: c.maxHeight,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: c.maxHeight * 0.6,
                  child: Center(
                    child: Text(
                      "暂无数据",
                      style: TextStyle(
                        fontSize: 14,
                        color: ref.watch(themeProvider).themeColor.descColor(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return SizedBox(
          height: c.maxHeight,
          child: ListBodyWidget(
            model: model,
            list: list,
            searchText: searchText.text,
            editMode: editMode,
            checked: checkedIds,
            onlyShowPullRepo: widget.onlyShowPullRepo,
            changed: (id) {
              if (checkedIds.contains(id)) {
                checkedIds.remove(id);
              } else {
                checkedIds.add(id);
              }
              setState(() {});
            },
          ),
        );
      },
    );
  }

  Widget searchCell(WidgetRef context, TaskViewModel model) {
    return Container(
      color: ref.watch(themeProvider).themeColor.searchBgColor(),
      padding: const EdgeInsets.only(left: 15, right: 15, top: 10, bottom: 10),
      height: searchCellHeight.toDouble(),
      child: SearchCell(controller: searchText),
    );
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _tabController?.removeListener(_onTabChanged);
    WidgetsBinding.instance.removeObserver(this);
    removeOverlay();
    super.dispose();
  }

  OverlayEntry? _editModeOverlay;

  void showOverlay(BuildContext context) {
    removeOverlay();
    _editModeOverlay = OverlayEntry(
      builder: (BuildContext context) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: MediaQuery.of(context).size.width,
            color: ref
                .watch(themeProvider)
                .currentTheme
                .bottomNavigationBarTheme
                .backgroundColor
                ?.withValues(alpha: 1),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: kBottomNavigationBarHeight,
                child: SingleChildScrollView(
                  primary: true,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(width: 15),
                      EditModeButton(
                        "运行",
                        icon: CupertinoIcons.memories,
                        onTap: () {
                          _executeCode(context, "运行");
                        },
                      ),
                      EditModeButton(
                        "停止",
                        icon: CupertinoIcons.stop_circle,
                        onTap: () {
                          _executeCode(context, "停止");
                        },
                      ),
                      EditModeButton(
                        "启用",
                        icon: Icons.check_circle_outline_sharp,
                        onTap: () {
                          _executeCode(context, "启用");
                        },
                      ),
                      EditModeButton(
                        "禁用",
                        icon: Icons.dnd_forwardslash,
                        onTap: () {
                          _executeCode(context, "禁用");
                        },
                      ),
                      EditModeButton(
                        "置顶",
                        icon: CupertinoIcons.pin,
                        onTap: () {
                          _executeCode(context, "置顶");
                        },
                      ),
                      EditModeButton(
                        "取消置顶",
                        icon: CupertinoIcons.pin_slash,
                        onTap: () {
                          _executeCode(context, "取消置顶");
                        },
                      ),
                      EditModeButton(
                        "删除",
                        icon: CupertinoIcons.delete,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          _executeCode(context, "删除");
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(_editModeOverlay!);
  }

  void removeOverlay() {
    if (_editModeOverlay != null && _editModeOverlay!.mounted) {
      _editModeOverlay?.remove();
      _editModeOverlay = null;
    }
  }

  void _executeCode(BuildContext context, String s) {
    if (checkedIds.isEmpty) {
      "至少选择1个任务".toast();
      return;
    }

    showCupertinoDialog(
      context: context,
      useRootNavigator: false,
      builder: (context) => CupertinoAlertDialog(
        title: Text("确认$s"),
        content: Text("确认$s吗"),
        actions: [
          CupertinoDialogAction(
            child: const Text("取消", style: TextStyle(color: Color(0xff999999))),
            onPressed: () {
              Navigator.of(context).pop();
            },
          ),
          CupertinoDialogAction(
            child: Text(
              "确定",
              style: TextStyle(color: ref.watch(themeProvider).primaryColor),
            ),
            onPressed: () {
              Navigator.of(context).pop();
              editMode = false;
              removeOverlay();
              WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
                if (s == "运行") {
                  runTasks();
                } else if (s == "停止") {
                  stopTasks();
                } else if (s == "置顶") {
                  pinTasks();
                } else if (s == "取消置顶") {
                  unPinTasks();
                } else if (s == "启用") {
                  enableTask();
                } else if (s == "禁用") {
                  disableTasks();
                } else if (s == "删除") {
                  deleteTasks();
                }
              });
              setState(() {});
            },
          ),
        ],
      ),
    );
  }

  void runTasks() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .runCrons(context, checkedIds.toList());
  }

  void deleteTasks() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .delCron(context, checkedIds.toList());
  }

  void disableTasks() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .enableTask(context, checkedIds.toList(), 0);
  }

  void enableTask() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .enableTask(context, checkedIds.toList(), 1);
  }

  void unPinTasks() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .pinTask(context, checkedIds.toList(), 1);
  }

  void pinTasks() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .pinTask(context, checkedIds.toList(), 0);
  }

  void stopTasks() {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .stopCrons(context, checkedIds.toList());
  }

  Notify? notify;

  void show(
    BuildContext context,
    String title,
    String name,
    String cronId,
    String command,
  ) {
    notify = Notify();
    notify!.show(
      context,
      view(context, "\"$title\"已结束", name, cronId, command, "点击查看具体日志"),
      topOffset: MediaQuery.of(context).viewPadding.top + 10,
      keepDuration: 3000,
    );
  }

  Widget view(
    BuildContext context,
    String title,
    String name,
    String cronId,
    String command,
    String? desc,
  ) {
    return GestureDetector(
      onTap: () {
        if (notify != null && notify!.isShown()) {
          notify?.dismiss(true);
        }

        Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (context) =>
                InTimeLogPage(cronId, false, name, command: command),
          ),
        );
      },
      child: SizedBox(
        width: MediaQuery.of(context).size.width,
        child: Container(
          padding: const EdgeInsets.only(left: 15, top: 5, bottom: 5),
          margin: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: ref.watch(themeProvider).themeColor.blackAndWhite(),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                spreadRadius: 0,
                color: Color(0x4d000000),
                blurRadius: 15,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: const AppLogo(height: 45),
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ref.watch(themeProvider).themeColor.titleColor(),
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Visibility(
                      visible: desc != null && desc.isNotEmpty,
                      child: Text(
                        desc ?? "",
                        style: TextStyle(
                          color: ref
                              .watch(themeProvider)
                              .themeColor
                              .descColor(),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ListBodyWidget extends ConsumerStatefulWidget {
  final TaskViewModel model;
  final List<TaskBean> list;
  final String searchText;
  final bool editMode;
  final Set<String> checked;
  final ValueChanged<String> changed;
  final bool onlyShowPullRepo;

  const ListBodyWidget({
    super.key,
    required this.model,
    required this.list,
    required this.searchText,
    required this.editMode,
    required this.checked,
    required this.changed,
    required this.onlyShowPullRepo,
  });

  @override
  ConsumerState<ListBodyWidget> createState() => _ListBodyState();
}

class _ListBodyState extends ConsumerState<ListBodyWidget>
    with AutomaticKeepAliveClientMixin {
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final Color descColor = ref.watch(themeProvider).themeColor.descColor();
    // 监听内层列表自身的滚动：外层 NestedScrollView 的 maxScrollExtent 只覆盖头部，
    // 不能作为翻页触发依据
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification n) {
        // depth == 0 表示只接收当前 ListView 自己的滚动通知
        if (n.depth != 0 || n.metrics.axis != Axis.vertical) {
          return false;
        }
        final TaskViewModel model = widget.model;
        if (n.metrics.extentAfter < 300 &&
            model.hasMore &&
            !model.loadingMore &&
            !model.loadMoreFailed &&
            !model.tabLoading) {
          model.loadMore(context);
        }
        return false;
      },
      child: ListView.separated(
        padding: EdgeInsets.only(
          bottom: kBottomNavigationBarHeight + 50,
          top: widget.onlyShowPullRepo ? 0 : kToolbarHeight,
        ),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemBuilder: (context, index) {
          // 末项为翻页状态区
          if (index == widget.list.length) {
            return _buildFooter(context, descColor);
          }
          TaskBean item = widget.list[index];
          if (widget.searchText.isEmpty ||
              (item.name?.toLowerCase().contains(
                    widget.searchText.toLowerCase(),
                  ) ??
                  false) ||
              (item.command?.toLowerCase().contains(
                    widget.searchText.toLowerCase(),
                  ) ??
                  false) ||
              (item.schedule?.contains(widget.searchText.toLowerCase()) ??
                  false)) {
            return TaskItemCell(
              item,
              ref,
              editMode: widget.editMode,
              checkedCallback: (id) {
                widget.changed(id);
              },
              checked: widget.checked.contains(widget.list[index].sId),
            );
          } else {
            return const SizedBox.shrink();
          }
        },
        itemCount: widget.list.length + 1,
        separatorBuilder: (BuildContext context, int index) {
          if (index >= widget.list.length) {
            return const SizedBox.shrink();
          }
          TaskBean item = widget.list[index];
          if (widget.searchText.isEmpty ||
              (item.name?.toLowerCase().contains(
                    widget.searchText.toLowerCase(),
                  ) ??
                  false) ||
              (item.command?.toLowerCase().contains(
                    widget.searchText.toLowerCase(),
                  ) ??
                  false) ||
              (item.schedule?.contains(widget.searchText.toLowerCase()) ??
                  false)) {
            // 与环境变量列表一致：不加额外间隔，靠卡片自身 margin 形成间距
            return const SizedBox.shrink();
          } else {
            return const SizedBox.shrink();
          }
        },
      ),
    );
  }

  /// 列表底部翻页状态区：加载中 / 失败重试 / 没有更多 / 上拉加载
  Widget _buildFooter(BuildContext context, Color descColor) {
    if (widget.onlyShowPullRepo) {
      return const SizedBox.shrink();
    }
    final TaskViewModel model = widget.model;
    final TextStyle style = TextStyle(fontSize: 13, color: descColor);
    Widget child;
    if (model.sorting) {
      final int shown = widget.list.length;
      child = Text(
        model.sortTruncated
            ? "任务过多，仅对前 $shown 条排序"
            : "已按「${taskSortFieldLabel(model.sortField)}」排序 · 共 $shown 条",
        style: style,
      );
    } else if (model.loadingMore) {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CupertinoActivityIndicator(),
          const SizedBox(width: 8),
          Text("加载中…", style: style),
        ],
      );
    } else if (model.loadMoreFailed) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          model.loadMoreFailed = false;
          model.loadMore(context);
        },
        child: Text("加载失败，点击重试", style: style),
      );
    } else if (!model.hasMore && widget.list.isNotEmpty) {
      child = Text("没有更多了", style: style);
    } else {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => model.loadMore(context),
        child: Text("上拉加载更多", style: style),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(child: child),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class TaskItemCell extends StatelessWidget {
  final TaskBean bean;
  final WidgetRef ref;
  final bool editMode;
  final bool checked;
  final ValueChanged<String> checkedCallback;

  const TaskItemCell(
    this.bean,
    this.ref, {
    super.key,
    this.editMode = false,
    required this.checkedCallback,
    required this.checked,
  });

  @override
  Widget build(BuildContext context) {
    // 命令指向的脚本引用，决定是否展示「查看脚本」快捷入口。
    final TaskScriptRef? scriptRef = resolveTaskScript(bean.command);
    // 滑动时卡片圆角归零与方形菜单平直对接，关闭后恢复圆角；
    // 边距放 Slidable 外层，保证菜单与卡片同宽、不贴屏幕边缘
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Slidable(
        enabled: !editMode,
        key: ValueKey(bean.sId),
        endActionPane: ActionPane(
          motion: const StretchMotion(),
          extentRatio: scriptRef != null ? 0.85 : 0.7,
          children: [
            SlidableAction(
              backgroundColor: const Color(0xff5D5E70),
              onPressed: (_) {
                Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (context) =>
                        AddTaskPage(taskBean: bean, hideUploadFile: true),
                  ),
                );
              },
              foregroundColor: Colors.white,
              icon: CupertinoIcons.pencil_outline,
            ),
            if (scriptRef != null)
              SlidableAction(
                backgroundColor: const Color(0xff2E9BC6),
                onPressed: (_) => viewScript(context, scriptRef),
                foregroundColor: Colors.white,
                icon: CupertinoIcons.doc_text,
              ),
            SlidableAction(
              backgroundColor: const Color(0xffF19A39),
              onPressed: (_) {
                WidgetsBinding.instance.endOfFrame.then((timeStamp) {
                  if (context.mounted) {
                    pinTask(context);
                  }
                });
              },
              foregroundColor: Colors.white,
              icon: (bean.isPinned ?? 0) == 0
                  ? CupertinoIcons.pin
                  : CupertinoIcons.pin_slash,
            ),
            SlidableAction(
              backgroundColor: const Color(0xffA356D6),
              onPressed: (_) {
                WidgetsBinding.instance.endOfFrame.then((timeStamp) {
                  if (context.mounted) {
                    enableTask(context);
                  }
                });
              },
              foregroundColor: Colors.white,
              icon: bean.isDisabled! == 0
                  ? Icons.dnd_forwardslash
                  : Icons.check_circle_outline_sharp,
            ),
            SlidableAction(
              backgroundColor: const Color(0xffEA4D3E),
              onPressed: (_) {
                WidgetsBinding.instance.endOfFrame.then((timeStamp) {
                  if (context.mounted) {
                    delTask(context, ref);
                  }
                });
              },
              foregroundColor: Colors.white,
              icon: CupertinoIcons.delete,
            ),
          ],
        ),
        startActionPane: ActionPane(
          motion: const StretchMotion(),
          extentRatio: 0.4,
          children: [
            SlidableAction(
              backgroundColor: const Color(0xffD25535),
              onPressed: (_) {
                if (bean.status! == 1) {
                  startCron(
                    context,
                    ref,
                    SpUtil.getBool(spAutoShowLog, defValue: true),
                  );
                } else {
                  stopCron(context, ref);
                }
              },
              foregroundColor: Colors.white,
              icon: bean.status! == 1
                  ? CupertinoIcons.memories
                  : CupertinoIcons.stop_circle,
            ),
            SlidableAction(
              backgroundColor: const Color(0xff606467),
              onPressed: (_) {
                logCron(context, ref);
              },
              foregroundColor: Colors.white,
              icon: CupertinoIcons.text_justifyleft,
            ),
          ],
        ),
        child: Builder(
          builder: (BuildContext itemContext) {
            // 监听滑动状态：滑出菜单时卡片变方形、边框消失，与菜单平直拼接
            return ValueListenableBuilder<ActionPaneType>(
              valueListenable: Slidable.of(itemContext)!.actionPaneType,
              builder: (context, paneType, cardChild) {
                final bool sliding = paneType != ActionPaneType.none;
                return Container(
                  decoration: BoxDecoration(
                    color: bean.isPinned == 1
                        ? ref.watch(themeProvider).themeColor.pinColor()
                        : ref.watch(themeProvider).themeColor.settingBgColor(),
                    borderRadius: BorderRadius.circular(sliding ? 0 : 14),
                    border: sliding
                        ? Border.all(color: Colors.transparent)
                        : Border.all(
                            color:
                                ref.watch(themeProvider).themeMode == modeDark
                                ? const Color(0xFF2E2E31)
                                : const Color(0xFFE6E8EC),
                          ),
                  ),
                  child: cardChild,
                );
              },
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    if (editMode) {
                      checkedCallback(bean.sId ?? "");
                    } else {
                      Navigator.of(context)
                          .pushNamed(Routes.routeTaskDetail, arguments: bean);
                    }
                  },
                  child: Row(
                    children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 250),
                        child: SizedBox(
                          width: editMode ? 40 : 0,
                          height: 40,
                          child: Visibility(
                            visible: editMode,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 15),
                              child: Icon(
                                checked
                                    ? CupertinoIcons.checkmark_alt_circle
                                    : CupertinoIcons.circle,
                                size: 25,
                                color: checked
                                    ? ref.watch(themeProvider).primaryColor
                                    : ref
                                          .watch(themeProvider)
                                          .themeColor
                                          .descColor(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          color: Colors.transparent,
                          // 行高对齐环境变量卡片（上下内边距 8 + 行间距 15 的结构）
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 10,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 第一行：任务名称 + 状态；右侧最近执行时间
                              Row(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.max,
                                      mainAxisAlignment:
                                          MainAxisAlignment.start,
                                      children: [
                                        Flexible(
                                          child: Material(
                                            color: Colors.transparent,
                                            child: Text(
                                              bean.name ?? "",
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: ref
                                                    .watch(themeProvider)
                                                    .themeColor
                                                    .titleColor(),
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width:
                                              bean.status == 0 ||
                                                  bean.status == 3
                                              ? 7
                                              : 0,
                                        ),
                                        if (bean.status == 0)
                                          const RunningWidget(),
                                        if (bean.status == 3)
                                          const QueueWidget(),
                                        const SizedBox(width: 7),
                                        bean.isDisabled == 1
                                            ? const StatusWidget(
                                                title: "已禁用",
                                                color: Color(0xffFB5858),
                                              )
                                            : const SizedBox.shrink(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Material(
                                    color: Colors.transparent,
                                    child: Text(
                                      (bean.lastExecutionTime == null ||
                                              bean.lastExecutionTime == 0)
                                          ? "从未执行"
                                          : Utils.formatRelativeTime(
                                              bean.lastExecutionTime!,
                                            ),
                                      maxLines: 1,
                                      style: TextStyle(
                                        overflow: TextOverflow.ellipsis,
                                        color: ref
                                            .watch(themeProvider)
                                            .themeColor
                                            .descColor(),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // 第二行：定时规则在左，命令在右
                              Row(
                                children: [
                                  Text(
                                    "定时",
                                    style: TextStyle(
                                      color: ref
                                          .watch(themeProvider)
                                          .themeColor
                                          .descColor(),
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Material(
                                      color: Colors.transparent,
                                      child: Text(
                                        bean.schedule ?? "",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: ref
                                              .watch(themeProvider)
                                              .themeColor
                                              .descColor(),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  // Expanded（tight）保证命令真正右对齐
                                  Expanded(
                                    flex: 2,
                                    child: Material(
                                      color: Colors.transparent,
                                      child: Text(
                                        bean.command ?? "",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.right,
                                        style: TextStyle(
                                          color: ref
                                              .watch(themeProvider)
                                              .themeColor
                                              .descColor(),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> startCron(
    BuildContext context,
    WidgetRef ref,
    bool showLog,
  ) async {
    await ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .runCrons(context, [bean.sId!]);
    if (showLog) {
      if (context.mounted) {
        logCron(context, ref);
      }
    }
  }

  void stopCron(BuildContext context, WidgetRef ref) {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .stopCrons(context, [bean.sId!]);
  }

  void logCron(BuildContext context, WidgetRef ref) {
    Navigator.of(context)
        .push(
          CupertinoPageRoute(
            builder: (context) => InTimeLogPage(
              bean.sId!,
              true,
              bean.name ?? "",
              command: bean.command,
            ),
          ),
        )
        .then((value) {
          if (context.mounted) {
            ref
                .read(
                  SingleAccountPageState.ofTaskProvider(context)(
                    getProviderName(context),
                  ).notifier,
                )
                .refreshLoaded(context);
          }
        });
  }

  /// 快捷查看任务脚本：跳转脚本详情，返回后不刷新，避免列表被拉回顶部。
  void viewScript(BuildContext context, TaskScriptRef scriptRef) {
    Navigator.of(context).pushNamed(
      Routes.routeScriptDetail,
      arguments: {"title": scriptRef.title, "path": scriptRef.path},
    );
  }

  void enableTask(BuildContext context) {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .enableTask(context, [bean.sId!], bean.isDisabled!);
  }

  void pinTask(BuildContext context) {
    ref
        .read(
          SingleAccountPageState.ofTaskProvider(context)(
            getProviderName(context),
          ).notifier,
        )
        .pinTask(context, [bean.sId!], bean.isPinned ?? 0);
  }

  void delTask(BuildContext context1, WidgetRef ref) {
    showCupertinoDialog(
      context: context1,
      useRootNavigator: false,
      builder: (context) => CupertinoAlertDialog(
        title: const Text("确认删除"),
        content: Text("确认删除定时任务 ${bean.name ?? ""} 吗"),
        actions: [
          CupertinoDialogAction(
            child: const Text("取消", style: TextStyle(color: Color(0xff999999))),
            onPressed: () {
              Navigator.of(context).pop();
            },
          ),
          CupertinoDialogAction(
            child: Text(
              "确定",
              style: TextStyle(color: ref.watch(themeProvider).primaryColor),
            ),
            onPressed: () {
              Navigator.of(context).pop();
              ref
                  .read(
                    SingleAccountPageState.ofTaskProvider(context1)(
                      getProviderName(context1),
                    ),
                  )
                  .delCron(context1, [bean.sId!]);
            },
          ),
        ],
      ),
    );
  }
}

class SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabController tabController;
  final WidgetRef ref;
  final bool editMode;

  const SliverTabBarDelegate(this.tabController, this.ref, this.editMode);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox(
      height: 55,
      child: IgnorePointer(
        ignoring: editMode,
        child: ColoredBox(
          color: ref.watch(themeProvider).currentTheme.scaffoldBackgroundColor,
          child: Padding(
            padding: const EdgeInsets.only(
              left: 15,
              right: 15,
              bottom: 10,
              top: 10,
            ),
            child: CustomSlidingSegmentedControl<int>(
              initialValue: 0,
              height: 35,
              isStretch: true,
              children: {
                0: Text(
                  TaskViewModel.allStr,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    color: ref.watch(themeProvider).themeColor.title2Color(),
                  ),
                ),
                1: Text(
                  TaskViewModel.runningStr,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    color: ref.watch(themeProvider).themeColor.title2Color(),
                  ),
                ),
                2: Text(
                  TaskViewModel.idleStr,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    color: ref.watch(themeProvider).themeColor.title2Color(),
                  ),
                ),
                3: Text(
                  TaskViewModel.disableStr,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    color: ref.watch(themeProvider).themeColor.title2Color(),
                  ),
                ),
              },
              decoration: BoxDecoration(
                color: ref.watch(themeProvider).themeColor.segmentedUnCheckBg(),
                borderRadius: BorderRadius.circular(8),
              ),
              thumbDecoration: BoxDecoration(
                color: ref.watch(themeProvider).themeColor.blackAndWhite(),
                borderRadius: BorderRadius.circular(6),
              ),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInToLinear,
              onValueChanged: (v) {
                tabController.index = v;
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(SliverTabBarDelegate oldDelegate) {
    return true;
  }

  @override
  double get maxExtent => 55;

  @override
  double get minExtent => 55;
}

class EditModeButton extends ConsumerWidget {
  final String title;
  final GestureTapCallback onTap;
  final IconData icon;

  const EditModeButton(
    this.title, {
    super.key,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, ref) {
    final BottomNavigationBarThemeData bottomTheme =
        BottomNavigationBarTheme.of(context);

    return Container(
      alignment: Alignment.center,
      margin: const EdgeInsets.only(right: 15),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        onPressed: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: bottomTheme.unselectedLabelStyle?.color ?? Colors.grey,
            ),
            const SizedBox(height: 3),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                color: bottomTheme.unselectedLabelStyle?.color ?? Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 排序面板：选择排序字段，再次点击当前字段翻转方向。
void showTaskSortSheet(BuildContext pageContext) {
  showCupertinoModalPopup(
    useRootNavigator: false,
    context: pageContext,
    builder: (popupContext) {
      return Consumer(
        builder: (context, ref, _) {
          final TaskViewModel model = ref.watch(
            SingleAccountPageState.ofTaskProvider(pageContext)(
              getProviderName(pageContext),
            ),
          );
          final bool dark = ref.watch(themeProvider).themeMode == modeDark;
          final ThemeColors themeColor = ref.watch(themeProvider).themeColor;
          final Color sheetBg = dark ? const Color(0xFF232326) : Colors.white;
          final Color borderColor = dark
              ? const Color(0xFF2E2E31)
              : const Color(0xFFE6E8EC);
          final Color descColor = dark
              ? const Color(0xFF9D9DA2)
              : const Color(0xFF8A8F99);

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Container(
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 4, 10, 4),
                        child: Row(
                          children: <Widget>[
                            Text(
                              "排序方式",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: themeColor.titleColor(),
                              ),
                            ),
                            const Spacer(),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () =>
                                  Navigator.of(popupContext).pop(),
                              child: const Text(
                                "完成",
                                style: TextStyle(fontSize: 15),
                              ),
                            ),
                          ],
                        ),
                      ),
                      addDivider(),
                      ..._buildSortOptions(
                        model: model,
                        titleColor: themeColor.titleColor(),
                        arrowColor: ref.watch(themeProvider).primaryColor,
                        onSelect: (TaskSortField field) {
                          // 点默认顺序取消排序；点当前字段翻转方向；换字段用默认方向
                          final bool nextAsc = field == TaskSortField.none
                              ? false
                              : (model.sortField == field
                                    ? !model.sortAsc
                                    : taskSortDefaultAsc(field));
                          Navigator.of(popupContext).pop();
                          model.setSort(pageContext, field, nextAsc);
                        },
                      ),
                      if (model.sortField == TaskSortField.nextRun) ...[
                        addDivider(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                          child: Text(
                            "下次运行按面板时区计算，面板时区获取失败时按 Asia/Shanghai",
                            style: TextStyle(fontSize: 12, color: descColor),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// 排序字段行：左侧标签，右侧仅当前字段显示方向箭头。
List<Widget> _buildSortOptions({
  required TaskViewModel model,
  required Color titleColor,
  required Color arrowColor,
  required ValueChanged<TaskSortField> onSelect,
}) {
  final List<Widget> rows = <Widget>[];
  final List<TaskSortField> fields = TaskSortField.values;
  for (int i = 0; i < fields.length; i++) {
    if (i > 0) rows.add(addDivider());
    final TaskSortField field = fields[i];
    final bool isSelected = field == model.sortField;
    rows.add(
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onSelect(field),
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      taskSortFieldLabel(field),
                      style: TextStyle(color: titleColor, fontSize: 15.5),
                    ),
                  ),
                  // 默认顺序没有方向语义，不显示箭头
                  if (isSelected && field != TaskSortField.none)
                    Text(
                      model.sortAsc ? "↑" : "↓",
                      style: TextStyle(color: arrowColor, fontSize: 18),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  return rows;
}
