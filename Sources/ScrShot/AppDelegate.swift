import SwiftUI
import UserNotifications
import AppKit
import Combine

@_silgen_name("system")
func posix_system(_ command: UnsafePointer<CChar>) -> Int32

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var previewController: PreviewWindowController?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    func setupEventTap() {
        let eventMask = (1 << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                let flags = event.flags

                let delegate = Unmanaged<AppDelegate>.fromOpaque(refcon!).takeUnretainedValue()

                // p
                if keyCode == 35 {
                    let hasOpt = flags.contains(.maskAlternate)
                    let hasCmd = flags.contains(.maskCommand)
                    let hasCtrl = flags.contains(.maskControl)

                    // option + command + control + p
                    if hasOpt && hasCmd && hasCtrl {
                        delegate.takeScreenshot(type: "monitor")
                        return nil
                    }

                    // option + command + p
                    if hasOpt && hasCmd && !hasCtrl {
                        delegate.takeScreenshot(type: "window")
                        return nil
                    }

                    // option + p
                    if hasOpt && !hasCmd && !hasCtrl {
                        delegate.takeScreenshot(type: "region")
                        return nil
                    }
                }

                return Unmanaged.passRetained(event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            print("Accessibility Permissions Required for Event Tap")
            return
        }

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func setupNotifs() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        UNUserNotificationCenter.current().delegate = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupNotifs()
        setupEventTap()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let path = response.notification.request.content.userInfo["path"] as? String {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
        completionHandler()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, url.host == "take" else { return }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let type = components?.queryItems?.first(where: { $0.name == "type" })?.value ?? "region"

        let validTypes = ["region", "monitor", "window"]
        if !validTypes.contains(type) { return }

        takeScreenshot(type: type)
    }

    func takeScreenshot(type: String) {
        let frontApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? "Desktop"

        let fileManager = FileManager.default
        guard let picturesURL = fileManager.urls(for: .picturesDirectory, in: .userDomainMask).first else { return }
        let screenshotDir = picturesURL.appendingPathComponent("Screenshots")
        try? fileManager.createDirectory(at: screenshotDir, withIntermediateDirectories: true)

        let unixTs = Int(Date().timeIntervalSince1970)
        let fileName = "ss-\(unixTs)-\(frontApp).png"
        let filePath = screenshotDir.appendingPathComponent(fileName).path

        var flags = "-i"
        if type == "monitor" { flags = "-m" }
        if type == "window" { flags = "-iW" }

        DispatchQueue.global(qos: .userInitiated).async {
            let command = "/usr/sbin/screencapture \(flags) \"\(filePath)\""
            let result = posix_system(command)

            if result == 0 && fileManager.fileExists(atPath: filePath) {
                let url = URL(fileURLWithPath: filePath)
                self.copyToClipboard(url: url)

                DispatchQueue.main.async {
                    self.previewController?.close()
                    self.previewController = PreviewWindowController(imageURL: url, onClose: {
                        self.previewController = nil
                    })
                }
            }
        }
    }

    func copyToClipboard(url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        if let image = NSImage(contentsOf: url) {
            pasteboard.writeObjects([image])
            print("Image copied to clipboard")
        }
    }

    func sendNotification(title: String, body: String, path: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["path": path]
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

class PreviewWindowController: NSWindowController {
    private var hideTimer: Timer?

    convenience init(imageURL: URL, onClose: @escaping () -> Void) {
        let width: CGFloat = 250
        let height: CGFloat = 180
        let padding: CGFloat = 20

        let screen = NSScreen.main?.visibleFrame ?? .zero
        let x = screen.maxX - width - padding
        let y = screen.maxY - height - padding
        let rect = NSRect(x: x, y: y, width: width, height: height)

        let window = NSWindow(contentRect: rect, styleMask: [.borderless, .fullSizeContentView], backing: .buffered, defer: false)
        self.init(window: window)

        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.hasShadow = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let rootView = PreviewView(imageURL: imageURL) {
            self.close()
            onClose()
        }
        window.contentView = NSHostingView(rootView: rootView)
        window.makeKeyAndOrderFront(nil)

        hideTimer = Timer.scheduledTimer(withTimeInterval: 7.0, repeats: false) { _ in
            self.close()
            onClose()
        }
    }

    override func close() {
        hideTimer?.invalidate()
        super.close()
    }
}

struct PreviewView: View {
    let imageURL: URL
    let onDone: () -> Void
    @State private var isHovering = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            AsyncImage(url: imageURL) { image in
                image.resizable().aspectRatio(contentMode: .fit)
            } placeholder: {
                Color.black.opacity(0.1)
            }
            .cornerRadius(4)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.2), lineWidth: 1))
            .shadow(radius: 10)
            .onDrag {
                return NSItemProvider(contentsOf: imageURL) ?? NSItemProvider()
            }
            .onTapGesture {
                NSWorkspace.shared.open(imageURL)
                onDone()
            }

            if isHovering {
                Button(action: onDone) {
                    Image(systemName: "xmark.circle.fill")
                        .background(Circle().fill(Color.white))
                }
                .buttonStyle(.plain)
                .padding(4)
            }
        }
        .padding(2)
        .onHover { isHovering = $0 }
        .frame(width: 250)
    }
}
