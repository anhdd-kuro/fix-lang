import { format, parseISO } from "date-fns";
import React, { useEffect, useMemo, useState } from "react";
import { twJoin } from "tailwind-merge";
import {
  heatmapCellClass,
  heatmapRatioClass,
} from "../../components/heatmapIntensity";
import { useI18n } from "../../i18n/useI18n";
import {
  HOUR_BLOCKS,
  HOURS_PER_BLOCK,
  sevenDayHourBlockHeatmap,
} from "../../MainWindow/overviewAggregations";
import type { HistoryEntry } from "~/features/history/store/historyTypes";

const blockHourLabel = (blockIndex: number): string => {
  const start = blockIndex * HOURS_PER_BLOCK;
  const end = start + HOURS_PER_BLOCK;
  return `${start}–${end}`;
};

type TrayActivityHeatmapProps = {
  entries: HistoryEntry[];
};

export const TrayActivityHeatmap: React.FC<TrayActivityHeatmapProps> = ({
  entries,
}) => {
  const { t, dateFnsLocale } = useI18n();

  const heatmap = useMemo(
    // oxlint-disable-next-line react/purity -- intentional wall-clock read: the aggregation is anchored to now whenever its deps change
    () => sevenDayHourBlockHeatmap(entries, new Date()),
    [entries],
  );

  const hasActivity = heatmap.max > 0;

  return (
    <div className="flex flex-col gap-xs rounded-lg bg-card p-sm">
      <div className="heading-4">{t("tray.heatmap.title")}</div>

      {!hasActivity ? (
        <p className="text-body-sm text-muted-foreground">
          {t("tray.heatmap.empty")}
        </p>
      ) : (
        <div className="flex flex-col gap-1">
          <div
            className="grid gap-0.5"
            style={{
              gridTemplateColumns: `repeat(${heatmap.days.length}, minmax(0, 1fr))`,
              gridTemplateRows: `repeat(${HOUR_BLOCKS}, minmax(0, 1fr))`,
            }}
          >
            {Array.from({ length: HOUR_BLOCKS }, (_, blockIndex) =>
              heatmap.days.map((dayKey, dayIndex) => {
                const count = heatmap.cells[dayIndex][blockIndex];
                const dayDate = parseISO(`${dayKey}T12:00:00`);
                const weekday = format(dayDate, "EEE", {
                  locale: dateFnsLocale,
                });
                const tooltip = t("tray.heatmap.tooltip", {
                  weekday,
                  hours: blockHourLabel(blockIndex),
                  count,
                });

                return (
                  <div
                    key={`${dayKey}-${blockIndex}`}
                    role="img"
                    aria-label={tooltip}
                    title={tooltip}
                    className={twJoin(
                      "h-4",
                      heatmapCellClass(heatmapRatioClass(count, heatmap.max)),
                    )}
                  />
                );
              }),
            )}
          </div>

          <div
            className="grid gap-0.5 text-center text-caption text-muted-foreground"
            style={{
              gridTemplateColumns: `repeat(${heatmap.days.length}, minmax(0, 1fr))`,
            }}
          >
            {heatmap.days.map((dayKey) => {
              const dayDate = parseISO(`${dayKey}T12:00:00`);
              return (
                <span key={dayKey}>
                  {format(dayDate, "EEE", { locale: dateFnsLocale })}
                </span>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
};

/** Loads correction history and refreshes on history updates. */
export const TrayActivityHeatmapLoader: React.FC = () => {
  const { t } = useI18n();
  const [entries, setEntries] = useState<HistoryEntry[] | "failed" | null>(
    null,
  );
  useEffect(() => {
    let revision = 0;
    const load = () => {
      const current = ++revision;
      void window.electronAPI.getHistory("corrections").then(
        (history) => {
          if (current === revision) setEntries(history);
        },
        () => {
          if (current === revision) setEntries("failed");
        },
      );
    };
    load();
    const removeListener = window.electronAPI.onHistoryUpdate?.(load);
    return () => {
      revision++;
      removeListener?.();
    };
  }, []);

  if (entries === null || entries === "failed") {
    return (
      <div className="flex flex-col gap-xs rounded-lg bg-card p-sm">
        <div className="heading-4">{t("tray.heatmap.title")}</div>
        <p role="status" className="text-body-sm text-muted-foreground">
          {entries === "failed"
            ? t("tray.heatmap.failed")
            : t("common.loading")}
        </p>
      </div>
    );
  }
  return <TrayActivityHeatmap entries={entries} />;
};
