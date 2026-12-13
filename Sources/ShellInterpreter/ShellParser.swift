import Foundation
import AppCore
import FileSystem

public enum ChainOperator: Equatable, Sendable {
    case sequence   // ;
    case and        // &&
    case or         // ||
}

public enum RedirectionType: Equatable, Sendable {
    case stdin
    case stdoutOverwrite
    case stdoutAppend
}

public struct Redirection: Equatable, Sendable {
    public let type: RedirectionType
    public let target: String

    public init(type: RedirectionType, target: String) {
        self.type = type
        self.target = target
    }
}

public struct ParsedCommand: Equatable, Sendable {
    public let name: String
    public let arguments: [String]
    public let redirections: [Redirection]
    public let assignments: [String: String]

    public init(
        name: String,
        arguments: [String],
        redirections: [Redirection] = [],
        assignments: [String: String] = [:]
    ) {
        self.name = name
        self.arguments = arguments
        self.redirections = redirections
        self.assignments = assignments
    }
}

public struct Pipeline: Equatable, Sendable {
    public let commands: [ParsedCommand]

    public init(commands: [ParsedCommand]) {
        self.commands = commands
    }
}

public struct ChainItem: Equatable, Sendable {
    public let pipeline: Pipeline
    public let nextOperator: ChainOperator?

    public init(pipeline: Pipeline, nextOperator: ChainOperator?) {
        self.pipeline = pipeline
        self.nextOperator = nextOperator
    }
}

/// Tokenizes and parses shell command lines into pipelines, redirections, and chained commands.
public enum ShellParser {
    private enum Token: Equatable {
        case word(String, quoted: Bool)
        case pipe
        case semicolon
        case andAnd
        case orOr
        case redirectOut
        case redirectAppend
        case redirectIn
    }

    public static func parse(
        _ input: String,
        environment: [String: String],
        fileSystem: SandboxFileSystem,
        currentDirectory: URL
    ) throws -> [ChainItem] {
        let tokens = try tokenize(input, environment: environment)
        if tokens.isEmpty { return [] }

        var items: [ChainItem] = []
        var currentPipelineCommands: [ParsedCommand] = []
        var currentWords: [(String, Bool)] = []
        var currentRedirections: [Redirection] = []
        var index = 0

        func flushCommand() throws {
            guard !currentWords.isEmpty else { return }

            var assignments: [String: String] = [:]
            var remainingWords: [(String, Bool)] = []
            var collectingAssignments = true

            for (word, quoted) in currentWords {
                if collectingAssignments && !quoted, let eqIndex = word.firstIndex(of: "=") {
                    let key = String(word[..<eqIndex])
                    if !key.isEmpty && key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) && !key.first!.isNumber {
                        let val = String(word[word.index(after: eqIndex)...])
                        assignments[key] = val
                        continue
                    }
                }
                collectingAssignments = false
                remainingWords.append((word, quoted))
            }

            if remainingWords.isEmpty && !assignments.isEmpty {
                currentPipelineCommands.append(
                    ParsedCommand(name: "__assign", arguments: [], redirections: currentRedirections, assignments: assignments)
                )
            } else if let first = remainingWords.first {
                var expandedArgs: [String] = []
                for (arg, quoted) in remainingWords.dropFirst() {
                    if quoted {
                        expandedArgs.append(arg)
                    } else {
                        expandedArgs.append(contentsOf: fileSystem.expandGlob(arg, currentDirectory: currentDirectory))
                    }
                }
                currentPipelineCommands.append(
                    ParsedCommand(
                        name: first.0,
                        arguments: expandedArgs,
                        redirections: currentRedirections,
                        assignments: assignments
                    )
                )
            }

            currentWords.removeAll()
            currentRedirections.removeAll()
        }

        while index < tokens.count {
            let token = tokens[index]
            switch token {
            case .word(let text, let quoted):
                currentWords.append((text, quoted))
            case .pipe:
                try flushCommand()
                if currentPipelineCommands.isEmpty {
                    throw ITermError.syntaxError("unexpected token `|'")
                }
            case .redirectOut, .redirectAppend, .redirectIn:
                guard index + 1 < tokens.count, case .word(let target, _) = tokens[index + 1] else {
                    throw ITermError.syntaxError("expected filename after redirection")
                }
                let type: RedirectionType = switch token {
                case .redirectOut: .stdoutOverwrite
                case .redirectAppend: .stdoutAppend
                case .redirectIn: .stdin
                default: .stdoutOverwrite
                }
                currentRedirections.append(Redirection(type: type, target: target))
                index += 1
            case .semicolon, .andAnd, .orOr:
                try flushCommand()
                if !currentPipelineCommands.isEmpty {
                    let op: ChainOperator = switch token {
                    case .semicolon: .sequence
                    case .andAnd: .and
                    case .orOr: .or
                    default: .sequence
                    }
                    items.append(ChainItem(pipeline: Pipeline(commands: currentPipelineCommands), nextOperator: op))
                    currentPipelineCommands.removeAll()
                }
            }
            index += 1
        }

        try flushCommand()
        if !currentPipelineCommands.isEmpty {
            items.append(ChainItem(pipeline: Pipeline(commands: currentPipelineCommands), nextOperator: nil))
        }

        return items
    }

    private static func tokenize(_ input: String, environment: [String: String]) throws -> [Token] {
        var tokens: [Token] = []
        var buffer = ""
        var hasBuffer = false
        var wasQuoted = false

        var idx = input.startIndex

        func flushBuffer() {
            if hasBuffer {
                tokens.append(.word(buffer, quoted: wasQuoted))
                buffer = ""
                hasBuffer = false
                wasQuoted = false
            }
        }

        while idx < input.endIndex {
            let ch = input[idx]

            // Skip comments at word boundary
            if ch == "#" && !hasBuffer {
                break
            }

            if ch.isWhitespace {
                flushBuffer()
                idx = input.index(after: idx)
                continue
            }

            if ch == "'" {
                hasBuffer = true
                wasQuoted = true
                idx = input.index(after: idx)
                var closed = false
                while idx < input.endIndex {
                    let c = input[idx]
                    if c == "'" {
                        closed = true
                        idx = input.index(after: idx)
                        break
                    }
                    buffer.append(c)
                    idx = input.index(after: idx)
                }
                if !closed {
                    throw ITermError.syntaxError("unterminated single quote")
                }
                continue
            }

            if ch == "\"" {
                hasBuffer = true
                wasQuoted = true
                idx = input.index(after: idx)
                var closed = false
                while idx < input.endIndex {
                    let c = input[idx]
                    if c == "\"" {
                        closed = true
                        idx = input.index(after: idx)
                        break
                    }
                    if c == "\\" {
                        let next = input.index(after: idx)
                        if next < input.endIndex {
                            let escaped = input[next]
                            switch escaped {
                            case "n": buffer.append("\n")
                            case "t": buffer.append("\t")
                            case "\"", "\\", "$": buffer.append(escaped)
                            default:
                                buffer.append("\\")
                                buffer.append(escaped)
                            }
                            idx = input.index(after: next)
                            continue
                        }
                    }
                    if c == "$" {
                        let (expanded, nextIdx) = expandVariable(in: input, from: idx, environment: environment)
                        buffer.append(expanded)
                        idx = nextIdx
                        continue
                    }
                    buffer.append(c)
                    idx = input.index(after: idx)
                }
                if !closed {
                    throw ITermError.syntaxError("unterminated double quote")
                }
                continue
            }

            if ch == "\\" {
                hasBuffer = true
                let next = input.index(after: idx)
                if next < input.endIndex {
                    buffer.append(input[next])
                    idx = input.index(after: next)
                } else {
                    idx = next
                }
                continue
            }

            if ch == "$" {
                hasBuffer = true
                let (expanded, nextIdx) = expandVariable(in: input, from: idx, environment: environment)
                buffer.append(expanded)
                idx = nextIdx
                continue
            }

            if ch == "|" {
                flushBuffer()
                let next = input.index(after: idx)
                if next < input.endIndex && input[next] == "|" {
                    tokens.append(.orOr)
                    idx = input.index(after: next)
                } else {
                    tokens.append(.pipe)
                    idx = next
                }
                continue
            }

            if ch == "&" {
                let next = input.index(after: idx)
                if next < input.endIndex && input[next] == "&" {
                    flushBuffer()
                    tokens.append(.andAnd)
                    idx = input.index(after: next)
                    continue
                }
            }

            if ch == ";" {
                flushBuffer()
                tokens.append(.semicolon)
                idx = input.index(after: idx)
                continue
            }

            if ch == ">" {
                flushBuffer()
                let next = input.index(after: idx)
                if next < input.endIndex && input[next] == ">" {
                    tokens.append(.redirectAppend)
                    idx = input.index(after: next)
                } else {
                    tokens.append(.redirectOut)
                    idx = next
                }
                continue
            }

            if ch == "<" {
                flushBuffer()
                tokens.append(.redirectIn)
                idx = input.index(after: idx)
                continue
            }

            hasBuffer = true
            buffer.append(ch)
            idx = input.index(after: idx)
        }

        flushBuffer()
        return tokens
    }

    private static func expandVariable(
        in input: String,
        from dollarIdx: String.Index,
        environment: [String: String]
    ) -> (String, String.Index) {
        let afterDollar = input.index(after: dollarIdx)
        guard afterDollar < input.endIndex else {
            return ("$", afterDollar)
        }

        let nextChar = input[afterDollar]
        if nextChar == "?" {
            return (environment["?"] ?? "0", input.index(after: afterDollar))
        }

        if nextChar == "{" {
            var cursor = input.index(after: afterDollar)
            var name = ""
            while cursor < input.endIndex && input[cursor] != "}" {
                name.append(input[cursor])
                cursor = input.index(after: cursor)
            }
            if cursor < input.endIndex && input[cursor] == "}" {
                cursor = input.index(after: cursor)
                return (environment[name] ?? "", cursor)
            }
            return ("${" + name, cursor)
        }

        if nextChar.isLetter || nextChar == "_" {
            var cursor = afterDollar
            var name = ""
            while cursor < input.endIndex {
                let c = input[cursor]
                if c.isLetter || c.isNumber || c == "_" {
                    name.append(c)
                    cursor = input.index(after: cursor)
                } else {
                    break
                }
            }
            return (environment[name] ?? "", cursor)
        }

        return ("$", afterDollar)
    }
}
