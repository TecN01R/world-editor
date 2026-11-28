// swift-tools-version: 6.2
// Prints the companion's prompt for each conversation in a test set, made by the app's own
// code (WriterKit), for ../check_parity.py to compare with the suite's port of it.
import PackageDescription

let package = Package(
    name: "parity",
    dependencies: [.package(path: "../../Packages/WriterKit")],
    targets: [
        .executableTarget(name: "parity", dependencies: [
            .product(name: "Guardrails", package: "WriterKit"),
            .product(name: "WriterCore", package: "WriterKit"),
        ]),
    ],
    swiftLanguageModes: [.v6]
)
