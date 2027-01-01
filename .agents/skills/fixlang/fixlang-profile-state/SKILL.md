---
name: fixlang-profile-state
description: Use when editing FixLang profiles, switching, import or export.
---

# FixLang profile state

Read `native/state.blood` for `Preferences`, profile-scoped `get` and `put`, and Keychain `slot`. Keep keys and drafts out of exports. Use `profiles.blood` for switching and validation. Flush pending controls before changing the active profile.

Preserve save and binding rollback in `events.blood`. Clean up removed profile keys only after saving. Check that switching refreshes the tray, dashboard and inline configuration. Test two disposable profiles with distinct providers, shortcuts, app choices and budgets.
