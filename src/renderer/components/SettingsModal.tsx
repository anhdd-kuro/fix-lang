import {
  UserRound,
  SlidersHorizontal,
  Sparkles,
  Workflow,
  TextCursorInput,
  ShieldCheck,
  Palette,
  Lightbulb,
  X,
} from "lucide-react";
import React, { useEffect, useRef, useState } from "react";
import { twJoin } from "tailwind-merge";
import { isPromptGenEnabled } from "~/features/core/shared/features";
import { Button } from "./Button";
import { SettingsHeader } from "./SettingsHeader";
import { TabList } from "./TabList";
import ProfileManager from "./ProfileManager";
import { SettingSecurity } from "./security/SettingSecurity";
import { SettingAppearance } from "./SettingAppearance";
import { SettingAutocomplete } from "./SettingAutocomplete";
import { SettingCombos } from "./SettingCombos";
import { SettingCorrection } from "./SettingCorrection";
import { SettingGeneral } from "./SettingGeneral";
import { SettingPromptGen } from "./SettingPromptGen";
import { useI18n } from "../i18n/useI18n";
import type { TranslationKey } from "~/features/i18n/shared/keys";

// Define the tab configuration type
// `labelKey` (not a translated string) is resolved via `t()` at render time,
// so the tab table itself stays locale-free — the same pattern used for the
// dashboard tab table (see `dashboardTabs.ts`).
type SettingsTab = {
  id: string;
  labelKey: TranslationKey;
  icon: React.ReactNode;
  component: React.ReactNode;
};

/** Stable ids for the settings tabs, in display order — mirrors the `id`s below. */
export type SettingsTabId =
  | "profiles"
  | "general"
  | "appearance"
  | "correction"
  | "combos"
  | "autocomplete"
  | "security"
  | "promptGen";

/**
 * Visible tab ids for the current build (promptGen only when the feature tag
 * is on). Lets callers outside this file (e.g. the user guide) resolve a tab
 * id to an index without importing the tabs' JSX.
 *
 * `autocomplete` is listed unconditionally, unlike `promptGen`: it has no
 * build-time feature tag, only a runtime `enabled` toggle that ships OFF —
 * and this tab is where that toggle lives, so hiding it while the feature is
 * off would leave no route to turning it on.
 */
export const visibleSettingsTabIds = (): SettingsTabId[] => {
  const ids: SettingsTabId[] = [
    "profiles",
    "general",
    "correction",
    "combos",
    "autocomplete",
    "security",
    "appearance",
  ];
  if (isPromptGenEnabled()) {
    ids.push("promptGen");
  }
  return ids;
};

/** Index of `id` in the visible tab list, or 0 (Profiles) when not found. */
export const settingsTabIndex = (id: SettingsTabId): number => {
  const index = visibleSettingsTabIds().indexOf(id);
  return index >= 0 ? index : 0;
};

type SettingsModalProps = {
  isOpen: boolean;
  onClose: () => void;
  /**
   * Initial active tab index (0-based) into the *visible* tab list
   * (Profiles, General, Transform, Autocomplete, Appearance, and PromptGen
   * only when the PromptGen feature tag is built in). Out-of-range values are
   * clamped.
   */
  initialTab?: number;
};

/**
 * A modal component for application settings.
 * Contains tabs for different settings categories.
 */
export const SettingsModal: React.FC<SettingsModalProps> = ({
  isOpen,
  onClose,
  initialTab = 0,
}) => {
  const { t } = useI18n();
  // Define all tab configurations - you can easily reorder these tabs by changing their position in the array
  const tabs: SettingsTab[] = [
    {
      id: "profiles",
      labelKey: "settings.modal.tabs.profiles",
      icon: <UserRound className="size-4" aria-hidden="true" />,
      component: <ProfileManager />,
    },
    {
      id: "general",
      labelKey: "settings.modal.tabs.general",
      icon: <SlidersHorizontal className="size-4" aria-hidden="true" />,
      component: <SettingGeneral />,
    },
    {
      id: "correction",
      labelKey: "settings.modal.tabs.correction",
      icon: <Sparkles className="size-4" aria-hidden="true" />,
      component: <SettingCorrection />,
    },
    // Directly after Transform: a combo is a chain of the presets edited there,
    // and the two tabs write the same `settingsCorrect` store node.
    {
      id: "combos",
      labelKey: "settings.modal.tabs.combos",
      icon: <Workflow className="size-4" aria-hidden="true" />,
      component: <SettingCombos />,
    },
    // Beside Transform, not inside General: both are per-feature areas.
    {
      id: "autocomplete",
      labelKey: "settings.modal.tabs.autocomplete",
      icon: <TextCursorInput className="size-4" aria-hidden="true" />,
      component: <SettingAutocomplete />,
    },
    // Configuration only; what the guards DID is the Security dashboard tab.
    {
      id: "security",
      labelKey: "settings.modal.tabs.security",
      icon: <ShieldCheck className="size-4" aria-hidden="true" />,
      component: <SettingSecurity />,
    },
    {
      id: "appearance",
      labelKey: "settings.modal.tabs.appearance",
      icon: <Palette className="size-4" aria-hidden="true" />,
      component: <SettingAppearance />,
    },
    // Build-time feature tag: no `--promptgen` => no PromptGen tab at all.
    ...(isPromptGenEnabled()
      ? ([
          {
            id: "promptGen",
            labelKey: "settings.modal.tabs.promptGen",
            icon: <Lightbulb className="size-4" aria-hidden="true" />,
            component: <SettingPromptGen />,
          },
        ] satisfies SettingsTab[])
      : []),
  ];

  // Tab state indexes into the (possibly filtered) tabs array, so clamp the
  // caller-supplied index — a disabled feature must not strand the modal on a
  // tab that no longer exists.
  const [activeTab, setActiveTab] = useState<number>(() =>
    Math.min(Math.max(initialTab, 0), tabs.length - 1),
  );

  // The modal stays mounted between opens (`isOpen` only gates the render
  // below), so the lazy initializer above only ever captures the FIRST
  // `initialTab`. Re-sync every time the modal opens so a caller that asks
  // for a specific tab (e.g. the user guide) actually lands on it, without
  // clobbering a tab the user picks manually while it stays open.
  useEffect(() => {
    if (isOpen) {
      // oxlint-disable-next-line react/set-state-in-effect
      setActiveTab(Math.min(Math.max(initialTab, 0), tabs.length - 1));
    }
  }, [isOpen, initialTab, tabs.length]);

  const dialog = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!isOpen) return;
    const previous = document.activeElement;
    const target = Math.min(Math.max(initialTab, 0), tabs.length - 1);
    dialog.current
      ?.querySelectorAll<HTMLButtonElement>(
        '[role="tablist"][aria-orientation="vertical"] > [role="tab"]',
      )
      [target]?.focus();
    return () => {
      if (previous instanceof HTMLElement) previous.focus();
    };
  }, [isOpen, initialTab, tabs.length]);

  const handleOverlayClick = (
    e: React.MouseEvent<HTMLDivElement, MouseEvent>,
  ) => {
    if (e.target === e.currentTarget) {
      onClose();
    }
  };

  // Don't render if not open
  if (!isOpen) {
    return null;
  }

  const selectedTab = tabs[activeTab];
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-overlay px-sm pt-10 pb-sm window-no-drag sm:px-lg sm:pb-lg"
      onMouseDown={handleOverlayClick}
    >
      <div
        ref={dialog}
        role="dialog"
        aria-modal="true"
        aria-labelledby="settings-title"
        className="flex size-full max-h-250 max-w-6xl overflow-hidden rounded-lg bg-background text-body-sm text-foreground shadow-popup"
      >
        <aside className="flex w-16 shrink-0 flex-col gap-xxs bg-sidebar p-xs text-sidebar-foreground sm:w-48 sm:p-sm [&>[role=tablist]]:p-xxs">
          <h2
            id="settings-title"
            className="window-drag sm:flex sm:h-10 sm:items-center sm:px-sm sm:heading-2 max-sm:sr-only"
          >
            {t("settings.modal.title")}
          </h2>
          <TabList vertical label={t("settings.modal.tabsAriaLabel")}>
            {tabs.map((tab, index) => {
              const isActive = activeTab === index;
              return (
                <Button
                  key={tab.id}
                  variant="ghost"
                  role="tab"
                  id={`tab-${tab.id}`}
                  aria-selected={isActive}
                  aria-controls={`settings-${tab.id}`}
                  title={t(tab.labelKey)}
                  tabIndex={isActive ? 0 : -1}
                  className={twJoin(
                    "h-control w-full shrink-0 justify-center px-0 sm:justify-start sm:px-xs",
                    isActive
                      ? "bg-accent font-medium hover:bg-accent"
                      : "font-normal hover:bg-muted",
                  )}
                  onClick={() => setActiveTab(index)}
                  type="button"
                >
                  <span className="inline-flex min-w-0 items-center gap-xs [&>svg]:shrink-0">
                    {tab.icon}
                    <span className="sm:truncate max-sm:sr-only">
                      {t(tab.labelKey)}
                    </span>
                  </span>
                </Button>
              );
            })}
          </TabList>
        </aside>
        <div className="flex min-w-0 flex-1 flex-col">
          <div className="flex shrink-0 items-center justify-between gap-sm p-md window-drag sm:px-lg">
            <SettingsHeader title={t(selectedTab.labelKey)} />
            <Button
              type="button"
              variant="ghost"
              size="icon"
              onClick={onClose}
              className="rounded-md p-1.5 text-muted-foreground hover:text-foreground"
              aria-label={t("settings.modal.close")}
              title={t("settings.modal.close")}
            >
              <X className="size-4" aria-hidden="true" />
            </Button>
          </div>

          <div
            key={selectedTab.id}
            id={`settings-${selectedTab.id}`}
            role="tabpanel"
            aria-labelledby={`tab-${selectedTab.id}`}
            tabIndex={0}
            className="@container min-h-0 flex-1 overflow-y-auto px-md pb-lg focus-visible:-outline-offset-2 focus-visible:outline-ring sm:px-lg"
          >
            {selectedTab.component}
          </div>
        </div>
      </div>
    </div>
  );
};
