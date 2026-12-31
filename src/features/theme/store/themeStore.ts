/**
 * @file themeStore.ts
 * @description Persists the active UI theme preset.
 */
import Store from "electron-store";
import {
  DEFAULT_THEME_ID,
  DEFAULT_LIGHT_THEME_ID,
  type ThemeId,
} from "./themeIds";
import { resolveStoredTheme } from "./legacyThemes";

type ThemeStoreSchema = {
  themeId: string | null;
};

class ThemeStore {
  private store: Store<ThemeStoreSchema>;

  constructor() {
    this.store = new Store<ThemeStoreSchema>({
      name: "theme",
      defaults: {
        themeId: null,
      },
      clearInvalidConfig: true,
    });
  }

  initialize(dark: boolean): void {
    const stored = this.store.get("themeId", null);
    const selected = resolveStoredTheme(
      stored,
      dark ? DEFAULT_THEME_ID : DEFAULT_LIGHT_THEME_ID,
    );
    if (selected !== stored) this.setThemeId(selected);
  }

  getThemeId(): ThemeId {
    return resolveStoredTheme(
      this.store.get("themeId", null),
      DEFAULT_THEME_ID,
    );
  }

  setThemeId(themeId: ThemeId): void {
    this.store.set("themeId", themeId);
  }
}

export const themeStore = new ThemeStore();

export type { ThemeId } from "./themeIds";
export { isThemeId } from "./themeIds";
