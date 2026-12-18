// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

/// 需要跟着容器一起释放的服务可以实现它。
///
/// 不想让服务类依赖这个接口时，也可以在 `register` 时传 `onDispose`。
abstract interface class KernelService {
  FutureOr<void> onDispose();
}

/// 容器里没注册过这个类型。
class ServiceNotRegistered implements Exception {
  ServiceNotRegistered(this.type, {this.tag, this.path = const []});

  final String type;
  final String? tag;

  /// 解析链路，出问题时能看出是谁要的。
  final List<String> path;

  @override
  String toString() {
    final where = path.isEmpty ? '' : '（解析路径：${path.join(' -> ')}）';
    final tagged = tag == null ? '' : '，tag=$tag';
    return 'ServiceNotRegistered: $type$tagged 没有注册$where';
  }
}

/// 依赖成环，例如 A 的构造依赖 B、B 又依赖 A。
class CircularDependency implements Exception {
  CircularDependency(this.chain);

  final List<String> chain;

  @override
  String toString() => 'CircularDependency: ${chain.join(' -> ')}';
}

/// 容器已经释放，不能再取服务。
class ServiceContainerDisposed implements Exception {
  ServiceContainerDisposed(this.type);

  final String type;

  @override
  String toString() => 'ServiceContainerDisposed: 容器已释放，无法再解析 $type';
}

typedef ServiceFactory<T> = T Function(ServiceContainer container);
typedef ServiceDisposer<T> = FutureOr<void> Function(T value);

class _Registration<T> {
  _Registration({
    required this.factory,
    required this.singleton,
    this.onDispose,
  });

  final ServiceFactory<T> factory;

  /// true：第一次解析时创建并缓存；false：每次解析都新建。
  final bool singleton;
  final ServiceDisposer<T>? onDispose;
}

/// 按类型（可再带一个 tag）注册和解析服务。
///
/// 设计取舍：
/// - 按类型做键，不做字符串 key，解析处不用记魔法字符串；
/// - 单例默认懒创建，构造顺序由使用方决定，避免启动时把所有东西都建起来；
/// - 重复注册同一个键时后来的覆盖前面的，方便测试和「用插件换实现」；
/// - 可以有父容器，子容器取不到就往上问，给「应用内核 + 会话/插件子容器」留位置。
class ServiceContainer {
  ServiceContainer({this.parent, this.name});

  /// 上层的容器。自己没注册、或注册的是别的实现时才会用到它。
  final ServiceContainer? parent;

  /// 只为排错方便。
  final String? name;

  final Map<String, _Registration<Object?>> _registrations = {};
  final Map<String, Object> _singletons = {};
  final List<FutureOr<void> Function()> _disposers = [];
  final List<String> _resolving = [];

  bool _disposed = false;
  bool get isDisposed => _disposed;

  static String _key<T>(String? tag) =>
      '${T.toString()}${tag == null ? '' : '#$tag'}';

  /// 注册一个由容器创建的的单例。
  ServiceContainer register<T>(
    ServiceFactory<T> factory, {
    String? tag,
    ServiceDisposer<T>? onDispose,
  }) =>
      _register(factory, tag: tag, singleton: true, onDispose: onDispose);

  /// 注册「每次解析都新建」的服务，适合短生命周期对象。
  ServiceContainer registerFactory<T>(
    ServiceFactory<T> factory, {
    String? tag,
    ServiceDisposer<T>? onDispose,
  }) =>
      _register(factory, tag: tag, singleton: false, onDispose: onDispose);

  /// 直接放入一个已经建好的实例（测试替身、外部传入的对象都走这个）。
  ServiceContainer registerInstance<T>(T instance, {String? tag}) {
    _ensureAlive();
    final key = _key<T>(tag);
    _registrations[key] = _Registration<Object?>(
      factory: (_) => instance,
      singleton: true,
    );
    _singletons[key] = instance as Object;
    return this;
  }

  ServiceContainer _register<T>(
    ServiceFactory<T> factory, {
    required bool singleton,
    String? tag,
    ServiceDisposer<T>? onDispose,
  }) {
    _ensureAlive();
    _registrations[_key<T>(tag)] = _Registration<Object?>(
      factory: (c) => factory(c),
      singleton: singleton,
      onDispose: onDispose == null ? null : (value) => onDispose(value as T),
    );
    return this;
  }

  bool isRegistered<T>({String? tag}) {
    final key = _key<T>(tag);
    if (_registrations.containsKey(key)) return true;
    return parent?.isRegistered<T>(tag: tag) ?? false;
  }

  /// 取服务；没注册就是 bug，直接抛，别让空值在业务里飘。
  T get<T>({String? tag}) {
    final value = tryGet<T>(tag: tag);
    if (value == null) {
      throw ServiceNotRegistered(T.toString(),
          tag: tag, path: List.unmodifiable(_resolving));
    }
    return value;
  }

  /// 取不到返回 null。给「可选依赖」和按能力探测（功能插件是否存在）用。
  T? tryGet<T>({String? tag}) {
    _ensureAlive();
    final key = _key<T>(tag);

    final cached = _singletons[key];
    if (cached != null) return cached as T;

    final registration = _registrations[key];
    if (registration == null) {
      // 父容器负责它自己的循环检测与释放。
      return parent?.tryGet<T>(tag: tag);
    }

    if (_resolving.contains(key)) {
      throw CircularDependency(List.unmodifiable([..._resolving, key]));
    }

    _resolving.add(key);
    try {
      final value = registration.factory(this);
      final dispose = registration.onDispose;
      if (dispose != null) {
        _disposers.add(() => dispose(value as T));
      } else if (value is KernelService) {
        _disposers.add(() => (value as KernelService).onDispose());
      }
      if (registration.singleton) _singletons[key] = value as Object;
      return value as T;
    } finally {
      _resolving.removeLast();
    }
  }

  /// 释放所有登记过释放逻辑的服务，后创建的先释放。
  ///
  /// 单个释放失败只记录、不中断，最后把第一个错误抛出来。
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;

    Object? firstError;
    StackTrace? firstStack;
    for (final dispose in _disposers.reversed) {
      try {
        await dispose();
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }
    _disposers.clear();
    _singletons.clear();
    _registrations.clear();

    if (firstError != null) Error.throwWithStackTrace(firstError, firstStack!);
  }

  void _ensureAlive() {
    if (_disposed) throw ServiceContainerDisposed(_resolving.isEmpty ? '*' : _resolving.last);
  }
}
