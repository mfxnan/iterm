import Foundation
import AppCore

/// Parses ANSI/VT100 escape sequences into styled `TerminalLine` values.
public final class ANSIParser {
    private var currentAttributes = TextAttributes.default

    public init() {}

    public func reset() {
        currentAttributes = .default
    }

    public func parse(_ rawText: String) -> (lines: [TerminalLine], shouldClear: Bool) {
        var shouldClear = false
        var lines: [TerminalLine] = []
        var currentSpans: [TerminalSpan] = []
        var buffer = ""

        func flushBuffer() {
            guard !buffer.isEmpty else { return }
            currentSpans.append(TerminalSpan(text: buffer, attributes: currentAttributes))
            buffer = ""
        }

        func commitLine() {
            flushBuffer()
            lines.append(TerminalLine(spans: currentSpans))
            currentSpans = []
        }

        var idx = rawText.startIndex
        while idx < rawText.endIndex {
            let ch = rawText[idx]

            if ch == "\n" {
                commitLine()
                idx = rawText.index(after: idx)
                continue
            }

            if ch == "\r" {
                let next = rawText.index(after: idx)
                if next < rawText.endIndex && rawText[next] == "\n" {
                    commitLine()
                    idx = rawText.index(after: next)
                } else {
                    // Carriage return overwrites current line
                    buffer = ""
                    currentSpans.removeAll()
                    idx = next
                }
                continue
            }

            if ch == "\u{001B}" {
                let next = rawText.index(after: idx)
                if next < rawText.endIndex && rawText[next] == "[" {
                    flushBuffer()
                    var cursor = rawText.index(after: next)
                    var params = ""
                    while cursor < rawText.endIndex {
                        let c = rawText[cursor]
                        if c.isLetter {
                            if c == "m" {
                                applySGR(params)
                            } else if c == "J" && (params == "2" || params == "3") {
                                shouldClear = true
                                lines.removeAll()
                                currentSpans.removeAll()
                            } else if c == "K" {
                                buffer = ""
                            }
                            cursor = rawText.index(after: cursor)
                            break
                        }
                        params.append(c)
                        cursor = rawText.index(after: cursor)
                    }
                    idx = cursor
                    continue
                }
            }

            buffer.append(ch)
            idx = rawText.index(after: idx)
        }

        flushBuffer()
        if !currentSpans.isEmpty {
            lines.append(TerminalLine(spans: currentSpans))
        }

        return (lines, shouldClear)
    }

    private func applySGR(_ paramString: String) {
        if paramString.isEmpty {
            currentAttributes = .default
            return
        }

        let codes = paramString.split(separator: ";").compactMap { Int($0) }
        if codes.isEmpty {
            currentAttributes = .default
            return
        }

        var i = 0
        while i < codes.count {
            let code = codes[i]
            switch code {
            case 0:
                currentAttributes = .default
            case 1:
                currentAttributes.isBold = true
            case 2:
                currentAttributes.isDim = true
            case 3:
                currentAttributes.isItalic = true
            case 4:
                currentAttributes.isUnderline = true
            case 7:
                currentAttributes.isInverse = true
            case 9:
                currentAttributes.isStrikethrough = true
            case 22:
                currentAttributes.isBold = false
                currentAttributes.isDim = false
            case 23:
                currentAttributes.isItalic = false
            case 24:
                currentAttributes.isUnderline = false
            case 27:
                currentAttributes.isInverse = false
            case 29:
                currentAttributes.isStrikethrough = false
            case 30...37:
                currentAttributes.foreground = .indexed(UInt8(code - 30))
            case 38:
                if i + 2 < codes.count && codes[i + 1] == 5 {
                    currentAttributes.foreground = .indexed(UInt8(clamping: codes[i + 2]))
                    i += 2
                } else if i + 4 < codes.count && codes[i + 1] == 2 {
                    let r = UInt8(clamping: codes[i + 2])
                    let g = UInt8(clamping: codes[i + 3])
                    let b = UInt8(clamping: codes[i + 4])
                    currentAttributes.foreground = .rgb(TerminalRGB(red: r, green: g, blue: b))
                    i += 4
                }
            case 39:
                currentAttributes.foreground = .default
            case 40...47:
                currentAttributes.background = .indexed(UInt8(code - 40))
            case 48:
                if i + 2 < codes.count && codes[i + 1] == 5 {
                    currentAttributes.background = .indexed(UInt8(clamping: codes[i + 2]))
                    i += 2
                } else if i + 4 < codes.count && codes[i + 1] == 2 {
                    let r = UInt8(clamping: codes[i + 2])
                    let g = UInt8(clamping: codes[i + 3])
                    let b = UInt8(clamping: codes[i + 4])
                    currentAttributes.background = .rgb(TerminalRGB(red: r, green: g, blue: b))
                    i += 4
                }
            case 49:
                currentAttributes.background = .default
            case 90...97:
                currentAttributes.foreground = .indexed(UInt8(code - 90 + 8))
            case 100...107:
                currentAttributes.background = .indexed(UInt8(code - 100 + 8))
            default:
                break
            }
            i += 1
        }
    }
}
