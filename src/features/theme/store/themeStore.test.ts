import { beforeEach, describe, expect, it, vi } from "vitest";
import {
  DEFAULT_LIGHT_THEME_ID,
  DEFAULT_THEME_ID,
  isThemeId,
  THEME_IDS,
} from "./themeIds";
import { THEME_IDS as LEGACY_IDS } from "./themeIds.generated";
import { themeStore } from "./themeStore";

const values = vi.hoisted(() => new Map<string, string>());

vi.mock("electron-store", () => ({
  default: class {
    get(key: string) {
      return values.get(key) ?? null;
    }
    set(key: string, value: string) {
      values.set(key, value);
    }
  },
}));

describe("theme store", () => {
  beforeEach(() => values.clear());

  it("accepts every bundled preset and rejects invalid IDs for new writes", () => {
    for (const id of THEME_IDS) expect(isThemeId(id)).toBe(true);
    for (const invalid of [
      "light",
      "",
      "default",
      "brand-codex-dark",
      null,
      undefined,
    ]) {
      expect(isThemeId(invalid)).toBe(false);
    }
  });

  it.each([
    [true, "vitesse-dark"],
    [false, "karabiner-light"],
  ] as const)(
    "uses the system mode only on first launch (dark = %s)",
    (dark, expected) => {
      themeStore.initialize(dark);
      expect(themeStore.getThemeId()).toBe(expected);
      themeStore.initialize(!dark);
      expect(themeStore.getThemeId()).toBe(expected);
      themeStore.setThemeId("dracula");
      themeStore.initialize(false);
      expect(themeStore.getThemeId()).toBe("dracula");
    },
  );

  it("migrates every previously shipped ID to a valid preset", () => {
    for (const id of LEGACY_IDS) {
      values.set("themeId", id);
      themeStore.initialize(false);
      expect(isThemeId(values.get("themeId")), id).toBe(true);
      const selected = themeStore.getThemeId();
      themeStore.initialize(true);
      expect(themeStore.getThemeId()).toBe(selected);
      if (isThemeId(id)) expect(selected).toBe(id);
    }
  });

  it.each([
    ["github-light-default", "github-light"],
    ["tc-github-dark", "github-dark"],
    ["tc-catppuccin-mocha", "catppuccin-mocha"],
    ["tc-nord-default", "nord"],
    ["brand-codex-dark", "codex-dark"],
    ["brand-cursor-dark", "cursor"],
    ["atom", "one-dark-pro"],
    ["tc-iceberg-light", DEFAULT_LIGHT_THEME_ID],
    ["tc-iceberg-dark", DEFAULT_THEME_ID],
  ])("maps saved %s to %s", (legacy, expected) => {
    values.set("themeId", legacy);
    themeStore.initialize(true);
    expect(values.get("themeId")).toBe(expected);
  });
});
