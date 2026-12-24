import Foundation

extension World {
    /// A pretend Mac in a folder of its own, with a pretend Steam that downloads the game in
    /// under a minute. Only the DXMT download is real. Used by the tests and by --demo.
    public static func demo(in home: URL, gameSeconds: Double = 25, options: String = "-windowed", archive: URL? = nil) throws -> World {
        let files = FileManager.default
        func write(_ text: String, _ path: String) throws {
            let url = home.appending(path: path)
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        func app(_ name: String, _ info: [String: Any]) throws -> URL {
            let url = home.appending(path: "Demo Apps/\(name).app")
            try files.createDirectory(at: url.appending(path: "Contents"), withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: url.appending(path: "Contents/Info.plist"))
            return url
        }
        let apps = [
            steamID: try app("Steam", ["LSEnvironment": ["DYLD_INSERT_LIBRARIES": "/x/notproton.dylib"]]),
            crossOverID: try app("CrossOver", ["CFBundleVersion": Pins.crossOverBuild]),
            notProtonID: try app("NotProton", ["CFBundleShortVersionString": "1.3.1"]),
        ]
        let steam = "Library/Application Support/Steam"
        try write("\"InstallConfigStore\"\n{\n\t\"Software\"\n\t{\n\t\t\"Valve\"\n\t\t{\n\t\t\t\"Steam\"\n\t\t\t{\n\t\t\t\t\"SomeSetting\"\t\t\"kept\"\n\t\t\t}\n\t\t}\n\t}\n}\n", "\(steam)/config/config.vdf")
        try write("\"UserLocalConfigStore\"\n{\n\t\"Software\"\n\t{\n\t\t\"Valve\"\n\t\t{\n\t\t\t\"Steam\"\n\t\t\t{\n\t\t\t\t\"apps\"\n\t\t\t\t{\n\t\t\t\t\t\"\(Pins.app)\"\n\t\t\t\t\t{\n\t\t\t\t\t\t\"LaunchOptions\"\t\t\"\(options)\"\n\t\t\t\t\t}\n\t\t\t\t}\n\t\t\t}\n\t\t}\n\t}\n}\n", "\(steam)/userdata/1/config/localconfig.vdf")
        try write("\(Pins.crossOverBuild)\n", "\(steam)/compatibilitytools.d/\(Pins.tool)/build")
        try write("np_variant_resolve() {\n}\n", "\(steam)/compatibilitytools.d/\(Pins.tool)/run")
        try files.createDirectory(at: home.appending(path: "Library/Application Support/notproton/runners/crossover-\(Pins.crossOverBuild)/CrossOver/lib/wine"), withIntermediateDirectories: true)

        let running = Flag(true)
        let manifest = "\(steam)/steamapps/appmanifest_\(Pins.app).acf"
        let log = "\(steam)/steamapps/compatdata/\(Pins.app)/notproton-run.log"
        let world = World(
            home: home, isDemo: true,
            findApp: { apps[$0].map { [$0] } ?? [] },
            steamRunning: { running.on },
            steamReady: { running.on },
            gameRunning: { false },
            askSteamToQuit: { DispatchQueue.global().asyncAfter(deadline: .now() + 1) { running.on = false } },
            startSteam: { running.on = true },
            open: { url in
                if url.absoluteString.hasPrefix("steam://install") {
                    _ = Task.detached {
                        let total = 163_233_968_192.0
                        let ticks = max(1, Int(gameSeconds * 4))
                        for tick in 0...ticks {
                            let share = Double(tick) / Double(ticks)
                            try write("\"AppState\"\n{\n\t\"StateFlags\"\t\t\"\(tick == ticks ? 4 : 1026)\"\n\t\"BytesToDownload\"\t\t\"\(Int(total))\"\n\t\"BytesDownloaded\"\t\t\"\(Int(total * share))\"\n}\n", manifest)
                            try await Task.sleep(for: .milliseconds(250))
                        }
                    }
                } else if url.absoluteString.hasPrefix("steam://rungameid") {
                    // As in a real launch, the install script runs first and without the launch options.
                    let old = (try? String(contentsOf: home.appending(path: log), encoding: .utf8)) ?? ""
                    let script = "=== notproton run \(Date.now) ===\nverb=run\nrunner: build \(Pins.crossOverBuild) (CrossOver 26.3) at /x\nsync: WINEMSYNC=1 from default\n=== helper exited status=0 ===\n"
                    let game = "=== notproton run \(Date.now) ===\nverb=waitforexitandrun\nrunner: build \(Pins.crossOverBuild) (CrossOver 26.3) at /x\nrunner: variant asked for dxmt-v081, using dxmt-v081\nsync: WINEMSYNC=1 from environment\n"
                    DispatchQueue.global().asyncAfter(deadline: .now() + 1) { try? write(old + script, log) }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 3) { try? write(old + script + game, log) }
                }
            },
            hasRosetta: { true }
        )
        if let archive { world.archiveSource = archive }
        return world
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Bool
    init(_ value: Bool) { self.value = value }
    var on: Bool {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}
