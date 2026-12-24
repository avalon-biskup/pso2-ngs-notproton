import Foundation

public struct Action: Sendable, Equatable {
    public enum Kind: Sendable, Equatable { case open(URL), startSteam, approve }
    public var title: String
    public var kind: Kind
}

public enum Check {
    case done(String)
    case ready                                   // the app can do this step now
    case waiting(String, Action?, Double?)       // something outside the app has to happen
    case impossible(String)
}

public struct Report: Sendable {
    var note: @Sendable (String) -> Void          // a finished piece of work
    var now: @Sendable (String, Double?) -> Void  // what is happening, and how far along
}

public struct Step: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var about: String
    public var symbol: String
    var check: @Sendable (World, Report) async -> Check
    var run: @Sendable (World, Report) async throws -> Void = { _, _ in }
}

extension Step {
    public static let all: [Step] = [mac, steam, crossOver, notProton, download, install, configure, game]

    static let mac = Step(
        id: "mac", title: "Check your Mac",
        about: "The game runs on Apple silicon Macs with macOS 15 or later. CrossOver 26.3 also needs Rosetta, which lets Intel software run on them.",
        symbol: "laptopcomputer",
        check: { world, report in
            var arm: Int32 = 0
            var length = MemoryLayout<Int32>.size
            sysctlbyname("hw.optional.arm64", &arm, &length, nil, 0)
            guard arm == 1 else { return .impossible("This Mac has an Intel processor. The setup was only made for Apple silicon.") }
            guard world.hasRosetta() else {
                return .waiting("Rosetta isn't installed. Open CrossOver once and accept when macOS offers to install it.", nil, nil)
            }
            let version = ProcessInfo.processInfo.operatingSystemVersion
            report.note("Apple silicon and Rosetta are ready")
            if world.game?.isInstalled != true,
               !world.libraries.contains(where: { ($0.freeBytes ?? 0) >= Pins.gameBytes }) {
                report.note("Heads-up: the game needs about \(size(Pins.gameBytes)), and none of your Steam drives has that much free")
            }
            return .done("macOS \(version.majorVersion).\(version.minorVersion) on Apple silicon")
        })

    static let steam = Step(
        id: "steam", title: "Find Steam",
        about: "You need Steam for Mac, opened and signed in at least once so it has created its settings.",
        symbol: "gamecontroller",
        check: { world, report in
            guard !world.findApp(World.steamID).isEmpty else {
                return .waiting("Steam isn't installed. Get it from Valve and sign in, then this step continues by itself.",
                                Action(title: "Get Steam", kind: .open(URL(string: "https://store.steampowered.com/about/")!)), nil)
            }
            guard world.steamConfig.exists, world.accountConfig != nil else {
                return .waiting("Open Steam and sign in once.", Action(title: "Open Steam", kind: .startSteam), nil)
            }
            let count = world.libraries.count
            report.note("Found your account and \(count) Steam \(count == 1 ? "library" : "libraries")")
            return .done("Steam is installed and signed in")
        })

    static let crossOver = Step(
        id: "crossover", title: "Find CrossOver 26.3",
        about: "CrossOver runs Windows software on a Mac. It's a paid app with a free trial. Only version 26.3 has been tested with this game.",
        symbol: "arrow.left.arrow.right",
        check: { world, report in
            let versions = world.findApp(World.crossOverID).compactMap { app -> (URL, String)? in
                let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
                return (info?["CFBundleVersion"] as? String).map { (app, $0) }
            }
            if let match = versions.first(where: { $0.1 == Pins.crossOverBuild }) {
                report.note("Found it at \(match.0.short)")
                return .done("CrossOver 26.3 is installed")
            }
            if world.runner.exists {
                report.note("NotProton already has its own copy of 26.3")
                return .done("CrossOver 26.3 is available through NotProton")
            }
            let other = versions.first.map { "You have CrossOver build \($0.1), and this setup needs \(Pins.crossOverBuild). " } ?? "CrossOver isn't installed. "
            return .waiting(other + "Install version 26.3 from CodeWeavers, then this step continues by itself.",
                            Action(title: "Get CrossOver", kind: .open(URL(string: "https://www.codeweavers.com/crossover")!)), nil)
        })

    static let notProton = Step(
        id: "notproton", title: "Find NotProton",
        about: "NotProton adds Steam Play to Steam for Mac, so Windows games install and run from your library like on a Steam Deck. Once you've set it up, start Steam: that's when CrossOver 26.3 is added to it.",
        symbol: "puzzlepiece.extension",
        check: { world, report in
            guard let app = world.findApp(World.notProtonID).first else {
                return .waiting("NotProton isn't installed. Download it and move it to Applications.",
                                Action(title: "Get NotProton", kind: .open(URL(string: "https://github.com/NotProtonNot/NotProton/releases/latest")!)), nil)
            }
            let openIt = Action(title: "Open NotProton", kind: .open(app))
            let build = (try? String(contentsOf: world.tool.appending(path: "build"), encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard world.findApp(World.steamID).contains(where: World.carriesNotProton), world.runner.exists else {
                return .waiting("NotProton hasn't set up Steam with CrossOver 26.3 yet. Open it and follow its install steps, then start Steam.", openIt, nil)
            }
            // NotProton's part inside Steam writes the tool each time Steam starts, never before.
            guard build == Pins.crossOverBuild else {
                if world.steamRunning() {
                    return .waiting("Waiting for Steam to add CrossOver 26.3. If nothing happens within a minute, quit Steam and open it again.", nil, nil)
                }
                return .waiting("NotProton is set up. Now start Steam, so it can add CrossOver 26.3.",
                                Action(title: "Start Steam", kind: .startSteam), nil)
            }
            let script = (try? String(contentsOf: world.tool.appending(path: "run"), encoding: .utf8)) ?? ""
            guard script.contains("np_variant_resolve") else {
                return .waiting("This NotProton is too old to use a separate DXMT. Update it to 1.3.1 or later, then quit Steam and open it again.", openIt, nil)
            }
            let version = (NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String) ?? ""
            report.note("Steam Play is on, with CrossOver 26.3 ready")
            return .done("NotProton \(version) is set up".replacingOccurrences(of: "  ", with: " "))
        })

    static var archive: @Sendable (World) -> URL { { $0.cache.appending(path: "dxmt-v0.81.tar.gz") } }

    static let download = Step(
        id: "download", title: "Download DXMT 0.81",
        about: "DXMT turns the game's DirectX graphics into Apple's Metal. The version inside CrossOver 26.3 crashes while the world loads, and 0.81 fixes that. It comes from DXMT's official GitHub page.",
        symbol: "arrow.down.circle",
        check: { world, report in
            if filesAreInstalled(world) { return .done("Not needed, DXMT 0.81 is already installed") }
            if (try? archive(world).sha256()) == Pins.archiveSHA { return .done("Downloaded and verified") }
            return .ready
        },
        run: { world, report in
            let total = Pins.archiveBytes
            report.now("Connecting to GitHub…", 0)
            let hint = Task {
                try await Task.sleep(for: .seconds(8))
                report.now("Still waiting for GitHub. If a firewall such as Little Snitch asks, allow this app to connect.", 0)
            }
            defer { hint.cancel() }
            do {
                try await Download.fetch(world.archiveSource, to: archive(world)) { got in
                    hint.cancel()
                    report.now("\(size(got)) of \(size(total))", min(1, Double(got) / Double(total)))
                }
            } catch let error as URLError where error.code != .cancelled {
                throw Problem("GitHub couldn't be reached. Check your internet connection, and your firewall if you use one, then try again. (\(error.localizedDescription))")
            }
            report.note("Downloaded \(size(total)) from github.com/3Shain/dxmt")
            report.now("Checking the download…", nil)
            guard try archive(world).sha256() == Pins.archiveSHA else {
                try? FileManager.default.removeItem(at: archive(world))
                throw Problem("The download doesn't match the official file, so it was deleted. Try again.")
            }
            report.note("Checksum matches the official release")
        })

    static func filesAreInstalled(_ world: World) -> Bool {
        Pins.files.allSatisfy { (try? world.dxmt.appending(path: $0.key).sha256()) == $0.value }
            && Shell.succeeds("/usr/bin/codesign", ["--verify", "--strict", world.dxmt.appending(path: Pins.library).path(percentEncoded: false)])
    }

    static func variantIsWritten(_ world: World) -> Bool {
        guard let text = try? String(contentsOf: world.variant, encoding: .utf8) else { return false }
        func clean(_ lines: [String]) -> [String] {
            lines.map { $0.filter { !$0.isWhitespace } }.filter { !$0.isEmpty && !$0.hasPrefix("#") }
        }
        return clean(text.components(separatedBy: .newlines)) == clean(Pins.variantSettings)
    }

    static let install = Step(
        id: "install", title: "Add DXMT to NotProton",
        about: "The new DXMT is added as a NotProton variant. That's a separate copy used only by this game, so CrossOver and your other games don't change.",
        symbol: "shippingbox",
        check: { world, _ in
            filesAreInstalled(world) && variantIsWritten(world) ? .done("NotProton knows about DXMT 0.81") : .ready
        },
        run: { world, report in
            let files = FileManager.default
            if !filesAreInstalled(world) {
                let parent = world.dxmt.deletingLastPathComponent()
                let staging = parent.appending(path: ".dxmt-v0.81-\(UUID().uuidString)")
                try files.createDirectory(at: staging, withIntermediateDirectories: true)
                defer { try? files.removeItem(at: staging) }
                report.now("Unpacking…", 0.1)
                try Shell.run("/usr/bin/tar", ["xzf", archive(world).path(percentEncoded: false), "-C", staging.path(percentEncoded: false),
                                               "--strip-components", "1", "v0.81/x86_64-unix", "v0.81/x86_64-windows", "v0.81/i386-windows"])
                report.now("Checking every file…", 0.4)
                for (name, hash) in Pins.files.merging([Pins.library: Pins.librarySHA], uniquingKeysWith: { a, _ in a }) {
                    guard try staging.appending(path: name).sha256() == hash else { throw Problem("\(name) isn't the file that was tested.") }
                }
                report.note("Unpacked and checked \(Pins.files.count + 1) files")
                report.now("Signing the Mac library…", 0.7)
                try Shell.run("/usr/bin/codesign", ["-f", "-s", "-", staging.appending(path: Pins.library).path(percentEncoded: false)])
                report.note("Signed the Mac library so macOS will load it")
                if world.dxmt.exists {
                    let old = parent.appending(path: "dxmt-v0.81 (replaced \(stamp()))")
                    try files.moveItem(at: world.dxmt, to: old)
                    report.note("Kept the previous folder as \(old.lastPathComponent)")
                }
                try files.moveItem(at: staging, to: world.dxmt)
                report.note("Installed in \(world.dxmt.short)")
            }
            if !variantIsWritten(world) {
                report.now("Telling NotProton…", 0.9)
                if world.variant.exists { try backUp([world.variant], in: world) }
                try files.createDirectory(at: world.variant.deletingLastPathComponent(), withIntermediateDirectories: true)
                let text = "# DXMT 0.81 from https://github.com/3Shain/dxmt/releases/tag/v0.81, for PSO2 New Genesis\n"
                    + Pins.variantSettings.joined(separator: "\n") + "\n"
                try Data(text.utf8).write(to: world.variant, options: .atomic)
                report.note("Added the variant to NotProton's settings")
            }
        })

    static let mapping = ["InstallConfigStore", "Software", "Valve", "Steam", "CompatToolMapping", Pins.app]
    static let options = ["UserLocalConfigStore", "Software", "Valve", "Steam", "apps", Pins.app, "LaunchOptions"]

    static let configure = Step(
        id: "configure", title: "Set up the game in Steam",
        about: "This selects CrossOver 26.3 for the game and sets its launch options. Steam has to be closed while its settings change. Both files are backed up first, and launch options you added yourself are kept.",
        symbol: "slider.horizontal.3",
        check: { world, _ in
            guard let account = world.accountConfig else { return .impossible("Steam's account settings disappeared. Open Steam, sign in and try again.") }
            do {
                let config = try VDF(Data(contentsOf: world.steamConfig))
                let local = try VDF(Data(contentsOf: account))
                if config.value(mapping + ["name"]) == Pins.tool, LaunchOptions.isReady(local.value(options) ?? "") {
                    return .done("CrossOver 26.3 and the launch options are set")
                }
            } catch { return .impossible(error.localizedDescription) }
            if world.gameRunning() { return .waiting("A game is running. Quit it first, then this step continues by itself.", nil, nil) }
            return .ready
        },
        run: { world, report in
            let wasOpen = world.steamRunning()
            if wasOpen {
                report.now("Closing Steam…", 0.1)
                world.askSteamToQuit()
                let deadline = Date.now.addingTimeInterval(60)
                while world.steamRunning() {
                    guard Date.now < deadline else { throw Problem("Steam didn't close. Quit it yourself, then try again.") }
                    try await Task.sleep(for: .milliseconds(500))
                }
                try await Task.sleep(for: .seconds(2))  // it writes its settings on the way out
                report.note("Closed Steam")
            }
            defer {
                if wasOpen {
                    world.startSteam()
                    report.note("Opened Steam again")
                }
            }
            guard let account = world.accountConfig else { throw Problem("Steam's account settings disappeared.") }
            report.now("Backing up your settings…", 0.5)
            let folder = try backUp([world.steamConfig, account], in: world)
            report.note("Backed up both files to \(folder.short)")

            report.now("Writing the new settings…", 0.7)
            var config = try VDF(Data(contentsOf: world.steamConfig))
            try config.set(mapping + ["name"], to: Pins.tool)
            if config.value(mapping + ["config"]) == nil { try config.set(mapping + ["config"], to: "") }
            try config.set(mapping + ["priority"], to: "250")
            var local = try VDF(Data(contentsOf: account))
            let before = local.value(options) ?? ""
            let after = LaunchOptions.merged(into: before)
            try local.set(options, to: after)
            try replace(world.steamConfig, with: config.data)
            report.note("Selected CrossOver 26.3 for the game")
            try replace(account, with: local.data)
            report.note("Launch options: \(after)")
        })

    static let game = Step(
        id: "game", title: "Install the game",
        about: "Steam downloads the game itself. It's about \(size(163_000_000_000)) to download and 173 GB on disk. You can close this app while it runs, and Steam keeps going.",
        symbol: "sparkles",
        check: { world, report in
            guard let game = world.game else {
                if let blocked = world.blockedLibraries.first {
                    return .waiting("macOS doesn't let this app look in \(blocked.short), so it can't tell whether the game is there. Allow access to the drive under Files & Folders, then reopen this app.",
                                    Action(title: "Open System Settings", kind: .open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)), nil)
                }
                return .waiting("Click below, choose a drive with \(size(Pins.gameBytes)) free in Steam, and start the install.",
                                Action(title: "Install in Steam", kind: .open(URL(string: "steam://install/\(Pins.app)")!)), nil)
            }
            if game.isInstalled {
                report.note("Installed in \(game.library.short)")
                return .done("The game is installed")
            }
            let show = Action(title: "Show downloads in Steam", kind: .open(URL(string: "steam://open/downloads")!))
            guard game.toDownload > 0 else { return .waiting("Steam is preparing the download…", show, nil) }
            if game.downloaded >= game.toDownload {
                return .waiting("Downloaded. Steam is finishing the install…", show,
                                game.toStage > 0 ? Double(game.staged) / Double(game.toStage) : nil)
            }
            return .waiting("\(size(game.downloaded)) of \(size(game.toDownload))", show, Double(game.downloaded) / Double(game.toDownload))
        })

    static func stamp() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return format.string(from: .now)
    }

    @discardableResult
    static func backUp(_ urls: [URL], in world: World) throws -> URL {
        let folder = world.backups.appending(path: stamp())
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for url in urls {
            let copy = folder.appending(path: url.lastPathComponent)
            if copy.exists { try FileManager.default.removeItem(at: copy) }
            try FileManager.default.copyItem(at: url, to: copy)
        }
        return folder
    }

    static func replace(_ file: URL, with data: Data) throws {
        let path = file.path(percentEncoded: false)
        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions]
        try data.write(to: file, options: .atomic)
        if let mode { try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: path) }
    }
}
