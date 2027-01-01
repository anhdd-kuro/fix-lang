# FixLang Blood for macOS

<img src="resources/icon.svg" alt="Red F with a drop hanging from its underline" width="96" />

This preview runs without Electron, React, Node or a web view. Blood owns the app state, preferences, transformations, provider requests, history queries and dashboard content. Objective-C connects the app to AppKit, Carbon shortcuts, Accessibility, Keychain and worker processes. A C bridge binds SQLite parameters. The app uses the system curl executable for HTTPS and AWS request signing.

## Build and run

Use macOS 15 or later on Apple Silicon, Xcode Command Line Tools and Blood 0.0.27. Run these commands from the repository root.

```sh
cd native
./build.sh
open 'dist/FixLang Blood.app'
```

The build signs the app locally and verifies its signature. It does not install or notarize the app. Quit the Electron app before testing global shortcuts, since macOS assigns each shortcut to one app at a time.

1. Open **Settings → General**, choose a provider and load its models. For a local test, run Ollama or LM Studio on the configured host and port.
2. Allow Accessibility access for **FixLang Blood** to read text and paste in other applications.
3. Select text in another app and press **Control+Shift+F** for Correction or **Control+Shift+A** for Ask AI. Use **Control+Esc** to stop a running combo. A request already sent to a provider may still be billed.
4. Choose **Settings → Appearance** to switch from the default wine-red [Blood](https://uiuxskills.com/library/blood) palette to any of the 92 imported themes.

## Data and compatibility

The bundle identifier is `com.fixlang.blood`. Profiles, history and logs live under `~/Library/Application Support/FixLang Blood/`. Credentials use the macOS Keychain. History stores text locally, and all native profiles share it. The preview leaves the 0.38.0 installation and its data untouched. Use **History → Import FixLang 0.38 history** once to add the old text, results and session details alongside existing native entries. The option appears on the first unfiltered page when the source database is available. The import opens that database read-only and leaves its records intact. Reconnect providers in the preview. Profile transfer accepts the native `fixlang-blood-v1` format and excludes credentials, endpoints, model choices and security settings.

The dashboard includes Overview, History, Models, Usage, Logs, Security, About and Settings. The preview has narrower account usage reports, session detail and Markdown support than 0.38.0. Local models count as zero cost. Cloud cost estimates use OpenRouter catalog prices. Autocomplete requires a local model or a priced OpenRouter model to track the daily limit. The optional PromptGen build and Homebrew in-app updater are unavailable here. The releases link opens the matching Blood release on GitHub.

## Package a native release

Keep the version in `package.blood` and `Info.plist` identical. Run the verification commands below and then `./package-dmg.sh`. The script mounts the disk image, checks its architecture, signature, bundle ID and resources, and writes the DMG and checksum manifest under `dist/`. Native releases use `blood-v<version>` tags and a separate `anhdd-kuro/tap/fixlang-blood` cask. The Electron release workflow only handles `v<version>`.

## Verify

Run from this directory with Python 3.9 or later available for the smoke test.

```sh
blood check
blood lint
blood test --engine native
./build.sh
python3 smoke.py
```

The smoke test checks that pending edits commit before profile, provider and shortcut actions. It then runs the signed executable against a temporary loopback server. It checks discovery, masking, the combo sequence, cancellation state, autocomplete, Ask AI, SQLite persistence, preferences and 38 cropped dashboard, settings, tray and popup images in English and Japanese. It skips real credentials, global shortcut registration, cross-app paste and interaction with visible popups or the menu bar. Test those separately on a Mac before distribution.

To keep the UI crops, pass an empty directory to the executable.

```sh
crops="$(mktemp -d)"
'dist/FixLang Blood.app/Contents/MacOS/FixLangBlood' --smoke "$crops"
open "$crops"
```

After editing the shared prompt sources or the generated theme manifest, run `python3 embed-prompts.py` or `python3 themes.py` respectively and rebuild. The generated Blood modules are checked in so Python is unnecessary at runtime.
