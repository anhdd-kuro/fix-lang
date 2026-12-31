/**
 * @file tray.ts
 * @description Tray icon, menu, and related logic for FixLang.
 */
import path from "path";
import {
  Tray,
  nativeImage,
  app,
  BrowserWindow,
  ipcMain,
  screen,
} from "electron";
import { clampToWorkArea } from "./cursorPlacement";
import { attachThemeSync } from "./attachThemeSync";
import appIcon from "../../../resources/tray.png?asset";

const TRAY_SIZE = { width: 336, height: 688 };

let trayWindow: BrowserWindow | null = null;

let appTray: Tray | null = null;

/**
 * Creates or returns the hidden tray BrowserWindow.
 */
export function createTrayWindow(): BrowserWindow {
  if (trayWindow) return trayWindow;
  trayWindow = new BrowserWindow({
    ...TRAY_SIZE,
    show: false,
    frame: false,
    resizable: false,
    focusable: true,
    alwaysOnTop: true,
    skipTaskbar: true,
    transparent: true,
    backgroundColor: "#00000000",
    hasShadow: true,
    webPreferences: {
      preload: path.join(app.getAppPath(), "out/preload/index.cjs"),
      contextIsolation: true,
      devTools: true,
      nodeIntegration: false,
      sandbox: false,
    },
  });
  // Prevent overlay from appearing in task switchers
  trayWindow.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });

  const trayWindowHtml = path.join(
    __dirname,
    "../renderer/TrayWindow/index.html",
  );
  void trayWindow.loadFile(trayWindowHtml);
  attachThemeSync(trayWindow);
  trayWindow.on("blur", hideTrayWindow);
  return trayWindow;
}

/**
 * Show or hide tray at tray icon with specified view
 */
export function showTrayWindow() {
  if (!trayWindow) return;
  if (trayWindow.isVisible()) {
    hideTrayWindow();
    return;
  }
  const bounds = getAppTrayBounds();
  if (bounds) {
    const { workArea } = screen.getDisplayMatching(bounds);
    const width = Math.min(TRAY_SIZE.width, workArea.width);
    const height = Math.min(TRAY_SIZE.height, workArea.height);
    const position = clampToWorkArea({
      cursor: {
        x: Math.round(bounds.x + (bounds.width - width) / 2),
        y:
          process.platform === "darwin"
            ? bounds.y + bounds.height
            : bounds.y - height,
      },
      workArea,
      width,
      height,
      offset: 0,
    });
    trayWindow.setBounds({ ...position, width, height });
  }
  trayWindow.showInactive();
  trayWindow.focus();
}

/**
 * Hides the tray window.
 */
export function hideTrayWindow(): void {
  trayWindow?.hide();
}

/**
 * Initializes the tray window on app ready and sets up IPC handlers.
 */
export function initializeTrayWindow(): void {
  void app.whenReady().then(() => {
    createTrayWindow();
    ipcMain.on("hide-tray", () => {
      hideTrayWindow();
    });
  });

  app.on("will-quit", () => {
    if (trayWindow) {
      trayWindow.destroy();
      trayWindow = null;
    }
  });
}

export const setupTray = () => {
  try {
    const trayIcon = nativeImage.createFromPath(appIcon);
    if (process.platform === "darwin") {
      trayIcon.setTemplateImage(false);
    }
    appTray = new Tray(trayIcon);
    appTray.setToolTip("FixLang");
    appTray.on("click", () => {
      showTrayWindow();
    });
  } catch (err) {
    console.error("Failed to initialize app tray:", err);
  }
};

export const getAppTrayBounds = () => {
  if (!appTray) return null;
  return appTray.getBounds();
};
