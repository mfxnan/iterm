# Handoff: iTerm — iOS Terminal Emulator

- **Tanggal:** 2026-12-15
- **Repository:** `https://github.com/mfxnan/iterm`
- **Branch:** `main`
- **Identitas Aplikasi:** `iTerm` (`com.maftuh.iterm`) — *"Your Terminal. Your iPhone."*

---

## 1. Tujuan & Konteks Awal

Membangun aplikasi terminal emulator native iOS bernama **iTerm** (Swift + SwiftUI, iOS 16.0+) yang menggabungkan pengalaman visual **macOS Terminal** (dark mode / pure black, traffic lights, multi-tab, font monospace, syntax highlighting, kursor berkedip) dengan kemampuan command-line bergaya **Termux** (shell interaktif, filesystem sandbox nyata, command history, auto-completion, custom keyboard toolbar, file manager terintegrasi dengan iOS Files, serta package manager `pkg`).

Selain kode sumber, user juga meminta agar proyek di-push ke GitHub dan menghasilkan file `.ipa` (unsigned) agar dapat di-install langsung ke iPhone melalui **SideStore**.

---

## 2. Keputusan Teknis & Desain

1. **Arsitektur Modular (Swift Package + iOS App Target):**
   - Core aplikasi dipisah menjadi 10 target Swift Package di `Sources/` dan didefinisikan di `Package.swift`, lalu dikonsumsi oleh target iOS `iTermApp/` via `iTerm.xcodeproj` & `project.yml` (XcodeGen).
   - Alasan: memisahkan logika shell/engine dari UI agar core logic bisa diuji dengan `swift test` di macOS sekaligus mudah dikembangkan per modul.

2. **Kepatuhan Sandbox iOS (Tanpa `fork()`/`execve()` atau Binary Linux Unsigned):**
   - Karena iOS melarang aplikasi mengunduh dan mengeksekusi binary unsigned dari internet (kebijakan *W^X* & *code signing*), shell dan perintah dijalankan **in-process** melalui `ShellInterpreter` + `CommandRegistry`.
   - Filesystem menggunakan sandbox nyata aplikasi (`Documents/home`, `Documents/usr`, `tmp`) dan mengaktifkan `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` di `iTermApp/Info.plist` agar langsung terbaca di aplikasi **Files** iOS.
   - Paket pada `PackageManager` (`pkg`) menggunakan framework native/pure-Swift yang kompatibel iOS:
     - `nodejs` (`node`/`js`) → Apple `JavaScriptCore`
     - `sqlite` (`sqlite3`) → system `libsqlite3`
     - `curl` & `wget` → `URLSession`
     - `git` → engine pure-Swift lokal (`init`, `status`, `add`, `commit`, `log`, `branch`)
     - `nano` / `vim` / `vi` → membuka `FileEditorView` terintegrasi
     - `openssh` → `ssh-keygen` lokal ke `~/.ssh`
     - `python3` → evaluator ringan + hook integrasi untuk menautkan `Python.xcframework` jika dibutuhkan.

3. **Build `.ipa` via GitHub Actions (`macos-15`):**
   - Karena environment Remote Agent berjalan di Linux Ubuntu 24.04 tanpa Xcode/iOS SDK, pipeline `.github/workflows/build-ipa.yml` dibuat untuk menjalankan `swift test`, `xcodegen generate`, `xcodebuild build` (`CODE_SIGNING_ALLOWED=NO`), mengemas `Payload/iTerm.app` menjadi `iTerm.ipa`, dan mempublikasikannya ke **GitHub Releases**.

---

## 3. Perubahan & File Terkait

### Konfigurasi Proyek & CI
- `Package.swift` — Definisi 10 modul library + target unit test `iTermTests`.
- `project.yml` — Spesifikasi XcodeGen untuk target iOS `iTerm` (`com.maftuh.iterm`).
- `iTerm.xcodeproj/project.pbxproj` & `iTerm.xcodeproj/xcshareddata/xcschemes/iTerm.xcscheme` — Proyek & scheme Xcode.
- `.github/workflows/build-ipa.yml` — Workflow macOS-15 untuk test, build unsigned `iTerm.ipa`, dan publish ke GitHub Releases.
- `.gitignore` — Mengabaikan `.DS_Store`, `.build/`, `.swiftpm/`, `DerivedData/`, `*.xcuserdatad/`.
- `README.md` — Dokumentasi arsitektur, kompatibilitas iOS, dan cara build.

### Modul Core (`Sources/`)
- `Sources/AppCore/` (`AppIdentity.swift`, `ProcessModels.swift`, `TerminalModels.swift`) — Identitas aplikasi, error `ITermError`, model ANSI (`ANSIColor`, `TextAttributes`, `TerminalSpan`, `TerminalLine`), `CancellationToken`, `ProcessInfoRecord`.
- `Sources/SettingsManager/` (`SettingsManager.swift`, `TerminalTheme.swift`) — Pengaturan persisten (`UserDefaults`) & tema (`iTerm Pure Black`, `macOS Terminal Dark`, `Dracula`, `One Dark`, `macOS Terminal Light`).
- `Sources/FileSystem/SandboxFileSystem.swift` — Filesystem sandbox nyata (`$HOME`, `$PREFIX`, `$TMPDIR`), `chmod`, globbing `*`/`?`, dan publisher perubahan `didChange`.
- `Sources/ShellInterpreter/ShellParser.swift` — Lexer & parser untuk quoting, ekspansi `$VAR`/`$?`, globbing, pipeline `|`, chaining `;`/`&&`/`||`, dan redirection `>`/`>>`/`<`.
- `Sources/PackageManager/PackageManager.swift` — Katalog `pkg` (`python3`, `nodejs`, `git`, `openssh`, `curl`, `wget`, `sqlite`, `vim`, `nano`), resolusi dependensi, dan persistensi di `$PREFIX/var/lib/pkg/installed.json`.
- `Sources/CommandRegistry/` (`CommandProtocol.swift`, `CommandRegistry.swift`, `BuiltinFileCommands.swift`, `BuiltinSystemCommands.swift`, `PackageToolCommands.swift`) — Implementasi 22+ command dasar (`ls`, `cd`, `pwd`, `mkdir`, `touch`, `rm`, `cp`, `mv`, `cat`, `echo`, `grep`, `find`, `chmod`, `whoami`, `uname`, `ps`, `clear`, `history`, `env`, `export`, `which`, `help`, plus `head`, `tail`, `wc`, `tree`, `date`, `sleep`, `kill`, `pkg`, `node`, `sqlite3`, `curl`, `wget`, `git`, `python3`, `ssh-keygen`, `nano`, `vim`).
- `Sources/TerminalEngine/` (`ANSIParser.swift`, `TerminalEngine.swift`) — Parser ANSI 16/256/24-bit RGB, scrollback buffer, persistent history, Tab auto-completion, dan eksekusi pipeline.
- `Sources/SessionManager/SessionManager.swift` — Pengelolaan multi-tab sesi terminal & koordinasi editor file.
- `Sources/TerminalKeyboard/TerminalKeyboardToolbar.swift` — Toolbar di atas keyboard iOS (`ESC`, `TAB`, `CTRL`, `ALT`, `^C`, `^D`, `^L`, `/ - _ ~ | & ;`, `↑ ↓ ← →`) dengan haptic feedback.
- `Sources/TerminalUI/` (`MacOSWindowHeader.swift`, `TerminalView.swift`, `ThemeColorHelpers.swift`) — Header jendela macOS (lampu merah/kuning/hijau, tab bar), syntax highlighting input, dan kursor berkedip.

### Aplikasi iOS (`iTermApp/`) & Tests (`Tests/`)
- `iTermApp/iTermApp.swift`, `iTermApp/Info.plist`, `iTermApp/Assets.xcassets/` — Entry point aplikasi, konfigurasi bundle & iOS Files, serta aset warna/ikon.
- `iTermApp/Views/SplashScreenView.swift` & `iTermApp/Views/MainTabView.swift` — Splash screen & navigasi 4 tab utama (`Terminal`, `Files`, `Packages`, `Settings`).
- `iTermApp/Views/Files/` (`FileManagerView.swift`, `FileEditorView.swift`, `FilePreviewView.swift`) — File manager sandbox dengan CRUD, preview, editor, dan import/export iOS Files.
- `iTermApp/Views/Packages/PackagesView.swift` — UI katalog & instalasi paket.
- `iTermApp/Views/Settings/SettingsView.swift` — UI seluruh pengaturan aplikasi.
- `Tests/iTermTests/iTermCoreTests.swift` — Unit test untuk `SandboxFileSystem`, `ShellParser`, `ANSIParser`, `PackageManager`, dan `TerminalEngine`.

---

## 4. Status Terakhir

- **Selesai & Teruji:**
  - Seluruh 10 modul dan 4 halaman utama iOS (`Terminal`, `Files`, `Packages`, `Settings`) sudah diimplementasikan dan di-push ke `main`.
  - GitHub Actions run `#49132777925` (commit `9882de9`) **sukses penuh** pada `macos-15`:
    - `swift test` ✓
    - `xcodegen generate` ✓
    - `xcodebuild build` (Release, Unsigned iOS) ✓
    - `iTerm.ipa` (~558 KB) sudah terbit di GitHub Releases tag `v1.0.0-4`.
- **Belum Diimplementasikan / Keterbatasan Saat Ini:**
  - Belum ada **Local HTTP/TCP Server** (mis. `serve 8080` / `python3 -m http.server` / `node` `http.createServer` berbasis `Network.framework` `NWListener`).
  - Belum ada **SSH Client** interaktif untuk remote ke VPS/server lain (baru tersedia `ssh-keygen` lokal).
  - `python3` baru evaluator ringan; CPython penuh memerlukan linking `Python.xcframework`.
  - Pengujian UI langsung di Simulator/iPhone fisik belum dilakukan dari VM Linux (siap diuji oleh user via SideStore atau Xcode lokal).

---

## 5. Setup & Cara Menjalankan

### A. Install Langsung di iPhone (SideStore)
1. Unduh `iTerm.ipa` dari GitHub Releases (`v1.0.0-4` atau release terbaru).
2. Buka **SideStore** → tab **My Apps** → **`+`** → pilih `iTerm.ipa`.

### B. Build & Test Lokal (macOS + Xcode 15+)
1. Clone atau pull branch `main` dari repository GitHub.
2. Jalankan unit test core:
   ```bash
   swift test
   ```
3. (Opsional) Regenerasi proyek Xcode jika mengubah `project.yml`:
   ```bash
   brew install xcodegen
   xcodegen generate
   ```
4. Buka `iTerm.xcodeproj` di Xcode, pilih target Simulator iPhone atau perangkat iOS, lalu tekan **Run (`Cmd+R`)** atau **Test (`Cmd+U`)**.

---

## 6. Langkah Selanjutnya (Next Steps)

1. **Uji `iTerm.ipa` di iPhone** via SideStore (cek keyboard toolbar, auto-completion, `pkg install nodejs`/`sqlite`/`curl`, dan sinkronisasi tab Files dengan iOS Files app).
2. **Tambahkan App Icon 1024x1024** ke `iTermApp/Assets.xcassets/AppIcon.appiconset/` agar ikon aplikasi tampil penuh di Home Screen iPhone.
3. **(Opsional) Tambahkan Local HTTP Server (`NWListener`)** pada `CommandRegistry` (mis. `serve <port>` atau `python3 -m http.server`) untuk kebutuhan web server lokal selama app berada di foreground.
4. **(Opsional) Integrasikan `SwiftNIOSSH` & `Python.xcframework`** jika ingin dukungan `ssh` remote client penuh dan runtime Python 3 lengkap.
