// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MapleWorkUsage",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "MapleWorkUsageKit", targets: ["MapleWorkUsageKit"]),
        .executable(name: "MapleWorkUsage", targets: ["MapleWorkUsage"]),
    ],
    targets: [
        .target(name: "MapleWorkUsageKit"),
        .executableTarget(
            name: "MapleWorkUsage",
            dependencies: ["MapleWorkUsageKit"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "MapleWorkUsageKitTests",
            dependencies: ["MapleWorkUsageKit"]
        ),
    ]
)
