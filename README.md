# iTerm — iOS Terminal Emulator

**Your Terminal. Your iPhone.**

iTerm is a native iOS terminal emulator built with **Swift** and **SwiftUI**, combining the visual polish of **macOS Terminal** with a real sandboxed command-line environment and Termux-inspired package manager (`pkg`).

## Identity

- **Application Name:** `iTerm`
- **Bundle Identifier:** `com.maftuh.iterm`
- **Platform:** iOS 16.0+
- **Language / UI:** Swift 5.9 / SwiftUI

## Modular Architecture

All core systems are separated into clean Swift Package targets under `Sources/`, consumed by the `iTermApp/` iOS target:

- `AppCore` — Identity, errors, ANSI models, cancellation & process tracking
- `SettingsManager` — Persistent themes, font family/size, cursor style, shell, history, and scrollback
- `FileSystem` — Real iOS sandbox filesystem (`$HOME`, `$PREFIX`, `$TMPDIR`) with POSIX-like permissions & globbing
- `ShellInterpreter` — Lexer & parser for quoting, variables, pipelines (`|`), chains (`&&`, `||`, `;`), and redirections (`>`, `>>`, `<`)
- `CommandRegistry` — 22+ built-in commands (`ls`, `cd`, `pwd`, `mkdir`, `touch`, `rm`, `cp`, `mv`, `cat`, `echo`, `grep`, `find`, `chmod`, `whoami`, `uname`, `ps`, `clear`, `history`, `env`, `export`, `which`, `help`, plus `head`, `tail`, `wc`, `tree`, `date`, `sleep`, `kill`)
- `TerminalEngine` — ANSI/VT100 parser (16/256/24-bit color), scrollback buffer, history, tab auto-completion
- `PackageManager` — Termux-style `pkg` CLI & catalog (`python3`, `nodejs`, `git`, `openssh`, `curl`, `wget`, `sqlite`, `vim`, `nano`)
- `SessionManager` — Multi-tab terminal sessions
- `TerminalKeyboard` — Custom iOS accessory toolbar (`ESC`, `TAB`, `CTRL`, `ALT`, `^C`, `^D`, `^L`, symbols, arrow keys)
- `TerminalUI` — macOS-style window header with traffic lights, tabs, blinking cursor, and syntax highlighting

## iOS Sandbox & Runtime Compatibility

- **Real Filesystem:** Operates on the app's real sandbox (`Documents/home`, `Documents/usr`, `tmp`) with `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` enabled for iOS Files app integration.
- **No `fork()`/`execve()` or unsigned Linux ELF binaries:** In accordance with iOS security policy, shell execution runs in-process via `ShellInterpreter` and `CommandRegistry`, while installed packages use native iOS frameworks (`JavaScriptCore` for `node`, `libsqlite3` for `sqlite3`, `URLSession` for `curl`/`wget`, pure-Swift `git`, and an integrated editor for `nano`/`vim`).

## Building in Xcode (macOS)

1. Open `iTerm.xcodeproj` in Xcode 15+ (or regenerate via `xcodegen generate` using `project.yml`).
2. Select an iPhone Simulator or iOS device target.
3. Press **Run (`Cmd+R`)**.
4. Run unit tests with `swift test` or `Cmd+U` in Xcode.
