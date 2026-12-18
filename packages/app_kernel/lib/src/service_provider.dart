// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'service_container.dart';

/// 一个「服务提供者」= 一组注册 + 启动/关闭钩子。
///
/// 应用内核和插件用的是同一套东西：
/// - 想给应用加一层能力（主题包、同步后端、分析上报），写一个 provider 挂到内核上；
/// - 想换掉某个已有实现，注册同名类型覆盖即可（后注册的胜出）。
///
/// 生命周期固定为 `register` → `boot` → （运行）→ `shutdown`，[boot] 里适合做
/// 需要 IO 的初始化（读配置、迁移数据、预热缓存），同步能跑完的就不用覆写。
abstract class ServiceProvider {
  const ServiceProvider();

  /// 日志/报错里用的名字，默认类名。
  String get name => runtimeType.toString();

  /// 依赖的其它 provider 类型，[AppKernel] 按它做拓扑排序。
  ///
  /// 只影响「谁先 register / boot」，具体的服务依赖仍然靠容器按类型解析。
  List<Type> get dependencies => const [];

  /// 在这里往容器里注册服务。不能做慢操作。
  void register(ServiceContainer container);

  /// 需要 IO 的初始化。
  Future<void> boot(ServiceContainer container) async {}

  /// 释放自己额外持有的资源；容器里的服务由容器统一释放，不用在这里再释放一遍。
  Future<void> shutdown(ServiceContainer container) async {}
}
