---
name: fixlang-presets
description: Use when editing FixLang presets, combo steps or per-preset options.
---

# FixLang presets

Start in `native/transforms.blood` for IDs, names, default shortcuts, steps and prompt construction. Use `presets.blood` for settings and edits, `models.blood` for inheritance and `pipeline.blood` for execution. Keep IDs stable across renames, profile exports and migration.

Validate combo steps with `valid_combo`. Exercise missing questions, cancellation, guarded intermediate text and final output. Check shortcut conflicts and both locales. Regenerate embedded prompts if their source changes.
