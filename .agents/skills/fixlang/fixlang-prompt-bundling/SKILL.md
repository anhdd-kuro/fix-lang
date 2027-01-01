---
name: fixlang-prompt-bundling
description: Use when editing or embedding FixLang prompt assets.
---

# FixLang prompt bundling

Edit `native/resources/prompts/*.md`. From `native/`, run `python3 embed-prompts.py` and include the generated `prompts.blood` with the source. Run `./verify-migration.sh` to check drift.

Check prompt IDs and message construction in `transforms.blood`, `pipeline.blood` and `inline.blood`. Exercise synthetic selections, questions and bounded prefixes. Preserve the separate Ollama inline prompt and secret checks.
