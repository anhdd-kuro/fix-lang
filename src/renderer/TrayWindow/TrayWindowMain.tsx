/**
 * @file TrayWindowMain.tsx
 * @description The tray panel's component tree. Split from `index.tsx` — which
 * is a bootstrap that calls `createRoot` at module scope — so this tree can be
 * rendered in a test without a `#root` element.
 */
import React from "react";
import { DefaultReasoningEffortSlider } from "../components/DefaultReasoningEffortSlider";
import { LanguageTabs } from "../components/LanguageTabs";
import { ModelSelect } from "../components/ModelSelect";
import { OutputModeTabs } from "../components/OutputModeTabs";
import Tooltip from "../components/Tooltip";
import { useActiveProfileId } from "../hooks/useActiveProfileId";
import { useAppearanceTypography } from "../hooks/useAppearanceTypography";
import { useTheme } from "../hooks/useTheme";
import { useI18n } from "../i18n/useI18n";
import { TrayActivityHeatmapLoader } from "./components/TrayActivityHeatmap";
import { TrayProviderSummary } from "./components/TrayProviderSummary";
import { TrayToolbar } from "./components/TrayToolbar";

const TrayGlobalSelectors: React.FC = () => {
  const { t } = useI18n();

  const overrideTooltip = (
    <Tooltip
      tooltipText={t("tray.global.overrideTooltip")}
      width="w-64"
      className="shrink-0"
      portal
    />
  );

  return (
    <div className="flex flex-col gap-md rounded-lg bg-card p-sm">
      <div className="flex flex-col gap-xs">
        <div className="flex items-center gap-xxs">
          <label htmlFor="model-input" className="heading-4">
            {t("tray.global.model.label")}
          </label>
          {overrideTooltip}
        </div>
        <ModelSelect
          saveOnChange
          showAdditionalInfo
          menuPortal
          menuMaxHeight={200}
          compact
        />
      </div>

      <DefaultReasoningEffortSlider
        label={t("tray.global.reasoning.label")}
        labelAdornment={overrideTooltip}
      />
    </div>
  );
};

export const TrayWindowMain: React.FC = () => {
  useTheme();
  useAppearanceTypography();
  // Account figures below carry a 60s cache and a latched `hasKey`, so they must
  // not survive a profile switch — the tray stays open across one, and a stale
  // balance reads as the new profile's.
  //
  // Each key is PREFIXED. `useActiveProfileId` returns "" until its IPC
  // resolves, and two siblings keyed by that same "" collide in React's
  // reconciliation map: the second evicts the first, so when the key flips to
  // the real id the first component is never unmounted and its DOM node stays
  // behind as a duplicate card. Production React logs no duplicate-key warning.
  const profileId = useActiveProfileId();

  return (
    <main className="flex size-full flex-col overflow-hidden rounded-lg border border-border bg-background text-foreground">
      <TrayToolbar />
      <div className="flex min-h-0 flex-1 flex-col gap-sm overflow-y-auto p-sm">
        <TrayProviderSummary key={`providers-${profileId}`} />
        <div className="flex flex-col gap-xs rounded-lg bg-card p-sm">
          <LanguageTabs size="md" className="w-full" />
          <OutputModeTabs size="md" className="w-full" />
        </div>
        <TrayGlobalSelectors key={`selectors-${profileId}`} />
        <TrayActivityHeatmapLoader />
      </div>
    </main>
  );
};

export default TrayWindowMain;
