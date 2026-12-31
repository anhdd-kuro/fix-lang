/**
 * @file ModelsPanel.tsx
 * @description Models dashboard tab. Presentational: receives the
 * already-fetched corrections `history` (owned + live-updated by App) and the
 * active range (lifted to the shared header). Renders a token-volume-over-time
 * bar chart plus a Model Breakdown section (share donut above a ranked
 * per-model table) from the PURE aggregators in modelsAggregations.ts. No
 * fetch/IPC on mount or tab switch (reads from props).
 */
import { categoryToken } from "../analytics/chartPalette";
import { useMemo, useState } from "react";
import { Button } from "./Button";
import { ModelsBreakdownDonut, ModelsTokenUsageChart } from "./ModelsCharts";
import { ModelSelect } from "./ModelSelect";
import {
  MODEL_BREAKDOWN_TITLE_KEY,
  MODEL_TABLE_HEADER_KEYS,
  showMoreMessage,
} from "./modelsView";
import { filterByRange, type AnalyticsRange } from "../analytics/shared";
import { useI18n } from "../i18n/useI18n";
import {
  perModelBreakdown,
  tokensPerDay,
  UNKNOWN_MODEL_ID,
} from "../MainWindow/modelsAggregations";
import type { HistoryEntry } from "~/features/history/store/historyStore";

type ModelsPanelProps = {
  /** Corrections-bucket history (App passes the corrections subset). */
  history: HistoryEntry[];
  /** Active time range (All / 30d / 7d), owned by the shared header. */
  range: AnalyticsRange;
};

/** How many model rows to show before "Show more". */
const COLLAPSED_ROWS = 5;

const markerColor = (rank: number): string => `var(${categoryToken(rank)})`;

export const ModelsPanel = ({ history, range }: ModelsPanelProps) => {
  const { t, tl, tm, formatNumber } = useI18n();
  const [expanded, setExpanded] = useState<boolean>(false);

  // Descriptor-free data only — no locale-sensitive string is built inside
  // this memo, so it needs no `t`/`locale` dependency (unlike
  // `PresetWeightChart`'s chart-options memo — see spec.i18n-dashboard.md §5.3
  // trap 2, which calls out reviewing this memo for the same risk).
  const { rows, bars } = useMemo(() => {
    // oxlint-disable-next-line react/purity -- intentional wall-clock read: the aggregation is anchored to now whenever its deps change
    const now = new Date();
    const filtered = filterByRange(history, range, now);
    return {
      rows: perModelBreakdown(filtered),
      bars: tokensPerDay(filtered, range, now),
    };
  }, [history, range]);

  const visibleRows = expanded ? rows : rows.slice(0, COLLAPSED_ROWS);
  const hiddenCount = rows.length - visibleRows.length;

  return (
    <div className="stack-md w-full">
      {/* Global model switch — same persist path as Tray. */}
      <div className="surface-card overflow-x-auto p-md">
        <ModelSelect saveOnChange showAdditionalInfo />
      </div>

      {rows.length === 0 ? (
        <p role="status" className="p-md text-body-sm text-muted-foreground">
          {t("models.usage.empty")}
        </p>
      ) : (
        <>
          <ModelsTokenUsageChart bars={bars} />

          <div className="surface-card overflow-x-auto p-md">
            <div className="mb-3 heading-3">{t(MODEL_BREAKDOWN_TITLE_KEY)}</div>
            <ModelsBreakdownDonut rows={rows} />

            <table className="mt-4 w-full text-body-sm">
              <thead>
                <tr className="table-header-text bg-muted text-left text-foreground">
                  <th className="px-2 py-2 font-medium">
                    {t(MODEL_TABLE_HEADER_KEYS.model)}
                  </th>
                  <th className="px-2 py-2 text-right font-medium">
                    {t(MODEL_TABLE_HEADER_KEYS.input)}
                  </th>
                  <th className="px-2 py-2 text-right font-medium">
                    {t(MODEL_TABLE_HEADER_KEYS.output)}
                  </th>
                  <th className="px-2 py-2 text-right font-medium">
                    {t(MODEL_TABLE_HEADER_KEYS.usage)}
                  </th>
                </tr>
              </thead>
              <tbody>
                {visibleRows.map((row, rank) => (
                  <tr key={row.model} className="border-t border-border">
                    <td className="px-2 py-2 text-foreground">
                      <span className="flex items-center gap-xs">
                        <span
                          className="h-2.5 w-2.5 shrink-0 rounded-full"
                          style={{ backgroundColor: markerColor(rank) }}
                        />
                        <span
                          className="max-w-3xs truncate"
                          // Raw model id — identity, never translated (see
                          // spec.i18n-dashboard.md §1.3). Display text below
                          // uses `modelLabel` instead. Except the
                          // UNKNOWN_MODEL_ID sentinel is not a real id (it's
                          // never shown to the user anywhere else) — fall
                          // back to the translated label so the tooltip
                          // doesn't leak the raw "__unknown__" token.
                          title={
                            row.model === UNKNOWN_MODEL_ID
                              ? tl(row.modelLabel)
                              : row.model
                          }
                        >
                          {tl(row.modelLabel)}
                        </span>
                      </span>
                    </td>
                    <td className="px-2 py-2 text-right tabular-nums text-card-foreground">
                      {formatNumber(row.inputTokens)}
                    </td>
                    <td className="px-2 py-2 text-right tabular-nums text-card-foreground">
                      {formatNumber(row.outputTokens)}
                    </td>
                    <td className="px-2 py-2 text-right tabular-nums text-card-foreground">
                      {formatNumber(row.usageSharePct, {
                        minimumFractionDigits: 1,
                        maximumFractionDigits: 1,
                      })}
                      %
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>

            {rows.length > COLLAPSED_ROWS && (
              <Button
                variant="ghost"
                aria-expanded={expanded}
                onClick={() => setExpanded((v) => !v)}
                className="mt-1 w-full rounded-md px-2 py-1.5 text-caption text-primary"
              >
                {tm(showMoreMessage(expanded, hiddenCount))}
              </Button>
            )}
          </div>
        </>
      )}
    </div>
  );
};
