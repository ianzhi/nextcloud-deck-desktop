import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationDidFinishLaunching(_ notification: Notification) {
    // 托盘应用的必备处理：面板隐藏后不能算「空闲可回收」。
    // 不加这两行，打开浏览器授权时面板一失焦隐藏，AppKit 就会触发
    // 自动终止（日志里 AutomaticTermination -> NSTerminateNow），
    // 表现就是「一点登录，应用自己退出了」。
    ProcessInfo.processInfo.disableAutomaticTermination("Deck 是常驻托盘应用")
    ProcessInfo.processInfo.disableSuddenTermination()
    super.applicationDidFinishLaunching(notification)
  }

  // Flutter 3.3x 起要求显式声明「恢复窗口状态是否安全」。不写这一条，
  // 每次构建都会提示「AppDelegate 被改过、无法自动迁移」。
  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  // 关掉最后一个窗口不等于退出——退出只走托盘菜单的「退出 Deck」。
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }
}
