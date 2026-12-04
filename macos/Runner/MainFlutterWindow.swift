import Cocoa
import FlutterMacOS
import ImageIO
import PhotosUI
import SwiftUI

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var enteringOrUsingFullScreen = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    styleMask.insert(.fullSizeContentView)
    titleVisibility = .hidden
    toolbarStyle = .unifiedCompact
    toolbar = NSToolbar(identifier: "CompassWindow")
    titlebarAppearsTransparent = true
    titlebarSeparatorStyle = .none
    self.setFrame(windowFrame, display: true)

    let messenger = flutterViewController.engine.binaryMessenger
    let titleBarMetrics = FlutterEventChannel(
      name: "compass/macos_title_bar_inset",
      binaryMessenger: messenger
    )
    titleBarMetrics.setStreamHandler(TitleBarMetrics(window: self))

    let photoLibrary = FlutterMethodChannel(
      name: "compass/macos_photo_library",
      binaryMessenger: messenger
    )
    photoLibrary.setMethodCallHandler { [weak self] call, result in
      guard call.method == "pickPhoto" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self else {
        result(nil)
        return
      }
      self.pickChatPhoto(result)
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

  private func pickChatPhoto(_ result: @escaping FlutterResult) {
    guard attachedSheet == nil else {
      result(nil)
      return
    }
    let sheet = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 128),
      styleMask: [.titled],
      backing: .buffered,
      defer: false
    )
    sheet.title = "Photo library"
    sheet.contentViewController = NSHostingController(
      rootView: ChatPhotoLibrary { [weak self, weak sheet] selection in
        guard let self, let sheet, self.attachedSheet === sheet else { return }
        self.endSheet(sheet)
        switch selection {
        case .success(let data):
          result(data.map { FlutterStandardTypedData(bytes: $0) })
        case .failure:
          result(FlutterError(
            code: "photo_unavailable",
            message: "Could not open this photo.",
            details: nil
          ))
        }
      }
    )
    beginSheet(sheet)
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

private struct ChatPhotoLibrary: View {
  let finish: (Result<Data?, Error>) -> Void
  @State private var presented = false
  @State private var photo: PhotosPickerItem?

  var body: some View {
    VStack(spacing: 16) {
      if photo == nil {
        Button("Open Photo Library") { presented = true }
      } else {
        ProgressView()
      }
      Button("Cancel") { finish(.success(nil)) }
    }
    .frame(width: 320, height: 128)
    .photosPicker(
      isPresented: $presented,
      selection: $photo,
      matching: .images,
      preferredItemEncoding: .compatible
    )
    .task { presented = true }
    .onChange(of: presented) { wasPresented, isPresented in
      if wasPresented && !isPresented {
        Task { @MainActor in
          await Task.yield()
          if photo == nil && !presented { finish(.success(nil)) }
        }
      }
    }
    .onChange(of: photo) { _, selected in
      guard let selected else { return }
      Task { @MainActor in
        do {
          guard
            let data = try await selected.loadTransferable(type: Data.self),
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
              kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: 1440,
            ] as CFDictionary),
            let jpeg = NSBitmapImageRep(cgImage: thumbnail).representation(
              using: .jpeg, properties: [.compressionFactor: 0.88]
            )
          else { throw CocoaError(.fileReadCorruptFile) }
          finish(.success(jpeg))
        } catch {
          finish(.failure(error))
        }
      }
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
