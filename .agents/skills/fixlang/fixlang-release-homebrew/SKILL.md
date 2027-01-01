---
name: fixlang-release-homebrew
description: Use when publishing FixLang, retrying a failed release or verifying the Homebrew tap and cask.
---

# FixLang release and Homebrew

Ship only on request. In `native/`, bump `package.blood` to a higher stable version and match both version fields in `Info.plist`. Run `python3 version.py`, the root AGENTS.md verification sequence and `./package-dmg.sh`. Check the arm64 DMG and `SHA256SUMS.txt` in `dist/`. Keep `FixLang.app`, `com.fixlang.app` and ad-hoc signing. Never automate Gatekeeper or quarantine removal.

## Publish and retry

Merge the verified PR into `main`. In `.github/workflows/release.yml`, prepare checks version ordering and ancestry and creates the tag. The release job uses `.github/actions/native-release` on `macos-15`.

A public release skips publication. If a build failed after tagging, a descendant push to main with the same version can resume the existing tag when its version matches. The release builds tagged source. Use a higher version for source fixes. Never move an existing tag.

Confirm the public release, tag on main, `FixLang-<version>-arm64.dmg` and checksum. Compare the asset digest with the checksum file.

## Sync anhdd-kuro/homebrew-tap

Dispatch `sync-fixlang.yml` after publication. Scheduled sync can lag by hours. Check `Casks/fixlang.rb` for the exact version and SHA-256. A no-op run can skip rendering and validation. A successful brew upgrade exit can also mean the tap still offers the installed version. Verify the installed bundle by path when checking an authorized upgrade. Other builds can share its bundle ID.

- Keep `scripts/sync-fixlang.mjs` and its contract test aligned. Write the rendered cask with `jq -je` to preserve its single trailing newline. Check staged whitespace.
- Use Ruby `#{version}` in the URL, a real SHA-256, arm64 followed by the macOS requirement, then a blank line before `app "FixLang.app"`.
- Run `brew style --cask`, `brew audit --cask` and `brew fetch --cask` with the registered token `anhdd-kuro/tap/fixlang`. Bare file paths can fail. Remove only the temporary CI tap link before the isolated install smoke step.
