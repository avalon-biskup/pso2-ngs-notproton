import AppKit
import Foundation

/// Everything the setup reads or touches on this Mac. Tests and the demo swap in a folder
/// of their own, so they never reach the real Steam.
public final class World: @unchecked Sendable {
    public let home: URL
    public let isDemo: Bool
    var findApp: (String) -> [URL]
    var steamRunning: () -> Bool
    var steamReady: () -> Bool
    var gameRunning: () -> Bool
    var askSteamToQuit: () -> Void
    var startSteam: () -> Void
    public var open: (URL) -> Void
    var hasRosetta: () -> Bool
    var archiveSource = Pins.archive

    init(home: URL, isDemo: Bool,
         findApp: @escaping (String) -> [URL],
         steamRunning: @escaping () -> Bool,
         steamReady: @escaping () -> Bool,
         gameRunning: @escaping () -> Bool,
         askSteamToQuit: @escaping () -> Void,
         startSteam: @escaping () -> Void,
         open: @escaping (URL) -> Void,
         hasRosetta: @escaping () -> Bool) {
        self.home = home
        self.isDemo = isDemo
        self.findApp = findApp
        self.steamRunning = steamRunning
        self.steamReady = steamReady
        self.gameRunning = gameRunning
        self.askSteamToQuit = askSteamToQuit
        self.startSteam = startSteam
        self.open = open
        self.hasRosetta = hasRosetta
    }

    public static func real() -> World {
        let find: (String) -> [URL] = { NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0) }
        let home = URL(filePath: NSHomeDirectory())
        let running = { Shell.succeeds("/usr/bin/pgrep", ["-x", "steam_osx"]) }
        return World(
            home: home,
            isDemo: false,
            findApp: find,
            steamRunning: running,
            steamReady: {
                let log = home.appending(path: "Library/Application Support/Steam/logs/connection_log.txt")
                guard running(), let data = try? Data(contentsOf: log) else { return false }
                return isSignedIn(String(decoding: data.suffix(65536), as: UTF8.self))
            },
            gameRunning: { Shell.succeeds("/usr/bin/pgrep", ["-f", "compatibilitytools.d/notproton[^/]*/run waitforexitandrun"]) },
            askSteamToQuit: { _ = Shell.succeeds("/usr/bin/open", ["-g", "steam://exit"]) },
            startSteam: {
                // The copy NotProton changed, which is not always the first one macOS finds.
                let apps = find(World.steamID)
                let app = apps.first(where: World.carriesNotProton) ?? apps.first ?? URL(filePath: "/Applications/Steam.app")
                _ = Shell.succeeds("/usr/bin/open", [app.path(percentEncoded: false)])
            },
            open: { NSWorkspace.shared.open($0) },
            hasRosetta: { FileManager.default.fileExists(atPath: "/Library/Apple/usr/libexec/oah/libRosettaRuntime") }
        )
    }

    static let steamID = "com.valvesoftware.steam"
    static let crossOverID = "com.codeweavers.CrossOver"
    static let notProtonID = "com.notproton.NotProton"

    static func carriesNotProton(_ steam: URL) -> Bool {
        guard let info = NSDictionary(contentsOf: steam.appending(path: "Contents/Info.plist")),
              let environment = info["LSEnvironment"] as? [String: Any],
              let insert = environment["DYLD_INSERT_LIBRARIES"] as? String else { return false }
        return insert.contains("notproton.dylib")
    }

    var steam: URL { home.appending(path: "Library/Application Support/Steam") }
    var notproton: URL { home.appending(path: "Library/Application Support/notproton") }
    var dxmt: URL { home.appending(path: "Applications/notproton/dxmt-v0.81") }
    var variant: URL { notproton.appending(path: "variants/10-dxmt-v081.conf") }
    var tool: URL { steam.appending(path: "compatibilitytools.d/\(Pins.tool)") }
    var runner: URL { notproton.appending(path: "runners/crossover-\(Pins.crossOverBuild)/CrossOver/lib/wine") }
    var steamConfig: URL { steam.appending(path: "config/config.vdf") }
    var cache: URL { home.appending(path: "Library/Caches/PSO2 NGS Setup") }
    public var backups: URL { home.appending(path: "Library/Application Support/PSO2 NGS Setup/Backups") }

    /// Steam writes its state on every line of its connection log.
    static func isSignedIn(_ log: String) -> Bool {
        log.components(separatedBy: .newlines).last { $0.contains("] [Logg") }?.contains("] [Logged On,") ?? false
    }

    /// The settings of the account that signed in last. Going by the newest file alone can pick
    /// another account on a Mac with several.
    var accountConfig: URL? {
        let folder = steam.appending(path: "userdata")
        if let users = try? VDF(Data(contentsOf: steam.appending(path: "config/loginusers.vdf"))) {
            let known = users.keys(["users"]).compactMap { id -> (file: URL, recent: Int, time: Int)? in
                guard let number = UInt64(id), number > 76_561_197_960_265_728 else { return nil }
                let file = folder.appending(path: "\(number - 76_561_197_960_265_728)/config/localconfig.vdf")
                guard file.exists else { return nil }
                return (file, users.value(["users", id, "MostRecent"]) == "1" ? 1 : 0, Int(users.value(["users", id, "timestamp"]) ?? "") ?? 0)
            }
            if let last = known.max(by: { ($0.recent, $0.time) < ($1.recent, $1.time) }) { return last.file }
        }
        let accounts = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return accounts.filter { $0 != "0" }
            .map { folder.appending(path: "\($0)/config/localconfig.vdf") }
            .compactMap { file in file.modified.map { (file, $0) } }
            .max { $0.1 < $1.1 }?.0
    }

    var libraries: [URL] {
        var found = [steam]
        if let vdf = try? VDF(Data(contentsOf: steam.appending(path: "steamapps/libraryfolders.vdf"))) {
            for key in vdf.keys(["libraryfolders"]) {
                guard let path = vdf.value(["libraryfolders", key, "path"]) else { continue }
                let url = URL(filePath: path)
                if !found.contains(where: { $0.path() == url.path() }) { found.append(url) }
            }
        }
        return found.filter(\.exists)
    }

    /// Steam libraries on drives macOS doesn't let the app read.
    var blockedLibraries: [URL] {
        libraries.filter { library in
            do {
                _ = try FileManager.default.contentsOfDirectory(atPath: library.appending(path: "steamapps").path(percentEncoded: false))
                return false
            } catch CocoaError.fileReadNoPermission { return true } catch { return false }
        }
    }

    var game: GameInstall? {
        libraries.lazy.compactMap { library -> GameInstall? in
            let file = library.appending(path: "steamapps/appmanifest_\(Pins.app).acf")
            guard let vdf = try? VDF(Data(contentsOf: file)) else { return nil }
            func number(_ key: String) -> Int64 { Int64(vdf.value(["AppState", key]) ?? "") ?? 0 }
            return GameInstall(library: library, flags: number("StateFlags"),
                               downloaded: number("BytesDownloaded"), toDownload: number("BytesToDownload"),
                               staged: number("BytesStaged"), toStage: number("BytesToStage"))
        }.first
    }

    /// The game's banner, which Steam downloads for its own library page. It belongs to SEGA,
    /// so the app shows this Mac's copy and doesn't carry one.
    public static var artwork: URL? {
        let cache = URL(filePath: NSHomeDirectory()).appending(path: "Library/Application Support/Steam/appcache/librarycache")
        let folder = cache.appending(path: Pins.app)
        let inside = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        return (inside.filter { $0.lastPathComponent == "library_hero.jpg" } + [cache.appending(path: "\(Pins.app)_library_hero.jpg")])
            .compactMap { file in file.modified.map { (file, $0) } }
            .max { $0.1 < $1.1 }?.0
    }

    var launchLog: URL? {
        game?.library.appending(path: "steamapps/compatdata/\(Pins.app)/notproton-run.log")
    }
}

struct GameInstall {
    var library: URL
    var flags: Int64
    var downloaded, toDownload, staged, toStage: Int64
    var isInstalled: Bool { flags & 4 != 0 }
}

/// The exact versions this setup was tested with.
enum Pins {
    static let app = "1056640"
    static let crossOverBuild = "26.3.0.39832"
    static let tool = "notproton-26.3"
    static let gameBytes: Int64 = 175_000_000_000
    static let archive = URL(string: "https://github.com/3Shain/dxmt/releases/download/v0.81/dxmt-v0.81.tar.gz")!
    static let archiveSHA = "476e59eccd974c3dc74510ea8a9d8d923684414ff1a67c3c76d919cc05eccbe3"
    static let archiveBytes: Int64 = 35_092_578
    static let library = "x86_64-unix/winemetal.so"
    static let librarySHA = "e45f6c936ac61e241c40b86a49f1ac59706de68bb392b32d5be5b8e1ed585ca0"  // before signing
    static let files = [
        "i386-windows/d3d10core.dll": "766898c9b753f1a6954acbb0214b1148f22ec17e4c677864ed1e6067938d39b0",
        "i386-windows/d3d11.dll": "fe3e53aa41229a83e3d7bbc731d1daf66567f54d9aaa0d010e42f140ece2df39",
        "i386-windows/dxgi.dll": "d684a8a3f5f42e97a02fa20edf683b2d89cce6a51178cd9b78e127373d1238f6",
        "i386-windows/winemetal.dll": "de86739f50bf29788bdfc276810369caf3bfe16d0453985d2191500c3e3ebc4a",
        "x86_64-windows/d3d10core.dll": "b1ae6d474e8dacae443d3d1ce66e8750238dcb2ff941f19876e9904f2ca63664",
        "x86_64-windows/d3d11.dll": "f7a88e0c970063bc5919966e6831ae24a000242c0e4591a2770a07c69ae72dbe",
        "x86_64-windows/dxgi.dll": "92ed6ac27f7c8de575aae0f947df63c7b006b8530ea6cec325f31711af5c21a2",
        "x86_64-windows/nvapi64.dll": "f8000da59564dfba5f38e72c919728e66eeb37e8ed8482e8b4005e2e24072ef5",
        "x86_64-windows/nvngx.dll": "fe7fbe6ce39b145039fc4da078958205d6909b2adda5cb0174bf5c8e65d4497c",
        "x86_64-windows/winemetal.dll": "41b5e68aaed2b8625e096faefa6e10aa8a9461b31747232be9cfe968442dbb77",
    ]
    static let variantSettings = [
        "[dxmt-v081]",
        "label = DXMT 0.81",
        "src   = Applications/notproton/dxmt-v0.81",
        "dst   = lib/dxmt",
        "build = 26.3.0.39832",
        "apps  = 1056640",
    ]
}
