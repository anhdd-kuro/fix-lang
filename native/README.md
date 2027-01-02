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
3. Select text in another app and press **Control+Shift+F** for Correction. Use **Control+Esc** to stop a running combo. A request already sent to a provider may still be billed.
4. Choose **Settings → Appearance** to switch from the default wine-red [Blood](https://uiuxskills.com/library/blood) palette to any of the 92 imported themes.

Close the dashboard with the red button or **Command+W** to hide FixLang from the Dock. Shortcuts stay active. Open **Overview** or **Settings** from the menu bar to bring back the dashboard and Dock icon. Choose **Quit FixLang** to exit.

Type in an open dropdown to filter its options. Use the arrow keys to move, Return to select or Escape to keep the previous value. In History, scrolling over short text or past the edge of a long entry scrolls the Preview pane.

Switches, range filters, dropdown selections, primary actions and charts use the current theme’s primary color. The Overview activity calendar always shows the past year. The range filter applies to totals, preset share and time series. Existing native installs keep the saved theme. Choose **Settings → Appearance → Use Blood** to switch.

## Suggestions in other apps

In **Settings → Autocomplete → Suggestions in other apps**, choose a model, grant **Accessibility** access and turn on **Suggest as you type**. Manually enable each app. Select TextEdit, Notes, Messages, Mail, Google Chrome or T3 Code, or choose **Add apps…** for other installed apps. Unchecking a custom app removes it. Security blocks take precedence. The menu-bar switch retains the profile’s model and app choices when turned off.

After at least three UTF-16 code units and a 350 ms typing pause, FixLang reads up to 512 UTF-16 code units before the caret. By default the caret must be at the end of the document with no selection. Secure input, detected marked text and suspected secrets suppress suggestions. Some input methods hide composition state.

FixLang is native and bundles no Electron runtime. For an allowed Electron app, FixLang requests Accessibility support from the app. Each editor must expose readable text ranges, a writable selected-text attribute and enough geometry to locate the caret through macOS Accessibility (AX). Support can vary between fields in the same app.

Press **Tab** for the next word, **Control+Tab** for the visible suggestion or **Esc** to dismiss. Ordinary typing, scrolling, changing focus or switching profiles invalidates an old suggestion. The overlay uses a temporary keyboard event tap while visible. If macOS cannot install the tap, no suggestion is shown. Acceptance writes the selected-text attribute at the verified insertion point. In Chromium editors that only expose text marker bounds, FixLang sends the accepted text as a Unicode key event to the verified app instead. There is no clipboard fallback.

- **Apple Intelligence** requires macOS 26 or later and a build with the macOS 26 SDK or later. Reopen the menu or Settings to refresh availability after macOS prepares the model.
- **Ollama and LM Studio** must use `127.0.0.1` or `localhost`. Use an offline model. The server can forward requests, for example through LM Link. FixLang cannot verify where a separate server runs inference.
- **OpenAI, Anthropic (Claude) and OpenRouter** require a connection in **General**. Refresh models, turn on **Allow cloud models** in **Autocomplete**, then select a model explicitly. The rewrite model does not carry over. Only connected models with known prices appear. OpenRouter uses catalog prices. Direct API estimates use built-in standard rates for [GPT-6 Luna](https://developers.openai.com/api/docs/models/gpt-6-luna), [GPT-5.4 nano](https://developers.openai.com/api/docs/models/gpt-5.4-nano), [GPT-5.4 mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini), [GPT-4.1 mini](https://developers.openai.com/api/docs/models/gpt-4.1-mini) and [Claude Haiku 4.5 / 5.5 and Sonnet 4.6 / 5.6](https://platform.claude.com/docs/en/about-claude/pricing).

Cloud providers share one daily estimate. The per-profile estimate defaults to USD 1 per local day. Set 0 to disable cloud suggestions. Each attempt reserves the request body byte count plus 128 input tokens and 96 output tokens at the selected model’s rates. Cancelled attempts count. This conservative estimate can stop suggestions early and cannot guarantee the final bill.

### Troubleshooting suggestions

If Accessibility is missing, FixLang asks macOS for access once per launch when suggestions are enabled. If macOS still rejects an updated build, remove FixLang from **System Settings → Privacy & Security → Accessibility** and add the exact app you are running again.

In **Logs**, search for `autocomplete` after typing in an enabled app. The log distinguishes edit monitoring, unavailable fields, Keychain access, budget checks, provider errors and displayed suggestions. Repeated events of the same kind are limited to one per minute. These entries contain fixed codes and timestamps, with no app names, drafts, API keys or response bodies. For Keychain errors, refresh the selected provider’s models in **General** to allow interactive access.

### Extra context

Each source starts off. Choose a model in **Settings → Autocomplete**, then enable individual sources under **Extra context**. Cloud requests include the text before the caret, any sources enabled for that provider and applicable instructions entered for it. Choices apply across selected apps in this profile. OpenAI, Anthropic and OpenRouter each have separate settings, shared by models of that provider. Switching back restores that provider’s choices. Local settings and instructions stay separate. Extra input counts toward the daily estimate.

- **Window** adds the app name, window title and nearby visible static text exposed by AX. Qwen3 1.7B uses the app name and window title only when nearby text is unavailable.
- **OCR** requires separate Screen Recording permission. Enable the switch to request access. If macOS denies access, allow FixLang in System Settings and retry. FixLang captures the verified focused window and runs on-device text recognition on a crop near the field. It skips OCR if it cannot identify the window. Only recognized text is included in requests.
- **Clipboard** accepts a single plain-text item up to 512 UTF-16 code units. If the clipboard is empty or unsupported, copy a short, harmless plain-text phrase and enable the switch again. On macOS 15.4 or later, choose **Always Allow** for FixLang in Pasteboard settings. Clipboard text can come from another app. Switching to a cloud model clears local Clipboard and OCR toggles. FixLang never pastes suggestions.
- **Text after the cursor** allows insertion mid-document and adds up to 160 UTF-16 code units after the caret.
- **Learn my style** uses per-app session counts of accepted suggestions, short suggestions and sentence endings. After three acceptances it can add a style hint. Turning learning off or quitting clears the counts.
- **Writing instructions** are saved in the profile for all selected apps or individual apps. Each field allows up to 512 UTF-16 code units.

#### Test Extra context locally

Test in a disposable macOS account. Use either the installed release (0.42.0 or later) or the signed `native/dist/FixLang.app` from [Build and run](#build-and-run). Both builds use the same app identity and data location.

1. Load `qwen3-1.7b` (Q4_K_M) in LM Studio and start its offline server. In **Settings → General**, connect to `127.0.0.1` on the server’s port and load models. FixLang uses the `/v1` API and requests `/v1/completions` for this model ID.
2. In **Autocomplete**, select the LM Studio model and enable only TextEdit. Grant Accessibility access and turn on **Suggest as you type**. In a new plain-text document, type “The next meeting is” and pause.
3. Enable **Use text after the cursor** under **Extra context**. Type “ on Friday.”, move the caret before that phrase and type “ scheduled”. If a suggestion appears, accept it and check that the existing ending remains intact.
4. Try one other source at a time with disposable text. For the clipboard test, copy a short plain-text phrase and check that accepting a suggestion leaves the clipboard unchanged. A model may ignore context or return no suggestion.

## Data and compatibility

The stable app keeps the bundle identifier `com.fixlang.app`. On first launch, it reads the Electron stores under `~/Library/Application Support/fix-lang/` and stages a private `native-v1` directory alongside them. A SQLite backup includes committed WAL rows. Missing history columns are added to the copy. Only daily `fixlang.jsonl` files are imported. A successful directory rename completes migration. Later launches never reimport old records, including history you have deleted.

The importer converts profiles, model catalogs and endpoints, preset shortcuts, inline combo questions, guard settings, appearance and language. The old default Vitesse Dark maps to Blood on import. Other saved themes are preserved. You can select Vitesse Dark again under **Settings → Appearance**. Keychain access may require approval. API keys and admin keys go into per-profile Keychain items. If a key cannot be transferred, retry or choose **Reconnect later** and enter the affected keys in Settings. If history or logs are damaged, you can retry or explicitly skip that data. The previous stores, encrypted files and the separate 0.39 preview remain on disk. Clearing data in the native app does not erase those older copies.

If a combo references a missing preset, replace that step in **Settings → Combos** to restore its shortcut. Custom presets that require input keep their saved combo questions.

Native profile exports use `fixlang-blood-v1` and exclude credentials, endpoints, model choices and security settings. Account usage reports, session details and Markdown support are more limited than in 0.38. Local models count as zero cost. PromptGen remains disabled in release builds.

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

The migration suite creates synthetic encrypted stores, a simulated Keychain and temporary SQLite files. The smoke test checks that pending edits commit before profile, provider and shortcut actions. It then runs the signed executable against a temporary loopback server. It checks discovery, masking, the combo sequence, cancellation state, custom preset input, SQLite persistence, preferences, inline key handling, synthetic Accessibility targets and context sources, loopback suggestions and 54 cropped dashboard, settings, tray and popup images in English and Japanese. It skips real credentials, global shortcut registration, cross-app paste and interaction with visible popups or the menu bar. Test those separately on a Mac before distribution.

To keep the UI crops, pass an empty directory to the executable.

```sh
crops="$(mktemp -d)"
'dist/FixLang.app/Contents/MacOS/FixLang' --smoke "$crops"
open "$crops"
```

Run `python3 embed-prompts.py` after editing `resources/prompts/*.md` and `python3 themes.py` after editing `resources/themes.json`. Commit the generated files `prompts.blood`, `themes.blood` and `legacy-themes.h`. The migration checks verify all three. The app runs without Python.

The bundled [Lexend font](https://github.com/google/fonts/tree/main/ofl/lexend) is distributed under the [SIL Open Font License](resources/Lexend-OFL.txt).
