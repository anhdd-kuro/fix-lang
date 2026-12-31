/**
 * @file TrayProviderSummary.tsx
 * @description The tray's Providers card: one sub-tab per connected,
 * usage-capable provider over a single account figure.
 *
 * The tab list comes from the Usage tab's own `buildUsageSubTabs`, so the tray and
 * the dashboard can never disagree about which providers have an account to
 * report on. Only the ACTIVE tab's body is rendered, which is what keeps opening
 * the tray to one request instead of one per provider.
 *
 * The figures are deliberately asymmetric, because the providers are: OpenRouter
 * exposes a prepaid credit balance, while OpenAI exposes no balance at all — only
 * billed spend, and per project only when the user has said which project
 * (an admin key is organization-scoped; see `~/features/providers/shared/openaiProject`).
 */
import React, { useEffect, useState } from "react";
import { twJoin } from "tailwind-merge";
import { selectProjectSpend } from "./trayProviderSummaryView";
import { Button } from "../../components/Button";
import { TabList } from "../../components/TabList";
import {
  formatOpenRouterUsd,
  openRouterDegradedMessage,
  type OpenRouterDegradedReason,
} from "../../components/openRouterFormat";
import {
  usageDegradedMessage,
  type UsageDegradedReason,
} from "../../components/usage/usageFormat";
import {
  buildUsageSubTabs,
  resolveActiveUsageProvider,
  type UsageSubTab,
} from "../../components/usage/usageTabs";
import { useOpenAIProjectId } from "../../hooks/useOpenAIProjectId";
import { useOpenAIUsage } from "../../hooks/useOpenAIUsage";
import { useOpenRouterAnalytics } from "../../hooks/useOpenRouterAnalytics";
import { useI18n } from "../../i18n/useI18n";
import type { ProviderId } from "~/features/providers/shared/providers";

/** The tray's own window is not the dashboard, so opening a tab closes it. */
const openUsageTab = (provider: ProviderId): void => {
  window.electronAPI.hideTray();
  window.electronAPI.showMainWindowTab("usage", provider);
};

type BodyProps = {
  /** Rendered above the figure; states what the number actually measures. */
  label: string;
};

const SummaryLine: React.FC<{
  label: string;
  children: React.ReactNode;
}> = ({ label, children }) => (
  <>
    <div className="text-caption text-muted-foreground">{label}</div>
    {children}
  </>
);

const MutedMessage: React.FC<{ children: React.ReactNode }> = ({
  children,
}) => (
  <span className="text-body-sm font-normal text-muted-foreground">
    {children}
  </span>
);

const Figure: React.FC<{ emphasize?: boolean; children: React.ReactNode }> = ({
  emphasize = false,
  children,
}) => (
  <span
    className={twJoin(
      "text-title font-medium tabular-nums",
      emphasize ? "text-destructive-foreground" : "text-foreground",
    )}
  >
    {children}
  </span>
);

const OpenRouterCreditBody: React.FC<BodyProps> = ({ label }) => {
  const { t } = useI18n();
  const { data, loading, hasKey } = useOpenRouterAnalytics("7d");
  const credits = data?.credits;

  if (hasKey === false) {
    return <MutedMessage>{t("tray.credit.missingKey")}</MutedMessage>;
  }
  if (loading && !credits) {
    return <MutedMessage>{t("common.loading")}</MutedMessage>;
  }
  if (!credits?.ok) {
    const reason: OpenRouterDegradedReason = credits?.reason ?? "unavailable";
    return <MutedMessage>{openRouterDegradedMessage(reason, t)}</MutedMessage>;
  }

  return (
    <SummaryLine label={label}>
      <div className="flex flex-wrap items-baseline gap-xs">
        <Figure emphasize={credits.data.lowBalance}>
          {formatOpenRouterUsd(credits.data.availableUsd)}
        </Figure>
        {credits.data.lowBalance && (
          <span className="text-caption text-destructive-foreground">
            {t("tray.credit.lowBalance")}
          </span>
        )}
      </div>
    </SummaryLine>
  );
};

const OpenAIProjectSpendBody: React.FC<BodyProps> = ({ label }) => {
  const { t } = useI18n();
  const projectId = useOpenAIProjectId();
  const { data, loading, hasKey } = useOpenAIUsage("7d");
  const projectCosts = data?.projectCosts;

  if (hasKey === false) {
    return <MutedMessage>{t("tray.providers.openai.missingKey")}</MutedMessage>;
  }
  // `undefined` is "not read yet" — only a resolved `null` means unconfigured.
  if (projectId === null) {
    return (
      <MutedMessage>{t("tray.providers.openai.missingProject")}</MutedMessage>
    );
  }
  if (projectId === undefined || (loading && !projectCosts)) {
    return <MutedMessage>{t("common.loading")}</MutedMessage>;
  }
  if (!projectCosts?.ok) {
    const reason: UsageDegradedReason = projectCosts?.reason ?? "unavailable";
    return <MutedMessage>{usageDegradedMessage(reason, t)}</MutedMessage>;
  }

  const spend = selectProjectSpend(projectCosts.data, projectId);
  if (spend.kind === "no-spend") {
    return <MutedMessage>{t("tray.providers.openai.noSpend")}</MutedMessage>;
  }

  return (
    <SummaryLine label={label}>
      <div className="flex flex-col">
        <Figure>{formatOpenRouterUsd(spend.costUsd)}</Figure>
        {/* Falls back to the raw id: an unresolved name still identifies the
            project, where a blank line would leave the figure unattributed. */}
        <span className="truncate text-caption text-muted-foreground">
          {spend.name ?? projectId}
        </span>
      </div>
    </SummaryLine>
  );
};

export const TrayProviderSummary: React.FC = () => {
  const { t } = useI18n();
  const [tabs, setTabs] = useState<UsageSubTab[] | "failed" | null>(null);
  const subTabs = Array.isArray(tabs) ? tabs : [];
  const [chosenProvider, setChosenProvider] = useState<ProviderId | null>(null);

  useEffect(() => {
    let mounted = true;

    const load = (): void => {
      void Promise.resolve(window.electronAPI.getProviderStates?.())
        .then((states) => {
          if (mounted) setTabs(buildUsageSubTabs(states ?? {}));
        })
        .catch(() => {
          if (mounted) setTabs("failed");
        });
    };

    load();
    const offSettings = window.electronAPI.onSettingsUpdated?.(load);

    return () => {
      mounted = false;
      offSettings?.();
    };
  }, []);

  // Derived, not synced: an effect writing this would cascade a render, and
  // `resolveActiveUsageProvider` already drops a choice whose tab disappeared.
  const activeProvider = resolveActiveUsageProvider(subTabs, chosenProvider);

  const activeTab = subTabs.find((tab) => tab.provider === activeProvider);
  const openUsageLabel = activeTab
    ? t("tray.providers.openUsage", { provider: t(activeTab.labelKey) })
    : undefined;
  return (
    <div className="flex flex-col gap-xs rounded-lg bg-card p-sm">
      <div className="heading-4">{t("tray.providers.title")}</div>

      {activeProvider === null ? (
        <div role="status">
          <MutedMessage>
            {tabs === null
              ? t("common.loading")
              : tabs === "failed"
                ? t("tray.providers.failed")
                : t("tray.providers.empty")}
          </MutedMessage>
        </div>
      ) : (
        <>
          <TabList label={t("tray.providers.tabsAriaLabel")}>
            {subTabs.map((tab) => {
              const isActive = tab.provider === activeProvider;
              return (
                <Button
                  key={tab.provider}
                  type="button"
                  variant="ghost"
                  size="sm"
                  role="tab"
                  id={`tray-provider-tab-${tab.provider}`}
                  aria-selected={isActive}
                  aria-controls={`tray-provider-panel-${tab.provider}`}
                  tabIndex={isActive ? 0 : -1}
                  onClick={() => setChosenProvider(tab.provider)}
                  className="text-muted-foreground hover:text-foreground aria-selected:bg-accent aria-selected:text-foreground"
                >
                  {t(tab.labelKey)}
                </Button>
              );
            })}
          </TabList>

          {/* The panel is the `tabpanel`, not the button inside it: a `role` on
              the button would strip the semantics that make it activatable. */}
          <div
            role="tabpanel"
            id={`tray-provider-panel-${activeProvider}`}
            aria-labelledby={`tray-provider-tab-${activeProvider}`}
          >
            <Button
              type="button"
              variant="ghost"
              title={openUsageLabel}
              onClick={() => openUsageTab(activeProvider)}
              className="flex w-full flex-col items-stretch gap-xxs rounded-md p-xs text-left"
            >
              <span className="sr-only">{openUsageLabel}</span>
              {activeProvider === "openrouter" && (
                <OpenRouterCreditBody
                  label={t("tray.providers.openrouter.creditLabel")}
                />
              )}
              {activeProvider === "openai" && (
                <OpenAIProjectSpendBody
                  label={t("tray.providers.openai.projectSpendLabel")}
                />
              )}
            </Button>
          </div>
        </>
      )}
    </div>
  );
};
