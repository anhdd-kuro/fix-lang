---
name: fixlang-settings-writes
description: Use when editing FixLang settings controls, persistence or rollback.
---

# FixLang settings writes

Follow `native/widgets.m` through `FLFlushSettings` and `FLAction` in `mac.m` to `handle` in `events.blood`. Flush field editors before navigation, profile switches and dependent actions. Validate changes in Blood and use `get` and `put` for profile values.

Keep save failure and shortcut conflict rollback intact. Refresh the tray and dashboard from committed state. Exercise pending edits with `tests/edits.m` via `python3 smoke.py` from a signed native build using disposable data.
