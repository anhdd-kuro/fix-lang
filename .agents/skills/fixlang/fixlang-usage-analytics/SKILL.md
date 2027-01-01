---
name: fixlang-usage-analytics
description: Use when changing FixLang usage reporting, cost estimates or charts.
---

# FixLang usage analytics

Separate local history totals in `native/history.blood` and `dashboard.blood` from provider account data in `connections.blood` and `providers_usage.blood`. Keep SQL parameterized through `history_sql.c`. Verify missing prices, date ranges and empty data with temporary SQLite fixtures.

Check OpenAI and OpenRouter account results, errors and balances in the dashboard and tray. Keep unknown amounts distinct from zero. Ask and inline daily budgets are separate from account spend. Test day rollover and cancelled reservations with synthetic data.
