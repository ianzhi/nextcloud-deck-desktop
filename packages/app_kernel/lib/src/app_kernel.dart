// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'service_container.dart';
import 'service_provider.dart';

/// 应用内核：一个容器 + 一串服务提供者，负责把它们的顺序排好、跑完生命周期。
///
/// 典型用法（启动即用）：
/// ```dart
/// final kernel = AppKernel(providers: [StorageProvider(), NetworkProvider()]);
/// await kernel.boot();          // register 已在构造时完成，boot 只跑 IO 初始化
/// final client = kernel.services.get<DeckClient>();
/// ...
/// await kernel.dispose();       // 关闭钩子 + 容器里的服务，逆序释放
/// ```
///
/// 测试里可以完全不起内核，直接 `kernel.services.registerInstance<T>(fake)` 覆盖。
class AppKernel {
  AppKernel({
    List<ServiceProvider> providers = const [],
    ServiceContainer? parent,
    String debugName = 'app',
  }) : services = ServiceContainer(parent: parent, name: debugName) {
    for (final provider in providers) {
      _providers.add(provider);
    }
    _registerAll();
  }

  final ServiceContainer services;
  final List<ServiceProvider> _providers = [];
  final List<ServiceProvider> _booted = [];

  bool _isBooted = false;
  bool _isDisposed = false;

  List<ServiceProvider> get providers => List.unmodifiable(_providers);
  bool get isBooted => _isBooted;
  bool get isDisposed => _isDisposed;

  /// 启动后再加 provider 会让「谁先 boot」变得不可预测，所以直接拒绝。
  /// 真要动态挂载，在 boot 之前加，或者给插件单独开子容器。
  void add(ServiceProvider provider) {
    if (_isBooted) {
      throw StateError('内核已启动，不能再添加 provider：${provider.name}');
    }
    if (_isDisposed) {
      throw StateError('内核已释放，不能再添加 provider：${provider.name}');
    }
    _providers.add(provider);
    _registerAll();
  }

  /// 跑所有 provider 的 [ServiceProvider.boot]，按依赖排序、只跑一次。
  Future<void> boot() async {
    if (_isDisposed) throw StateError('内核已释放，不能再启动');
    if (_isBooted) return;
    _isBooted = true;
    for (final provider in _ordered) {
      await provider.boot(services);
      _booted.add(provider);
    }
  }

  /// 逆序关掉已经 boot 过的 provider，再释放容器里的服务。
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;

    Object? firstError;
    StackTrace? firstStack;
    for (final provider in _booted.reversed) {
      try {
        await provider.shutdown(services);
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }
    _booted.clear();

    try {
      await services.dispose();
    } catch (error, stack) {
      firstError ??= error;
      firstStack ??= stack;
    }

    if (firstError != null) Error.throwWithStackTrace(firstError, firstStack!);
  }

  void _registerAll() {
    for (final provider in _ordered) {
      provider.register(services);
    }
  }

  /// 按 `dependencies` 做拓扑排序；没声明依赖的保持添加顺序。
  ///
  /// 依赖了一个没挂上的 provider 时不报错——那通常意味着「能力可选」，
  /// 具体服务取不到时容器自己会抛 ServiceNotRegistered，定位更准。
  List<ServiceProvider> get _ordered {
    final byType = <Type, ServiceProvider>{
      for (final provider in _providers) provider.runtimeType: provider,
    };

    final ordered = <ServiceProvider>[];
    final state = <Type, _VisitState>{};

    void visit(ServiceProvider provider) {
      final type = provider.runtimeType;
      final current = state[type];
      if (current == _VisitState.done) return;
      if (current == _VisitState.visiting) {
        throw StateError('provider 依赖成环：${type.toString()}');
      }
      state[type] = _VisitState.visiting;
      for (final dependency in provider.dependencies) {
        final target = byType[dependency];
        if (target != null) visit(target);
      }
      state[type] = _VisitState.done;
      ordered.add(provider);
    }

    for (final provider in _providers) {
      visit(provider);
    }
    return ordered;
  }
}

enum _VisitState { visiting, done }
