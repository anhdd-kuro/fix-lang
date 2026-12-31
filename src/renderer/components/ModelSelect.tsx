import { format as formatDateFns } from "date-fns";
import { RefreshCw } from "lucide-react";
import React, {
  useState,
  useEffect,
  useMemo,
  useCallback,
  useRef,
} from "react";
import { components as reactSelectComponents } from "react-select";
import { twJoin } from "tailwind-merge";
import { messageLabel, type Label } from "~/features/i18n/shared/message";
// Value import: `~/features/providers/store/apiStore`'s re-export shim would pull
// `electron-store` into the renderer bundle.
import { isProviderId } from "~/features/providers/shared/providers";
import { Button } from "./Button";
import {
  buildModelOptionGroups,
  findOption,
  modelOptionText,
  resolveModelSelectCopy,
  selectedModelOptionText,
  withInheritOption,
  withUnavailableOption,
  type ModelOption,
  type ModelOptionGroup,
} from "./modelSelectOptions";
import { SearchableSelect, SelectOption } from "./SearchableSelect";
import { selectOptionClassName } from "./selectOptionSurface";
import { SettingsButton } from "./SettingsIcon";
import { useI18n } from "../i18n/useI18n";
import type { GroupBase, GroupHeadingProps } from "react-select";
import type { TranslationKey } from "~/features/i18n/shared/keys";
import type { Model, ProviderId } from "~/features/providers/store/apiStore";

/** Stable identity so an errorless fetch does not invalidate the option memo. */
const NO_PROVIDER_ERRORS: Partial<Record<ProviderId, string>> = Object.freeze(
  {},
);

export const ModelSelect: React.FC<{
  onChange?: (modelId: string) => void;
  featureId?: string;
  useFeatureModel?: boolean;
  saveOnChange?: boolean;
  showAdditionalInfo?: boolean;
  selectedModelId?: string;
  persistSelection?: boolean;
  menuPortal?: boolean;
  compact?: boolean;
  menuMaxHeight?: number;
  labelKey?: TranslationKey;
  descriptionKey?: TranslationKey;
}> = ({
  onChange,
  featureId,
  useFeatureModel = false,
  saveOnChange = false,
  showAdditionalInfo = true,
  selectedModelId,
  persistSelection = true,
  menuPortal = false,
  compact = false,
  menuMaxHeight,
  labelKey,
  descriptionKey,
}) => {
  const { t, tl, formatCurrency, dateFnsLocale } = useI18n();
  const [models, setModels] = useState<Model[]>([]);
  const [selectedModel, setSelectedModel] = useState<string>("");
  /** Describes what the inherit row resolves to; never this control's value. */
  const [globalDefaultModel, setGlobalDefaultModel] = useState<string>("");
  /** `undefined` means "not known yet" — renders every provider, not none. */
  const [connectedProviders, setConnectedProviders] = useState<
    ProviderId[] | undefined
  >(undefined);
  const [providerErrors, setProviderErrors] =
    useState<Partial<Record<ProviderId, string>>>(NO_PROVIDER_ERRORS);
  // Store the currently saved feature-specific model to detect changes and enable reset
  const [savedFeatureModel, setSavedFeatureModel] = useState<string>("");
  const [modelsLoading, setModelsLoading] = useState<boolean>(false);
  // Holds a locale-free descriptor (never rendered prose) so `fetchModels`
  // does not need to close over `t` — see the `fetchModels` comment below.
  const [modelsError, setModelsError] = useState<Label | null>(null);

  const containerRef = useRef<HTMLDivElement>(null);
  const [menuWidth, setMenuWidth] = useState<number | undefined>(undefined);

  // The tray provides its own label. A settings picker can coexist with the
  // Models tab in the same document, so each other instance needs its own ID.
  const instanceId = React.useId();
  const inputId = compact ? "model-input" : `model-input-${instanceId}`;
  const copy = resolveModelSelectCopy({
    labelKey,
    descriptionKey,
    useFeatureModel,
  });

  /** The global default picker must not offer inherit — it cannot inherit from itself. */
  const offersInherit = selectedModelId !== undefined || useFeatureModel;

  useEffect(() => {
    if (!menuPortal || !containerRef.current) {
      return;
    }
    const node = containerRef.current;
    const updateWidth = (): void => {
      setMenuWidth(node.offsetWidth);
    };
    updateWidth();
    const observer = new ResizeObserver(updateWidth);
    observer.observe(node);
    return () => {
      observer.disconnect();
    };
  }, [menuPortal]);

  // Keep validation messages translatable across locale changes. Provider and
  // IPC exceptions can include request details and must stay out of the UI.
  const fetchModels = useCallback(async (refetch = false) => {
    setModelsLoading(true);
    setModelsError(null);
    try {
      if (!window.electronAPI?.fetchAIModels) {
        setModelsError(messageLabel("models.select.error.apiUnavailable"));
        setModelsLoading(false);
        return;
      }
      const result = await window.electronAPI.fetchAIModels(refetch);
      if (result.success && result.models) {
        setModels(result.models);
        setProviderErrors(result.errors ?? NO_PROVIDER_ERRORS);
      } else {
        setModelsError(
          result.error?.kind === "message"
            ? result.error
            : messageLabel("models.select.error.fetchFailed"),
        );
      }
    } catch {
      setModelsError(messageLabel("models.select.error.fetchFailed"));
    } finally {
      setModelsLoading(false);
    }
  }, []);

  const loadProviderStates = useCallback(async () => {
    try {
      const states = await window.electronAPI?.getProviderStates?.();
      if (!states) return;
      // Guard, not cast: these keys cross the IPC boundary, and an
      // unrecognized one must not be treated as a provider id.
      setConnectedProviders(
        Object.keys(states)
          .filter(isProviderId)
          .filter((provider) => states[provider].connected),
      );
    } catch (err) {
      console.error("ModelSelect: Error loading provider states:", err);
    }
  }, []);

  const loadModelSetting = useCallback(async () => {
    try {
      const globalDefault =
        (await window.electronAPI?.getSelectedModel?.()) || "";
      setGlobalDefaultModel(globalDefault);

      // Parent-controlled: it owns the value; only the global default above
      // was needed here.
      if (selectedModelId !== undefined) return;

      if (useFeatureModel && featureId && window.electronAPI?.getFeatureModel) {
        const featureModel =
          await window.electronAPI.getFeatureModel(featureId);
        setSelectedModel(featureModel || "");
        setSavedFeatureModel(featureModel || "");
        return;
      }
      setSelectedModel(globalDefault);
    } catch (err) {
      console.error("Error loading model settings:", err);
    }
  }, [featureId, useFeatureModel, selectedModelId]);

  const handleModelChange = async (value: string) => {
    setSelectedModel(value);

    // Notify parent component of the change if a callback is provided
    if (onChange) {
      onChange(value);
    }

    if (!persistSelection) {
      return;
    }

    try {
      if (useFeatureModel && featureId && window.electronAPI?.setFeatureModel) {
        // If this is a feature-specific model selector, save to that feature
        if (saveOnChange) {
          await window.electronAPI.setFeatureModel(featureId, value);
        }
      } else if (window.electronAPI?.setSelectedModel) {
        // Otherwise save as the default model
        await window.electronAPI.setSelectedModel(value);
      }
    } catch (err) {
      console.error("ModelSelect: Failed to persist model setting", err);
    }
  };

  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect
    void fetchModels();
    void loadProviderStates();
    void loadModelSetting();
  }, [fetchModels, loadProviderStates, loadModelSetting]);

  // Cross-window sync: any window's connect/disconnect/model change broadcasts
  // 'settings-updated', so every mounted instance refreshes without a remount.
  useEffect(() => {
    const off = window.electronAPI?.onSettingsUpdated?.(() => {
      void fetchModels(true);
      void loadProviderStates();
      void loadModelSetting();
    });
    return () => off?.();
  }, [fetchModels, loadProviderStates, loadModelSetting]);

  useEffect(() => {
    // Parent-controlled when provided, including the `""` inherit sentinel.
    if (selectedModelId !== undefined) {
      // oxlint-disable-next-line react/set-state-in-effect
      setSelectedModel(selectedModelId);
    }
  }, [selectedModelId]);

  const optionGroups = useMemo<ModelOptionGroup[]>(() => {
    const grouped = buildModelOptionGroups(models, {
      showAdditionalInfo,
      errors: providerErrors,
      enabledProviders: connectedProviders,
      t,
      formatCurrency,
    });
    // Unavailable first: the probe must not see the inherit row.
    const withUnavailable = withUnavailableOption(grouped, selectedModel, t);
    return offersInherit
      ? withInheritOption(withUnavailable, globalDefaultModel)
      : withUnavailable;
    // `t`/`formatCurrency` change identity on a locale switch and must stay in
    // the deps, or headings and price badges keep the old language.
  }, [
    models,
    showAdditionalInfo,
    providerErrors,
    connectedProviders,
    selectedModel,
    offersInherit,
    globalDefaultModel,
    t,
    formatCurrency,
  ]);

  const selectedOption = findOption(optionGroups, selectedModel);
  const hasNoConnectedProviders =
    connectedProviders !== undefined && connectedProviders.length === 0;

  return (
    <div className="flex min-w-0 flex-col gap-xs">
      {!compact && (
        <label
          htmlFor={inputId}
          className="text-body-sm font-medium text-foreground"
        >
          {t(copy.labelKey)}
        </label>
      )}
      <div ref={containerRef} className="flex min-w-0 items-center gap-xxs">
        <SearchableSelect<ModelOption>
          id={`model-select-${instanceId}`}
          inputId={inputId}
          className="min-w-0 flex-1"
          value={selectedOption}
          onChange={(option) => option && handleModelChange(option.value)}
          options={optionGroups}
          isDisabled={modelsLoading || !!modelsError}
          placeholder={
            modelsLoading
              ? t("models.select.loading")
              : hasNoConnectedProviders
                ? t(
                    compact
                      ? "guide.setup.provider.title"
                      : "models.select.placeholder.noProviders",
                  )
                : t("models.select.placeholder")
          }
          noOptionsMessage={t("models.select.noOptions")}
          menuPortal={menuPortal}
          menuMaxHeight={menuMaxHeight}
          menuWidth={menuWidth}
          components={{
            GroupHeading: (
              props: GroupHeadingProps<
                ModelOption,
                false,
                GroupBase<ModelOption>
              >,
            ) => {
              // SAFETY: `GroupBase` declares no `error`; `options` is always a
              // `ModelOptionGroup[]`, so the narrowing holds.
              const group = props.data as ModelOptionGroup;
              if (!group.label && !group.error) return null;
              return (
                <div className="px-xs pt-xs pb-xxs">
                  {group.label ? (
                    <span className="block text-caption font-medium text-muted-foreground">
                      {group.label}
                    </span>
                  ) : null}
                  {group.error ? (
                    <span
                      className="block text-caption text-destructive-foreground"
                      role="alert"
                    >
                      {group.error}
                    </span>
                  ) : null}
                </div>
              );
            },
            // Wraps react-select's SingleValue to keep its placement and
            // styling while taking the text from `selectedModelOptionText`: an
            // inherit selection (`label: ""`) would otherwise render blank.
            SingleValue: (props) => (
              <reactSelectComponents.SingleValue {...props}>
                {selectedModelOptionText(props.data, t)}
              </reactSelectComponents.SingleValue>
            ),
            Option: (props) => {
              const { data } = props;
              const text = modelOptionText(data, t);
              const details =
                showAdditionalInfo && data.kind === "model" && !data.isDisabled
                  ? data
                  : null;
              const createdAt =
                details?.createdAt == null
                  ? null
                  : formatDateFns(new Date(details.createdAt), "yyyy-MM-dd", {
                      locale: dateFnsLocale,
                    });

              return (
                <SelectOption
                  {...props}
                  className={selectOptionClassName(props)}
                >
                  <span
                    className="flex min-w-0 flex-wrap items-center gap-xs"
                    title={text}
                  >
                    <span
                      className={
                        compact ? "min-w-0 wrap-anywhere" : "min-w-0 truncate"
                      }
                    >
                      {text}
                    </span>
                    {createdAt ? (
                      <span className="text-caption text-muted-foreground tabular-nums">
                        {createdAt}
                      </span>
                    ) : null}
                    {details?.detail ? (
                      <span
                        className={twJoin(
                          "min-w-0 text-caption wrap-anywhere",
                          details.isLocal
                            ? "text-success-ink"
                            : "text-muted-foreground",
                        )}
                      >
                        {details.isLocal && (
                          <span
                            className="mr-xxs inline-block size-2 rounded-full bg-success"
                            title={t("models.select.localModelTitle")}
                          />
                        )}
                        {details.detail}
                      </span>
                    ) : null}
                  </span>
                </SelectOption>
              );
            },
          }}
        />
        <Button
          variant="ghost"
          aria-label={t("models.select.refetch")}
          title={t("models.select.refetch")}
          size="icon"
          className="shrink-0 text-muted-foreground"
          onClick={() => fetchModels(true)}
          disabled={modelsLoading}
        >
          <RefreshCw aria-hidden="true" className="size-4" />
        </Button>

        {/* Add button to manage local models if any exist */}
        {models.find((model) => model.local !== undefined) && (
          <SettingsButton
            title={t("models.select.manageLocal")}
            iconClassName="stroke-success"
            onClick={() => {
              if (window.electronAPI?.openModelManager) {
                void window.electronAPI.openModelManager();
              } else {
                alert(t("models.select.managerUnavailable"));
              }
            }}
          />
        )}

        {/* Add reset button for feature-specific models */}
        {useFeatureModel && featureId && (
          <Button
            variant="ghost"
            aria-label={t("models.select.resetToDefault")}
            title={t("models.select.resetToDefault")}
            className="shrink-0 px-xs"
            onClick={async () => {
              if (window.electronAPI?.setFeatureModel) {
                try {
                  // `""` is the inherit sentinel, not a model id.
                  await window.electronAPI.setFeatureModel(featureId, "");
                  setSavedFeatureModel("");
                  setSelectedModel("");
                  if (onChange) onChange("");
                } catch (err) {
                  console.error("Error resetting to default model:", err);
                }
              }
            }}
            disabled={!savedFeatureModel} // Only enable if a feature-specific model is set
          >
            {t("models.select.resetButton")}
          </Button>
        )}
      </div>
      {modelsError && (
        <p className="text-caption text-destructive-foreground" role="alert">
          {tl(modelsError)}
        </p>
      )}
      {!compact && (
        <p className="text-caption text-muted-foreground">
          {t(copy.descriptionKey)}
        </p>
      )}
    </div>
  );
};
