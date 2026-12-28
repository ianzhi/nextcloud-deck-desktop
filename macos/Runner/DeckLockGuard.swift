// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import Cocoa
import FlutterMacOS

/// 应用锁屏期间的原生侧拦截。
///
/// Flutter 层的锁屏遮罩能吞掉鼠标、焦点和输入法，但 macOS 的一批快捷键是
/// 由**菜单项**派发的（⌘Q 退出、⌘W 关窗、⌘M 最小化、⌘H 隐藏、⌃⌘F 全屏、
/// ⌘, 设置……）。这些键在到达 Flutter 之前就被 AppKit 处理掉了，所以只能
/// 在这一层拦：锁定时把整个主菜单的自动启用关掉并逐项禁用，解锁时还原。
///
/// 拦不住的只有系统级快捷键（⌘Tab、⌘Space、⌘⌥Esc），那属于 OS 范畴。
final class DeckLockGuard {
  /// AppDelegate 也要问「现在锁着吗」，用一个共享实例即可。
  static let shared = DeckLockGuard()

  private weak var window: NSWindow?
  private(set) var locked = false

  /// 锁定时把窗口的「关」「最小化」「缩放」三个按钮一起禁用：它们不经过菜单，
  /// 点一下就能把窗口收走或关掉。
  func attach(window: NSWindow) {
    self.window = window
  }

  func setLocked(_ value: Bool) {
    if locked == value { return }
    locked = value
    applyMenu(locked: value)
    applyWindowButtons(locked: value)
    if value {
      // 锁屏要求窗口就在眼前：托盘唤出、或本来就最小化着，都拉回来。
      window?.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
    }
  }

  /// 菜单项的 `isEnabled` 默认由 responder chain 自动决定，手工设会被覆盖，
  /// 所以锁定时先把 `autoenablesItems` 关掉，解锁时再打开（回到自动行为，
  /// 而不是记一堆旧值去还原——那些旧值本来就随上下文变化）。
  private func applyMenu(locked: Bool) {
    guard let mainMenu = NSApp.mainMenu else { return }
    mainMenu.autoenablesItems = !locked
    for item in mainMenu.items {
      walk(item, locked: locked)
    }
  }

  private func walk(_ item: NSMenuItem, locked: Bool) {
    if let submenu = item.submenu {
      submenu.autoenablesItems = !locked
      for child in submenu.items {
        if child.isSeparatorItem { continue }
        walk(child, locked: locked)
      }
    }
    guard !item.isSeparatorItem else { return }
    item.isEnabled = !locked
    if locked {
      // 顺手把「按下就弹面板」类的菜单项也停掉：isEnabled=false 已经够了，
      // 这里只清掉高亮态，免得锁屏时菜单里留一个反白的项。
      item.state = .off
    }
  }

  private func applyWindowButtons(locked: Bool) {
    guard let window = window else { return }
    window.standardWindowButton(.closeButton)?.isEnabled = !locked
    window.standardWindowButton(.miniaturizeButton)?.isEnabled = !locked
    window.standardWindowButton(.zoomButton)?.isEnabled = !locked
  }
}

/// Flutter 侧 `BiometricService.setNativeLock` 对应的实现。
final class DeckLockChannel {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger, window: NSWindow) {
    DeckLockGuard.shared.attach(window: window)
    channel = FlutterMethodChannel(name: "deck/lock", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "setLocked":
        let args = call.arguments as? [String: Any]
        let locked = (args?["locked"] as? Bool) ?? false
        DeckLockGuard.shared.setLocked(locked)
        result(true)
      case "isLocked":
        result(DeckLockGuard.shared.locked)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
