import Foundation
import Observation

@MainActor @Observable
public final class Setup {
    public enum State: Equatable {
        case pending
        case working
        case waiting(Action?)
        case done
        case failed

        public var isWaiting: Bool { if case .waiting = self { true } else { false } }
    }

    public struct Row: Identifiable {
        public let step: Step
        public var state = State.pending
        public var message = ""
        public var fraction: Double?
        public var notes: [String] = []
        public var id: String { step.id }
    }

    public enum Launch: Equatable {
        case none, checking, starting, right, unseen
        case withoutOptions          // Steam didn't pass on the launch options
        case withoutVariant(String)  // NotProton got them but couldn't use DXMT 0.81, and why
    }

    public let world: World
    public private(set) var rows = Step.all.map { Row(step: $0) }
    public private(set) var isRunning = false
    public private(set) var launch = Launch.none
    public private(set) var hasLookedAround = false
    private var approved = false
    private var steamIgnoredOptions = false
    private var task: Task<Void, Never>?
    private let pause: Duration

    static let driveHint = "If macOS asks, allow access to the drive. The app looks for the game in your Steam libraries there."

    public init(world: World, pause: Duration = .seconds(2)) {
        self.world = world
        self.pause = pause
    }

    public var isFinished: Bool { rows.allSatisfy { $0.state == .done } }
    public var doneCount: Int { rows.count { $0.state == .done } }
    public var current: Int? { rows.firstIndex { $0.state != .done } }

    /// Reads what is already in place. Changes nothing.
    public func lookAround() async {
        for index in rows.indices {
            let world = world, step = rows[index].step
            let silent = Report(note: { _ in }, now: { _, _ in })
            // Reading a library on another drive makes macOS ask first, and the check waits for the answer.
            let hint = Task {
                try await Task.sleep(for: .seconds(2))
                rows[index].message = Self.driveHint
            }
            let check = await Task.detached { await step.check(world, silent) }.value
            hint.cancel()
            if rows[index].message == Self.driveHint { rows[index].message = "" }
            guard !isRunning else { return }
            if case .done(let text) = check {
                rows[index].state = .done
                rows[index].message = text
            }
        }
        hasLookedAround = true
    }

    public func start() {
        guard !isRunning, launch != .starting else { return }
        isRunning = true
        approved = false
        launch = .none
        task = Task {
            for index in rows.indices {
                guard await finish(index) else { break }
            }
            isRunning = false
        }
    }

    public func stop() {
        task?.cancel()
    }

    public func perform(_ action: Action) {
        switch action.kind {
        case .open(let url): world.open(url)
        case .startSteam: world.startSteam()
        case .approve: approved = true
        }
    }

    private func finish(_ index: Int) async -> Bool {
        let step = rows[index].step, world = world
        rows[index].state = .working
        rows[index].message = "Checking…"
        rows[index].fraction = nil
        rows[index].notes = []
        let report = Report(
            note: { text in Task { @MainActor in self.note(text, on: index) } },
            now: { text, fraction in Task { @MainActor in self.show(text, fraction, on: index) } }
        )
        var ran = false
        while !Task.isCancelled {
            var check = await Task.detached(operation: { await step.check(world, report) }).value
            if case .done = check, step.id == "configure", steamIgnoredOptions {
                // The files are right, but the running Steam didn't use them. Closing it and writing them again settles it.
                if ran { steamIgnoredOptions = false } else {
                    check = world.gameRunning() ? .waiting("The game is still running. Quit it, then this step continues by itself.", nil, nil) : .ready
                }
            }
            switch check {
            case .done(let text):
                await Task.yield()
                rows[index].state = .done
                rows[index].message = text
                rows[index].fraction = nil
                return true
            case .impossible(let text):
                return fail(index, text)
            case .waiting(let text, let action, let fraction):
                rows[index].state = .waiting(action)
                rows[index].message = text
                rows[index].fraction = fraction
                try? await Task.sleep(for: pause)
            case .ready:
                if ran { return fail(index, "This finished without an error, but the result isn't in place. Try again.") }
                if step.id == "configure", world.steamRunning(), !approved {
                    rows[index].state = .waiting(Action(title: "Close Steam and continue", kind: .approve))
                    rows[index].message = "Steam is open and needs to close for a few seconds. Unfinished downloads resume when it opens again."
                    try? await Task.sleep(for: .milliseconds(200))
                    continue
                }
                rows[index].state = .working
                do {
                    let work = Task.detached { try await step.run(world, report) }
                    try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
                    ran = true
                } catch {
                    if Task.isCancelled { break }
                    return fail(index, error.localizedDescription)
                }
            }
        }
        rows[index].state = .pending
        rows[index].message = "Stopped"
        rows[index].fraction = nil
        return false
    }

    private func fail(_ index: Int, _ text: String) -> Bool {
        rows[index].state = .failed
        rows[index].message = text
        rows[index].fraction = nil
        return false
    }

    private func note(_ text: String, on index: Int) {
        if !rows[index].notes.contains(text) { rows[index].notes.append(text) }
    }

    private func show(_ text: String, _ fraction: Double?, on index: Int) {
        guard rows[index].state == .working else { return }
        rows[index].message = text
        rows[index].fraction = fraction
    }

    /// Checks every step again, repairs what isn't in place, and only then starts the game.
    /// Afterwards it reads NotProton's log to see whether DXMT 0.81 was really used.
    public func play() {
        guard !isRunning, launch != .checking, launch != .starting else { return }
        isRunning = true
        approved = false
        launch = .checking
        task = Task {
            let ready = await makeReady()
            isRunning = false
            guard ready, !Task.isCancelled else {
                launch = .none
                return
            }
            await startGame()
        }
    }

    private func makeReady() async -> Bool {
        let world = world, silent = Report(note: { _ in }, now: { _, _ in })
        var broken: [Int] = []
        for index in rows.indices {
            let step = rows[index].step
            if case .done = await Task.detached(operation: { await step.check(world, silent) }).value,
               !(step.id == "configure" && steamIgnoredOptions) { continue }
            broken.append(index)
        }
        for index in broken {
            rows[index].state = .pending
            rows[index].message = ""
        }
        for index in broken {
            guard await finish(index) else { return false }
        }
        return true
    }

    private func startGame() async {
        launch = .starting
        let world = world
        if !world.steamReady() {
            if !world.steamRunning() { world.startSteam() }
            // Steam can drop a link it gets before it has signed in. Offline it never does, so don't wait forever.
            let deadline = Date.now.addingTimeInterval(60)
            while !world.steamReady(), Date.now < deadline { try? await Task.sleep(for: pause) }
            try? await Task.sleep(for: pause)
        }
        let log = world.launchLog
        let old = log.flatMap { try? Data(contentsOf: $0) } ?? Data()
        world.open(URL(string: "steam://rungameid/\(Pins.app)")!)
        // The first launch also installs what the game needs and builds the DXMT copy, so keep
        // waiting for as long as the log moves.
        var deadline = Date.now.addingTimeInterval(300)
        var seen = old.count
        while Date.now < deadline {
            try? await Task.sleep(for: pause)
            guard let log, let data = try? Data(contentsOf: log) else { continue }
            if data.count != seen {
                seen = data.count
                deadline = Date.now.addingTimeInterval(300)
            }
            // NotProton empties the log when it gets long.
            let fresh = data.starts(with: old) ? data.dropFirst(old.count) : data[...]
            if let result = Self.readLaunch(String(decoding: fresh, as: UTF8.self)) {
                steamIgnoredOptions = result == .withoutOptions
                launch = result
                return
            }
        }
        launch = .unseen
    }

    /// Steam runs NotProton more than once per launch. It first runs the game's install script,
    /// without the launch options, so only the run that starts the game says which DXMT was used.
    nonisolated static func readLaunch(_ log: String) -> Launch? {
        let lines = Array(log.components(separatedBy: .newlines).dropLast())  // the last one may be half written
        guard let verb = lines.lastIndex(of: "verb=waitforexitandrun") else { return nil }
        let end = lines[verb...].firstIndex { $0.hasPrefix("=== notproton run ") } ?? lines.endIndex
        guard let runner = lines[verb..<end].firstIndex(where: { $0.hasPrefix("runner: build ") }), runner + 1 < end else { return nil }
        let next = lines[runner + 1]
        if next.hasPrefix("runner: variant asked for "), let used = next.components(separatedBy: ", using ").last {
            return used.components(separatedBy: "+").contains("dxmt-v081") ? .right : .withoutOptions
        }
        guard next.hasPrefix("=== runner variant ") else { return .withoutOptions }
        // NotProton gives its reason just before the run it belongs to.
        let start = lines[..<verb].lastIndex { $0.hasPrefix("=== notproton run ") } ?? verb
        let reason = lines[..<start].last.flatMap { $0.hasPrefix("=== variants: ") ? $0 : nil }
        return .withoutVariant(reason?.dropFirst(14).replacingOccurrences(of: " ===", with: "") ?? "")
    }
}
