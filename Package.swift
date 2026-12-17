// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Caffeina",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "Caffeina",
            path: "Sources/Caffeina",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
            ]
        )
    ]
)
