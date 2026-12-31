import { readFileSync } from "node:fs";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { applyThemeToDocument, THEME_PRESETS } from "./index";
import { THEME_IDS } from "~/features/theme/store/themeIds";

describe("internal-agents background presets", () => {
  const root = document.documentElement;

  afterEach(() => {
    root.classList.remove("dark");
    root.style.removeProperty("color-scheme");
    delete root.dataset.theme;
    delete root.dataset.themeBackgroundLight;
    delete root.dataset.themeBackgroundDark;
  });

  it("keeps the catalog, CSS selectors, swatches and standalone overlay in sync", () => {
    const css = readFileSync(join(import.meta.dirname, "presets.css"), "utf8");
    const overlay = readFileSync(
      "src/main/webViewWindows/overlay.html",
      "utf8",
    );
    expect(new Set(THEME_IDS).size).toBe(92);
    expect(THEME_PRESETS.filter(({ mode }) => mode === "light")).toHaveLength(
      41,
    );
    expect(THEME_PRESETS.filter(({ mode }) => mode === "dark")).toHaveLength(
      51,
    );
    for (const { id, mode, swatch, backgroundId } of THEME_PRESETS) {
      const prefix = mode === "dark" ? "html.dark" : "html:not(.dark)";
      const selector = `${prefix}[data-theme-background-${mode}="${backgroundId}"]`;
      const rule = css.split(`${selector} {`)[1]?.split("}")[0];
      for (const [token, value] of Object.entries(swatch)) {
        expect(rule, id).toContain(`--${token}: ${value};`);
      }
      const overlayRule = overlay
        .split(`html[data-theme="${id}"] {`)[1]
        ?.split("}")[0];
      expect(overlayRule, id).toContain(
        `--overlay-spinner: ${swatch.primary};`,
      );
      expect(overlayRule, id).toContain("--popover-foreground:");
    }
  });

  it("keeps the two GitHub choices distinct and removes stale mode selectors", () => {
    applyThemeToDocument("github-dark");
    expect(root.classList.contains("dark")).toBe(true);
    expect(root.dataset.themeBackgroundDark).toBe("default");
    expect(root.dataset.theme).toBe("github-dark");
    applyThemeToDocument("github-light");
    expect(root.classList.contains("dark")).toBe(false);
    expect(root.dataset.themeBackgroundDark).toBeUndefined();
    expect(root.dataset.themeBackgroundLight).toBe("default");
    expect(root.dataset.theme).toBe("github-light");
    applyThemeToDocument("vitesse-dark");
    expect(root.dataset.themeBackgroundLight).toBeUndefined();
    expect(root.dataset.themeBackgroundDark).toBe("vitesse-dark");
  });
});
