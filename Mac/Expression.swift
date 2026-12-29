import Foundation
import RektileBlood

private struct Operation {
    var kind = ""
    var left = 0
    var right = 0
    var text = ""

    init(reading input: inout EngineReader) throws {
        try input.object(4) { name, value in
            switch name {
            case "kind": kind = try value.string()
            case "left": left = try value.integer()
            case "right": right = try value.integer()
            case "text": text = try value.string()
            default: return false
            }
            return true
        }
    }
}

private struct PipedCommand: Decodable {
    let action: String
    let stdin: String
}

extension Controller {
    func evaluateRequest(_ request: String) throws -> String? {
        if request.hasPrefix("{") {
            let envelope = try JSONDecoder().decode(PipedCommand.self, from: Data(request.utf8))
            guard envelope.action.utf8.count <= 4096, envelope.stdin.utf8.count <= 32768 else {
                throw EngineError.invalidCommand
            }
            if envelope.action.hasPrefix("eval ") {
                return try evaluate(envelope.action, input: envelope.stdin, activate: true)
            }
            return try runStep(envelope.action, input: envelope.stdin, activate: true)
        }
        if request.hasPrefix("eval ") { return try evaluate(request, activate: true) }
        return try inspectCommand(request)
    }

    func evaluate(_ source: String, input: String = "", activate: Bool) throws -> String {
        var text = source.hasPrefix("eval ") ? String(source.dropFirst(5)) : source
        if text.hasPrefix("--stdin ") { text.removeFirst(8) }
        if text.hasPrefix("-- ") { text.removeFirst(3) }
        let bytes = Array(text.utf8)
        let plan = try EngineReader.call(
            capacity: 65_536, failure: EngineError.invalidCommand,
            { rt_expression(bytes, bytes.count, $0, $1) },
            read: { try $0.array { try Operation(reading: &$0) } })
        func run(_ index: Int, input: String) throws -> String {
            guard plan.indices.contains(index) else { throw EngineError.invalidCommand }
            let op = plan[index]
            if op.kind == "command" { return try runStep(op.text, input: input, activate: activate) }
            guard op.left < index, op.right < index else { throw EngineError.invalidCommand }
            let lhs = Result { try run(op.left, input: input) }
            let output: String
            switch op.kind {
            case "|": output = try run(op.right, input: lhs.get())
            case "||":
                if case .success(let value) = lhs { return value }
                output = try run(op.right, input: input)
            case "&&": output = try lhs.get() + run(op.right, input: input)
            case ";": output = try ((try? lhs.get()) ?? "") + run(op.right, input: input)
            default: throw EngineError.invalidCommand
            }
            guard output.utf8.count <= 1_048_576 else { throw EngineError.capacity }
            return output
        }
        return try run(plan.count - 1, input: input)
    }

    private func runStep(_ text: String, input: String, activate: Bool) throws -> String {
        var parts = text.split(separator: " ").map(String.init)
        guard let verb = parts.first,
            !["eval", "exec-and-forget", "subscribe", "trigger-binding"].contains(verb)
        else { throw EngineError.invalidCommand }
        if parts.contains("--stdin") {
            guard ["workspace", "move-node-to-workspace"].contains(verb),
                let target = parts.last, target == "next" || target == "prev"
            else { throw EngineError.invalidCommand }
            let values = input.split(whereSeparator: \.isNewline).map(String.init)
            guard !values.isEmpty else { throw EngineError.unavailable }
            let offset: Int
            if let here = values.firstIndex(of: workspaceKey) {
                offset = here + (target == "next" ? 1 : -1)
            } else {
                // An empty workspace is missing from a list of those with
                // windows. Continue from where it would stand.
                let after =
                    values.firstIndex { $0.compare(workspaceKey, options: .numeric) == .orderedDescending }
                    ?? values.count
                offset = target == "next" ? after : after - 1
            }
            guard values.indices.contains(offset) || parts.contains("--wrap-around") else {
                throw EngineError.unavailable
            }
            let name = values[(offset + values.count) % values.count]
            parts.removeLast()
            parts.removeAll { $0 == "--stdin" || $0 == "--wrap-around" }
            parts += ["--", name]
        }
        let command = parts.joined(separator: " ")
        if let value = try inspectCommand(command) { return value }
        try dispatch(command, activate: activate)
        return ""
    }
}
