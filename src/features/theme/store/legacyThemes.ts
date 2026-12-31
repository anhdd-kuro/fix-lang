import { z } from "zod";
import {
  DEFAULT_LIGHT_THEME_ID,
  DEFAULT_THEME_ID,
  isThemeId,
  type ThemeId,
} from "./themeIds";
import { isThemeId as isLegacyThemeId } from "./themeIds.generated";

// The terminal collection reused palette names with a tc- prefix and a
// -default suffix. Only strip those on IDs that actually shipped.
const aliases = new Map<string, ThemeId>([
  ["default", "vscode-plus-dark"],
  ["ocean-dark", "ocean-navy"],
  ["cursor-dark", "cursor"],
  ["atom", "one-dark-pro"],
  ["copilot", "night-owl"],
  ["claude-code-dark", "claude-dark"],
  ["ayu-dark", "ayu"],
  ["brand-claude-code-dark", "claude-dark"],
  ["brand-codex-dark", "codex-dark"],
  ["brand-cursor-dark", "cursor"],
  ["dark-plus", "vscode-plus-dark"],
  ["light-plus", "vscode-plus-light"],
  ["dracula-soft", "dracula"],
  ["everforest-dark", "everforest"],
  ["github-dark-colorblind", "github-dark"],
  ["github-dark-dimmed", "github-dark"],
  ["github-dark-high-contrast", "github-dark"],
  ["github-light-high-contrast", "github-light"],
  ["gruvbox-dark", "gruvbox"],
  ["gruvbox-dark-hard", "gruvbox"],
  ["gruvbox-dark-medium", "gruvbox"],
  ["gruvbox-dark-soft", "gruvbox"],
  ["gruvbox-dark-hard-contrast", "gruvbox"],
  ["gruvbox-dark-soft-contrast", "gruvbox"],
  ["kanagawa-dragon", "kanagawa-wave"],
  ["material-theme", "material"],
  ["material-theme-darker", "material"],
  ["material-theme-lighter", "material-lighter"],
  ["material-theme-ocean", "ocean-navy"],
  ["material-theme-palenight", "material-palenight"],
  ["night-owl-dark", "night-owl"],
  ["nordic", "nord"],
  ["one-half-dark", "one-dark"],
  ["one-half-light", "one-light"],
  ["rose-pine-moon", "rose-pine"],
  ["shades-of-purple-super-dark", "shades-of-purple"],
  ["tokyo-night-day", "tokyo-night-light"],
  ["tokyo-night-moon", "tokyo-night"],
  ["tokyo-night-storm", "tokyo-night"],
  ["vitesse-black", "vitesse-dark"],
]);

// A few discontinued palettes have no equivalent. Keep their light/dark
// appearance while falling back to the new default for that mode.
const retiredLight = new Set([
  "gruvbox-light-hard",
  "gruvbox-light-medium",
  "gruvbox-light-soft",
  "horizon-bright",
  "kanagawa-lotus",
  "slack-ochin",
  "snazzy-light",
  "tc-gruvbox-light",
  "tc-iceberg-light",
  "tc-kanagawa-lotus",
  "tc-nightfox-dawnfox",
  "tc-nightfox-dayfox",
  "tc-seoul256-light",
  "tc-tomorrow-default",
  "tc-zenbones-neobones-light",
  "tc-zenbones-zenwritten-light",
]);

export const resolveStoredTheme = <Input>(
  value: Input,
  fallback: ThemeId,
): ThemeId => {
  const parsed = z.string().safeParse(value);
  if (!parsed.success) return fallback;
  const id = parsed.data;
  if (isThemeId(id)) return id;
  if (!isLegacyThemeId(id)) return aliases.get(id) ?? fallback;
  const shortId = id.replace(/^tc-/, "").replace(/-default$/, "");
  if (isThemeId(shortId)) return shortId;
  return (
    aliases.get(shortId) ??
    (retiredLight.has(id) ? DEFAULT_LIGHT_THEME_ID : DEFAULT_THEME_ID)
  );
};
