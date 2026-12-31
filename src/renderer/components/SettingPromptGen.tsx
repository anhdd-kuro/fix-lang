import { SettingsSection } from "./SettingsSection";
import React, { useState, useEffect } from "react";
import { messageLabel } from "~/features/i18n/shared/message";
import { Button } from "./Button";
import { Checkbox } from "./Checkbox";
import { HotkeyInput } from "./HotkeyInput";
import { Input, Textarea } from "./Input";
import { ModelSelect } from "./ModelSelect";
import {
  plainStatus,
  wrappedError,
  resolveStatus,
  type StatusDescriptor,
} from "./statusDescriptor";
import Tooltip from "./Tooltip";
import {
  DEFAULT_PROMPT_GEN_PROMPT,
  DEFAULT_PROMPT_GEN_IMAGE_PROMPT,
} from "../../prompts";
import { useI18n } from "../i18n/useI18n";

const defaultSettings = {
  minLength: 50,
  maxLength: 150,
  batchCount: 5,
  nsfw: true,
  context: "",
  // `""` inherits the profile default rather than pinning a hardcoded id.
  model: "",
  autoCopy: false,
};

export const SettingPromptGen: React.FC = () => {
  const { t, tm, tl } = useI18n();
  const [isLoading, setIsLoading] = useState(true);
  const [promptGenSettings, setPromptGenSettings] = useState<{
    minLength: number;
    maxLength: number;
    batchCount: number;
    nsfw: boolean;
    context: string;
    model: string;
    autoCopy: boolean;
  }>(defaultSettings);

  // Get initial values from store and listen for updates
  useEffect(() => {
    const loadSettings = async () => {
      try {
        setIsLoading(true);
        const settings = await window.electronAPI.getPromptGenSettings();
        setPromptGenSettings(settings);
      } catch (err) {
        console.error("Failed to load PromptGen settings:", err);
      } finally {
        setIsLoading(false);
      }
    };

    // Load initial settings
    void loadSettings();

    // Listen for settings updates
    const off = window.electronAPI.onSettingsUpdated?.(() => {
      void loadSettings();
    });

    return () => off?.();
  }, []);

  // Get initial values from store and listen for updates
  useEffect(() => {
    const loadSettings = async () => {
      try {
        setIsLoading(true);
        const settings = await window.electronAPI.getPromptGenSettings();
        setPromptGenSettings(settings);
      } catch (err) {
        console.error("Failed to load PromptGen settings:", err);
      } finally {
        setIsLoading(false);
      }
    };

    // Load initial settings
    void loadSettings();

    // Listen for settings updates
    const off = window.electronAPI.onSettingsUpdated?.(() => {
      void loadSettings();
    });

    return () => off?.();
  }, []);

  // Locale-free descriptor — was `useState<string>` filled by `t()` at
  // action time, which froze the message into whatever locale was active
  // when the action ran and never re-translated after a later locale switch.
  const [status, setStatus] = useState<StatusDescriptor | null>(null);

  const handleReset = async () => {
    try {
      setPromptGenSettings(defaultSettings);

      // Save to store
      const result =
        await window.electronAPI.setPromptGenSettings(defaultSettings);

      if (result.success) {
        setStatus(plainStatus("settings.promptGen.resetDone"));
        setTimeout(() => setStatus(null), 2000);
      } else {
        setStatus(plainStatus("settings.promptGen.resetError"));
      }
    } catch (err) {
      console.error("Failed to reset PromptGen settings:", err);
      setStatus(plainStatus("settings.promptGen.resetError"));
    }
  };

  const handleSubmit = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    if (
      promptGenSettings.minLength === null ||
      promptGenSettings.maxLength === null ||
      promptGenSettings.batchCount === null ||
      promptGenSettings.nsfw === null
    ) {
      setStatus(wrappedError(messageLabel("settings.promptGen.notLoaded")));
      return;
    }

    try {
      const result =
        await window.electronAPI.setPromptGenSettings(promptGenSettings);
      if (result.success) {
        setStatus(plainStatus("settings.promptGen.saved"));
        setTimeout(() => setStatus(null), 2000);
      } else {
        setStatus(plainStatus("settings.promptGen.saveError"));
      }
    } catch (err) {
      console.error("Failed to save PromptGen settings:", err);
      setStatus(plainStatus("settings.promptGen.saveError"));
    }
  };

  if (isLoading) {
    return (
      <div className="flex items-center justify-center p-xl text-foreground">
        {t("settings.promptGen.loading")}
      </div>
    );
  }

  // Ensure we have loaded values before rendering form
  if (
    promptGenSettings.minLength === null ||
    promptGenSettings.maxLength === null ||
    promptGenSettings.nsfw === null ||
    promptGenSettings.batchCount === null
  ) {
    return (
      <div className="flex items-center justify-center p-xl text-foreground">
        {t("settings.promptGen.failedToLoad")}
      </div>
    );
  }

  return (
    <form onSubmit={handleSubmit} className="flex flex-col gap-lg">
      <SettingsSection>
        {/* Model Selection */}
        <ModelSelect
          featureId="settingsPromptGen"
          useFeatureModel={true}
          onChange={(modelId) =>
            setPromptGenSettings({ ...promptGenSettings, model: modelId })
          }
        />

        <fieldset className="flex flex-col gap-md">
          <div className="grid gap-md @md:grid-cols-3">
            <div className="flex flex-col gap-xs">
              <label
                htmlFor="promptGen-min"
                className="block text-body-sm text-foreground"
              >
                {t("settings.promptGen.minLength")}
              </label>
              <Input
                id="promptGen-min"
                type="number"
                name="minLength"
                required
                aria-label={t("settings.promptGen.minLengthAria")}
                value={promptGenSettings.minLength}
                onChange={(e) =>
                  setPromptGenSettings({
                    ...promptGenSettings,
                    minLength: Number(e.target.value),
                  })
                }
                className="w-full"
                placeholder={t("settings.promptGen.minPlaceholder")}
              />
            </div>
            <div className="flex flex-col gap-xs">
              <label
                htmlFor="promptGen-max"
                className="block text-body-sm text-foreground"
              >
                {t("settings.promptGen.maxLength")}
              </label>
              <Input
                id="promptGen-max"
                type="number"
                name="maxLength"
                required
                aria-label={t("settings.promptGen.maxLengthAria")}
                value={promptGenSettings.maxLength}
                onChange={(e) =>
                  setPromptGenSettings({
                    ...promptGenSettings,
                    maxLength: Number(e.target.value),
                  })
                }
                className="w-full"
                placeholder={t("settings.promptGen.maxPlaceholder")}
              />
            </div>
            <div className="flex flex-col gap-xs">
              <label
                htmlFor="promptGen-batch"
                className="block cursor-help text-body-sm text-foreground"
                aria-label={t("settings.promptGen.batchCountHint")}
                title={t("settings.promptGen.batchCountHint")}
              >
                {t("settings.promptGen.batchCount")}
              </label>
              <Input
                id="promptGen-batch"
                type="number"
                name="batchCount"
                required
                value={promptGenSettings.batchCount}
                onChange={(e) =>
                  setPromptGenSettings({
                    ...promptGenSettings,
                    batchCount: Number(e.target.value),
                  })
                }
                className="w-20"
                placeholder={t("settings.promptGen.countPlaceholder")}
                min="1"
              />
            </div>
          </div>
        </fieldset>

        <fieldset className="mt-md flex flex-col gap-md">
          <div className="flex flex-col gap-xs">
            <label
              htmlFor="promptGen-context"
              className="block text-body-sm text-foreground"
            >
              {t("settings.promptGen.customContext")}
              <span className="ml-xs text-caption text-muted-foreground">
                {t("settings.promptGen.customContextHint")}
              </span>
            </label>
            <div className="mb-xs flex flex-col gap-xs">
              {/* Text prompt template row */}
              <div className="flex items-center gap-xs text-caption text-muted-foreground">
                <span>{t("settings.promptGen.textTemplateLabel")}</span>
                <Tooltip tooltipText={DEFAULT_PROMPT_GEN_PROMPT} />
                <Button
                  type="button"
                  variant="ghost"
                  className="text-primary hover:text-primary"
                  onClick={() =>
                    setPromptGenSettings({
                      ...promptGenSettings,
                      context: DEFAULT_PROMPT_GEN_PROMPT.trim(),
                    })
                  }
                  title={t("settings.promptGen.useDefaultTextTemplateTitle")}
                >
                  {t("settings.promptGen.useAsTemplate")}
                </Button>
              </div>

              {/* Image prompt template row */}
              <div className="flex items-center gap-xs text-caption text-muted-foreground">
                <span>{t("settings.promptGen.imageTemplateLabel")}</span>
                <Tooltip tooltipText={DEFAULT_PROMPT_GEN_IMAGE_PROMPT} />
                <Button
                  type="button"
                  variant="ghost"
                  className="text-primary hover:text-primary"
                  onClick={() =>
                    setPromptGenSettings({
                      ...promptGenSettings,
                      context: DEFAULT_PROMPT_GEN_IMAGE_PROMPT.trim(),
                    })
                  }
                  title={t("settings.promptGen.useImageTemplateTitle")}
                >
                  {t("settings.promptGen.useAsTemplate")}
                </Button>
              </div>
            </div>
            <Textarea
              id="promptGen-context"
              name="context"
              aria-label={t("settings.promptGen.customContextAria")}
              value={promptGenSettings.context}
              onChange={(e) =>
                setPromptGenSettings({
                  ...promptGenSettings,
                  context: e.target.value,
                })
              }
              className="min-h-20 w-full"
              placeholder={t("settings.promptGen.customContextPlaceholder")}
              rows={4}
            />
          </div>

          <div className="mt-md flex flex-col gap-xs">
            <Checkbox
              name="nsfw"
              checked={promptGenSettings.nsfw}
              onChange={(nsfw) =>
                setPromptGenSettings({ ...promptGenSettings, nsfw })
              }
              label={t("settings.promptGen.allowNsfw")}
              className="text-foreground"
            />

            <Checkbox
              name="autoCopy"
              checked={promptGenSettings.autoCopy}
              onChange={(autoCopy) =>
                setPromptGenSettings({ ...promptGenSettings, autoCopy })
              }
              label={
                <>
                  {t("settings.promptGen.autoCopy")}
                  <span className="ml-xs text-caption text-muted-foreground">
                    {t("settings.promptGen.autoCopyHint")}
                  </span>
                </>
              }
              className="text-foreground"
            />
          </div>
        </fieldset>

        {/* Prompt Generator Shortcut — co-located per issue #45 */}
      </SettingsSection>
      <SettingsSection title={t("settings.promptGen.shortcutLegend")}>
        <HotkeyInput
          hotkeyKey="promptGen"
          label={t("settings.promptGen.shortcutLabel")}
        />
      </SettingsSection>

      <div className="flex flex-wrap justify-end gap-xs">
        {status && (
          <p className="self-center text-body-sm" role="status">
            {resolveStatus(status, t, tm, tl)}
          </p>
        )}
        <Button type="submit">{t("common.save")}</Button>
        <Button type="button" onClick={handleReset} variant="secondary">
          {t("settings.promptGen.resetButton")}
        </Button>
      </div>
    </form>
  );
};
