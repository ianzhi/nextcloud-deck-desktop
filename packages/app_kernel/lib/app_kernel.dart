// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 应用基底内核：服务容器 + 服务提供者 + 生命周期。
///
/// 只依赖 dart core，不依赖 Flutter，命令行工具、服务端、Flutter 应用可以共用。
library;

export 'src/app_kernel.dart';
export 'src/service_container.dart';
export 'src/service_provider.dart';
