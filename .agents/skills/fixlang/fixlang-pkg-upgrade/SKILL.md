---
name: fixlang-pkg-upgrade
description: Use when changing FixLang native dependencies or the Blood toolchain.
---

# FixLang pkg upgrade

Work in `native/`. Inspect `package.blood` and `package.lock`, then use `blood pkg` to resolve a deliberate change. Review and include the lock diff. For routine builds run `blood pkg fetch` and verify the lock stays unchanged.

For compiler changes align the pinned version and arm64 archive checksum in `.github/actions/native-release/action.yml` with the repository guides. Check FFI sources, frameworks and the optional Swift adapter. Run the frozen checks, native tests, migration, build and smoke sequence in the root AGENTS.md.
