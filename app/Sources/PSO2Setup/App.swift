import SetupCore
import SwiftUI

@main
struct PSO2SetupApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var setup = Setup(world: Self.world)

    /// --demo runs the whole setup on a pretend Mac in a temporary folder.
    private static let world: World = {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--demo") else { return .real() }
        let folder = FileManager.default.temporaryDirectory.appending(path: "pso2-setup-demo-\(UUID().uuidString)")
        let archive = arguments.dropFirst(index + 1).first.flatMap(URL.init)
        guard let demo = try? World.demo(in: folder, archive: archive) else { fatalError("The demo folder could not be created.") }
        return demo
    }()

    var body: some Scene {
        Window("PSO2 New Genesis Setup", id: "main") {
            SetupView(setup: setup)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .help) {
                Button("Show Settings Backups") {
                    let folder = setup.world.backups
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(folder)
                }
            }
        }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}
