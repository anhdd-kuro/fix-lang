---
name: fixlang-theme-mapping
description: Use when changing FixLang palettes, theme selection or legacy theme migration.
---

# FixLang theme mapping

Edit `native/resources/themes.json`, then run `python3 themes.py` from `native/`. Include both `themes.blood` and `legacy-themes.h`. Check the Blood default in `interface.blood` and preserve legacy mappings in `legacy-preferences.m`. Run `./verify-migration.sh`.

Check light and dark backgrounds, text contrast, focus rings and selected states across dashboard, tray and popups in English and Japanese. Use cropped captures with disposable data.
