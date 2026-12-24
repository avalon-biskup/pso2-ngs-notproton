import Foundation

public enum LaunchOptions {
    public static let required = [
        ("NOTPROTON_RUNNER_VARIANT", "dxmt-v081"),
        ("CX_GRAPHICS_BACKEND", "dxmt"),
        ("WINEMSYNC", "1"),
    ]

    /// The whole line, for someone setting the game up by hand.
    public static var line: String { merged(into: "") }

    public static func isReady(_ options: String) -> Bool {
        let words = options.split(separator: " ").map(String.init)
        guard let command = words.firstIndex(of: "%command%") else { return false }
        return required.allSatisfy { name, value in
            words[..<command].filter { $0.hasPrefix(name + "=") } == ["\(name)=\(value)"]
        }
    }

    /// Adds what the game needs and keeps everything else the player had.
    public static func merged(into options: String) -> String {
        if isReady(options) { return options }
        var words = options.split(separator: " ").map(String.init)
            .filter { word in !required.contains { word.hasPrefix($0.0 + "=") } }
        // Without %command%, Steam treats the whole line as arguments for the game.
        if !words.contains("%command%") { words.insert("%command%", at: 0) }
        return (required.map { "\($0.0)=\($0.1)" } + words).joined(separator: " ")
    }
}
