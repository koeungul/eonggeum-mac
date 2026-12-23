// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EonggeumMac",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Eonggeum", resources: [.copy("Media")])]
)
