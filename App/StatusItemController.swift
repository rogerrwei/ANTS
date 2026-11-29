import AppKit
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
