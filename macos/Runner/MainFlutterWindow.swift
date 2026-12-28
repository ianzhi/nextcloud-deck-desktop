import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// 日历通道要活到应用退出：方法处理闭包对它只有弱引用，得有人强引用住。
  private var calendarChannel: DeckCalendarChannel?

  /// 锁屏通道：锁定时禁掉菜单快捷键与窗口按钮，生命周期跟窗口走。
  private var lockChannel: DeckLockChannel?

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

    // 系统日历（EventKit）。只有用户在设置里打开「同步到系统日历」才会用。
    calendarChannel = DeckCalendarChannel(
      messenger: flutterViewController.engine.binaryMessenger)

    // 锁屏：Flutter 侧挡住画面，这里挡住菜单快捷键（⌘Q/⌘W/⌘M/⌘H…）。
    lockChannel = DeckLockChannel(
      messenger: flutterViewController.engine.binaryMessenger,
      window: self)

    super.awakeFromNib()
  }
}
