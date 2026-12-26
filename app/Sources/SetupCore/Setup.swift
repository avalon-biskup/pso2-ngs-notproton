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

    public let world: World
    public private(set) var rows = Step.all.map { Row(step: $0) }
    public private(set) var isRunning = false
    public private(set) var hasLookedAround = false
    private var approved = false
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
        guard !isRunning else { return }
        isRunning = true
        approved = false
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
            let check = await Task.detached(operation: { await step.check(world, report) }).value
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
}
