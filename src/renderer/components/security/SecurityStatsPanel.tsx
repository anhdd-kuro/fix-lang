/**
 * @file SecurityStatsPanel.tsx
 * @description Security dashboard tab: what the guard rails did over the shared
 * analytics range. Read-only — the controls live in Settings → Security
 * (`SettingSecurity.tsx`).
 *
 * The preload bridge REJECTS a malformed reply rather than returning zeros (see
 * `~/features/guards/preload/guards.ts`), so a failure shows the error state
 * instead of rendering as "no guard ever fired".
 */
import { useEffect, useMemo, useState } from "react";
import { SecurityCharts, SecurityRulesBar } from "./SecurityCharts";
import { resolveSecurityStatsView } from "./securityStatsView";
import { useI18n } from "../../i18n/useI18n";
import { resolveStatus, type StatusDescriptor } from "../statusDescriptor";
import type { SecurityStatCard } from "./securityStatsView";
import type { AnalyticsRange } from "../../analytics/shared";
import type { SecurityStats } from "~/features/guards/shared/securityStats";

type LoadState =
  | { status: "loading" }
  | { status: "error" }
  | { status: "ready"; stats: SecurityStats };

type SecurityStatsPanelProps = {
  range: AnalyticsRange;
};

export const SecurityStatsPanel = ({ range }: SecurityStatsPanelProps) => {
  const { t, tm, tl, formatNumber, formatDate } = useI18n();
  const [state, setState] = useState<LoadState>({ status: "loading" });

  useEffect(() => {
    let cancelled = false;

    const load = async (): Promise<void> => {
      setState({ status: "loading" });
      try {
        const stats = await window.electronAPI.getSecurityStats(range);
        if (!cancelled) {
          setState({ status: "ready", stats });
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
  }, [range]);

  const view = useMemo(
    () =>
      state.status === "ready" ? resolveSecurityStatsView(state.stats) : null,
    [state],
  );

  const resolve = (status: StatusDescriptor | null): string =>
    resolveStatus(status, t, tm, tl);

  if (state.status === "loading") {
    return (
      <p role="status" className="p-md text-body-sm text-muted-foreground">
        {t("security.stats.loading")}
      </p>
    );
  }

  if (state.status === "error" || view === null) {
    return (
      <p role="alert" className="p-md text-body-sm text-muted-foreground">
        {t("security.stats.error")}
      </p>
    );
  }

  const renderCard = (card: SecurityStatCard) => (
    <div key={card.id} className="flex flex-col gap-xxs surface-card p-md">
      <span className="text-body-sm text-muted-foreground">
        {t(card.labelKey)}
      </span>
      <span className="text-title tabular-nums text-foreground">
        {formatNumber(card.value)}
      </span>
      {card.details.map((detail, index) => (
        <span
          key={`${card.id}-detail-${index}`}
          className="text-caption text-muted-foreground"
        >
          {resolve(detail)}
        </span>
      ))}
      <span className="text-caption text-muted-foreground">
        {t(card.hintKey)}
      </span>
    </div>
  );

  return (
    <div className="stack-md w-full">
      <div className="flex flex-col gap-sm">
        {view.lastEventAt !== null && (
          <span className="text-caption text-muted-foreground">
            {t("security.stats.lastEvent", {
              date: formatDate(new Date(view.lastEventAt)),
            })}
          </span>
        )}
        {!view.hasActivity && (
          <p className="text-body-sm text-muted-foreground">
            {resolve(view.emptyHint)}
          </p>
        )}
        {view.legacyNotice !== null && (
          <p className="text-body-sm text-muted-foreground">
            {resolve(view.legacyNotice)}
          </p>
        )}
        <SecurityCharts
          secretCards={view.secretMixCards}
          selectionCards={view.selectionCards}
        />
      </div>

      <section className="flex flex-col gap-sm">
        <h2 className="heading-2">{t("security.stats.secretSection.title")}</h2>
        <div className="grid grid-cols-1 gap-sm sm:grid-cols-2 lg:grid-cols-4">
          {view.secretCards.map(renderCard)}
        </div>
      </section>

      <section className="flex flex-col gap-sm">
        <h2 className="heading-2">
          {t("security.stats.selectionSection.title")}
        </h2>
        <div className="grid grid-cols-1 gap-sm sm:grid-cols-2 lg:grid-cols-3">
          {view.selectionCards.map(renderCard)}
        </div>
      </section>

      {view.ruleRows.length > 0 && (
        <section className="flex flex-col gap-sm surface-card p-md">
          <h2 className="heading-2">{t("security.stats.rules.title")}</h2>
          <p className="text-body-sm text-muted-foreground">
            {resolve(view.rulesHint)}
          </p>
          <SecurityRulesBar rows={view.ruleRows} />
          <ul className="flex flex-col gap-xxs">
            {view.ruleRows.map((row) => (
              <li
                key={row.ruleId}
                className="flex items-baseline justify-between gap-md text-body-sm"
              >
                <span className="text-card-foreground">
                  {row.labelKey === null ? row.ruleId : t(row.labelKey)}
                </span>
                <span className="tabular-nums text-muted-foreground">
                  {formatNumber(row.count)}
                </span>
              </li>
            ))}
          </ul>
        </section>
      )}

      <p className="text-caption text-muted-foreground">
        {t("security.stats.footnote")}
      </p>
    </div>
  );
};
