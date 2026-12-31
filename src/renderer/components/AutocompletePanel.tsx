import { SettingsSection } from "./SettingsSection";
/**
 * @file AutocompletePanel.tsx
 * @description Autocomplete usage, rendered as the Usage tab's Autocomplete
 * sub-tab: today, month-to-date, the up-to-62-day rollup series, and how much of
 * the daily SPEND cap today has used.
 * Fetches its own snapshot over IPC on mount (`getAutocompleteUsage`) — unlike
 * Overview/Models it has no shared `history` prop to derive from, so it
 * follows `LogsPanel.tsx`'s self-fetching load/error/empty-state shape
 * instead.
 *
 * All derivation (totals, cap ratio, the N/A-vs-value call, partial-coverage
 * detection) lives in `autocompleteUsageView.ts`; this component only resolves
 * the descriptors it returns through
 * `t()`/`formatNumber`/`formatCurrency`/`formatPercent`.
 */
import { useEffect, useMemo, useState } from "react";
import {
  formatAutocompleteCost,
  formatAutocompleteCount,
  formatAutocompleteCoverage,
  isAutocompleteUsageEmpty,
  resolveAutocompleteUsageView,
  type AutocompleteRollupView,
  type AutocompleteUsageView,
} from "./autocompleteUsageView";
import { StatCard } from "./StatCard";
import { useI18n } from "../i18n/useI18n";
import type { AutocompleteUsageSnapshot } from "~/features/autocomplete/shared/autocompleteWire";

type LoadState =
  | { status: "loading" }
  | { status: "error" }
  | { status: "ready"; snapshot: AutocompleteUsageSnapshot };

const dayRowKey = (row: AutocompleteRollupView, index: number): string =>
  row.date.length > 0 ? row.date : `row-${String(index)}`;

export const AutocompletePanel = () => {
  const { t, formatNumber, formatCurrency, formatPercent, formatDate } =
    useI18n();
  const [state, setState] = useState<LoadState>({ status: "loading" });

  useEffect(() => {
    let cancelled = false;

    const load = async (): Promise<void> => {
      setState({ status: "loading" });
      try {
        const snapshot = await window.electronAPI.getAutocompleteUsage();
        if (!cancelled) {
          setState({ status: "ready", snapshot });
        }
      } catch {
        if (!cancelled) {
          setState({ status: "error" });
        }
      }
    };

    void load();
    return () => {
      cancelled = true;
    };
  }, []);

  const view: AutocompleteUsageView | null = useMemo(
    () =>
      state.status === "ready"
        ? resolveAutocompleteUsageView(state.snapshot)
        : null,
    [state],
  );

  if (state.status === "loading") {
    return (
      <p role="status" className="p-md text-body-sm text-muted-foreground">
        {t("common.loading")}
      </p>
    );
  }

  if (state.status === "error" || view === null) {
    return (
      <p role="alert" className="p-md text-body-sm text-muted-foreground">
        {t("autocomplete.error.loadFailed")}
      </p>
    );
  }

  const capCoverage = formatAutocompleteCoverage(view.cap.spent, t);

  const renderRollupStats = (rollup: AutocompleteRollupView) => (
    <>
      <StatCard
        label={t("autocomplete.stat.requests")}
        value={formatNumber(rollup.requests)}
        hint={t("autocomplete.stat.requestsHint")}
      />
      <StatCard
        label={t("autocomplete.stat.tokens")}
        value={formatAutocompleteCount(rollup.totalTokens, t, formatNumber)}
        hint={formatAutocompleteCoverage(rollup.totalTokens, t)}
      />
      <StatCard
        label={t("autocomplete.stat.cost")}
        value={formatAutocompleteCost(
          rollup.estimatedCostUsd,
          t,
          formatCurrency,
        )}
        hint={formatAutocompleteCoverage(rollup.estimatedCostUsd, t)}
      />
    </>
  );

  return (
    <div className="mx-auto flex w-full max-w-5xl flex-col gap-lg pb-xl">
      <section className="flex flex-col gap-sm">
        <h2 className="heading-3">{t("autocomplete.section.today")}</h2>
        <div className="grid gap-md sm:grid-cols-3">
          {renderRollupStats(view.today)}
        </div>
      </section>

      <section className="flex flex-col gap-sm">
        <h2 className="heading-3">{t("autocomplete.section.monthToDate")}</h2>
        <div className="grid gap-md sm:grid-cols-3">
          {renderRollupStats(view.month)}
        </div>
      </section>

      <SettingsSection title={t("autocomplete.cap.title")}>
        <div className="h-2 w-full overflow-hidden rounded-full bg-muted">
          <div
            className="h-full rounded-full bg-primary"
            style={{ width: `${String(view.cap.ratio * 100)}%` }}
          />
        </div>
        <div className="mt-xs text-body-sm text-foreground">
          {/* An unmeasured day gets its own sentence rather than "N/A of $5.00
              spent today (0%)", which reads as a measurement at zero. */}
          {view.cap.spent.kind === "na"
            ? t("autocomplete.cap.unmeasured", {
                cap: formatCurrency(view.cap.capUsd, "USD"),
              })
            : t("autocomplete.cap.usage", {
                spent: formatCurrency(view.cap.spent.value, "USD"),
                cap: formatCurrency(view.cap.capUsd, "USD"),
                percent: formatPercent(view.cap.ratio),
              })}
        </div>
        {/* The bar above is drawn from priced responses only. Saying so beats
            letting it read as "budget left" over spend nobody can measure. */}
        {capCoverage && (
          <div className="mt-xxs text-caption text-muted-foreground">
            {capCoverage}
          </div>
        )}
      </SettingsSection>

      <section className="flex flex-col gap-sm">
        <h2 className="heading-3">{t("autocomplete.section.dailyHistory")}</h2>
        {isAutocompleteUsageEmpty(view) ? (
          <p className="p-md text-body-sm text-muted-foreground">
            {t("autocomplete.empty")}
          </p>
        ) : (
          <div className="overflow-x-auto surface-card">
            <table className="w-full text-body-sm">
              <thead>
                <tr className="bg-muted text-left text-body-sm text-foreground">
                  <th className="px-sm py-xs font-semibold">
                    {t("autocomplete.day.date")}
                  </th>
                  <th className="px-sm py-xs text-right font-semibold">
                    {t("autocomplete.day.requests")}
                  </th>
                  <th className="px-sm py-xs text-right font-semibold">
                    {t("autocomplete.day.tokens")}
                  </th>
                  <th className="px-sm py-xs text-right font-semibold">
                    {t("autocomplete.day.cost")}
                  </th>
                </tr>
              </thead>
              <tbody>
                {view.days.map((row, index) => (
                  <tr
                    key={dayRowKey(row, index)}
                    className="border-t border-border"
                  >
                    <td className="px-sm py-xs text-foreground">
                      {row.date.length > 0 ? formatDate(row.date) : "—"}
                    </td>
                    <td className="px-sm py-xs text-right text-foreground tabular-nums">
                      {formatNumber(row.requests)}
                    </td>
                    <td
                      className="px-sm py-xs text-right text-foreground tabular-nums"
                      title={formatAutocompleteCoverage(row.totalTokens, t)}
                    >
                      {formatAutocompleteCount(
                        row.totalTokens,
                        t,
                        formatNumber,
                      )}
                    </td>
                    <td
                      className="px-sm py-xs text-right text-foreground tabular-nums"
                      title={formatAutocompleteCoverage(
                        row.estimatedCostUsd,
                        t,
                      )}
                    >
                      {formatAutocompleteCost(
                        row.estimatedCostUsd,
                        t,
                        formatCurrency,
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
};
