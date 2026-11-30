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
        app.mainMenu = editMenu()
        app.delegate = appDelegate
        app.run()
    }
}

/// A menu-bar app has no Edit menu unless we build one. Without Paste,
/// Command-V never reaches the address field.
private func editMenu() -> NSMenu {
    let edit = NSMenu(title: "Edit")
    edit.addItem(menuItem("Cut", #selector(NSText.cut(_:)), "x"))
    edit.addItem(menuItem("Copy", #selector(NSText.copy(_:)), "c"))
    edit.addItem(menuItem("Paste", #selector(NSText.paste(_:)), "v"))
    edit.addItem(menuItem("Select All", #selector(NSText.selectAll(_:)), "a"))
    let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
    editItem.submenu = edit
    let main = NSMenu()
    main.addItem(editItem)
    return main
}

private func menuItem(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
    NSMenuItem(title: title, action: action, keyEquivalent: key)
}
