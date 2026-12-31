import { readFileSync } from "node:fs";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { DEFAULT_APPEARANCE_TYPOGRAPHY } from "~/features/appearance/shared/typography";
import { applyTypographyToDocument } from "./applyTypographyToDocument";

describe("design system scale", () => {
  afterEach(() => {
    const root = document.documentElement;
    delete root.dataset.fontSize;
    delete root.dataset.fontFamily;
    root.style.removeProperty("--font-size-base");
    root.style.removeProperty("--font-family-ui");
  });

  it("scales rem spacing and text from the same 13px body baseline", () => {
    const css = readFileSync(join(__dirname, "../main.css"), "utf8");
    const tokens = readFileSync(
      join(__dirname, "../styles/tokens.css"),
      "utf8",
    );
    expect(css).toContain(
      "--ui-font-size: calc(var(--font-size-base, 13px) * 16 / 13)",
    );
    expect(css).toContain(
      "font-size: clamp(14px, var(--ui-font-size, 1rem), 22px)",
    );
    expect(tokens).toContain("--text-body-sm: 0.8125rem");
    expect(tokens).toContain("--spacing-control: 2rem");
  });

  it("applies the bundled font by default and preserves custom CSS units", () => {
    const root = document.documentElement;
    applyTypographyToDocument(DEFAULT_APPEARANCE_TYPOGRAPHY);
    expect(root.style.getPropertyValue("--font-size-base")).toBe("13px");
    expect(root.style.getPropertyValue("--font-family-ui")).toContain(
      "Lexend Variable",
    );
    applyTypographyToDocument({
      ...DEFAULT_APPEARANCE_TYPOGRAPHY,
      fontSize: "custom",
      customFontSize: "1.1rem",
    });
    expect(root.style.getPropertyValue("--font-size-base")).toBe("1.1rem");
  });
});
