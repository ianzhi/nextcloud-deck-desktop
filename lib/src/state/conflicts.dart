import 'dart:async';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 「没能同步的改动」列表。
///
/// 以前只放在内存里，关一次应用就丢了；现在真正落在账号库里（`failed_ops` 表），
/// 打开应用时先读出来，所以「明确失败」的改动不会被悄悄吞掉。
///
/// 生命周期跟着账号走：切账号就换一个控制器，读的是另一个账号自己的库。
class ConflictsController extends StateNotifier<List<FailedOp>> {
  ConflictsController(this._store) : super(const []) {
    unawaited(reload());
  }

  final LocalStore? _store;

  Future<void> reload() async {
    final store = _store;
    if (store == null) {
      if (state.isNotEmpty) state = const [];
      return;
    }
    final items = await store.readFailedOps();
    if (!mounted) return;
    state = items;
  }

  /// 记一条失败：先落盘，再刷新内存里的列表。
  Future<void> record(PendingOp op, String message) async {
    final store = _store;
    if (store == null) return;
    await store.addFailedOp(op, message);
    await reload();
  }

  /// 丢掉一条。
  ///
  /// 先改内存再落盘：删一行失败记录不值得让界面等着，万一落盘失败也只是
  /// 下次启动又冒出来一次，比点不动按钮好。
  Future<void> forget(FailedOp failed) async {
    state = [
      for (final item in state)
        if (item.seq != failed.seq) item,
    ];
    await _store?.deleteFailedOp(failed.seq);
  }

  Future<void> clear() async {
    state = const [];
    await _store?.clearFailedOps();
  }
}

final conflictsProvider =
    StateNotifierProvider<ConflictsController, List<FailedOp>>((ref) {
  // watch：换账号（store 变了）就重建，列表跟着换库。
  final store = ref.watch(localStoreProvider);
  return ConflictsController(store);
});
