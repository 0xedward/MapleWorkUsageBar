import AppKit
import Foundation
import MapleWorkUsageKit

@main
struct MapleWorkUsageMain {
    @MainActor
    static func main() async {
        #if DEBUG
        let arguments = CommandLine.arguments
        if arguments.contains("--selftest") {
            let code = await SelfTest.run()
            exit(code)
        }

        if let index = arguments.firstIndex(of: "--snapshot") {
            guard arguments.indices.contains(index + 1) else {
                fputs("usage: MapleWorkUsage --snapshot <output-directory>\n", stderr)
                exit(64)
            }
            let code = await Snapshot.run(directory: arguments[index + 1])
            exit(code)
        }
        #endif

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
