import { expect, it, vi } from "vitest";
import { themeFeature } from "./theme";
import type { ThemeId } from "../store/themeIds";

const bridge = vi.hoisted(() => ({
  invoke: vi.fn().mockResolvedValue({ success: true }),
  on: vi.fn(),
  removeListener: vi.fn(),
}));
vi.mock("electron", () => ({ ipcRenderer: bridge }));

it("only writes active IDs and ignores invalid broadcasts", async () => {
  expect(await themeFeature.setTheme("brand-codex-dark" as ThemeId)).toEqual({
    success: false,
    error: "Invalid theme id",
  });
  expect(bridge.invoke).not.toHaveBeenCalled();
  await themeFeature.setTheme("github-dark");
  expect(bridge.invoke).toHaveBeenCalledWith("set-theme", "github-dark");

  const callback = vi.fn();
  const unsubscribe = themeFeature.onThemeChanged(callback);
  const listener = bridge.on.mock.calls[0][1];
  listener({}, "unknown");
  listener({}, "github-light");
  expect(callback).toHaveBeenCalledExactlyOnceWith("github-light");
  unsubscribe();
  expect(bridge.removeListener).toHaveBeenCalledWith("theme-changed", listener);
});
