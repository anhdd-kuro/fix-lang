import { readFile } from "node:fs/promises";
import path from "node:path";
import { act, createElement, type ReactElement } from "react";
import { createRoot, type Root } from "react-dom/client";
import { afterEach, describe, expect, it, vi } from "vitest";
import { createTranslator } from "~/features/i18n/shared/translate";
import CopyButton from "./CopyButton";
import { SettingTabBtn } from "./SettingTabBtn";

vi.mock("../i18n/useI18n", () => ({
  useI18n: () => ({ t: createTranslator("en") }),
}));
describe("Button behavioral wrappers", () => {
  let container: HTMLDivElement | undefined;
  let root: Root | undefined;

  const render = async (element: ReactElement): Promise<HTMLButtonElement> => {
    container = document.createElement("div");
    document.body.append(container);
    root = createRoot(container);
    await act(async () => {
      root?.render(element);
    });

    const button = container.querySelector("button");
    if (button === null) {
      throw new Error("Expected the wrapper to render a native button");
    }
    return button;
  };

  afterEach(async () => {
    if (root !== undefined) {
      await act(async () => {
        root?.unmount();
      });
    }
    container?.remove();
    container = undefined;
    root = undefined;
    vi.restoreAllMocks();
  });

  it("keeps CopyButton keyboard-capable and delegates its copy handler once", async () => {
    const writeText = vi.fn().mockResolvedValue(undefined);
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: { writeText },
    });
    const button = await render(
      createElement(CopyButton, {
        value: "Copied value",
        label: "Copy value",
        showLabel: true,
      }),
    );

    expect(button.type).toBe("button");
    expect(button.getAttribute("aria-label")).toBe("Copy value");
    expect(button.title).toBe("Copy value");
    expect(button.className).toContain("focus-visible:ring-offset-background");

    await act(async () => {
      button.focus();
      button.click();
      await Promise.resolve();
    });

    expect(document.activeElement).toBe(button);
    expect(writeText).toHaveBeenCalledTimes(1);
    expect(writeText).toHaveBeenCalledWith("Copied value");
    expect(container?.querySelector("[role=status]")?.textContent).toBe(
      "Copied to clipboard",
    );
    writeText.mockRejectedValueOnce(new Error("private clipboard details"));
    await act(async () => {
      button.click();
    });
    expect(button.title).toBe("Couldn’t copy. Try again.");
    expect(container?.querySelector("[role=status]")?.textContent).toBe(
      button.title,
    );
    expect(button.getAttribute("aria-label")).toBe("Copy value");
  });

  it("keeps SettingTabBtn selected state, tab semantics, and one activation", async () => {
    const onClick = vi.fn();
    const button = await render(
      createElement(SettingTabBtn, {
        icon: createElement("span", null, "icon"),
        label: "General",
        active: true,
        ariaControls: "settings-general",
        tabIndex: 0,
        id: "tab-general",
        onClick,
      }),
    );

    expect(button.type).toBe("button");
    expect(button.getAttribute("role")).toBe("tab");
    expect(button.getAttribute("aria-selected")).toBe("true");
    expect(button.getAttribute("aria-controls")).toBe("settings-general");
    expect(button.className).toContain("bg-accent");
    expect(button.className).toContain("focus-visible:ring-offset-background");

    await act(async () => {
      button.focus();
      button.click();
    });

    expect(document.activeElement).toBe(button);
    expect(onClick).toHaveBeenCalledTimes(1);
  });

  it("uses the shared segmented control for dashboard ranges", async () => {
    const source = await readFile(
      path.join(process.cwd(), "src/renderer/MainWindow/App.tsx"),
      "utf8",
    );
    expect(source).toContain("<SegmentedControl");
    expect(source).toContain("onChange={setRange}");
    expect(source).toContain('ariaLabel={t("dashboard.range.ariaLabel")}');
  });

  it.each([
    [
      "CopyButton",
      "src/renderer/components/CopyButton/index.tsx",
      [
        "variant={variant}",
        'type="button"',
        "aria-label={label}",
        "title={feedback || label}",
        "onClick={handleCopy}",
        'size={showLabel ? "sm" : button}',
        'button: "icon-sm"',
      ],
    ],
    [
      "TrashButton",
      "src/renderer/components/TrashButton.tsx",
      [
        'variant={showLabel ? "destructive" : "ghost"}',
        'type="button"',
        "onClick={onClick}",
        "aria-label={accessibleName}",
        'aria-hidden="true"',
        "hover:text-destructive",
      ],
    ],
    [
      "SettingTabBtn",
      "src/renderer/components/SettingTabBtn.tsx",
      [
        'variant="ghost"',
        'role="tab"',
        'aria-selected={active ? "true" : "false"}',
        "aria-controls={ariaControls}",
        'type="button"',
        "onClick={onClick}",
        "h-control justify-start",
      ],
    ],
    [
      "SettingsButton",
      "src/renderer/components/SettingsIcon.tsx",
      [
        'variant="ghost"',
        'type="button"',
        "aria-label={resolvedTitle}",
        "title={resolvedTitle}",
        "onClick={onClick}",
        "rounded-md cursor-pointer",
      ],
    ],
    [
      "Dialog close",
      "src/renderer/components/Dialog.tsx",
      [
        'variant="ghost"',
        'type="button"',
        'aria-label={t("common.close")}',
        'title={t("common.close")}',
        "onClick={onClose}",
        "text-muted-foreground hover:text-foreground",
      ],
    ],
    [
      "HistoryReviewModal close",
      "src/renderer/components/HistoryReviewModal.tsx",
      [
        'variant="primary"',
        'type="button"',
        'aria-label={t("history.reviewModal.closeAriaLabel")}',
        "onClick={onClose}",
      ],
    ],
    [
      "SettingsModal close",
      "src/renderer/components/SettingsModal.tsx",
      [
        'variant="ghost"',
        'type="button"',
        'aria-label={t("settings.modal.close")}',
        'title={t("settings.modal.close")}',
        "onClick={onClose}",
        "rounded-md p-1.5 text-muted-foreground hover:text-foreground",
      ],
    ],
    [
      "SettingsModal tabs",
      "src/renderer/components/SettingsModal.tsx",
      [
        'variant="ghost"',
        'role="tab"',
        "aria-selected={isActive}",
        "aria-controls={`settings-${tab.id}`}",
        "onClick={() => setActiveTab(index)}",
        '<TabList vertical label={t("settings.modal.tabsAriaLabel")}>',
      ],
    ],
    [
      "CorrectionResultWindow close",
      "src/renderer/CorrectionResultWindow/index.tsx",
      [
        'variant="outline"',
        'type="button"',
        "h-8 shrink-0 px-sm",
        "onClick={() => window.electronAPI.closeCorrectionResultWindow()}",
        "closeCorrectionResultWindow()",
      ],
    ],
    [
      "dashboard tabs",
      "src/renderer/MainWindow/PageRail.tsx",
      [
        'variant="ghost"',
        'role="tab"',
        "aria-selected={active}",
        "aria-controls={`dashboard-panel-${tab.id}`}",
        "onClick={() => onNavigate(index)}",
        'size="custom"',
        "className={rowClass}",
      ],
    ],
    [
      "TrayProviderSummary tabs",
      "src/renderer/TrayWindow/components/TrayProviderSummary.tsx",
      [
        'variant="ghost"',
        'type="button"',
        'role="tab"',
        "aria-selected={isActive}",
        "onClick={() => setChosenProvider(tab.provider)}",
        "aria-selected:bg-accent aria-selected:text-foreground",
      ],
    ],
    [
      "TrayProviderSummary panel",
      "src/renderer/TrayWindow/components/TrayProviderSummary.tsx",
      [
        'variant="ghost"',
        'type="button"',
        "onClick={() => openUsageTab(activeProvider)}",
        "flex w-full flex-col items-stretch gap-xxs rounded-md p-xs text-left",
      ],
    ],
    [
      "TrayIconButton",
      "src/renderer/TrayWindow/components/TrayToolbar.tsx",
      [
        'variant="ghost"',
        'type="button"',
        "onClick={onClick}",
        "disabled={disabled}",
        "aria-label={title}",
        'size={showLabel ? "default" : "icon"}',
      ],
    ],
  ])(
    "keeps the %s Button variant, behavior props, and caller geometry",
    async (_name, relativePath, expectedFragments) => {
      const source = await readFile(
        path.join(process.cwd(), relativePath),
        "utf8",
      );

      expect(source).toContain("<Button");
      for (const fragment of expectedFragments) {
        expect(source).toContain(fragment);
      }
    },
  );
});
