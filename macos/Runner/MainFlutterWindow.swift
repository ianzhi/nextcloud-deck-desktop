import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // 普通窗口：不透明、有标题栏。窗口尺寸/标题/是否可缩放都交给
    // window_manager（Flutter 侧）管理，这里保持系统默认外观。
    self.title = "Deck"

    RegisterGeneratedPlugins(registry: flutterViewController)

    // 系统侧的两件小事：Dock 角标、跳到系统通知设置。
    // 走一个通道，做不到就回 false，Flutter 那边据此藏入口。
    let system = FlutterMethodChannel(
      name: "deck/system",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    system.setMethodCallHandler { call, result in
      switch call.method {
      case "setBadge":
        let args = call.arguments as? [String: Any]
        let count = (args?["count"] as? Int) ?? 0
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
        result(true)
      case "openNotificationSettings":
        let url = URL(
          string: "x-apple.systempreferences:com.apple.preference.notifications")!
        NSWorkspace.shared.open(url)
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
