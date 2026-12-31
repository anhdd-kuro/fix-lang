/** WCAG 2.2 AA against the actual background presets loaded by Electron. */
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { contrastRatio } from "~/themes/compositeColor";
import { THEME_PRESETS } from "../themes";
import { selectOptionSurface } from "./selectOptionSurface";

const TEXT_FLOOR = 4.5;
const NON_TEXT_FLOOR = 3;

type Preset = { theme: string; tokens: Map<string, string> };

const css = readFileSync("src/renderer/themes/presets.css", "utf8");
const PRESETS: Preset[] = THEME_PRESETS.map(({ id, mode, backgroundId }) => {
  const selector = mode === "dark" ? "html.dark" : "html:not(.dark)";
  const rule = `${selector}[data-theme-background-${mode}="${backgroundId}"]`;
  const body = css.split(rule)[1]?.split("}")[0];
  if (!body) throw new Error(`Missing preset CSS for ${id}`);
  const tokens = new Map<string, string>();
  for (const [, key, value] of body.matchAll(/^\s*--([\w-]+):\s*([^;]+);/gm)) {
    tokens.set(key, value.trim());
  }
  return { theme: id, tokens };
});

/** `var(--x)` → `x`; anything else (e.g. `transparent`) is returned as null. */
const tokenName = (cssValue: string): string | null =>
  /^var\(--([\w-]+)\)$/.exec(cssValue)?.[1] ?? null;

const resolve = (preset: Preset, token: string): string => {
  const value = preset.tokens.get(token);
  if (value === undefined) {
    throw new Error(`${preset.theme} is missing --${token}`);
  }
  return value;
};

const worstPairing = (
  background: string,
  foreground: string,
): { ratio: number; theme: string } =>
  PRESETS.reduce(
    (worst, preset) => {
      const ratio = contrastRatio(
        resolve(preset, background),
        resolve(preset, foreground),
      );
      return ratio < worst.ratio ? { ratio, theme: preset.theme } : worst;
    },
    { ratio: Infinity, theme: "" },
  );

const expectFloor = (
  background: string,
  foreground: string,
  floor: number,
): void => {
  const { ratio, theme } = worstPairing(background, foreground);
  expect(
    ratio,
    `--${foreground} on --${background} is ${ratio.toFixed(2)}:1 in ${theme}, below ${floor}:1`,
  ).toBeGreaterThanOrEqual(floor);
};

describe("select colour pairings across every generated theme", () => {
  it("reads all active presets", () => {
    expect(PRESETS).toHaveLength(92);
    expect(PRESETS.every((preset) => preset.tokens.size > 0)).toBe(true);
  });

  it("keeps every menu row's text readable on the row it sits on", () => {
    // Straight from the shared table, so a token swapped there is measured here
    // rather than merely re-asserted.
    const rows = [
      { state: { isFocused: false, isSelected: false }, background: "popover" },
      {
        state: { isFocused: true, isSelected: false },
        background: "muted",
      },
      { state: { isFocused: false, isSelected: true }, background: "accent" },
    ];

    for (const { state, background } of rows) {
      const foreground = tokenName(selectOptionSurface(state).color);
      expect(foreground).not.toBeNull();
      expectFloor(background, foreground as string, TEXT_FLOOR);
    }
  });

  it("uses distinct menu, hover and selection colors in each preset", () => {
    for (const preset of PRESETS) {
      const colors = ["popover", "muted", "accent"].map((token) =>
        resolve(preset, token),
      );
      expect(new Set(colors).size, preset.theme).toBe(3);
    }
  });

  it("keeps the primary button and selected segments readable", () => {
    expectFloor("primary", "primary-foreground", TEXT_FLOOR);
  });

  it("keeps the control's own text readable on the field surface", () => {
    expectFloor("background", "foreground", TEXT_FLOOR);
  });

  it("keeps the empty-result message readable on the menu", () => {
    expectFloor("popover", "popover-foreground", TEXT_FLOOR);
  });

  it("keeps both indicator icons above the non-text floor, resting and hovered", () => {
    expectFloor("background", "muted-foreground", NON_TEXT_FLOOR);
    expectFloor("muted", "foreground", NON_TEXT_FLOOR);
    expectFloor("background", "ring", NON_TEXT_FLOOR);
    expectFloor("background", "foreground", NON_TEXT_FLOOR);
  });

  it("keeps MultiSelect's hovered row readable, since it shares the hover pairing", () => {
    expectFloor("muted", "foreground", TEXT_FLOOR);
  });

  it("keeps disabled options and metadata legible on both menu surfaces", () => {
    expectFloor("popover", "muted-foreground", TEXT_FLOOR);
    expectFloor("accent", "muted-foreground", TEXT_FLOOR);
  });

  it("detects an incorrect primary button text pairing", () => {
    expect(worstPairing("primary", "foreground").ratio).toBeLessThan(
      NON_TEXT_FLOOR,
    );
  });
});
