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

    super.awakeFromNib()
  }
}
