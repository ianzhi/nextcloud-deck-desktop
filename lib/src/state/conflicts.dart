import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/local_store.dart';

/// 一条被服务器拒绝、没能推上去的改动。
///
/// 以前这类操作是直接丢掉的（只留一句横幅文案），用户既看不到改了什么，
/// 也没机会选「留我的还是留服务器的」。现在把它连同原始请求一起留住：
/// 重试就是把这条请求再发一遍（等于「用我的版本覆盖服务器」），
/// 丢弃就是把本地缓存丢给服务器刷新（等于「用服务器版本」）。
class SyncConflict {
  const SyncConflict({
    required this.op,
    required this.message,
    required this.at,
  });

  final PendingOp op;
  final String message;
  final DateTime at;

  /// 例如「修改卡片」。
  String get label => op.describe;
}

class ConflictsController extends StateNotifier<List<SyncConflict>> {
  ConflictsController() : super(const []);

  /// 只留最近 20 条：冲突大多是同一批操作连着失败，多了没意义还占内存。
  static const _limit = 20;

  void add(SyncConflict conflict) {
    final next = [...state, conflict];
    state = next.length <= _limit ? next : next.sublist(next.length - _limit);
  }

  void remove(SyncConflict conflict) {
    state = [
      for (final item in state)
        if (!identical(item, conflict)) item,
    ];
  }

  void clear() => state = const [];
}

final conflictsProvider =
    StateNotifierProvider<ConflictsController, List<SyncConflict>>(
        (ref) => ConflictsController());
