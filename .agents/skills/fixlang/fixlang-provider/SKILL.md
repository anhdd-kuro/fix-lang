---
name: fixlang-provider
description: Use when adding or changing a FixLang provider, discovery or transport.
---

# FixLang provider

Start in `native/models.blood` and `connections.blood` for provider IDs, credential fields, endpoint validation and discovery. Follow requests through `providers.blood`, `providers_transport.blood`, `providers_responses.blood` and `providers_usage.blood`. Keep slow work off the AppKit thread via `bridge.blood` and `mac.m`.

Scope Keychain items by profile, provider and key kind. Keep credentials and drafts out of arguments and logs. Test synthetic catalogs, malformed responses, missing prices and loopback requests. Inline eligibility and transport are separate. Never opt in a new provider implicitly.
