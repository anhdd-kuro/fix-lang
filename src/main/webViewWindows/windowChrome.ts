import type { BrowserWindowConstructorOptions } from "electron";

/** Native macOS buttons stay in the first 40px of the renderer's drag region. */
export const hiddenTitleBar = {
  titleBarStyle: "hidden",
  trafficLightPosition: { x: 16, y: 13 },
} satisfies BrowserWindowConstructorOptions;
