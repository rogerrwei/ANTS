import AppKit
import ObjectiveC
import SwiftUI

final class StatusItemController: NSObject, NSPopoverDelegate {
    private let model = AppModel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var timer: Timer?

    override init() {
        super.init()
        let host = NSHostingController(rootView: PopoverView(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.model.tick()
            self?.updateIcon()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        updateIcon()
    }

    func shutdown() {
        timer?.invalidate()
        model.shutdown()
    }

    func popoverDidClose(_ notification: Notification) {
        model.commitDrafts()
        model.tick()
        updateIcon()
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
            return
        }
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        // A menu-bar popover does not become the key window on its own, so the
        // address field can look focused while keystrokes still go to the front app.
        makePopoverKey()
    }

    func popoverDidShow(_ notification: Notification) {
        makePopoverKey()
    }

    private func makePopoverKey() {
        guard let window = popover.contentViewController?.view.window else { return }
        PopoverKeyWindow.allow(window)
        window.makeKey()
    }

    private func updateIcon() {
        let symbol = model.isMining ? "ant.fill" : "ant"
        guard let button = statusItem.button else { return }
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "ANTS") {
            let configured = image.withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            )
            let shown = configured ?? image
            shown.isTemplate = true
            button.image = shown
            button.title = ""
        } else {
            button.image = nil
            button.title = "A"
        }
        button.toolTip = model.statusLine
        button.setAccessibilityLabel("ANTS. \(model.statusLine)")
    }
}

/// The status-item popover window refuses to become key. Give that one window
/// a subclass whose `canBecomeKey` is true, without changing any other window.
private enum PopoverKeyWindow {
    private static let className = "ANTSKeyPopoverWindow"

    static func allow(_ window: NSWindow) {
        if String(cString: class_getName(object_getClass(window)!)) == className {
            return
        }
        let subclass: AnyClass
        if let existing = NSClassFromString(className) {
            subclass = existing
        } else {
            let current = object_getClass(window)!
            guard let created = objc_allocateClassPair(current, className, 0) else { return }
            let selector = #selector(getter: NSWindow.canBecomeKey)
            let block: @convention(block) (AnyObject) -> Bool = { _ in true }
            let implementation = imp_implementationWithBlock(block)
            let encoding = method_getTypeEncoding(class_getInstanceMethod(NSWindow.self, selector)!)
            class_addMethod(created, selector, implementation, encoding)
            objc_registerClassPair(created)
            subclass = created
        }
        object_setClass(window, subclass)
    }
}
