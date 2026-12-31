// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AwaitDog",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "AwaitDog", targets: ["AwaitDog"]),
        // APFS 大小写不敏感：AwaitDog 与 awaitdog 不能共存于同一目录，
        // 故 CLI 构建产物名为 AwaitDogCLI，安装脚本再改名安装为 awaitdog 命令。
        .executable(name: "AwaitDogCLI", targets: ["AwaitDogCLI"]),
    ],
    targets: [
        .target(name: "AwaitDogCore"),
        .executableTarget(
            name: "AwaitDog",
            dependencies: ["AwaitDogCore"]
        ),
        .executableTarget(
            name: "AwaitDogCLI",
            dependencies: ["AwaitDogCore"],
            path: "Sources/AwaitDogCLI"
        ),
        // 本机只有 CLT、无 XCTest/Swift Testing 测试发现支持，
        // 故用自包含断言运行器代替 XCTest（`swift run AwaitDogCoreTests`，失败返回非 0 退出码）。
        .executableTarget(
            name: "AwaitDogCoreTests",
            dependencies: ["AwaitDogCore"],
            path: "Tests/AwaitDogTests"
        ),
    ]
)
