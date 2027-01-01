#if DEBUG
import Observation
import SwiftUI

/// Layout probes are active only in snapshot mode. Normal launch skips the
/// geometry modifiers entirely, so the app carries no runtime layout overhead.
@Observable
final class GridProbes {
    static let shared = GridProbes()

    static var enabled: Bool {
        CommandLine.arguments.contains("--snapshot")
            || ProcessInfo.processInfo.environment["APP_GRID"] == "1"
    }

    enum Kind: String, Codable { case area, probe }

    struct Probe: Codable {
        var kind: Kind
        var name: String
        var area: String
        var edge: String?
        var inset: Double
        var x: Double
        var y: Double
        var width: Double
        var height: Double
    }

    private(set) var probes: [String: Probe] = [:]

    func update(_ probe: Probe) {
        probes["\(probe.kind.rawValue):\(probe.name)"] = probe
    }

    func remove(kind: Kind, name: String) {
        probes.removeValue(forKey: "\(kind.rawValue):\(name)")
    }

    func reset() {
        probes.removeAll()
    }

    func write(to path: String, window: CGSize) {
        struct File: Codable {
            var window: [String: Double]
            var probes: [Probe]
        }
        let file = File(
            window: ["width": window.width, "height": window.height],
            probes: probes.values.sorted { ($0.area, $0.y, $0.x) < ($1.area, $1.y, $1.x) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(file).write(to: URL(fileURLWithPath: path))
    }
}

extension View {
    func gridArea(_ name: String, inset: CGFloat = Space.xl) -> some View {
        modifier(GridProbeModifier(kind: .area, name: name, area: name, edge: nil, inset: inset))
    }

    func gridProbe(_ name: String, area: String, edge: String? = "lead") -> some View {
        modifier(GridProbeModifier(kind: .probe, name: name, area: area, edge: edge, inset: 0))
    }
}

private struct GridProbeModifier: ViewModifier {
    let kind: GridProbes.Kind
    let name: String
    let area: String
    let edge: String?
    let inset: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if GridProbes.enabled {
            content
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    GridProbes.shared.update(
                        .init(
                            kind: kind,
                            name: name,
                            area: area,
                            edge: edge,
                            inset: inset,
                            x: frame.minX,
                            y: frame.minY,
                            width: frame.width,
                            height: frame.height
                        )
                    )
                }
                .onDisappear {
                    GridProbes.shared.remove(kind: kind, name: name)
                }
        } else {
            content
        }
    }
}
#else
import SwiftUI

// Release builds compile snapshot probes away completely. The popover keeps
// the same source call sites; these no-op modifiers add no runtime work.
extension View {
    @ViewBuilder
    func gridArea(_ name: String, inset: CGFloat = Space.xl) -> some View {
        self
    }

    @ViewBuilder
    func gridProbe(_ name: String, area: String, edge: String? = "lead") -> some View {
        self
    }
}
#endif
