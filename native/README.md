# FixLang for macOS

<img src="resources/icon.svg" alt="Red F with a single drop" width="96" />

FixLang is a native Blood package. Blood owns the app state, preferences, transformations, provider requests, history queries and dashboard content. Objective-C connects the app to AppKit, Carbon shortcuts, Accessibility, Keychain and worker processes. A C bridge binds SQLite parameters. Provider workers use system curl for HTTPS and AWS request signing. Inline suggestions use a separate ephemeral URL session or the optional Swift adapter.

## Build and run

Use macOS 15 or later on Apple Silicon, Xcode Command Line Tools and Blood 0.0.27. Run these commands from the repository root.

```sh
cd native
blood pkg fetch
./build.sh
open 'dist/FixLang.app'
```

The build signs the app locally and verifies its signature. It does not install or notarize the app. Quit any installed copy of FixLang before testing global shortcuts, since macOS assigns each shortcut to one app at a time.

1. Open **Settings → General**, choose a provider and load its models. For a local test, run Ollama or LM Studio on the configured host and port.
2. Allow Accessibility access for **FixLang** to read text and paste in other applications.
3. Select text in another app and press **Control+Shift+F** for Correction or **Control+Shift+A** for Ask AI. Use **Control+Esc** to stop a running combo. A request already sent to a provider may still be billed.
4. Choose **Settings → Appearance** to switch from the default wine-red [Blood](https://uiuxskills.com/library/blood) palette to any of the 92 imported themes.

Close the dashboard with the red button or **Command+W** to hide FixLang from the Dock. Shortcuts stay active. Open **Overview** or **Settings** from the menu bar to bring back the dashboard and Dock icon. Choose **Quit FixLang** to exit.

Type in an open dropdown to filter its options. Use the arrow keys to move, Return to select or Escape to keep the previous value. In History, scrolling over short text or past the edge of a long entry scrolls the Preview pane.

Switches, range filters, dropdown selections, primary actions and charts use the current theme’s primary color. The Overview activity calendar always shows the past year. The range filter applies to totals, preset share and time series. Existing native installs keep the saved theme. Choose **Settings → Appearance → Use Blood** to switch.

## Suggestions in other apps

**Settings → Autocomplete** has separate controls for Ask AI and other apps. Use the menu-bar switch and model picker for suggestions in other apps. If you turn it on without a model, an allowed app or Accessibility permission, FixLang opens **Settings → Autocomplete**. The menu shows the next setup step or a reached daily limit. Turning the switch off retains your model and apps. Use the button beside the model picker to select TextEdit, Notes, Messages or Mail, or use **Add apps…** to enable other installed apps. Unchecking a custom app removes it from the list. The Security block list takes precedence. The feature requires Accessibility permission. Build with the macOS 26 SDK or later to include the optional Apple Intelligence adapter. The app still runs on macOS 15.

After a short typing pause, FixLang reads up to 512 UTF-16 code units immediately before the caret. Only writable, focused Accessibility text fields and text areas with an empty selection at the end of the document qualify. Some message composers and rich editors do not expose the required attributes. Secure input, detected marked text and detected secrets suppress suggestions. Input methods may not expose their composition state. Test with disposable text before using an unfamiliar editor or input method.

Press **Tab** for the next word, **Control+Tab** for the visible suggestion or **Esc** to dismiss. Ordinary typing, scrolling, changing focus or switching profiles invalidates an old suggestion. The overlay uses a temporary keyboard event tap while visible. If macOS cannot install the tap, no suggestion is shown. Acceptance writes only the selected-text attribute at the verified insertion point. There is no clipboard fallback.

- **Apple Intelligence** appears when the on-device model is ready at startup on macOS 26 or later. Relaunch after model setup. The operating system manages model downloads.
- **Ollama and LM Studio** must use `127.0.0.1` or `localhost`. Use an offline model. The server can forward requests, for example through LM Link. FixLang cannot verify where a separate server runs inference.
- **OpenRouter** requires separate consent and a model with known token prices. The per-profile estimate defaults to USD 1 per local day. Set 0 to disable cloud suggestions. Each attempt reserves the request body byte count plus 128 input tokens and 96 output tokens at catalog prices. Cancelled attempts count. This conservative estimate can stop suggestions early and cannot guarantee the final bill. Ask AI has its own limit.

## Data and compatibility

The stable app keeps the bundle identifier `com.fixlang.app`. On first launch, it reads the Electron stores under `~/Library/Application Support/fix-lang/` and stages a private `native-v1` directory alongside them. A SQLite backup includes committed WAL rows. Missing history columns are added to the copy. Only daily `fixlang.jsonl` files are imported. A successful directory rename completes migration. Later launches never reimport old records, including history you have deleted.

The importer converts profiles, model catalogs and endpoints, preset shortcuts, inline combo questions, guard settings, appearance, language and autocomplete budgets. The old default Vitesse Dark maps to Blood on import. Other saved themes are preserved. You can select Vitesse Dark again under **Settings → Appearance**. Keychain access may require approval. API keys and admin keys go into per-profile Keychain items. If a key cannot be transferred, retry or choose **Reconnect later** and enter the affected keys in Settings. If history or logs are damaged, you can retry or explicitly skip that data. The previous stores, encrypted files and the separate 0.39 preview remain on disk. Clearing data in the native app does not erase those older copies.

Native profile exports use `fixlang-blood-v1` and exclude credentials, endpoints, model choices and security settings. Account usage reports, session details and Markdown support are more limited than in 0.38. Local models count as zero cost. Autocomplete needs a local model or a priced OpenRouter model for its daily cap. PromptGen remains disabled in release builds.

## Package a native release

Set the version in `native/package.blood` and both version fields in `native/Info.plist`. Run `python3 version.py` from this directory to check them. Run the verification commands below and then `./package-dmg.sh`. The script mounts the disk image, checks its architecture, signature, bundle ID and resources, and writes the DMG and checksum manifest under `dist/`. Merging a higher stable version to main publishes `v<version>` for `anhdd-kuro/tap/fixlang`. The native CI and release jobs share the same pinned Blood compiler and checks.

## Verify

Run from this directory with Python 3.9 or later.

```sh
blood pkg fetch
blood --frozen check
blood --frozen lint
blood --frozen test --engine native
./verify-migration.sh
./build.sh
python3 smoke.py
```

The migration suite creates synthetic encrypted stores, a simulated Keychain and temporary SQLite files. The smoke test checks that pending edits commit before profile, provider and shortcut actions. It then runs the signed executable against a temporary loopback server. It checks discovery, masking, the combo sequence, cancellation state, autocomplete, Ask AI, SQLite persistence, preferences, inline key handling, synthetic Accessibility targets, loopback suggestions and 46 cropped dashboard, settings, tray and popup images in English and Japanese. It skips real credentials, global shortcut registration, cross-app paste and interaction with visible popups or the menu bar. Test those separately on a Mac before distribution.

To keep the UI crops, pass an empty directory to the executable.

```sh
crops="$(mktemp -d)"
'dist/FixLang.app/Contents/MacOS/FixLang' --smoke "$crops"
open "$crops"
```

Run `python3 embed-prompts.py` after editing `resources/prompts/*.md` and `python3 themes.py` after editing `resources/themes.json`. Commit the generated files `prompts.blood`, `themes.blood` and `legacy-themes.h`. The migration checks verify all three. The app runs without Python.

The bundled [Lexend font](https://github.com/google/fonts/tree/main/ofl/lexend) is distributed under the [SIL Open Font License](resources/Lexend-OFL.txt).
