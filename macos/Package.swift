// swift-tools-version: 6.0
import Foundation
import PackageDescription

let githubOwner = "ggth1516-oss"
let localAppleKitPath = "../../../libs/apple-kit"
let localAppleKitManifest = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent(localAppleKitPath)
    .appendingPathComponent("Package.swift")
    .path

let appleKitDep: Package.Dependency = FileManager.default.fileExists(atPath: localAppleKitManifest)
    ? .package(path: localAppleKitPath)
    : .package(url: "https://github.com/\(githubOwner)/apple-kit.git", branch: "main")

let package = Package(
    name: "StageDock",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "StageDockCore", targets: ["StageDockCore"]),
        .library(name: "StageDockSystem", targets: ["StageDockSystem"]),
        .library(name: "StageDockModules", targets: ["StageDockModules"]),
        .library(name: "StageDockUI", targets: ["StageDockUI"]),
        .executable(name: "StageDockApp", targets: ["StageDockApp"]),
        .executable(name: "StageDockVerify", targets: ["StageDockVerify"])
    ],
    dependencies: [
        appleKitDep,
        .package(url: "https://github.com/phosphor-icons/swift.git", from: "2.0.0"),
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts.git", from: "2.0.0")
    ],
    targets: [
        .target(
            name: "StageDockCore",
            dependencies: [
                .product(name: "LocalIPCKit", package: "apple-kit")
            ]
        ),
        .target(
            name: "StageDockSystem",
            dependencies: [
                "StageDockCore",
                .product(name: "MacSystemKit", package: "apple-kit")
            ]
        ),
        .target(
            name: "StageDockModules",
            dependencies: [
                "StageDockCore",
                .product(name: "LocalIPCKit", package: "apple-kit")
            ]
        ),
        .target(
            name: "StageDockUI",
            dependencies: [
                "StageDockCore",
                "StageDockSystem",
                "StageDockModules",
                .product(name: "AppShellKit", package: "apple-kit"),
                .product(name: "FloatingPanelKit", package: "apple-kit"),
                .product(name: "DesignTokens", package: "apple-kit"),
                .product(name: "MacSystemKit", package: "apple-kit"),
                .product(name: "LocalIPCKit", package: "apple-kit"),
                .product(name: "PhosphorSwift", package: "swift"),
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
            ]
        ),
        .executableTarget(
            name: "StageDockApp",
            dependencies: [
                "StageDockCore",
                "StageDockSystem",
                "StageDockModules",
                "StageDockUI",
                .product(name: "AppShellKit", package: "apple-kit"),
                .product(name: "MacSystemKit", package: "apple-kit"),
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
            ]
        ),
        .executableTarget(
            name: "StageDockVerify",
            dependencies: [
                "StageDockCore",
                "StageDockSystem",
                "StageDockModules",
                "StageDockUI",
                .product(name: "LocalIPCKit", package: "apple-kit")
            ]
        ),
        .testTarget(
            name: "StageDockCoreTests",
            dependencies: [
                "StageDockCore",
                "StageDockModules",
                "StageDockSystem",
                "StageDockUI",
                .product(name: "LocalIPCKit", package: "apple-kit")
            ]
        )
    ]
)
