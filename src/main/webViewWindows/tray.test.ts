import { expect, it, vi } from "vitest";
import { createTrayWindow, setupTray, showTrayWindow } from "./tray";

const display = vi.hoisted(() => ({
  workArea: { x: -960, y: 24, width: 960, height: 600 },
}));
const icon = vi.hoisted(() => ({ x: -22, y: 0, width: 20, height: 24 }));

vi.mock("./attachThemeSync", () => ({ attachThemeSync: vi.fn() }));
vi.mock("../../../resources/tray.png?asset", () => ({ default: "tray.png" }));
vi.mock("electron", () => ({
  app: { getAppPath: () => "/app" },
  nativeImage: { createFromPath: () => ({ setTemplateImage: vi.fn() }) },
  screen: { getDisplayMatching: () => display },
  Tray: class {
    getBounds = () => icon;
    setToolTip = vi.fn();
    on = vi.fn();
  },
  BrowserWindow: class {
    setVisibleOnAllWorkspaces = vi.fn();
    loadFile = vi.fn();
    on = vi.fn();
    isVisible = () => false;
    setBounds = vi.fn();
    showInactive = vi.fn();
    focus = vi.fn();
  },
}));

it("keeps the tray within a small display and restores its size on a larger one", () => {
  setupTray();
  const win = createTrayWindow();
  showTrayWindow();
  expect(win.setBounds).toHaveBeenCalledWith({
    x: -336,
    y: 24,
    width: 336,
    height: 600,
  });
  expect(win.setBounds).toHaveBeenCalledBefore(vi.mocked(win.showInactive));

  display.workArea = { x: 0, y: 24, width: 1440, height: 920 };
  icon.x = 710;
  showTrayWindow();
  expect(win.setBounds).toHaveBeenLastCalledWith({
    x: 552,
    y: 24,
    width: 336,
    height: 688,
  });
});
