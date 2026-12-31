import { act, createElement } from "react";
import { createRoot } from "react-dom/client";
import { expect, it, vi } from "vitest";
import { PageRail } from "./PageRail";
import { DASHBOARD_TABS } from "./dashboardTabs";

vi.mock("../i18n/useI18n", () => ({
  useI18n: () => ({ t: (key: string) => key }),
}));

it("wraps keyboard focus within dashboard tabs and keeps Settings separate", async () => {
  const host = document.createElement("div");
  document.body.append(host);
  const root = createRoot(host);
  const onNavigate = vi.fn();
  const onSettings = vi.fn();
  try {
    await act(async () => {
      root.render(
        createElement(PageRail, { activeIndex: 0, onNavigate, onSettings }),
      );
    });
    const tabs = host.querySelectorAll<HTMLButtonElement>('[role="tab"]');
    expect(tabs).toHaveLength(DASHBOARD_TABS.length);
    expect(tabs[0].getAttribute("aria-selected")).toBe("true");
    expect(Array.from(tabs).filter((tab) => tab.tabIndex === 0)).toEqual([
      tabs[0],
    ]);
    const last = tabs.length - 1;
    tabs[0].focus();
    for (const [key, target] of [
      ["ArrowUp", last],
      ["ArrowDown", 0],
      ["End", last],
      ["Home", 0],
    ] as const) {
      document.activeElement?.dispatchEvent(
        new KeyboardEvent("keydown", { key, bubbles: true }),
      );
      expect(document.activeElement).toBe(tabs[target]);
      expect(onNavigate).toHaveBeenLastCalledWith(target);
    }
    expect(onSettings).not.toHaveBeenCalled();
    host.querySelector<HTMLButtonElement>("aside > button")?.click();
    expect(onSettings).toHaveBeenCalledOnce();
  } finally {
    await act(async () => root.unmount());
    host.remove();
  }
});
