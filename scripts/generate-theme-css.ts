/**
 * @file generate-theme-css.ts
 * @description Builds the active swatches and standalone popup colors from
 * presets.css. The old tm-themes CSS remains a migration and contrast fixture.
 *
 * Usage: bun run themes:generate
 */
import { mkdir, readdir, readFile, unlink, writeFile } from "node:fs/promises";
import path from "node:path";
import { BACKGROUNDS } from "../src/features/theme/store/backgrounds";
import {
  backgroundId,
  DEFAULT_THEME_ID as ACTIVE_DEFAULT,
} from "../src/features/theme/store/themeIds";
import { tmThemeToSemanticTokens } from "../src/themes/tmThemeToSemanticTokens";
import type { SemanticTokenKey, TmTheme } from "../src/themes/tmThemeTypes";
import {
  DEFAULT_THEME_ID,
  OVERLAY_HTML,
  THEME_CSS_DIR,
  THEME_IDS_GENERATED,
  THEME_IMPORTS_CSS,
  THEME_JSON_DIR,
  THEME_BRANDS_JSON_DIR,
  THEME_MANIFEST_GENERATED,
  THEME_TERMINAL_JSON_DIR,
} from "./themes-paths";

type ThemeEntry = {
  id: string;
  label: string;
  type: "dark" | "light";
  tokens: ReturnType<typeof tmThemeToSemanticTokens>;
};

// SAFETY: `tmThemeToSemanticTokens` returns a `SemanticTokens` record, whose
// keys are exactly the `SemanticTokenKey` union.
const SEMANTIC_KEYS = Object.keys(
  tmThemeToSemanticTokens({ name: "fallback", colors: {} }),
) as SemanticTokenKey[];

const toCssBlock = (selector: string, tokens: ThemeEntry["tokens"]): string => {
  const lines = SEMANTIC_KEYS.map((key) => `  ${key}: ${tokens[key]};`);
  return `${selector} {\n${lines.join("\n")}\n}`;
};

const themeSelector = (id: string, isDefault: boolean): string => {
  if (isDefault) {
    return [
      "html:not([data-theme])",
      'html[data-theme="default"]',
      `html[data-theme="${id}"]`,
    ].join(",\n");
  }

  return `html[data-theme="${id}"]`;
};

const toPresetCss = (entry: ThemeEntry, isDefault: boolean): string => {
  const header = `/**\n * Auto-generated from ${entry.id}.json — do not edit.\n * Run \`bun run themes:generate\` to regenerate.\n */`;

  return [
    header,
    toCssBlock(themeSelector(entry.id, isDefault), entry.tokens),
  ].join("\n\n");
};

const overlaySelector = (id: string, isDefault: boolean): string => {
  if (isDefault) {
    return [
      "html:not([data-theme])",
      'html[data-theme="default"]',
      `html[data-theme="${id}"]`,
    ].join(",\n    ");
  }

  return `html[data-theme="${id}"]`;
};

const generateActiveThemes = async (): Promise<void> => {
  const css = await readFile(
    path.join(THEME_CSS_DIR, "../presets.css"),
    "utf8",
  );
  const overlays: string[] = [];
  const swatches = BACKGROUNDS.map(([id, , mode]) => {
    const root = mode === "light" ? "html:not(.dark)" : "html.dark";
    const selector = `${root}[data-theme-background-${mode}="${backgroundId(id)}"]`;
    const block = css.split(`${selector} {`)[1]?.split("}")[0];
    if (!block) throw new Error(`Missing theme selector ${selector}`);

    const color = (role: string) => {
      const value = block.match(
        new RegExp(`--${role}:\\s*(#[a-f0-9]{6});`, "i"),
      )?.[1];
      if (!value) throw new Error(`Missing color --${role} for ${id}`);
      return value;
    };
    const swatch = {
      background: color("background"),
      primary: color("primary"),
      accent: color("accent"),
    };
    overlays.push(`    ${overlaySelector(id, id === ACTIVE_DEFAULT)} {
      --overlay-spinner: ${swatch.primary};
      --overlay-spinner-track: ${color("muted-foreground")};
      --popover: ${color("popover")};
      --popover-foreground: ${color("popover-foreground")};
      --primary-foreground: ${color("primary-foreground")};
      --accent: ${swatch.accent};
      --border: ${color("border")};
    }`);
    return [id, swatch];
  });

  const content = `// Generated from presets.css by bun run themes:generate.
export const SWATCHES = ${JSON.stringify(Object.fromEntries(swatches), null, 2)} as const;
`;
  await writeFile(THEME_MANIFEST_GENERATED, content, "utf8");
  await patchOverlayHtml(overlays.join("\n\n"));
};

const patchOverlayHtml = async (overlayStyles: string): Promise<void> => {
  const html = await readFile(OVERLAY_HTML, "utf8");
  const startMarker = "    /* GENERATED_OVERLAY_THEMES_START */";
  const endMarker = "    /* GENERATED_OVERLAY_THEMES_END */";

  const startIndex = html.indexOf(startMarker);
  const endIndex = html.indexOf(endMarker);

  if (startIndex === -1 || endIndex === -1) {
    throw new Error(
      "overlay.html is missing GENERATED_OVERLAY_THEMES markers — cannot patch",
    );
  }

  const before = html.slice(0, startIndex + startMarker.length);
  const after = html.slice(endIndex);
  const patched = `${before}\n${overlayStyles}\n${after}`;

  await writeFile(OVERLAY_HTML, patched, "utf8");
};

const generateThemeIdsFile = async (entries: ThemeEntry[]): Promise<void> => {
  const ids = entries.map((entry) => entry.id);
  const idsLiteral = ids.map((id) => `  "${id}",`).join("\n");

  const content = `/**
 * AUTO-GENERATED — do not edit.
 * Run \`bun run themes:generate\` to regenerate.
 */

export const THEME_IDS = [
${idsLiteral}
] as const;

export type ThemeId = (typeof THEME_IDS)[number];

export const DEFAULT_THEME_ID: ThemeId = "${DEFAULT_THEME_ID}";

/**
 * Type guard for theme IDs received over IPC.
 */
export const isThemeId = (value: unknown): value is ThemeId =>
  typeof value === "string" && (THEME_IDS as readonly string[]).includes(value);
`;

  await writeFile(THEME_IDS_GENERATED, content, "utf8");
};

const loadThemeEntries = async (): Promise<ThemeEntry[]> => {
  const sourceFiles: { id: string; filePath: string }[] = [];

  const shikiFiles = (await readdir(THEME_JSON_DIR))
    .filter((file) => file.endsWith(".json"))
    .sort((a, b) => a.localeCompare(b));

  for (const file of shikiFiles) {
    sourceFiles.push({
      id: file.replace(/\.json$/, ""),
      filePath: path.join(THEME_JSON_DIR, file),
    });
  }

  for (const dir of [THEME_TERMINAL_JSON_DIR, THEME_BRANDS_JSON_DIR]) {
    let files: string[];
    try {
      files = (await readdir(dir))
        .filter((file) => file.endsWith(".json"))
        .sort((a, b) => a.localeCompare(b));
    } catch {
      files = [];
    }

    for (const file of files) {
      sourceFiles.push({
        id: file.replace(/\.json$/, ""),
        filePath: path.join(dir, file),
      });
    }
  }

  if (sourceFiles.length === 0) {
    throw new Error("No JSON themes found in theme source directories");
  }

  const sourceIds = sourceFiles.map((source) => source.id);
  const duplicateIds = sourceIds.filter(
    (id, index) => sourceIds.indexOf(id) !== index,
  );
  if (duplicateIds.length > 0) {
    throw new Error(
      `Duplicate theme source IDs: ${[...new Set(duplicateIds)].join(", ")}`,
    );
  }

  const entries: ThemeEntry[] = [];

  for (const source of sourceFiles) {
    const raw = await readFile(source.filePath, "utf8");
    // SAFETY: every source is a checked-in tm-theme JSON written by
    // `themes:download` (shiki tm-themes) or `alacrittyToTmTheme`, and
    // `tmThemeToSemanticTokens` falls back for any absent optional field.
    const theme = JSON.parse(raw) as TmTheme;
    const tokens = tmThemeToSemanticTokens(theme);
    const type = theme.type === "light" ? "light" : "dark";

    entries.push({
      id: source.id,
      label: theme.displayName ?? theme.name ?? source.id,
      type,
      tokens,
    });
  }

  entries.sort((a, b) => a.id.localeCompare(b.id));

  if (!entries.some((entry) => entry.id === DEFAULT_THEME_ID)) {
    throw new Error(
      `Default theme "${DEFAULT_THEME_ID}" not found in theme sources`,
    );
  }

  return entries;
};

const removeStalePresetFiles = async (
  entries: readonly ThemeEntry[],
): Promise<void> => {
  const expectedPresetFiles = new Set(
    entries.map((entry) => `preset-${entry.id}.css`),
  );
  const existingPresetFiles = (await readdir(THEME_CSS_DIR)).filter((file) =>
    /^preset-.+\.css$/.test(file),
  );

  await Promise.all(
    existingPresetFiles
      .filter((file) => !expectedPresetFiles.has(file))
      .map((file) => unlink(path.join(THEME_CSS_DIR, file))),
  );
};

const main = async (): Promise<void> => {
  await mkdir(THEME_CSS_DIR, { recursive: true });

  const entries = await loadThemeEntries();
  await removeStalePresetFiles(entries);
  const importLines: string[] = [];

  for (const entry of entries) {
    const cssFileName = `preset-${entry.id}.css`;
    const cssPath = path.join(THEME_CSS_DIR, cssFileName);
    const isDefault = entry.id === DEFAULT_THEME_ID;

    await writeFile(cssPath, `${toPresetCss(entry, isDefault)}\n`, "utf8");
    importLines.push(`@import "./${cssFileName}";`);
  }

  const importsContent = `/**
 * AUTO-GENERATED — do not edit.
 * Run \`bun run themes:generate\` to regenerate.
 */
${importLines.join("\n")}
`;

  await writeFile(THEME_IMPORTS_CSS, importsContent, "utf8");
  await generateThemeIdsFile(entries);
  await generateActiveThemes();

  console.log(
    `Generated ${BACKGROUNDS.length} theme previews and ${entries.length} legacy fixtures`,
  );
};

main().catch((cause: unknown) => {
  const message = cause instanceof Error ? cause.message : String(cause);
  console.error(`Theme generation failed: ${message}`);
  process.exit(1);
});
