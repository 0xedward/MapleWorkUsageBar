#if DEBUG
import AppKit
import Foundation
import MapleWorkUsageKit
import SwiftUI

/// Deterministic snapshots for visual review. Uses sample data and never
/// invokes Maple Agent or reads the user's account.
enum Snapshot {
    @MainActor
    static func run(directory: String) async -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let fileManager = FileManager.default
        let outputDirectory = URL(fileURLWithPath: directory, isDirectory: true)
        do {
            try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        } catch {
            fputs("SNAPSHOT cannot create output directory\n", stderr)
            return 1
        }

        let fixedNow = (try? Date("2027-01-01T09:39:44Z", strategy: .iso8601))
            ?? Date(timeIntervalSince1970: 1_798_796_384)
        let samples: [(name: String, state: UsageState)] = [
            ("loaded", .loaded(.sample(now: fixedNow))),
            ("error", .failed(.commandFailed(exitCode: 1))),
            ("loading", .loading),
        ]
        let modes: [(name: String, appearance: NSAppearance.Name)] = [
            ("light", .aqua),
            ("dark", .darkAqua),
        ]

        var failures = 0
        for mode in modes {
            let appearance = NSAppearance(named: mode.appearance)
            NSApp.appearance = appearance

            for sample in samples {
                let path = outputDirectory.appendingPathComponent("\(sample.name)-\(mode.name).png").path
                let layoutPath = outputDirectory
                    .appendingPathComponent("\(sample.name)-\(mode.name)-layout.json").path
                let ok = render(
                    state: sample.state,
                    fixedNow: fixedNow,
                    appearance: appearance,
                    pngPath: path,
                    layoutPath: layoutPath
                )
                if ok {
                    print("SNAPSHOT \(path)")
                } else {
                    fputs("SNAPSHOT failed \(path)\n", stderr)
                    failures += 1
                }
                await Task.yield()
            }
        }

        print("SNAPSHOT done \(outputDirectory.path)")
        return failures == 0 ? 0 : 1
    }

    @MainActor
    private static func render(
        state: UsageState,
        fixedNow: Date,
        appearance: NSAppearance?,
        pngPath: String,
        layoutPath: String
    ) -> Bool {
        GridProbes.shared.reset()

        let model = UsageModel(previewState: state, fixedNow: fixedNow)
        let hosting = NSHostingView(
            rootView: UsagePopoverView(
                model: model,
                onRefresh: {},
                onQuit: {},
                onScheduleChange: {}
            )
        )
        hosting.sizingOptions = [.intrinsicContentSize]

        let window = NSWindow(
            contentRect: NSRect(x: 80, y: 80, width: Space.popoverWidth, height: 360),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: 80, y: 80))
        window.orderFrontRegardless()

        // Let SwiftUI lay out, resolve dynamic colors, and publish geometry.
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        hosting.layoutSubtreeIfNeeded()

        let fitted = hosting.fittingSize
        let height = max(1, ceil(fitted.height))
        window.setContentSize(NSSize(width: Space.popoverWidth, height: height))
        hosting.frame = NSRect(x: 0, y: 0, width: Space.popoverWidth, height: height)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        hosting.layoutSubtreeIfNeeded()

        let size = window.contentView?.bounds.size ?? NSSize(width: Space.popoverWidth, height: height)
        GridProbes.shared.write(to: layoutPath, window: size)

        var captured = false
        if let view = window.contentView,
           let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        {
            view.cacheDisplay(in: view.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                captured = (try? data.write(to: URL(fileURLWithPath: pngPath))) != nil
            }
        }

        window.orderOut(nil)
        window.contentView = nil
        window.close()
        return captured
    }
}
#endif
