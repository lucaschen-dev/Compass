import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var enteringOrUsingFullScreen = false
  private var appearanceBeforeChat: NSAppearance?
  private lazy var chatToolbar = NSToolbar(identifier: "CompassChat")

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    styleMask.insert(.fullSizeContentView)
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    titlebarSeparatorStyle = .none
    self.setFrame(windowFrame, display: true)

    let messenger = flutterViewController.engine.binaryMessenger
    let titleBarMetrics = FlutterEventChannel(
      name: "compass/macos_title_bar_inset",
      binaryMessenger: messenger
    )
    titleBarMetrics.setStreamHandler(TitleBarMetrics(window: self))

    let windowChrome = FlutterMethodChannel(
      name: "compass/macos_window_chrome",
      binaryMessenger: messenger
    )
    windowChrome.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setChatToolbar",
            let arguments = call.arguments as? [String: Bool],
            let enabled = arguments["enabled"] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.setChatToolbar(enabled, dark: arguments["dark"] == true)
      result(nil)
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    delegate = self
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(displayChanged(_:)),
      name: NSApplication.didChangeScreenParametersNotification,
      object: NSApp
    )
    updateWindowedSizeLimits()
  }

  private func setChatToolbar(_ enabled: Bool, dark: Bool) {
    if enabled {
      if toolbar !== chatToolbar {
        appearanceBeforeChat = appearance
      }
      appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      toolbarStyle = .unifiedCompact
      toolbar = chatToolbar
    } else if toolbar === chatToolbar {
      toolbar = nil
      toolbarStyle = .automatic
      appearance = appearanceBeforeChat
      appearanceBeforeChat = nil
    }
  }

  @objc private func displayChanged(_ notification: Notification) {
    updateWindowedSizeLimits()
  }

  func windowDidChangeScreen(_ notification: Notification) {
    updateWindowedSizeLimits()
  }

  func windowWillEnterFullScreen(_ notification: Notification) {
    enteringOrUsingFullScreen = true
    contentMaxSize = maxFullScreenContentSize
  }

  func windowDidExitFullScreen(_ notification: Notification) {
    restoreWindowedSizeLimits()
  }

  func windowDidFailToEnterFullScreen(_ window: NSWindow) {
    restoreWindowedSizeLimits()
  }

  private func restoreWindowedSizeLimits() {
    enteringOrUsingFullScreen = false
    updateWindowedSizeLimits()
  }

  private func updateWindowedSizeLimits() {
    guard !enteringOrUsingFullScreen, !styleMask.contains(.fullScreen) else { return }
    let display = screen ?? NSScreen.main
    let standardMaximum = NSSize(width: 1200, height: 820)
    let maximum = display.map { screen in
      let available = screen.visibleFrame.size
      return NSSize(
        width: min(standardMaximum.width, floor(available.width * 0.9)),
        height: min(standardMaximum.height, floor(available.height * 0.9))
      )
    } ?? standardMaximum
    let minimum = NSSize(width: min(760, maximum.width), height: min(560, maximum.height))
    // AppKit can consult the normal content maximum while deciding the full-screen size.
    maxFullScreenContentSize = NSSize(
      width: CGFloat(Float.greatestFiniteMagnitude),
      height: CGFloat(Float.greatestFiniteMagnitude)
    )
    contentMaxSize = maximum
    contentMinSize = minimum

    let current = contentRect(forFrameRect: frame).size
    let fitted = NSSize(
      width: min(maximum.width, max(minimum.width, current.width)),
      height: min(maximum.height, max(minimum.height, current.height))
    )
    if fitted != current {
      setContentSize(fitted)
      setFrame(constrainFrameRect(frame, to: display), display: true)
    }
  }

  override func sendEvent(_ event: NSEvent) {
    let location = event.locationInWindow
    if event.type == .leftMouseDown,
       event.clickCount == 1,
       isMovable,
       !styleMask.contains(.fullScreen),
       let contentView,
       contentView.convert(contentView.bounds, to: nil)
         .insetBy(dx: 4, dy: 4).contains(location),
       location.y >= contentLayoutRect.maxY,
       !isOverWindowButton(location) {
      performDrag(with: event)
      return
    }
    super.sendEvent(event)
  }

  private func isOverWindowButton(_ location: NSPoint) -> Bool {
    let buttonTypes: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
    return buttonTypes.contains { type in
      guard let button = standardWindowButton(type), !button.isHidden else { return false }
      return button.convert(button.bounds, to: nil).insetBy(dx: -3, dy: -3).contains(location)
    }
  }
}

private final class TitleBarMetrics: NSObject, FlutterStreamHandler {
  private weak var window: NSWindow?
  private var observation: NSKeyValueObservation?

  init(window: NSWindow) {
    self.window = window
  }

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    observation = window?.observe(\.contentLayoutRect, options: [.initial, .new]) { window, _ in
      guard let contentView = window.contentView else { return }
      let contentTop = contentView.convert(contentView.bounds, to: nil).maxY
      events(Double(max(0, contentTop - window.contentLayoutRect.maxY)))
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    observation = nil
    return nil
  }
}
