import {
  ChartNoAxesCombined,
  History,
  Info,
  LayoutDashboard,
  ScrollText,
  Settings,
  ShieldCheck,
  Boxes,
  type LucideIcon,
} from "lucide-react";
import { DASHBOARD_TABS, type DashboardTabId } from "./dashboardTabs";
import { Button } from "../components/Button";
import { TabList } from "../components/TabList";
import { useI18n } from "../i18n/useI18n";

const icons = {
  overview: LayoutDashboard,
  history: History,
  models: Boxes,
  usage: ChartNoAxesCombined,
  logs: ScrollText,
  security: ShieldCheck,
  about: Info,
} satisfies Record<DashboardTabId, LucideIcon>;

const rowClass =
  "group/rail flex w-full shrink-0 flex-col items-center justify-center gap-xxs rounded-md py-xs text-caption text-sidebar-foreground enabled:hover:bg-transparent aria-selected:font-medium";
const iconClass =
  "flex size-control-sm items-center justify-center rounded-md text-sidebar-muted group-hover/rail:text-sidebar-foreground group-aria-selected/rail:text-sidebar-foreground group-hover/rail:bg-sidebar-rail-accent/55 group-aria-selected/rail:bg-sidebar-rail-accent group-aria-selected/rail:ring-1 group-aria-selected/rail:ring-sidebar-foreground/15";

type PageRailProps = {
  activeIndex: number;
  onNavigate: (index: number) => void;
  onSettings: () => void;
};

export function PageRail({
  activeIndex,
  onNavigate,
  onSettings,
}: PageRailProps) {
  const { t } = useI18n();
  return (
    <aside className="flex w-rail min-w-window-inset shrink-0 flex-col bg-sidebar-rail px-xxs pb-xs">
      <div
        aria-hidden="true"
        className="window-drag h-topbar min-h-window-controls shrink-0"
      />
      <TabList vertical label={t("dashboard.tabs.ariaLabel")}>
        {DASHBOARD_TABS.map((tab, index) => {
          const Icon = icons[tab.id];
          const active = index === activeIndex;
          return (
            <Button
              key={tab.id}
              variant="ghost"
              size="custom"
              role="tab"
              id={`dashboard-tab-${tab.id}`}
              aria-selected={active}
              aria-controls={`dashboard-panel-${tab.id}`}
              tabIndex={active ? 0 : -1}
              onClick={() => onNavigate(index)}
              className={rowClass}
              title={t(tab.labelKey)}
            >
              <span className={iconClass}>
                <Icon className="size-4" aria-hidden="true" />
              </span>
              <span className="max-w-full wrap-anywhere">
                {t(tab.labelKey)}
              </span>
            </Button>
          );
        })}
      </TabList>
      <div className="window-drag flex-1" />
      <Button
        variant="ghost"
        size="custom"
        onClick={onSettings}
        className={rowClass}
        title={t("settings.icon.defaultTitle")}
      >
        <span className={iconClass}>
          <Settings className="size-4" aria-hidden="true" />
        </span>
        {t("settings.modal.title")}
      </Button>
    </aside>
  );
}
