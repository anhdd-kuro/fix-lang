---
name: fixlang-security-guards
description: Use when editing FixLang selection, secret, focus or inline safety checks.
---

# FixLang security guards

In `native/pipeline.blood` check the active app against the block list before reading a selection. Preserve size limits and guard text and metadata through `transforms.blood`. Test masking, failed restoration and changed focus. Keep the target checks in `shortcuts.m` before paste.

For inline suggestions check app consent, secure input and the focused target in `FLInline*.m`. Bound context, suppress secrets and reserve cloud cost in `inline.blood` before dispatch. Revalidate before insertion. Never use a clipboard or provider fallback. Use synthetic fields and loopback fixtures only.
