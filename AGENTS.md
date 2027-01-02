# FixLang

FixLang is a native macOS menu-bar app. The application, tests, assets and packaging live in [native/](native/README.md). Use Blood 0.0.27, Apple Silicon, macOS 15+, Xcode Command Line Tools and Python 3.9+. Use a macOS 26+ SDK for the optional Apple Intelligence adapter.

## Work in the native package

- Run commands from `native/`. Use `blood guide` for syntax, `blood guide std` for signatures and `blood map --sig` before adding helpers. Check the package manifest and lock before changing dependencies.
- Start at `main.blood` and `events.blood`. Keep state and validation in Blood. `bridge.blood` defines the Mac service and worker payloads. `mac.m` drives the AppKit event loop, window lifecycle, Keychain and workers.
- Use `interface.blood`, `dashboard.blood` and `presets.blood` for views. Reuse `widgets.m`, `FLSelect.m`, `segments.m` and the controls in `popups.m`. Keep labels and accessibility text in English and Japanese. Check both locales, keyboard navigation and light and dark themes. Crop screenshots to the changed area.
- Keep preferences profile-scoped through `get` and `put`. Flush pending edits before switching views or profiles. Preserve rollback on conflicting shortcuts or failed saves. Refresh the menu bar and dashboard from the saved state.
- Use `pipeline.blood` and `transforms.blood` for transforms and custom presets that require input. Preserve combo questions for those presets. Keep provider validation, discovery, transport and parsing in `connections.blood`, `models.blood` and `providers*.blood`. Keep UI work on the main thread and slow requests off it.

## Protect user data

- Test with synthetic stores, temporary directories and loopback servers. Never use real credentials or modify a user's installed app, Keychain or history for a smoke test.
- Keep provider keys in Keychain, scoped to provider and profile. Never put credentials or drafts in process arguments, logs or profile exports. Use parameterized SQL through `history_sql.c`. Store app data under `~/Library/Application Support/fix-lang/native-v1/`.
- Preserve read-only migration of previous stores in `migration.m` and `legacy-*.m`. Stage a complete copy before activation. Never erase old data or reimport after a successful migration.
- Check blocked apps before reading selections. Keep selection limits, secret handling and focus checks intact. Never paste into a stale target.
- Suggestions in other apps use `inline*.blood`, `FLInline*.m` and `InlineModel.swift`. Keep the switch, app choices, selected model and cloud consent scoped to each profile. Check the active app and secure field before reading. Bound context, scan secrets, reserve cloud cost before sending and revalidate before insertion. Keep extra context off by default. For cloud suggestions, identify the recipient and send only sources explicitly enabled and writing instructions entered for that provider in the active profile. Never inherit local choices or instructions across providers. Require separate Screen Recording access for OCR and verify the focused window before capture. Keep style counters in memory without retaining examples. Read plain-text clipboard context only when enabled. Never insert suggestions via the clipboard or fall back to another provider.

## Build and verify

Run these checks in `native/` after a change. Use the native test engine for filesystem, SQLite and clock tests.

```sh
blood pkg fetch
git diff --exit-code HEAD -- package.lock
blood --frozen check
blood --frozen lint
blood --frozen test --engine native
./verify-migration.sh
./build.sh
python3 smoke.py
```

For a deliberate dependency update, review and commit the lock change. Run UI checks against the signed bundle with disposable data. Smoke tests skip actual global hotkeys, user apps and real provider requests. Report unverified behavior explicitly.

Edit `resources/prompts/*.md` and run `python3 embed-prompts.py`. Edit `resources/themes.json` and run `python3 themes.py`. Commit the generated `prompts.blood`, `themes.blood` and `legacy-themes.h` with their sources. The migration suite checks for drift.

## Ship only when requested

1. Use a `feature/*` or `fix/*` branch from `main` and Conventional Commits. Keep generated builds, local settings, scratch work, plans and credentials out of the PR. Review the scoped diff before committing.
2. Bump `package.blood` to a higher stable version. Match both version fields in `Info.plist`. Verify with `python3 version.py`. Keep the bundle identity `com.fixlang.app` and product name `FixLang.app`.
3. Run the checks above and `./package-dmg.sh`. Verify the arm64 DMG and `SHA256SUMS.txt` in `dist/`. Preserve ad-hoc signing. Never automate Gatekeeper or quarantine removal.
4. Merge the verified PR to `main`. CI and release share `.github/actions/native-release`. Confirm the public GitHub release, tag, DMG and checksum. Never move a published tag.
5. Dispatch `sync-fixlang.yml` in `anhdd-kuro/homebrew-tap`. Confirm `Casks/fixlang.rb` lists the released version and matching SHA-256. A published GitHub release alone does not confirm cask availability.
