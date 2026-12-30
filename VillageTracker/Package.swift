// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VillageCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "VillageCore", targets: ["VillageCore"])],
    targets: [
        .target(name: "VillageCore", path: "Core", resources: [
            .copy("GameData"), .copy("UpgradeDurations.json"), .copy("UpgradeIcons.plist")
        ]),
        .testTarget(name: "VillageCoreTests", dependencies: ["VillageCore"], path: "Tests")
    ]
)
