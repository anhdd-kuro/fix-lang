/**
 * Theme-related preload functionality.
 */
import { ipcRenderer } from "electron";
import { isThemeId, type ThemeId } from "~/features/theme/store/themeIds";

export const themeFeature = {
  getTheme: (): Promise<{ themeId: ThemeId }> =>
    ipcRenderer.invoke("get-theme"),

  setTheme: (
    themeId: ThemeId,
  ): Promise<{ success: boolean; error?: string }> => {
    if (!isThemeId(themeId)) {
      return Promise.resolve({ success: false, error: "Invalid theme id" });
    }
    return ipcRenderer.invoke("set-theme", themeId);
  },

  onThemeChanged: (callback: (themeId: ThemeId) => void): (() => void) => {
    const listener = (_event: Electron.IpcRendererEvent, themeId: ThemeId) => {
      if (isThemeId(themeId)) callback(themeId);
    };
    ipcRenderer.on("theme-changed", listener);
    return () => {
      ipcRenderer.removeListener("theme-changed", listener);
    };
  },
};

export type ThemeFeature = typeof themeFeature;
