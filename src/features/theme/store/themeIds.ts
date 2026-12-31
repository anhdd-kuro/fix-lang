import { z } from "zod";
import { schemaGuard } from "../../core/shared/schemaGuard";
import { BACKGROUNDS } from "./backgrounds";

export const THEME_IDS = BACKGROUNDS.map(([id]) => id);
export type ThemeId = (typeof THEME_IDS)[number];
export const DEFAULT_THEME_ID = "vitesse-dark" satisfies ThemeId;
export const DEFAULT_LIGHT_THEME_ID = "karabiner-light" satisfies ThemeId;
export const isThemeId = schemaGuard(z.enum(THEME_IDS));

export const backgroundId = (id: ThemeId) =>
  id === "github-light" || id === "github-dark" ? "default" : id;
