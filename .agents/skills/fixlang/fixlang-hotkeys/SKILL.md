---
name: fixlang-hotkeys
description: Use when editing FixLang global shortcuts or resolving binding conflicts.
---

# FixLang hotkeys

Start in `native/profiles.blood` for `bindings` and `transforms.blood` for preset defaults. Match shortcut strings to the Carbon parser in `shortcuts.m`. Keep profile cycling and temporary combo cancellation separate.

In `events.blood`, compare old and new bindings, register changes, and roll back preferences and registrations on a new conflict or failed save. Preserve existing unavailable shortcuts and report their names. Use synthetic conflicts and test pending field edits. Smoke skips real global registration.
