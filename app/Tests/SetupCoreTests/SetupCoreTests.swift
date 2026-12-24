import Foundation
import Testing
@testable import SetupCore

private let archiveURL = ProcessInfo.processInfo.environment["DXMT_URL"].flatMap(URL.init)

private let sample = """
"Root"
{
\t"Steam"
\t{
\t\t"Pad"\t\t"one,
two \\"quoted\\" C:\\\\x"
\t\t"apps"
\t\t{
\t\t\t"1"
\t\t\t{
\t\t\t\t"LaunchOptions"\t\t"-a"
\t\t\t}
\t\t}
\t}
}

"""

@Test func editsOnlyTheValue() throws {
    var vdf = try VDF(Data(sample.utf8))
    #expect(vdf.value(["root", "steam", "Pad"]) == "one,\ntwo \"quoted\" C:\\x")
    try vdf.set(["Root", "Steam", "apps", "1", "LaunchOptions"], to: "A=\"b c\" %command%")
    #expect(String(decoding: vdf.data, as: UTF8.self) == sample.replacingOccurrences(of: "\"-a\"", with: "\"A=\\\"b c\\\" %command%\""))
    #expect(vdf.value(["Root", "Steam", "apps", "1", "LaunchOptions"]) == "A=\"b c\" %command%")
}

@Test func addsMissingBlocks() throws {
    var vdf = try VDF(Data(sample.utf8))
    try vdf.set(["Root", "Steam", "CompatToolMapping", "2", "name"], to: "tool")
    try vdf.set(["Root", "Steam", "CompatToolMapping", "2", "config"], to: "")
    #expect(vdf.value(["Root", "Steam", "CompatToolMapping", "2", "name"]) == "tool")
    let added = "\t\t\"CompatToolMapping\"\n\t\t{\n\t\t\t\"2\"\n\t\t\t{\n\t\t\t\t\"name\"\t\t\"tool\"\n\t\t\t\t\"config\"\t\t\"\"\n\t\t\t}\n\t\t}\n"
    #expect(String(decoding: vdf.data, as: UTF8.self).replacingOccurrences(of: added, with: "") == sample)
}

@Test func refusesBrokenFiles() {
    for text in ["\"a\" {", "\"a\"", "}", "\"a\" { \"b\" \"c }", "a b"] {
        #expect(throws: VDF.Broken.self) { try VDF(Data(text.utf8)) }
    }
}

@Test func launchOptionsKeepWhatThePlayerHad() {
    let base = "NOTPROTON_RUNNER_VARIANT=dxmt-v081 CX_GRAPHICS_BACKEND=dxmt WINEMSYNC=1"
    #expect(LaunchOptions.merged(into: "") == "\(base) %command%")
    #expect(LaunchOptions.merged(into: "-windowed") == "\(base) %command% -windowed")
    #expect(LaunchOptions.merged(into: "CX_GRAPHICS_BACKEND=d3dmetal NOTPROTON_RETINA=1 %command% -x") == "\(base) NOTPROTON_RETINA=1 %command% -x")
    #expect(!LaunchOptions.isReady("%command% \(base)"))
    let mine = "A=1 WINEMSYNC=1 CX_GRAPHICS_BACKEND=dxmt NOTPROTON_RUNNER_VARIANT=dxmt-v081 %command%"
    #expect(LaunchOptions.merged(into: mine) == mine)
}

@Test func readsWhichRunnerAGameUsed() {
    let script = "=== notproton run 1 ===\nverb=run\nrunner: build 1 (x) at y\na\nb\nc\nd\n=== helper exited status=0 ===\n"
    let game = "=== notproton run 2 ===\nverb=waitforexitandrun\nargs:\nrunner: build 1 (x) at y\n"
    let used = "runner: variant asked for dxmt-v081, using dxmt-v081\n"
    #expect(Setup.readLaunch("starting\n") == nil)
    // The install script never gets the launch options, which says nothing about the game.
    #expect(Setup.readLaunch(script) == nil)
    #expect(Setup.readLaunch(script + game) == nil)
    #expect(Setup.readLaunch(script + game + "runner: variant asked for dx") == nil)
    #expect(Setup.readLaunch(script + game + used) == .right)
    #expect(Setup.readLaunch(script + game + used + "more\n" + script) == .right)
    #expect(Setup.readLaunch(script + game + "sync: from default\n") == .withoutOptions)
    let refused = "=== runner variant dxmt-v081 not installed, using the base runner ===\n"
    #expect(Setup.readLaunch(script + "=== variants: dxmt-v081 is left out ===\n" + game + refused) == .withoutVariant("dxmt-v081 is left out"))
    #expect(Setup.readLaunch(script + game + refused) == .withoutVariant(""))
}

@Test func knowsWhenSteamIsSignedIn() {
    let on = "[2026-12-24 14:08:55] [Logged On, 4, 15] [U:1:1] processing complete\n"
    let off = "[2026-12-24 17:27:59] [Logged Off, 0, 0] [U:1:1] Log session ended\n"
    #expect(World.isSignedIn(on))
    #expect(!World.isSignedIn(on + off))
    #expect(!World.isSignedIn(on + off + "[2026-12-24 17:30:00] [Logging On, 4, 1] [U:1:1] x\n"))
    #expect(World.isSignedIn(off + on + "a line without a state\n"))
    #expect(!World.isSignedIn(""))
}

@Test func usesTheAccountThatSignedInLast() throws {
    let home = FileManager.default.temporaryDirectory.appending(path: "pso2setup-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let world = try World.demo(in: home)
    func write(_ text: String, _ path: String) throws {
        let url = world.steam.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    func users(_ recent: String) -> String {
        "\"users\"\n{\n\t\"76561197960265829\"\n\t{\n\t\t\"timestamp\"\t\t\"200\"\n\t}\n\t\"76561197960265830\"\n\t{\n\(recent)\t\t\"timestamp\"\t\t\"100\"\n\t}\n}\n"
    }
    try write("\"UserLocalConfigStore\"\n{\n}\n", "userdata/101/config/localconfig.vdf")
    try write(users(""), "config/loginusers.vdf")
    try write("\"UserLocalConfigStore\"\n{\n}\n", "userdata/102/config/localconfig.vdf")  // the newest file
    #expect(world.accountConfig?.path().contains("userdata/101/") == true)
    try write(users("\t\t\"MostRecent\"\t\t\"1\"\n"), "config/loginusers.vdf")
    #expect(world.accountConfig?.path().contains("userdata/102/") == true)
}

/// Downloads the real DXMT release, or a copy of it from DXMT_URL.
@MainActor @Test(.timeLimit(.minutes(3))) func setsEverythingUp() async throws {
    let home = FileManager.default.temporaryDirectory.appending(path: "pso2setup-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let world = try World.demo(in: home, gameSeconds: 1, archive: archiveURL)
    let configBefore = try String(contentsOf: world.steamConfig, encoding: .utf8)
    let setup = Setup(world: world, pause: .milliseconds(100))
    await setup.lookAround()
    #expect(setup.doneCount == 4)

    var clicked: [String] = []
    setup.start()
    while setup.isRunning {
        if let index = setup.current, case .waiting(let action?) = setup.rows[index].state, !clicked.contains(action.title) {
            clicked.append(action.title)
            if action.kind == .approve { #expect(try String(contentsOf: world.steamConfig, encoding: .utf8) == configBefore) }
            setup.perform(action)
        }
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(setup.isFinished, "\(setup.rows.map { "\($0.id): \($0.message)" })")
    #expect(clicked.prefix(2) == ["Close Steam and continue", "Install in Steam"])
    #expect(world.steamRunning())
    let options = try VDF(Data(contentsOf: world.accountConfig!)).value(Step.options)
    #expect(options == "NOTPROTON_RUNNER_VARIANT=dxmt-v081 CX_GRAPHICS_BACKEND=dxmt WINEMSYNC=1 %command% -windowed")
    #expect(try String(contentsOf: world.steamConfig, encoding: .utf8).contains("\"kept\""))
    let backup = try #require(try FileManager.default.contentsOfDirectory(at: world.backups, includingPropertiesForKeys: nil).first)
    #expect(try String(contentsOf: backup.appending(path: "config.vdf"), encoding: .utf8) == configBefore)

    // A damaged file is noticed and repaired, and the old folder is kept.
    try Data("x".utf8).write(to: world.dxmt.appending(path: "x86_64-windows/d3d11.dll"))
    let again = Setup(world: world, pause: .milliseconds(100))
    await again.lookAround()
    #expect(again.rows.first { $0.id == "install" }?.state != .done)
    again.start()
    while again.isRunning { try await Task.sleep(for: .milliseconds(20)) }
    #expect(again.isFinished)

    /// Plays, clicks what the app asks for, and returns the settings Steam had when the game was started.
    let open = world.open
    var asked: [String] = [], atLaunch: [String] = []
    world.open = { url in
        if url.absoluteString.hasPrefix("steam://rungameid") {
            atLaunch.append((try? VDF(Data(contentsOf: world.accountConfig!)).value(Step.options)) ?? "none")
            #expect(Step.filesAreInstalled(world) && Step.variantIsWritten(world) && world.steamRunning())
        }
        open(url)
    }
    func play() async throws {
        asked = []
        atLaunch = []
        again.play()
        while again.isRunning || again.launch == .starting {
            if again.isRunning, let index = again.current, case .waiting(let action?) = again.rows[index].state {
                asked.append(action.title)
                again.perform(action)
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
    let right = "NOTPROTON_RUNNER_VARIANT=dxmt-v081 CX_GRAPHICS_BACKEND=dxmt WINEMSYNC=1 %command% -windowed"

    // Nothing to repair: it doesn't touch Steam and starts the game.
    try await play()
    #expect(again.launch == .right && asked.isEmpty && atLaunch == [right])

    // The launch options, the DXMT files and the variant went missing after the setup.
    var local = try VDF(Data(contentsOf: world.accountConfig!))
    try local.set(Step.options, to: "-windowed")
    try local.data.write(to: world.accountConfig!)
    try FileManager.default.removeItem(at: world.dxmt)
    try FileManager.default.removeItem(at: world.variant)
    try await play()
    #expect(again.launch == .right && again.isFinished)
    #expect(Set(asked) == ["Close Steam and continue"] && atLaunch == [right])

    // Steam ignores the options although its files are right, so the next Play restarts it.
    let working = world.open
    world.open = { url in
        guard url.absoluteString.hasPrefix("steam://rungameid") else { return working(url) }
        let old = (try? String(contentsOf: world.launchLog!, encoding: .utf8)) ?? ""
        try? Data((old + "=== notproton run 3 ===\nverb=waitforexitandrun\nrunner: build 1 (x) at y\nsync: x\n").utf8).write(to: world.launchLog!)
    }
    try await play()
    #expect(again.launch == .withoutOptions && asked.isEmpty)
    world.open = working
    try await play()
    #expect(again.launch == .right && Set(asked) == ["Close Steam and continue"] && atLaunch == [right])
    try await play()
    #expect(again.launch == .right && asked.isEmpty)
}

@MainActor @Test func stopsOnADownloadThatIsNotTheRelease() async throws {
    let home = FileManager.default.temporaryDirectory.appending(path: "pso2setup-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let world = try World.demo(in: home)
    let archive = Step.archive(world)
    try FileManager.default.createDirectory(at: archive.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("not dxmt".utf8).write(to: archive)
    guard case .ready = await Step.download.check(world, Report(note: { _ in }, now: { _, _ in })) else {
        Issue.record("a wrong archive was accepted")
        return
    }
}

/// Reads this Mac's own Steam files, edits them in memory and compares. Writes nothing.
@Test(.enabled(if: ProcessInfo.processInfo.environment["REAL_STEAM"] == "1"))
func handlesRealSteamFiles() throws {
    let world = World.real()
    for (file, path) in [(world.steamConfig, Step.mapping + ["name"]), (try #require(world.accountConfig), Step.options)] {
        let original = try Data(contentsOf: file)
        var vdf = try VDF(original)
        let value = try #require(vdf.value(path))
        try vdf.set(path, to: "something else")
        #expect(vdf.data != original)
        try vdf.set(path, to: value)
        #expect(vdf.data == original)
        var other = try VDF(original)
        try other.set(path.map { $0 == Pins.app ? "999999999" : $0 }, to: "x")
        #expect(other.value(path) == value)
        #expect(other.data.count > original.count)
    }
    #expect(world.game?.isInstalled == true)
    // The log of a real session: the last launch used DXMT 0.81 and an install script ran before it.
    if let log = world.launchLog.flatMap({ try? String(contentsOf: $0, encoding: .utf8) }), log.contains("using dxmt-v081") {
        #expect(Setup.readLaunch(log) == .right)
        let game = try #require(log.range(of: "verb=waitforexitandrun", options: .backwards))
        #expect(Setup.readLaunch(String(log[..<game.lowerBound])) != .right)
    }
}

@MainActor @Test func explainsAFailedDownload() async throws {
    let home = FileManager.default.temporaryDirectory.appending(path: "pso2setup-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let setup = Setup(world: try World.demo(in: home, archive: URL(string: "http://127.0.0.1:9/none")!))
    setup.start()
    while setup.isRunning { try await Task.sleep(for: .milliseconds(20)) }
    #expect(setup.rows[4].state == .failed)
    #expect(setup.rows[4].message.hasPrefix("GitHub couldn't be reached."))
    #expect(setup.rows[5].state == .pending)
}

@Test func explainsADriveItMayNotRead() async throws {
    let home = FileManager.default.temporaryDirectory.appending(path: "pso2setup-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let world = try World.demo(in: home)
    let library = home.appending(path: "Drive"), apps = library.appending(path: "steamapps")
    try FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
    let list = world.steam.appending(path: "steamapps/libraryfolders.vdf")
    try FileManager.default.createDirectory(at: list.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"\(library.path(percentEncoded: false))\"\n\t}\n}\n".utf8).write(to: list)
    #expect(world.blockedLibraries.isEmpty)

    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: apps.path(percentEncoded: false))
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: apps.path(percentEncoded: false)) }
    #expect(world.blockedLibraries.count == 1)
    guard case .waiting(let text, _, _) = await Step.game.check(world, Report(note: { _ in }, now: { _, _ in })) else {
        Issue.record("a blocked drive went unnoticed")
        return
    }
    #expect(text.hasPrefix("macOS doesn't let this app look in"))
}

@Test func guidesThroughNotProton() async throws {
    let home = FileManager.default.temporaryDirectory.appending(path: "pso2setup-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let world = try World.demo(in: home)
    let files = FileManager.default
    func waiting() async -> (String, String?)? {
        let check = await Step.notProton.check(world, Report(note: { _ in }, now: { _, _ in }))
        guard case .waiting(let text, let action, _) = check else { return nil }
        return (text, action?.title)
    }
    #expect(await waiting() == nil)

    // NotProton is set up, but Steam hasn't started since.
    let script = try Data(contentsOf: world.tool.appending(path: "run"))
    try files.removeItem(at: world.tool)
    let open = try #require(await waiting())
    #expect(open.0.hasPrefix("Waiting for Steam") && open.1 == nil)
    world.askSteamToQuit()
    while world.steamRunning() { try await Task.sleep(for: .milliseconds(50)) }
    let closed = try #require(await waiting())
    #expect(closed.0.contains("Now start Steam") && closed.1 == "Start Steam")

    // Steam starts and adds the tool.
    try files.createDirectory(at: world.tool, withIntermediateDirectories: true)
    try Data("\(Pins.crossOverBuild)\n".utf8).write(to: world.tool.appending(path: "build"))
    try Data("old".utf8).write(to: world.tool.appending(path: "run"))
    #expect(try #require(await waiting()).0.contains("too old"))
    try script.write(to: world.tool.appending(path: "run"))
    #expect(await waiting() == nil)

    try files.removeItem(at: world.runner)
    let unset = try #require(await waiting())
    #expect(unset.0.contains("then start Steam") && unset.1 == "Open NotProton")
    let find = world.findApp
    world.findApp = { $0 == World.notProtonID ? [] : find($0) }
    #expect(try #require(await waiting()).1 == "Get NotProton")
}
