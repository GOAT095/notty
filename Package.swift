// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Notty",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Notty", targets: ["Notty"])
    ],
    targets: [
        .executableTarget(
            name: "Notty",
            path: "Sources/Notty",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Vision"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("QuickLookUI"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("IOKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        )
    ]
)
