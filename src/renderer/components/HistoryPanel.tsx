/**
 * @file HistoryPanel.tsx
 * @description The history sidebar panel, extracted verbatim from App.tsx (#54)
 * so it can be hosted inside the "History" dashboard tab with zero regression.
 *
 * Self-contained: owns its local search + active-filter state and derives the
 * filtered list (preset filter then fuzzy search) internally. App stays the
 * data owner (fetches history, owns lastHistoryData + modals) and passes the
 * raw `history` plus narrow callbacks down. No network/IPC is performed here
 * beyond the delete/clear callbacks the parent supplies.
 */
import { addDays, format } from "date-fns";
import { useState } from "react";
import { Button } from "./Button";
import HistoryEntryItem from "./HistoryEntryItem";
import SearchInput from "./SearchInput";
import { TrashButton } from "./TrashButton";
import useFuzzySearch from "../hooks/useFuzzySearch";
import { useI18n } from "../i18n/useI18n";
import {
  applyPresetFilter,
  deriveAvailableFilters,
  toggleFilter,
} from "../MainWindow/dashboardTabs";
import type {
  HistoryEntry,
  HistoryFeatureId,
} from "~/features/history/store/historyStore";

type HistoryPanelProps = {
  /** Full, already-sorted history list (corrections + promptGen). */
  history: HistoryEntry[];
  loading: boolean;
  error?: string;
  /** Select an entry → parent updates the Last Action Preview. */
  onSelectEntry: (entry: HistoryEntry) => void;
  /**
   * Delete an entry. `nextEntry` is the entry the parent should preview after
   * deletion (or null to clear the preview). The parent performs the IPC
   * removal so this panel stays presentation + local-filter only.
   */
  onDeleteEntry: (
    entry: HistoryEntry,
    featureId: HistoryFeatureId,
    nextEntry: HistoryEntry | null,
  ) => void;
  /** Clear the buckets implied by the current active filter. */
  onClear: (activeFilter: string | null) => void;
};

export const HistoryPanel = ({
  history,
  loading,
  error,
  onSelectEntry,
  onDeleteEntry,
  onClear,
}: HistoryPanelProps) => {
  const { t, dateFnsLocale } = useI18n();

  // Search state for fuzzy search
  const [searchQuery, setSearchQuery] = useState<string>("");
  // Active preset name filter — null means "show all"
  const [activeFilter, setActiveFilter] = useState<string | null>(null);

  // Derive available filter tabs dynamically from loaded history
  const availableFilters = deriveAvailableFilters(history);

  // Apply preset-name filter first, then fuzzy search on top
  const preFilteredHistory = applyPresetFilter(history, activeFilter);
  const filteredHistory = useFuzzySearch(preFilteredHistory, searchQuery);

  const clearLabel =
    activeFilter === null
      ? t("common.trashButton.clearLabel")
      : activeFilter === "PromptGen"
        ? t("history.panel.clearPromptGen")
        : t("history.panel.clearPresets");
  const warning =
    activeFilter !== null &&
    activeFilter !== "PromptGen" &&
    history.some((entry) => entry.presetName === "PromptGen")
      ? t("history.panel.clearPresetsWarning")
      : t("history.panel.clearWarning");

  return (
    <div className="stack-sm h-full">
      <div className="flex items-center">
        <div className="stack-xxs w-full">
          <label htmlFor="history-search" className="text-body-sm font-medium">
            {t("common.searchInput.ariaLabel")}
          </label>
          <SearchInput
            onSearch={setSearchQuery}
            placeholder={t("history.panel.searchPlaceholder")}
            className="w-full"
            debounceMs={300}
            suggestions={[
              ...availableFilters,
              // Today and yesterday
              // oxlint-disable-next-line react/purity -- today/yesterday filter chips are meant to follow the wall clock on each render
              format(new Date(), "MM/dd", { locale: dateFnsLocale }),
              // oxlint-disable-next-line react/purity -- today/yesterday filter chips are meant to follow the wall clock on each render
              format(addDays(new Date(), -1), "MM/dd", {
                locale: dateFnsLocale,
              }),
            ]}
            dataListId="history-search-suggestions"
          />
        </div>
      </div>

      {/* Dynamic filter tabs — built from preset names present in data */}
      {availableFilters.length > 0 && (
        <div className="cluster-xxs max-h-32 overflow-y-auto">
          <Button
            aria-pressed={activeFilter === null}
            variant={activeFilter === null ? "primary" : "ghost"}
            onClick={() => setActiveFilter(null)}
            size="xs"
            className="max-w-full wrap-anywhere"
          >
            {t("history.panel.filterAll")}
          </Button>
          {availableFilters.map((name) => (
            <Button
              key={name}
              aria-pressed={activeFilter === name}
              variant={activeFilter === name ? "primary" : "ghost"}
              onClick={() => setActiveFilter(toggleFilter(activeFilter, name))}
              size="xs"
              className="max-w-full wrap-anywhere"
            >
              {name}
            </Button>
          ))}
        </div>
      )}

      {error && (
        <p role="alert" className="text-caption text-destructive-foreground">
          {error}
        </p>
      )}
      <ul className="min-h-0 min-w-0 flex-1 divide-y divide-border overflow-y-auto overflow-x-hidden">
        {filteredHistory.length === 0 && !error && (
          <li
            className="py-sm text-body-sm text-muted-foreground"
            role="status"
          >
            {loading
              ? t("common.loading")
              : activeFilter !== null || searchQuery.trim()
                ? t("history.panel.noMatches")
                : t("history.panel.empty")}
          </li>
        )}
        {filteredHistory.map((entry: HistoryEntry, idx: number) => (
          <li
            key={idx}
            className="min-w-0 py-2 rounded-md hover:bg-hover px-2 relative group/history-entry"
          >
            <HistoryEntryItem
              entry={entry}
              onSelect={(selectedEntry) => onSelectEntry(selectedEntry)}
              onDelete={(entryToDelete, featureId) => {
                // Find next entry to select (preserves prior App.tsx behavior).
                const nextEntry = history[idx + 1] || history[idx - 1] || null;
                onDeleteEntry(entryToDelete, featureId, nextEntry);
              }}
            />
          </li>
        ))}
      </ul>
      <div className="stack-xs">
        <p
          id="history-clear-scope"
          className="text-caption text-muted-foreground"
        >
          {warning}
        </p>
        <TrashButton
          onClick={() => onClear(activeFilter)}
          className="ml-auto max-w-full"
          label={clearLabel}
          descriptionId="history-clear-scope"
          size="md"
        />
      </div>
    </div>
  );
};
