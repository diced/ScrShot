// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScrShot",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ScrShot", targets: ["ScrShot"])
    ],
    targets: [
        .executableTarget(
            name: "ScrShot",
            path: "Sources/ScrShot"
        )
    ]
)
