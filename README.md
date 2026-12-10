# MacTweaks

A lightweight, native macOS menu bar utility written in Swift and SwiftUI that fixes two everyday macOS annoyances:

1. **Dock Lock** — Keep the Dock anchored to a single display in multi-monitor setups so it never jumps unexpectedly to another screen.
2. **New File & New Folder in Finder** — Quickly create new files (with customizable extensions) and folders directly in Finder, including inside **iCloud Drive / Desktop / Documents**.

---

## Features

### Lock the Dock
- Prevents the Dock from jumping to non-anchor displays by holding the cursor 3 pt off the Dock edge (`bottom`, `left`, or `right`).
- Automatically detects passages between adjacent or stacked displays so cursor movement between monitors is never blocked.
- Identifies displays by persistent UUID (survives reboots and cable reconnects).
- Automatically moves the Dock to the newly chosen anchor display when you switch screens in the menu bar panel.

### New File & New Folder in Finder
- **Finder Context Menu (`FinderSync` extension):** Adds **New File ▸ `.txt` / `.md` / `.json` / `.html` / `.sh` / `.py` …** and **New Folder** to right-click menus in local folders.
- **Finder Shortcut (`⌥⌘N`):** Active only while Finder is frontmost. Pops up a quick creation menu at the cursor and works **everywhere** — including **iCloud Drive**, **Desktop**, and **Documents** (where macOS restricts third-party `FinderSync` extensions).
- **macOS Services:** Adds **MacTweaks: New File…** and **MacTweaks: New Folder** when right-clicking a folder or file (works in iCloud Drive too).
- **Customizable File Types:** Toggle default extensions on/off or add your own custom extensions from the menu bar panel. Newly created items are automatically named uniquely (`untitled.txt`, `untitled 2.txt`, …) and selected in Finder.

### Menu Bar Utility
- Runs quietly in the menu bar (`LSUIElement`, no Dock icon).
- Built-in **Open at Login** toggle (`SMAppService`).

---

## Requirements

- **macOS 13.0 (Ventura)** or later.
- To build from source: **Xcode Command Line Tools** (`xcode-select --install`). Full Xcode is not required.

---

## Installation

### Option 1: From a `.dmg` Installer
1. Open `MacTweaks.dmg` and drag **MacTweaks.app** into **Applications**.
2. If the build is not notarized by Apple, macOS Gatekeeper may block the app or its embedded Finder extension. Run this once in Terminal to clear the quarantine flag and launch the app:
   ```bash
   xattr -dr com.apple.quarantine /Applications/MacTweaks.app && open /Applications/MacTweaks.app
   ```

### Option 2: Build & Install from Source
```bash
git clone https://github.com/ricardodepuga/mac_tweaks.git
cd mac_tweaks
./scripts/build-app.sh
cp -R build/MacTweaks.app /Applications/
open /Applications/MacTweaks.app
```

To package a drag-and-drop `.dmg` installer at `build/MacTweaks.dmg`:
```bash
./scripts/build-dmg.sh
```

> **Optional — Developer ID Signing & Notarization:**
> If you have an Apple Developer ID Application certificate and a `notarytool` keychain profile, you can produce a notarized `.dmg` with:
> ```bash
> CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
> NOTARY_PROFILE="your-notary-profile" \
> ./scripts/build-dmg.sh
> ```
> For local rebuilds without an Apple Developer account, creating a self-signed code-signing certificate named `DockLock Local Signing` in Keychain Access keeps macOS Accessibility permissions intact across rebuilds.

---

## First-Time Setup & Usage

Click the wrench-and-screwdriver icon in the menu bar to open the **MacTweaks** panel:

1. **Accessibility Permission (required for Dock Lock):**
   - Click **Open Settings…** in the panel (or go to **System Settings → Privacy & Security → Accessibility**) and enable **MacTweaks**.
   - Select your anchor display under **Keep the Dock on**.
2. **Finder Extension (for right-click in local folders):**
   - Click **Enable…** in the panel (or go to **System Settings → General → Login Items & Extensions → Finder Extensions**) and enable **MacTweaks New File & Folder**.
3. **Finder Shortcut (`⌥⌘N`, works everywhere including iCloud Drive):**
   - Enabled by default (**Finder shortcut (⌥⌘N)** in the panel).
   - Press `⌥⌘N` while Finder is active. On first use, click **Allow** when macOS asks for Automation permission so MacTweaks can read the active Finder folder.
4. **macOS Services (right-click on folders/files, including iCloud Drive):**
   - Right-click any folder or file in Finder and look for **MacTweaks: New File…** / **MacTweaks: New Folder** at the bottom of the menu or under **Services**.
   - If not visible, enable them in **System Settings → Keyboard → Keyboard Shortcuts → Services → Files and Folders**.

> **Why `⌥⌘N` and Services in addition to the Finder extension?**
> Modern macOS suppresses third-party `FinderSync` extensions inside File Provider–managed folders (such as iCloud Drive, iCloud Desktop & Documents, Google Drive, and OneDrive). The `⌥⌘N` shortcut and macOS Services work seamlessly in those folders too.

---

## Development & Testing

### Project Layout
- `Sources/MacTweaks/` — Menu bar SwiftUI app, `AppState`, `EventTapManager`, `DockMover`, `ScreenManager`, `NewItemBridge`, and `FinderQuickCreate`.
- `Sources/DockLockCore/` — Pure, testable display/edge geometry logic (`DockGeometry`).
- `Sources/NewItemCore/` — Shared IPC payload encoding/decoding, file-type sanitization, and unique file naming (`NewItem`).
- `Extensions/FinderExtension/` — Sandboxed `FinderSync` app extension (`MacTweaksFinder.appex`).
- `Tests/` — Unit tests for `DockLockCore` and `NewItemCore`.
- `scripts/` — Build (`build-app.sh`, `build-dmg.sh`), test (`test.sh`), and icon generator (`make-icon.swift`).

### Running Tests
```bash
./scripts/test.sh
```

### Regenerating the App Icon
```bash
swift scripts/make-icon.swift
```

### CI & Releases (GitHub Actions)
- **CI** (`.github/workflows/ci.yml`): runs plist/script checks, unit tests (`./scripts/test.sh`), and a release app build on every push or pull request to `main`.
- **Release** (`.github/workflows/release.yml`): runs automatically on every push/merge to `main` (and can also be triggered manually via *Run workflow* with an optional version tag like `v1.1.0`). It auto-increments the patch version (`v1.0.0`, `v1.0.1`, …), runs unit tests, builds `MacTweaks-<tag>.dmg` with a `.sha256` checksum, and publishes a GitHub Release.

---

## Uninstallation

1. Open the **MacTweaks** menu bar panel, uncheck **Open at Login**, and click **Quit** (or run `pkill -x MacTweaks`).
2. Disable the Finder extension and remove the app:
   ```bash
   pluginkit -e ignore -i local.mactweaks.MacTweaks.FinderExtension 2>/dev/null || true
   rm -rf /Applications/MacTweaks.app
   ```
3. *(Optional)* Remove saved preferences, extension container, and refresh the Services cache:
   ```bash
   defaults delete local.mactweaks.MacTweaks 2>/dev/null || true
   rm -rf ~/Library/Containers/local.mactweaks.MacTweaks.FinderExtension
   /System/Library/CoreServices/pbs -flush && /System/Library/CoreServices/pbs -update
   ```
4. *(Optional)* Remove **MacTweaks** from **System Settings → Privacy & Security → Accessibility** and **Automation**.
