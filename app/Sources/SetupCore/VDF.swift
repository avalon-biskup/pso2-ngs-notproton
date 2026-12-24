import Foundation

/// Steam's settings format. Edits touch only the value asked for, so the rest of the file
/// stays byte for byte as Steam wrote it.
public struct VDF {
    public struct Broken: LocalizedError {
        let offset: Int
        public var errorDescription: String? { "This Steam settings file could not be read (at byte \(offset)), so it was left alone." }
    }

    struct Node {
        var key: String
        var value: Range<Int>?      // between the quotes
        var children: [Node] = []
        var close = 0               // offset of the closing brace
    }

    public private(set) var bytes: [UInt8]
    private var roots: [Node]

    public init(_ data: Data) throws {
        bytes = [UInt8](data)
        roots = try Self.parse(bytes)
    }

    public var data: Data { Data(bytes) }

    public func value(_ path: [String]) -> String? {
        guard let range = find(path)?.value else { return nil }
        return Self.unescape(bytes[range])
    }

    public func keys(_ path: [String]) -> [String] {
        path.isEmpty ? roots.map(\.key) : (find(path)?.children.map(\.key) ?? [])
    }

    public mutating func set(_ path: [String], to value: String) throws {
        let quoted = Self.escape(value)
        if let node = find(path) {
            guard let range = node.value else { throw Broken(offset: node.close) }
            bytes.replaceSubrange(range, with: Array(quoted.utf8))
        } else {
            var depth = path.count - 1
            while depth > 0, find(Array(path.prefix(depth))) == nil { depth -= 1 }
            guard depth > 0, let parent = find(Array(path.prefix(depth))), parent.value == nil else {
                throw Broken(offset: 0)
            }
            var text = ""
            for level in depth..<(path.count - 1) {
                let tabs = String(repeating: "\t", count: level)
                text += "\(tabs)\"\(Self.escape(path[level]))\"\n\(tabs){\n"
            }
            text += String(repeating: "\t", count: path.count - 1) + "\"\(Self.escape(path.last!))\"\t\t\"\(quoted)\"\n"
            for level in (depth..<(path.count - 1)).reversed() {
                text += String(repeating: "\t", count: level) + "}\n"
            }
            var line = parent.close
            while line > 0, bytes[line - 1] == 9 || bytes[line - 1] == 32 { line -= 1 }
            if line > 0, bytes[line - 1] != 10 { text = "\n" + text; line = parent.close }
            bytes.insert(contentsOf: Array(text.utf8), at: line)
        }
        roots = try Self.parse(bytes)
    }

    private func find(_ path: [String]) -> Node? {
        var nodes = roots
        var found: Node?
        for key in path {
            guard let next = nodes.first(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }) else { return nil }
            found = next
            nodes = next.children
        }
        return found
    }

    private static func parse(_ b: [UInt8]) throws -> [Node] {
        var stack: [Node] = [Node(key: "")]
        var pending: String?
        var i = 0
        while i < b.count {
            switch b[i] {
            case 9, 10, 13, 32, 0xEF, 0xBB, 0xBF:
                i += 1
            case UInt8(ascii: "/") where i + 1 < b.count && b[i + 1] == UInt8(ascii: "/"):
                while i < b.count, b[i] != 10 { i += 1 }
            case UInt8(ascii: "\""):
                let start = i + 1
                i = start
                while i < b.count, b[i] != UInt8(ascii: "\"") { i += b[i] == UInt8(ascii: "\\") ? 2 : 1 }
                guard i < b.count else { throw Broken(offset: start) }
                if let key = pending {
                    stack[stack.count - 1].children.append(Node(key: key, value: start..<i))
                    pending = nil
                } else {
                    pending = unescape(b[start..<i])
                }
                i += 1
            case UInt8(ascii: "{"):
                guard let key = pending else { throw Broken(offset: i) }
                stack.append(Node(key: key))
                pending = nil
                i += 1
            case UInt8(ascii: "}"):
                guard pending == nil, stack.count > 1 else { throw Broken(offset: i) }
                var done = stack.removeLast()
                done.close = i
                stack[stack.count - 1].children.append(done)
                i += 1
            default:
                throw Broken(offset: i)
            }
        }
        guard stack.count == 1, pending == nil else { throw Broken(offset: i) }
        return stack[0].children
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func unescape(_ b: ArraySlice<UInt8>) -> String {
        var out: [UInt8] = []
        var escaped = false
        for c in b {
            if escaped {
                switch c {
                case UInt8(ascii: "n"): out.append(10)
                case UInt8(ascii: "t"): out.append(9)
                default: out.append(c)
                }
                escaped = false
            } else if c == UInt8(ascii: "\\") {
                escaped = true
            } else {
                out.append(c)
            }
        }
        return String(decoding: out, as: UTF8.self)
    }
}
