import React, { useState, useEffect, useCallback } from "react";
import { PageRail } from "./PageRail";
import {
  clampTabIndex,
  DASHBOARD_TABS,
  DEFAULT_DASHBOARD_TAB_INDEX,
  bucketsForClear,
} from "./dashboardTabs";
import { AboutPanel } from "../components/about/AboutPanel";
import { PageHeader } from "../components/PageHeader";
import { formatModelLineage } from "../components/historyModel";
import { HistoryPanel } from "../components/HistoryPanel";
import HistoryReviewModal from "../components/HistoryReviewModal";
import { LanguageTabs } from "../components/LanguageTabs";
import { LogsPanel } from "../components/LogsPanel";
import ModelManagerDialog from "../components/ModelManagerDialog";
import { ModelsPanel } from "../components/ModelsPanel";
import { OverviewPanel } from "../components/OverviewPanel";
import { SecurityStatsPanel } from "../components/security/SecurityStatsPanel";
import { SegmentedControl } from "../components/SegmentedControl";
import {
  SettingsModal,
  settingsTabIndex,
  type SettingsTabId,
} from "../components/SettingsModal";
import { TextAreaBox } from "../components/TextAreaBox";
import { UsagePanel } from "../components/usage/UsagePanel";
import { useAppearanceTypography } from "../hooks/useAppearanceTypography";
import { useTheme } from "../hooks/useTheme";
import { useUsageCacheInvalidation } from "../hooks/useUsageCacheInvalidation";
import { useI18n } from "../i18n/useI18n";
import type { DashboardTabId } from "./dashboardTabs";
import type { AnalyticsRange } from "../analytics/shared";
import type {
  HistoryEntry,
  HistoryFeatureId,
} from "~/features/history/store/historyStore";
import type { MessageKey } from "~/features/i18n/shared/message";
import type { ProviderId } from "~/features/providers/shared/providers";

/**
 * Range options for the analytics tabs (shared header pill group). Kept as a
 * module-level `labelKey` table (mirrors `DASHBOARD_TABS`) rather than raw
 * `label` prose, so the range pills stay locale-free data resolved via `t()`
 * at render time — no memo needed since nothing here closes over `t`.
 */
const RANGES: { id: AnalyticsRange; labelKey: MessageKey }[] = [
  { id: "all", labelKey: "dashboard.range.all" },
  { id: "30d", labelKey: "dashboard.range.last30Days" },
  { id: "7d", labelKey: "dashboard.range.last7Days" },
];

/** Tabs that read the shared time-range pills. */
const RANGE_AWARE_TABS = new Set(["overview", "models", "security"]);

const App: React.FC = () => {
  useTheme();
  useAppearanceTypography();
  useUsageCacheInvalidation();
  // Resolves DASHBOARD_TABS[]/RANGES[] labelKeys plus every other
  // user-facing string in this file (headings, TextAreaBox labels,
  // aria-labels) at render time.
  const { t } = useI18n();
  // History state — flat list combining corrections + promptGen buckets
  const [history, setHistory] = useState<HistoryEntry[]>([]);
  const [historyLoading, setHistoryLoading] = useState(true);
  const [historyError, setHistoryError] = useState<MessageKey | null>(null);

  const [initialSettingsTab, setInitialSettingsTab] = useState<number>(0);
  const [isSettingsOpen, setIsSettingsOpen] = useState<boolean>(false);
  const [showHistoryReview, setShowHistoryReview] = useState<boolean>(false);
  const [showModelManager, setShowModelManager] = useState<boolean>(false);
  const [lastHistoryData, setLastHistoryData] = useState<HistoryEntry>({
    original: "",
    corrected: "",
    model: "",
    // oxlint-disable-next-line react/purity -- placeholder timestamp; useState keeps only the first render's value
    timestamp: new Date().toISOString(),
  });
  // Active dashboard tab + shared analytics time range.
  const [activeDashboardTab, setActiveDashboardTab] = useState<number>(
    DEFAULT_DASHBOARD_TAB_INDEX,
  );
  const [range, setRange] = useState<AnalyticsRange>("all");
  // A tray card asking the Usage tab to open on ITS provider. Stamped rather
  // than stored bare so a repeat request is still a state change.
  const [requestedUsageProvider, setRequestedUsageProvider] = useState<{
    provider: ProviderId;
    at: number;
  } | null>(null);

  // Single stable reference shared by both useEffects and the clear handler.
  // Fetches both store buckets, merges, and sorts into the history state.
  const fetchAllHistories = useCallback(async (): Promise<void> => {
    try {
      const [corrections, promptGen] = await Promise.all([
        window.electronAPI.getHistory("corrections"),
        window.electronAPI.getHistory("promptGen"),
      ]);

      const combined: HistoryEntry[] = [...corrections, ...promptGen];

      // Sort by timestamp (newest first)
      combined.sort(
        (a, b) =>
          new Date(b.timestamp).getTime() - new Date(a.timestamp).getTime(),
      );

      setHistory(combined);
      setHistoryError(null);
    } catch {
      setHistoryError("history.panel.loadFailed");
    } finally {
      setHistoryLoading(false);
    }
  }, []);

  useEffect(() => {
    // Wrap in a local void callback so the linter sees setState called from
    // a callback rather than synchronously at effect top-level.
    void (async () => {
      await fetchAllHistories();
    })();

    const removeHistoryListener = window.electronAPI.onHistoryUpdate?.(
      (payload) => {
        console.log("onHistoryUpdate", payload);
        // Refresh all histories when any history is updated
        void fetchAllHistories();
      },
    );

    // Listen for model manager open requests triggered via IPC
    const openModelManagerHandler = () => {
      setShowModelManager(true);
      return { success: true };
    };

    const modelManagerEventName = "openModelManager";
    window.addEventListener(modelManagerEventName, openModelManagerHandler);

    return () => {
      removeHistoryListener?.();
      window.removeEventListener(
        modelManagerEventName,
        openModelManagerHandler,
      );
    };
  }, [fetchAllHistories]);

  useEffect(() => {
    const handleSettings = (type?: number) => {
      setInitialSettingsTab(type || 0);
      setIsSettingsOpen(true);
      void fetchAllHistories();
    };

    const offOpenSettings = window.electronAPI.onOpenSettings?.(() => {
      handleSettings();
    });
    const offKey = window.electronAPI.onOpenKeybindingsDialog?.(() => {
      handleSettings(1);
    });
    const offPrompt = window.electronAPI.onOpenPromptDialog?.(() => {
      setInitialSettingsTab(2);
      setIsSettingsOpen(true);
    });
    const offDashboardTab = window.electronAPI.onOpenDashboardTab?.(
      (tabId: DashboardTabId, subTabId?: ProviderId) => {
        const index = DASHBOARD_TABS.findIndex((tab) => tab.id === tabId);
        if (index >= 0) {
          setActiveDashboardTab(clampTabIndex(index));
          setIsSettingsOpen(false);
          // Bumped even when the provider repeats, so clicking the same tray
          // card twice re-targets a panel the user has since navigated away from.
          if (subTabId !== undefined) {
            setRequestedUsageProvider({ provider: subTabId, at: Date.now() });
          }
        }
      },
    );

    const offHistory = window.electronAPI.onOpenHistoryDialog?.(async () => {
      const history = await window.electronAPI.getHistory("corrections");
      const last = history[history.length - 1] || {
        original: "",
        corrected: "",
      };
      setLastHistoryData(last);
      setShowHistoryReview(true);
    });

    return () => {
      offOpenSettings?.();
      offKey?.();
      offPrompt?.();
      offHistory?.();
      offDashboardTab?.();
    };
  }, [fetchAllHistories]);

  // Select a history entry → update the Last Action Preview.
  const handleSelectEntry = (entry: HistoryEntry): void => {
    setLastHistoryData({ ...entry, timestamp: new Date().toISOString() });
  };

  // Delete a history entry → preview the next entry (or clear) then remove via IPC.
  const handleDeleteEntry = (
    entry: HistoryEntry,
    featureId: HistoryFeatureId,
    nextEntry: HistoryEntry | null,
  ): void => {
    if (nextEntry) {
      setLastHistoryData({
        ...nextEntry,
        timestamp: new Date().toISOString(),
      });
    } else {
      // If no other entries, clear the text areas
      setLastHistoryData({
        original: "",
        corrected: "",
        model: "",
        timestamp: new Date().toISOString(),
      });
    }
    void window.electronAPI
      .removeHistoryEntry(featureId, entry)
      .then(({ success }) => {
        if (!success) setHistoryError("history.panel.deleteFailed");
      })
      .catch(() => setHistoryError("history.panel.deleteFailed"));
  };

  // Clear the buckets implied by the active filter, then re-fetch so the UI
  // mirrors store state. Bucket selection logic lives in bucketsForClear.
  const handleClear = (activeFilter: string | null): void => {
    const buckets: HistoryFeatureId[] = bucketsForClear(activeFilter);
    Promise.all(
      buckets.map((featureId) => window.electronAPI.clearHistory(featureId)),
    )
      .then(async (results) => {
        await fetchAllHistories();
        if (results.some((result) => !result.success))
          setHistoryError("history.panel.clearFailed");
      })
      .catch(() => setHistoryError("history.panel.clearFailed"));
  };

  // Corrections-bucket subset for the analytics tabs (aggregate corrections
  // only; PromptGen lives in its own bucket and is excluded).
  const correctionsHistory = history.filter(
    (e) => e.presetName !== "PromptGen",
  );

  // History tab body: the history list beside the Last Action Preview.
  const historyTab = (
    <div className="grid h-full grid-cols-[minmax(17rem,38%)_minmax(0,1fr)] gap-md">
      <aside className="surface-card min-h-0 p-sm">
        <HistoryPanel
          history={history}
          loading={historyLoading}
          error={historyError ? t(historyError) : undefined}
          onSelectEntry={handleSelectEntry}
          onDeleteEntry={handleDeleteEntry}
          onClear={handleClear}
        />
      </aside>
      <section className="stack-sm min-h-0 overflow-y-auto">
        <div className="stack-xxs">
          <h2 className="heading-2">
            {t("dashboard.lastActionPreview.title")}
          </h2>
          <p className="text-caption text-muted-foreground">
            {t("history.panel.previewHint")}
          </p>
        </div>
        <div className="stack-md flex-1">
          <TextAreaBox
            kind="original"
            label={t("dashboard.lastActionPreview.originalLabel")}
            value={lastHistoryData.original}
            onChange={(value) =>
              setLastHistoryData({
                ...lastHistoryData,
                original: value,
                timestamp: new Date().toISOString(),
              })
            }
            textCount={lastHistoryData.promptTokens}
            model={formatModelLineage(
              lastHistoryData.model,
              lastHistoryData.resolvedModel,
            )}
            className="flex-1"
          />
          <TextAreaBox
            kind="result"
            label={t("dashboard.lastActionPreview.resultLabel")}
            value={lastHistoryData.corrected}
            onChange={(value) =>
              setLastHistoryData({
                ...lastHistoryData,
                corrected: value,
                timestamp: new Date().toISOString(),
              })
            }
            textCount={lastHistoryData.completionTokens}
            className="flex-1"
          />
        </div>
      </section>
    </div>
  );

  // Tab panel contents. Analytics tabs read the shared range; History hosts the
  // list + preview; Usage keeps its own per-provider data hooks.
  const tabPanels = {
    overview: <OverviewPanel history={correctionsHistory} range={range} />,
    history: historyTab,
    models: <ModelsPanel history={correctionsHistory} range={range} />,
    usage: (
      <UsagePanel
        onOpenSettings={() => {
          setInitialSettingsTab(settingsTabIndex("general"));
          setIsSettingsOpen(true);
        }}
        requestedProvider={requestedUsageProvider}
      />
    ),
    logs: <LogsPanel />,
    security: <SecurityStatsPanel range={range} />,
    // Two sub-tabs: the update controls (default) and the user guide. The
    // wrapping card lives inside AboutPanel, below its sub-tab bar.
    about: (
      <AboutPanel
        onOpenSettings={(tabId?: SettingsTabId) => {
          // Only steer to a specific tab when one is requested — the guide's
          // plain "Open Settings" button (no tab) keeps the prior behaviour
          // of leaving whatever tab was last active.
          if (tabId) {
            setInitialSettingsTab(settingsTabIndex(tabId));
          }
          setIsSettingsOpen(true);
        }}
        onNavigateToTab={(tabId: DashboardTabId) => {
          const index = DASHBOARD_TABS.findIndex((tab) => tab.id === tabId);
          if (index >= 0) {
            setActiveDashboardTab(clampTabIndex(index));
          }
        }}
      />
    ),
  } satisfies Record<DashboardTabId, React.ReactNode>;

  const activeTab = DASHBOARD_TABS[activeDashboardTab];
  const activeTabId = activeTab.id;
  const showRange = RANGE_AWARE_TABS.has(activeTabId);

  return (
    <div className="flex h-screen overflow-hidden bg-background font-sans text-foreground">
      <div
        inert={isSettingsOpen || showHistoryReview || showModelManager}
        className="flex size-full"
      >
        <PageRail
          activeIndex={activeDashboardTab}
          onNavigate={setActiveDashboardTab}
          onSettings={() => setIsSettingsOpen(true)}
        />
        <main className="flex min-w-0 flex-1 flex-col">
          <header className="window-drag flex shrink-0 flex-wrap items-center justify-between gap-sm px-md py-sm">
            <PageHeader title={t(activeTab.labelKey)} />
            <div className="window-no-drag cluster-sm">
              {showRange && (
                <SegmentedControl
                  value={range}
                  onChange={setRange}
                  ariaLabel={t("dashboard.range.ariaLabel")}
                  options={RANGES.map((r) => ({
                    value: r.id,
                    label: t(r.labelKey),
                  }))}
                />
              )}
              <LanguageTabs />
            </div>
          </header>
          <div
            key={activeTabId}
            id={`dashboard-panel-${activeTabId}`}
            role="tabpanel"
            aria-labelledby={`dashboard-tab-${activeTabId}`}
            tabIndex={0}
            className="focus-ring min-h-0 flex-1 overflow-y-auto px-md pb-md"
          >
            <div className="mx-auto h-full max-w-page @container/content">
              {tabPanels[activeTabId]}
            </div>
          </div>
        </main>
      </div>

      <SettingsModal
        isOpen={isSettingsOpen}
        onClose={() => setIsSettingsOpen(false)}
        initialTab={initialSettingsTab}
      />
      <HistoryReviewModal
        isOpen={showHistoryReview}
        data={lastHistoryData}
        onClose={() => setShowHistoryReview(false)}
      />
      <ModelManagerDialog
        isOpen={showModelManager}
        onClose={() => setShowModelManager(false)}
      />
    </div>
  );
};

export default App;
