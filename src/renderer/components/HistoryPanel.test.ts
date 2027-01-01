import { act, createElement } from "react";
import { createRoot } from "react-dom/client";
import { expect, it, vi } from "vitest";
import { HistoryPanel } from "./HistoryPanel";
import { TextAreaBox } from "./TextAreaBox";
import { I18nProvider } from "../i18n/I18nProvider";
import { createTranslator } from "~/features/i18n/shared/translate";
import { bucketsForClear } from "../MainWindow/dashboardTabs";

it.each(["en", "ja"] as const)(
  "names the actual history deletion scope and distinguishes both token counts in %s",
  async (locale) => {
    const t = createTranslator(locale);
    vi.stubGlobal("IS_REACT_ACT_ENVIRONMENT", true);
    vi.stubGlobal("__FEATURE_PROMPT_GEN__", true);
    const host = document.createElement("div");
    document.body.append(host);
    const root = createRoot(host);
    const originalApi = Object.getOwnPropertyDescriptor(window, "electronAPI");
    Object.defineProperty(window, "electronAPI", {
      configurable: true,
      value: {
        getLocale: async () => ({ locale }),
        onLocaleChanged: () => vi.fn(),
      },
    });
    const onClear = vi.fn();
    const entry = {
      original: "hello",
      corrected: "Hello",
      timestamp: "2026-06-03T00:00:00Z",
    };
    try {
      await act(async () => {
        root.render(
          createElement(
            I18nProvider,
            null,
            createElement(HistoryPanel, {
              history: [
                { ...entry, presetName: "Correction" },
                { ...entry, presetName: "Other" },
              ],
              loading: false,
              onSelectEntry: vi.fn(),
              onDeleteEntry: vi.fn(),
              onClear,
            }),
            createElement(TextAreaBox, {
              kind: "original",
              label: "Original",
              value: "hello",
              textCount: 0,
              readOnly: true,
            }),
            createElement(TextAreaBox, {
              kind: "result",
              label: "Result",
              value: "Hello",
              textCount: 12345678,
              readOnly: true,
            }),
          ),
        );
      });
      const search = host.querySelector("#history-search");
      expect(search?.getAttribute("aria-label")).toBe(
        t("common.searchInput.ariaLabel"),
      );
      expect(host.textContent).not.toContain(t("common.searchInput.ariaLabel"));
      const clear = () =>
        host.querySelector<HTMLButtonElement>(
          '[aria-describedby="history-clear-scope"]',
        );
      expect(clear()?.textContent).toBe(t("common.trashButton.clearLabel"));
      for (const [name, key, buckets] of [
        ["Correction", "history.panel.clearPresets", ["corrections"]],
        ["PromptGen", "history.panel.clearPromptGen", ["promptGen"]],
        [
          t("history.panel.filterAll"),
          "common.trashButton.clearLabel",
          ["corrections", "promptGen"],
        ],
      ] as const) {
        const button = Array.from(host.querySelectorAll("button")).find(
          (b) => b.textContent === name,
        );
        expect(button).toBeDefined();
        await act(async () => button?.click());
        expect(clear()?.textContent).toBe(t(key));
        expect(clear()?.getAttribute("aria-label")).toBe(t(key));
        if (name === "PromptGen")
          expect(host.textContent).toContain(t("history.panel.noMatches"));
        clear()?.click();
        expect(bucketsForClear(onClear.mock.lastCall?.[0])).toEqual(buckets);
      }
      expect(host.textContent).toContain(
        t("common.promptTokens", { count: 0 }),
      );
      expect(host.textContent).toContain(
        t("common.completionTokens", { count: 12345678 }),
      );
      const copyButtons = Array.from(
        host.querySelectorAll("button[title]"),
        (button) => button.getAttribute("title"),
      );
      expect(copyButtons).toContain(t("common.textAreaBox.copyOriginalText"));
      expect(copyButtons).toContain(t("common.textAreaBox.copyResultText"));
    } finally {
      await act(async () => root.unmount());
      host.remove();
      vi.unstubAllGlobals();
      if (originalApi)
        Object.defineProperty(window, "electronAPI", originalApi);
      else Reflect.deleteProperty(window, "electronAPI");
    }
  },
);
