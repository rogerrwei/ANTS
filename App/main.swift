import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = StatusItemController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }
}

private let appDelegate = AppDelegate()

@main
enum ANTSMain {
    static func main() {
        let app = NSApplication.shared
        if let identifier = Bundle.main.bundleIdentifier {
            let alreadyRunning = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .contains { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if alreadyRunning {
                exit(0)
            }
        }
        app.setActivationPolicy(.accessory)
        app.delegate = appDelegate
        app.run()
    }
}
