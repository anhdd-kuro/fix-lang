import { BACKGROUNDS } from "~/features/theme/store/backgrounds";
import {
  backgroundId,
  DEFAULT_THEME_ID,
  type ThemeId,
} from "~/features/theme/store/themeIds";
import { SWATCHES } from "./manifest.generated";

export type { ThemeId } from "~/features/theme/store/themeIds";

export const THEME_PRESETS = BACKGROUNDS.map(([id, label, mode]) => ({
  id,
  label,
  mode,
  backgroundId: backgroundId(id),
  description: mode === "dark" ? "Dark" : "Light",
  swatch: SWATCHES[id],
}));

export type ThemePreset = (typeof THEME_PRESETS)[number];

export const applyThemeToDocument = (themeId: ThemeId): void => {
  const root = document.documentElement;
  const preset =
    THEME_PRESETS.find(({ id }) => id === themeId) ??
    THEME_PRESETS.find(({ id }) => id === DEFAULT_THEME_ID);
  if (!preset) return;

  root.classList.toggle("dark", preset.mode === "dark");
  root.style.colorScheme = preset.mode;
  delete root.dataset.themeBackgroundDark;
  delete root.dataset.themeBackgroundLight;
  root.setAttribute(
    `data-theme-background-${preset.mode}`,
    preset.backgroundId,
  );
  root.dataset.theme = preset.id;
};
