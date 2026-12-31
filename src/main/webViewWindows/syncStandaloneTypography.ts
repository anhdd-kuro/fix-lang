/**
 * @file syncStandaloneTypography.ts
 * @description Pushes typography CSS variables into standalone HTML windows.
 */
import {
  resolveFontFamilyCss,
  resolveFontSizeCss,
  type AppearanceTypography,
} from "~/features/appearance/shared/typography";

export const buildStandaloneTypographyScript = (
  typography: AppearanceTypography,
): string =>
  `(() => {
    const root = document.documentElement;
    root.style.setProperty("--font-size-base", ${JSON.stringify(resolveFontSizeCss(typography))});
    root.style.setProperty("--font-family-ui", ${JSON.stringify(resolveFontFamilyCss(typography))});
    root.dataset.fontSize = ${JSON.stringify(typography.fontSize)};
    root.dataset.fontFamily = ${JSON.stringify(typography.fontFamily)};
  })()`;

export const applyStandaloneTypography = (
  webContents: Electron.WebContents,
  typography: AppearanceTypography,
): void => {
  if (webContents.isDestroyed?.() === true) {
    return;
  }

  void webContents.executeJavaScript(
    buildStandaloneTypographyScript(typography),
  );
};
