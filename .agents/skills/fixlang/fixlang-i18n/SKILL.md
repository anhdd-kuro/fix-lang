---
name: fixlang-i18n
description: Use when editing FixLang English and Japanese labels, notices or accessibility text.
---

# FixLang i18n

Use `tr(s, en, ja)` in native Blood views, `dash_text` in the dashboard and the Japanese flag in AppKit controls. Keep action IDs, model references and stored values stable. Where a control returns a translated label, check the mapping back to its ID in `native/events.blood`.

Localize tooltips and accessibility labels too. Run `python3 smoke.py` from `native/` after building. Inspect cropped English and Japanese views for clipping, then check keyboard navigation and both theme modes.
