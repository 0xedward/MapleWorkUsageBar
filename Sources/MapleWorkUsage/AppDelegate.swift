import AppKit
import MapleWorkUsageKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let model = UsageModel()

    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var timerTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp])
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.imageScaling = .scaleProportionallyDown
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        }
        statusItem = item

        model.onChange = { [weak self] in
            self?.updateStatusItem()
        }

        let hosting = NSHostingController(
            rootView: UsagePopoverView(
                model: model,
                onRefresh: { [weak self] in self?.model.refresh(force: true) },
                onQuit: { NSApp.terminate(nil) },
                onScheduleChange: { [weak self] in self?.rescheduleAutomaticRefresh() }
            )
        )
        hosting.sizingOptions = [.preferredContentSize]

        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentViewController = hosting

        updateStatusItem()
        model.refresh(force: true)
        rescheduleAutomaticRefresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        timerTask?.cancel()
        model.cancel()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem?.button?.highlight(false)
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
            return
        }

        updateStatusItem()
        button.highlight(true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if RefreshInterval.stored().pollDuration != nil {
            model.refreshIfStale()
        }
    }

    private func rescheduleAutomaticRefresh() {
        timerTask?.cancel()
        guard let poll = RefreshInterval.stored().pollDuration else {
            timerTask = nil
            return
        }
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: poll)
                } catch {
                    break
                }
                guard !Task.isCancelled, let self else { break }
                self.model.refresh(force: true)
            }
        }
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }

        let usedFraction: Double
        switch model.state {
        case .loaded(let snapshot):
            usedFraction = UsageFormatting.usedFraction(snapshot)
        case .loading, .failed:
            usedFraction = 0
        }

        button.image = UsageIcon.make(usedFraction: usedFraction)

        switch model.state {
        case .loading:
            button.title = "…"
            button.toolTip = "Maple Work usage: reading…"
            button.setAccessibilityLabel("Maple Work usage, loading")
            button.setAccessibilityValue("Loading")
        case .loaded(let snapshot):
            let now = Date()
            button.title = UsageFormatting.menuBarTitle(for: snapshot)
            let used = UsageFormatting.percent(snapshot.usedPercent)
            let left = UsageFormatting.percent(snapshot.remainingPercent)
            let localReset = (model.lastAttempt ?? now)
                .addingTimeInterval(snapshot.secondsUntilReset)
            let reset = UsageFormatting.countdown(to: localReset, now: now)
            button.toolTip = "Maple Work: \(used) used, \(left) left. Resets in \(reset)."
            button.setAccessibilityLabel("Maple Work usage")
            button.setAccessibilityValue("\(used) used, \(left) left, resets in \(reset)")
        case .failed(let error):
            button.title = "—"
            button.toolTip = "Maple Work usage: \(error.message)"
            button.setAccessibilityLabel("Maple Work usage unavailable")
            button.setAccessibilityValue(error.message)
        }
    }
}
