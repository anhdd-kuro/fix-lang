/**
 * @file HistoryEntryItem.tsx
 * @description One row in the history sidebar list.
 */
import { Eye } from "lucide-react";
import React, { useState } from "react";
import { Button } from "./Button";
import { formatCostLabel } from "./historyCost";
import { formatModelLineage } from "./historyModel";
import { HistorySessionDetailsModal } from "./HistorySessionDetailsModal";
import Tooltip from "./Tooltip";
import { TrashButton } from "./TrashButton";
import { useI18n } from "../i18n/useI18n";
import type {
  HistoryEntry,
  HistoryFeatureId,
} from "~/features/history/store/historyStore";

type HistoryEntryItemProps = {
  entry: HistoryEntry;
  onSelect: (entry: HistoryEntry) => void;
  onDelete: (entry: HistoryEntry, featureId: HistoryFeatureId) => void;
};

const getFeatureId = (entry: HistoryEntry): HistoryFeatureId =>
  entry.presetName === "PromptGen" ? "promptGen" : "corrections";

/**
 * Upper bound on the preview text handed to the DOM. The visible cut is made by
 * CSS (`truncate`), which is why no literal ellipsis is appended: this only
 * keeps a multi-kilobyte entry out of the row's text node.
 */
const PREVIEW_MAX_CHARS = 200;

const HistoryEntryItem: React.FC<HistoryEntryItemProps> = ({
  entry,
  onSelect,
  onDelete,
}) => {
  const { t, formatNumber, formatDateTime } = useI18n();
  const [showDetails, setShowDetails] = useState(false);
  const sessionJson = entry.sessionJson;
  const hasSession = (sessionJson ?? "").length > 0;
  const presetLabel = entry.presetName ?? t("common.unknown");
  const modelLineage = formatModelLineage(entry.model, entry.resolvedModel);

  return (
    <div className="flex min-w-0 justify-between items-start gap-xs">
      <div
        className="stack-xxs min-w-0 flex-1 cursor-pointer"
        onClick={() => onSelect(entry)}
      >
        <div className="flex min-w-0 items-center gap-xs text-caption">
          <span className="shrink-0 whitespace-nowrap text-muted-foreground">
            {formatDateTime(entry.timestamp)}
          </span>
          <div className="ml-auto flex min-w-0 items-center gap-xxs">
            <span
              className="min-w-0 truncate px-1.5 py-0.5 bg-fill text-foreground rounded-sm group-hover/history-entry:bg-card"
              title={presetLabel}
            >
              {presetLabel}
            </span>
            <TrashButton
              className="shrink-0"
              onClick={(e) => {
                e.stopPropagation();
                onDelete(entry, getFeatureId(entry));
              }}
              size="sm"
            />
          </div>
        </div>
        <div className="flex min-w-0 items-center gap-xxs">
          {hasSession ? (
            <Tooltip
              tooltipText={t("history.details.tooltip")}
              width="w-44"
              portal
              className="shrink-0"
              activator={
                <Button
                  type="button"
                  variant="ghost"
                  size="icon-xs"
                  className="rounded-md p-0.5 text-muted-foreground hover:text-foreground"
                  aria-label={t("history.details.tooltip")}
                  onClick={(event) => {
                    event.stopPropagation();
                    setShowDetails(true);
                  }}
                >
                  <Eye className="size-4" aria-hidden="true" />
                </Button>
              }
            />
          ) : null}
          <p
            className="min-w-0 flex-1 truncate text-body-sm text-foreground"
            title={entry.original}
          >
            {entry.original.slice(0, PREVIEW_MAX_CHARS)}
          </p>
        </div>
        <div className="flex min-w-0 items-center justify-between gap-xs">
          <p
            className="min-w-0 flex-1 truncate text-body-sm text-foreground"
            title={modelLineage}
          >
            {modelLineage}
          </p>
          <span
            className="shrink-0 text-caption text-muted-foreground tabular-nums"
            title={t("history.cost.tooltip")}
          >
            {formatCostLabel(entry, t, formatNumber)}
          </span>
        </div>
      </div>
      {hasSession && sessionJson ? (
        <HistorySessionDetailsModal
          isOpen={showDetails}
          sessionJson={sessionJson}
          onClose={() => setShowDetails(false)}
        />
      ) : null}
    </div>
  );
};

export default HistoryEntryItem;
