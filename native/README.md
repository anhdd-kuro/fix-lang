# FixLang for macOS

<img src="resources/icon.svg" alt="Red F with a single drop" width="96" />

FixLang 0.40 runs without Electron, React, Node or a web view. Blood owns the app state, preferences, transformations, provider requests, history queries and dashboard content. Objective-C connects the app to AppKit, Carbon shortcuts, Accessibility, Keychain and worker processes. A C bridge binds SQLite parameters. The app uses the system curl executable for HTTPS and AWS request signing.

## Build and run

Use macOS 15 or later on Apple Silicon, Xcode Command Line Tools and Blood 0.0.27. Run these commands from the repository root.

```sh
cd native
blood pkg fetch
./build.sh
open 'dist/FixLang.app'
```

The build signs the app locally and verifies its signature. It does not install or notarize the app. Quit the Electron app before testing global shortcuts, since macOS assigns each shortcut to one app at a time.

1. Open **Settings → General**, choose a provider and load its models. For a local test, run Ollama or LM Studio on the configured host and port.
2. Allow Accessibility access for **FixLang** to read text and paste in other applications.
3. Select text in another app and press **Control+Shift+F** for Correction or **Control+Shift+A** for Ask AI. Use **Control+Esc** to stop a running combo. A request already sent to a provider may still be billed.
4. Choose **Settings → Appearance** to switch from the default wine-red [Blood](https://uiuxskills.com/library/blood) palette to any of the 92 imported themes.

Close the dashboard with the red button or **Command+W** to hide FixLang from the Dock. Shortcuts stay active. Open **Overview** or **Settings** from the menu bar to bring back the dashboard and Dock icon. Choose **Quit FixLang** to exit.

Type in an open dropdown to filter its options. Use the arrow keys to move, Return to select or Escape to keep the previous value. In History, scrolling over short text or past the edge of a long entry scrolls the Preview pane.

Switches, range filters, dropdown selections, primary actions and charts use the current theme’s primary color. The Overview activity calendar always shows the past year. The range filter applies to totals, preset share and time series. Existing native installs keep the saved theme. Choose **Settings → Appearance → Use Blood** to switch.

## Data and compatibility

The stable app keeps the bundle identifier `com.fixlang.app`. On first launch, it reads the Electron stores under `~/Library/Application Support/fix-lang/` and stages a private `native-v1` directory alongside them. A SQLite backup includes committed WAL rows. Missing history columns are added to the copy. Only daily `fixlang.jsonl` files are imported. A successful directory rename completes migration. Later launches never reimport old records, including history you have deleted.

The importer converts profiles, model catalogs and endpoints, preset shortcuts, inline combo questions, guard settings, appearance, language and autocomplete budgets. The old default Vitesse Dark maps to Blood on import. Other saved themes are preserved. You can select Vitesse Dark again under **Settings → Appearance**. Keychain access may require approval. API keys and admin keys go into per-profile Keychain items. If a key cannot be transferred, retry or choose **Reconnect later** and enter the affected keys in Settings. If history or logs are damaged, you can retry or explicitly skip that data. The previous stores, encrypted files and the separate 0.39 preview remain on disk. Clearing data in the native app does not erase those older copies.

Native profile exports use `fixlang-blood-v1` and exclude credentials, endpoints, model choices and security settings. Account usage reports, session details and Markdown support are more limited than in 0.38. Local models count as zero cost. Autocomplete needs a local model or a priced OpenRouter model for its daily cap. PromptGen remains disabled in release builds.

## Package a native release

Keep `package.json`, `native/package.blood` and both versions in `native/Info.plist` in sync. Run the verification commands below and then `./package-dmg.sh`. The script mounts the disk image, checks its architecture, signature, bundle ID and resources, and writes the DMG and checksum manifest under `dist/`. Merging a higher stable version to main publishes `v<version>` for `anhdd-kuro/tap/fixlang`. The native CI and release jobs share the same pinned Blood compiler and checks.

## Verify

Run from this directory with Python 3.9 or later and Node 24 available.

```sh
blood check
blood lint
blood test --engine native
./verify-migration.sh
./build.sh
python3 smoke.py
```

The migration suite creates synthetic encrypted stores, a simulated Keychain and temporary SQLite files. The smoke test checks that pending edits commit before profile, provider and shortcut actions. It then runs the signed executable against a temporary loopback server. It checks discovery, masking, the combo sequence, cancellation state, autocomplete, Ask AI, SQLite persistence, preferences and 44 cropped dashboard, settings, tray and popup images in English and Japanese. It skips real credentials, global shortcut registration, cross-app paste and interaction with visible popups or the menu bar. Test those separately on a Mac before distribution.

To keep the UI crops, pass an empty directory to the executable.

```sh
crops="$(mktemp -d)"
'dist/FixLang.app/Contents/MacOS/FixLang' --smoke "$crops"
open "$crops"
```

Run `python3 embed-prompts.py` after editing shared prompts. When the theme registry or manifest changes, run `python3 themes.py` and rebuild. Commit both generated files, `themes.blood` and `legacy-themes.h`. The migration checks verify that both match the registry. The app runs without Python.

The bundled [Lexend font](https://github.com/google/fonts/tree/main/ofl/lexend) is distributed under the [SIL Open Font License](resources/Lexend-OFL.txt).
