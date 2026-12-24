import SetupCore
import SwiftUI

struct SetupView: View {
    let setup: Setup
    @State private var picked: String?

    private var shown: Setup.Row? {
        if let picked { return setup.rows.first { $0.id == picked } }
        return setup.current.map { setup.rows[$0] }
    }

    var body: some View {
        VStack(spacing: 0) {
            Header(setup: setup)
            HStack(spacing: 0) {
                StepList(setup: setup, shown: shown?.id) { picked = $0 }
                    .frame(width: 270)
                Divider()
                Group {
                    if let shown {
                        ScrollView { StepDetail(row: shown, number: number(shown)) { setup.perform($0) } }
                            .scrollBounceBehavior(.basedOnSize)
                    } else {
                        Finished(setup: setup)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            Divider()
            footer
        }
        .frame(width: 880, height: 724)
        .ignoresSafeArea()
        .frame(width: 880, height: 696)  // the hidden title bar adds the other 28
        .tint(.photon)
        .task { await setup.lookAround() }
        .onChange(of: setup.current) { picked = nil }
    }

    private func number(_ row: Setup.Row) -> Int { (setup.rows.firstIndex { $0.id == row.id } ?? 0) + 1 }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(footnote).font(.callout).foregroundStyle(.secondary)
            Spacer()
            if picked != nil {
                Button(setup.isFinished ? "Back" : "Back to current step") { picked = nil }
            }
            if setup.isRunning {
                Button("Stop") { setup.stop() }
            } else if setup.isFinished {
                Button("Check again") { setup.start() }.disabled(setup.launch == .starting)
            } else {
                Button {
                    picked = nil
                    setup.start()
                } label: {
                    Text(startTitle).foregroundStyle(setup.hasLookedAround ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!setup.hasLookedAround)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .frame(height: 64)
    }

    private var startTitle: String {
        if setup.rows.contains(where: { $0.state == .failed }) { return "Try again" }
        return setup.rows.contains { $0.message == "Stopped" } ? "Continue" : "Start setup"
    }

    private var footnote: String {
        if setup.world.isDemo { return "Demo: nothing on this Mac is changed." }
        return "Unofficial. Not made or supported by SEGA, Valve or CodeWeavers."
    }
}

extension Color {
    static let photon = Color(red: 0.0, green: 0.50, blue: 0.78)
    static let done = Color(red: 0.10, green: 0.62, blue: 0.45)
}

private struct Header: View {
    let setup: Setup
    @State private var artwork: NSImage?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let artwork { Banner(image: artwork) } else { Sky() }
            VStack(alignment: .leading, spacing: 10) {
                Text("PSO2 New Genesis Setup").font(.system(size: 28, weight: .bold))
                HStack(spacing: 12) {
                    ProgressTrack(value: Double(setup.doneCount) / Double(setup.rows.count))
                        .frame(width: 280)
                    Text(summary).font(.system(size: 13, weight: .medium)).monospacedDigit()
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.55), radius: 5, y: 1)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .frame(height: 180)
        .clipped()
        .task(id: setup.doneCount) {
            // Steam may only fetch it once the game is being installed.
            if artwork == nil { artwork = World.artwork.flatMap { NSImage(contentsOf: $0) } }
        }
    }

    private var summary: String {
        if !setup.hasLookedAround, !setup.isRunning { return "Looking at what's already set up…" }
        return setup.isFinished ? "Everything is ready" : "\(setup.doneCount) of \(setup.rows.count) steps done"
    }
}

/// The game's own banner, with the character to the right and dark sky behind the title.
private struct Banner: View {
    let image: NSImage
    private let sky = Color(red: 0.055, green: 0.045, blue: 0.22)

    var body: some View {
        GeometryReader { area in
            let width = area.size.width * 1.04
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: width, height: width * image.size.height / max(1, image.size.width))
                .offset(x: area.size.width * 0.17, y: -22)
            LinearGradient(stops: [.init(color: sky, location: 0.17), .init(color: sky.opacity(0.75), location: 0.36), .init(color: .clear, location: 0.6)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .background(sky)
        .accessibilityHidden(true)
    }
}

/// Dawn over a ringed planet, for a Mac that doesn't have the banner yet.
private struct Sky: View {
    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size)
            context.fill(Path(frame), with: .linearGradient(
                Gradient(colors: [Color(red: 0.02, green: 0.16, blue: 0.38), Color(red: 0.03, green: 0.42, blue: 0.68)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            for index in 0..<46 {
                let x = Double((index * 197) % 883) / 883 * size.width
                let y = Double((index * 89) % 131) / 131 * size.height
                let r = index % 7 == 0 ? 1.3 : 0.7
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.5)))
            }
            let center = CGPoint(x: size.width - 150, y: size.height + 6)
            let radius = 92.0
            func ring(front: Bool) {
                var layer = context
                layer.translateBy(x: center.x, y: center.y - 28)
                layer.rotate(by: .degrees(-16))
                layer.clip(to: Path(CGRect(x: -300, y: front ? 0 : -100, width: 600, height: 100)))
                for (width, opacity, line) in [(168.0, 0.85, 5.0), (184.0, 0.4, 9.0), (202.0, 0.55, 2.0)] {
                    layer.stroke(Path(ellipseIn: CGRect(x: -width, y: -width * 0.2, width: width * 2, height: width * 0.4)),
                                 with: .color(Color(red: 0.75, green: 0.95, blue: 1).opacity(opacity)), lineWidth: line)
                }
            }
            ring(front: false)
            let planet = CGRect(x: center.x - radius, y: center.y - radius - 28, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: planet), with: .linearGradient(
                Gradient(colors: [Color(red: 0.80, green: 0.97, blue: 1), Color(red: 0.16, green: 0.62, blue: 0.85), Color(red: 0.02, green: 0.25, blue: 0.5)]),
                startPoint: CGPoint(x: planet.minX + 20, y: planet.minY), endPoint: CGPoint(x: planet.maxX, y: planet.maxY - 30)))
            ring(front: true)
        }
        .accessibilityHidden(true)
    }
}

private struct ProgressTrack: View {
    var value: Double
    var body: some View {
        GeometryReader { area in
            Capsule().fill(.white.opacity(0.25))
            Capsule().fill(.white).frame(width: max(0, area.size.width * value))
        }
        .frame(height: 6)
        .animation(.smooth, value: value)
        .accessibilityHidden(true)
    }
}

private struct StepList: View {
    let setup: Setup
    let shown: String?
    let pick: (String) -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(setup.rows.enumerated()), id: \.element.id) { index, row in
                Button { pick(row.id) } label: {
                    HStack(spacing: 12) {
                        Badge(state: row.state, number: index + 1)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.step.title).font(.system(size: 13, weight: row.id == shown ? .semibold : .regular))
                            if let line = line(row) {
                                Text(line).font(.system(size: 11)).foregroundStyle(row.state == .failed ? Color.red : .secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .background(row.id == shown ? Color.photon.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step \(index + 1), \(row.step.title), \(line(row) ?? "not started")")
            }
            Spacer(minLength: 0)
        }
        .padding(12)
    }

    private func line(_ row: Setup.Row) -> String? {
        switch row.state {
        case .pending: row.message == "Stopped" ? "Stopped" : nil
        case .working: row.fraction.map { "\(Int($0 * 100))%" } ?? "Working…"
        case .waiting(let action): row.fraction.map { "\(Int($0 * 100))%" } ?? (action == nil ? "Waiting" : "Needs you")
        case .done: "Done"
        case .failed: "Didn't work"
        }
    }
}

private struct Badge: View {
    let state: Setup.State
    let number: Int

    var body: some View {
        ZStack {
            switch state {
            case .pending:
                Circle().strokeBorder(.tertiary, lineWidth: 1.5)
                Text("\(number)").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            case .working:
                ProgressView().controlSize(.small)
            case .waiting:
                Circle().fill(Color.photon)
                Image(systemName: "ellipsis").foregroundStyle(.white)
            case .done:
                Circle().fill(Color.done)
                Image(systemName: "checkmark").foregroundStyle(.white)
            case .failed:
                Circle().fill(.red)
                Image(systemName: "exclamationmark").foregroundStyle(.white)
            }
        }
        .font(.system(size: 11, weight: .bold))
        .frame(width: 24, height: 24)
    }
}

private struct StepDetail: View {
    let row: Setup.Row
    let number: Int
    let perform: (Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: row.step.symbol)
                    .font(.system(size: 26)).foregroundStyle(Color.photon)
                    .frame(width: 40, height: 36)
                VStack(alignment: .leading, spacing: 8) {
                    Text(row.step.title).font(.system(size: 22, weight: .semibold))
                    Text(row.step.about).foregroundStyle(.secondary).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if row.state != .pending || !row.message.isEmpty { status }
            if !row.notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(row.notes, id: \.self) { note in
                        Label {
                            Text(note).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            let warns = note.hasPrefix("Heads-up")
                            Image(systemName: warns ? "exclamationmark.triangle" : "checkmark")
                                .foregroundStyle(warns ? Color.orange : .done)
                        }
                        .font(.callout)
                    }
                }
                .padding(.leading, 56)
            }
            if row.id == "game", row.state != .done { ByHand().padding(.leading, 56) }
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(row.message)
                .font(.system(size: 14, weight: .medium)).monospacedDigit()
                .foregroundStyle(row.state == .failed ? Color.red : .primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let fraction = row.fraction {
                HStack(spacing: 12) {
                    ProgressView(value: min(1, max(0, fraction)))
                    Text("\(Int(fraction * 100))%").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            } else if row.state == .working {
                ProgressView().progressViewStyle(.linear)
            }
            if case .waiting(let action?) = row.state {
                if action.kind == .approve || row.fraction == nil {
                    Button { perform(action) } label: { Text(action.title).foregroundStyle(.white) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                } else {
                    Button(action.title) { perform(action) }.controlSize(.large)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .padding(.leading, 56)
    }
}

/// What the game needs from Steam, for anyone who installs it again without this app.
private struct ByHand: View {
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("Installing the game without this app next time?").fontWeight(.semibold)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            Text("It crashes without these two settings. Check them in Steam: right-click the game and open Properties.")
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text("Compatibility tool").foregroundStyle(.secondary)
                    Text("CrossOver 26.3").fontWeight(.medium)
                }
                GridRow {
                    Text("Launch options").foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(LaunchOptions.line).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        Button(copied ? "Copied" : "Copy") {
                            NSPasteboard.general.clearContents()
                            copied = NSPasteboard.general.setString(LaunchOptions.line, forType: .string)
                        }
                        .controlSize(.small)
                    }
                }
            }
            Text("On another Mac, run this app first. The game also needs DXMT 0.81 there.").foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.10), in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.orange.opacity(0.35)) }
    }
}

private struct Finished: View {
    let setup: Setup

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Ready to play").font(.system(size: 26, weight: .bold))
            Text("Start the game here or from Steam. In the PSO2 launcher, start the game, choose your character and wait for the world to load. Play checks DXMT 0.81 and the launch options first, and fixes them if needed.")
                .foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Button { setup.play() } label: {
                Label("Play", systemImage: "play.fill").font(.system(size: 15, weight: .semibold)).padding(.horizontal, 14)
                    .foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent).controlSize(.extraLarge)
            .disabled(setup.isRunning || setup.launch == .starting)
            if let launchLine {
                Label(launchLine.0, systemImage: launchLine.1)
                    .foregroundStyle(launchLine.2).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Good to know").font(.headline)
                Text("The game's anti-cheat accepted this setup in testing, but SEGA doesn't support it and an update could change that. Play at your own risk.")
                Text("Some effects may be missing or look wrong. If NotProton asks to rebuild the prefix, choose the option that backs it up first.")
            }
            .font(.callout).foregroundStyle(.secondary).padding(.top, 10)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
    }

    private var launchLine: (String, String, Color)? {
        switch setup.launch {
        case .none: nil
        case .checking: ("Checking DXMT 0.81 and the launch options…", "hourglass", .secondary)
        case .starting: ("Starting the game… The first time can take several minutes.", "hourglass", .secondary)
        case .right: ("The game started with DXMT 0.81.", "checkmark.circle.fill", .done)
        case .withoutOptions: ("Steam started the game without its launch options, so it will probably crash. Quit it and click Play again. The app will then restart Steam with the right ones.", "exclamationmark.triangle.fill", .orange)
        case .withoutVariant(let reason): ("NotProton couldn't use DXMT 0.81, so the game will probably crash. Quit it and click Play again.\(reason.isEmpty ? "" : " NotProton says: \(reason)")", "exclamationmark.triangle.fill", .orange)
        case .unseen: ("The game hasn't started yet. Check Steam for a message, then click Play again.", "exclamationmark.triangle.fill", .orange)
        }
    }
}
