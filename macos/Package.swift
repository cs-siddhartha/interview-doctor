// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "InterviewDoctor",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "InterviewDoctor", targets: ["InterviewDoctor"])],
    targets: [
        .executableTarget(name: "InterviewDoctor"),
        .testTarget(name: "InterviewDoctorTests", dependencies: ["InterviewDoctor"]),
    ]
)
