import { SettingsSection } from "./SettingsSection";
import React, { useMemo, useState } from "react";
import { twJoin } from "tailwind-merge";
import { useAppearanceTypography } from "../hooks/useAppearanceTypography";
import { useTheme } from "../hooks/useTheme";
import { useI18n } from "../i18n/useI18n";
import { THEME_PRESETS } from "../themes";
import { Button } from "./Button";
import { FontFamilyTabs } from "./FontFamilyTabs";
import { FontSizeTabs } from "./FontSizeTabs";
import { Input } from "./Input";
import type { ThemeId } from "~/features/theme/store/themeIds";

const THEME_CARD_MIN = "9.5rem";
const THEME_CARD_MAX = "13rem";

/**
 * Appearance settings — searchable theme preset picker with compact preview cards.
 */
export const SettingAppearance: React.FC = () => {
  const { t } = useI18n();
  const { themeId, setTheme, isLoading } = useTheme();
  const {
    typography,
    setFontSize,
    setFontFamily,
    setCustomFontSize,
    setCustomFontFamily,
    isLoading: typographyLoading,
  } = useAppearanceTypography();
  const [query, setQuery] = useState("");

  const filteredPresets = useMemo(() => {
    const normalized = query.trim().toLowerCase();
    if (!normalized) {
      return THEME_PRESETS;
    }

    return THEME_PRESETS.filter(
      (preset) =>
        preset.label.toLowerCase().includes(normalized) ||
        preset.id.toLowerCase().includes(normalized) ||
        preset.mode.includes(normalized) ||
        t(`settings.appearance.mode.${preset.mode}`)
          .toLowerCase()
          .includes(normalized),
    );
  }, [query, t]);

  const handleSelect = async (nextThemeId: ThemeId) => {
    if (nextThemeId === themeId) {
      return;
    }
    await setTheme(nextThemeId);
  };

  return (
    <div className="flex flex-col gap-lg">
      <SettingsSection title={t("settings.appearance.fontSize.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.appearance.fontSize.description")}
        </p>
        <div>
          <FontSizeTabs
            value={typography.fontSize}
            onChange={(fontSize) => {
              void setFontSize(fontSize);
            }}
            disabled={typographyLoading}
            className="w-full [&>button]:px-xs"
          />
        </div>
        {typography.fontSize === "custom" ? (
          <div className="flex flex-col gap-xxs">
            <label
              htmlFor="appearance-custom-font-size"
              className="text-body-sm text-foreground"
            >
              {t("settings.appearance.fontSize.customLabel")}
            </label>
            <Input
              key={typography.customFontSize}
              id="appearance-custom-font-size"
              type="text"
              defaultValue={typography.customFontSize}
              disabled={typographyLoading}
              placeholder={t("settings.appearance.fontSize.customPlaceholder")}
              className="w-full"
              onBlur={(event) => {
                const trimmed = event.target.value.trim();
                if (
                  trimmed.length === 0 ||
                  trimmed === typography.customFontSize
                ) {
                  event.target.value = typography.customFontSize;
                  return;
                }
                void setCustomFontSize(trimmed).catch(() => {
                  event.target.value = typography.customFontSize;
                });
              }}
              onKeyDown={(event) => {
                if (event.key === "Enter") {
                  event.currentTarget.blur();
                }
              }}
            />
            <p className="text-caption text-muted-foreground">
              {t("settings.appearance.fontSize.customHint")}
            </p>
          </div>
        ) : null}
      </SettingsSection>

      <SettingsSection title={t("settings.appearance.fontFamily.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.appearance.fontFamily.description")}
        </p>
        <div>
          <FontFamilyTabs
            value={typography.fontFamily}
            onChange={(fontFamily) => {
              void setFontFamily(fontFamily);
            }}
            disabled={typographyLoading}
            className="w-full [&>button]:px-xs"
          />
        </div>
        {typography.fontFamily === "custom" ? (
          <div className="flex flex-col gap-xxs">
            <label
              htmlFor="appearance-custom-font-family"
              className="text-body-sm text-foreground"
            >
              {t("settings.appearance.fontFamily.customLabel")}
            </label>
            <Input
              key={typography.customFontFamily}
              id="appearance-custom-font-family"
              type="text"
              defaultValue={typography.customFontFamily}
              disabled={typographyLoading}
              placeholder={t(
                "settings.appearance.fontFamily.customPlaceholder",
              )}
              className="w-full"
              onBlur={(event) => {
                const trimmed = event.target.value.trim();
                if (
                  trimmed.length === 0 ||
                  trimmed === typography.customFontFamily
                ) {
                  event.target.value = typography.customFontFamily;
                  return;
                }
                void setCustomFontFamily(trimmed).catch(() => {
                  event.target.value = typography.customFontFamily;
                });
              }}
              onKeyDown={(event) => {
                if (event.key === "Enter") {
                  event.currentTarget.blur();
                }
              }}
            />
            <p className="text-caption text-muted-foreground">
              {t("settings.appearance.fontFamily.customHint")}
            </p>
          </div>
        ) : null}
      </SettingsSection>

      <SettingsSection title={t("settings.appearance.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.appearance.description", {
            count: THEME_PRESETS.length,
          })}
        </p>
        <label className="stack-xxs shrink-0">
          <span className="text-body-sm font-medium">
            {t("settings.appearance.searchLabel")}
          </span>
          <Input
            type="search"
            value={query}
            onChange={(event) => {
              setQuery(event.target.value);
            }}
            placeholder={t("settings.appearance.searchPlaceholder")}
            className="w-full"
          />
        </label>

        {filteredPresets.length === 0 ? (
          <p
            role="status"
            className="py-xl text-center text-body-sm wrap-anywhere text-muted-foreground"
          >
            {t("settings.appearance.noMatches", { query })}
          </p>
        ) : (
          <div
            className="p-xxs"
            role="radiogroup"
            aria-label={t("settings.appearance.radioGroupLabel")}
          >
            <div
              className="grid gap-sm"
              style={{
                gridTemplateColumns: `repeat(auto-fill, minmax(min(100%, ${THEME_CARD_MIN}), 1fr))`,
              }}
            >
              {filteredPresets.map((preset) => {
                const isSelected = preset.id === themeId;
                const modeLabel = t(`settings.appearance.mode.${preset.mode}`);

                return (
                  <Button
                    key={preset.id}
                    type="button"
                    variant="ghost"
                    size="custom"
                    role="radio"
                    aria-checked={isSelected}
                    disabled={isLoading}
                    onClick={() => {
                      void handleSelect(preset.id);
                    }}
                    style={{ maxWidth: THEME_CARD_MAX }}
                    className={twJoin(
                      "group mx-auto flex w-full min-w-0 flex-col overflow-hidden rounded-md text-left",
                      isSelected
                        ? "bg-accent ring-2 ring-ring"
                        : "bg-muted hover:bg-accent",
                    )}
                  >
                    <div
                      className="relative aspect-video w-full overflow-hidden"
                      style={{ backgroundColor: preset.swatch.background }}
                      aria-hidden="true"
                    >
                      <div
                        className="absolute top-sm right-1/3 left-sm h-2 rounded-xs"
                        style={{ backgroundColor: preset.swatch.primary }}
                      />
                      <div
                        className="absolute inset-x-sm bottom-sm h-1/3 rounded-sm"
                        style={{ backgroundColor: preset.swatch.accent }}
                      />
                    </div>
                    <div className="w-full px-sm py-xs">
                      <div
                        className="truncate text-body-sm font-medium text-foreground"
                        title={preset.label}
                      >
                        {preset.label}
                      </div>
                      <div
                        className="truncate text-caption text-muted-foreground"
                        title={modeLabel}
                      >
                        {modeLabel}
                      </div>
                    </div>
                  </Button>
                );
              })}
            </div>
          </div>
        )}
      </SettingsSection>
    </div>
  );
};
