/**
 * @file ReasoningEffortSlider.tsx
 * @description Discrete 4-step None→Faster↔Smarter slider for generic AI reasoning.
 */
import React, { useId } from "react";
import {
  REASONING_EFFORT_SLIDER_STEPS,
  reasoningEffortToStepIndex,
  stepIndexToReasoningEffort,
  type ReasoningEffort,
  type ReasoningEffortSliderStep,
} from "~/features/correction/shared/reasoningEffort";
import { useI18n } from "../../i18n/useI18n";
import { controlFocusClassName } from "../Input";

type ReasoningEffortSliderProps = {
  value: ReasoningEffort | undefined;
  onChange: (effort: ReasoningEffortSliderStep) => void;
  disabled?: boolean;
  /** When set, unset/`provider-default` values map to this step instead of None. */
  inheritFrom?: ReasoningEffort;
  /** Overrides the default "Reasoning effort" label text. */
  label?: React.ReactNode;
  /**
   * Adornment rendered next to the label (e.g. a help tooltip). Kept outside
   * the `aria-labelledby` span so it never leaks into the slider's accessible
   * name.
   */
  labelAdornment?: React.ReactNode;
};

const stepLabelKey = (
  step: ReasoningEffortSliderStep,
):
  | "settings.correction.reasoning.none"
  | `settings.correction.reasoning.step.${Exclude<ReasoningEffortSliderStep, "none">}` => {
  if (step === "none") return "settings.correction.reasoning.none";
  return `settings.correction.reasoning.step.${step}`;
};

export const ReasoningEffortSlider: React.FC<ReasoningEffortSliderProps> = ({
  value,
  onChange,
  disabled = false,
  inheritFrom,
  label,
  labelAdornment,
}) => {
  const { t } = useI18n();
  const labelId = useId();
  const fallback = inheritFrom ?? "none";
  const stepIndex = reasoningEffortToStepIndex(value, fallback);
  const currentStep = stepIndexToReasoningEffort(stepIndex);
  const inheritsGlobal =
    inheritFrom !== undefined &&
    (value === undefined || value === "provider-default");

  return (
    <div data-slot="slider" className="flex flex-col">
      <div className="flex items-center justify-between gap-xs text-caption text-muted-foreground">
        <div className="flex items-center gap-xxs">
          <span
            id={`${labelId}-label`}
            className="text-body-sm font-medium text-card-foreground"
          >
            {label ?? t("settings.correction.reasoning.label")}
          </span>
          {labelAdornment}
        </div>
        {inheritsGlobal ? (
          <span className="tabular-nums">
            {t("settings.correction.reasoning.inheritGlobal", {
              value: t(stepLabelKey(currentStep)),
            })}
          </span>
        ) : null}
      </div>
      <div className="relative flex h-control items-center has-disabled:opacity-50">
        <div
          data-slot="slider-track"
          aria-hidden="true"
          className="h-1 w-full overflow-hidden rounded-sm bg-muted"
        >
          <div
            data-slot="slider-range"
            className="h-full bg-primary"
            style={{
              width: `${(stepIndex / (REASONING_EFFORT_SLIDER_STEPS.length - 1)) * 100}%`,
            }}
          />
        </div>
        <input
          type="range"
          min={0}
          max={REASONING_EFFORT_SLIDER_STEPS.length - 1}
          step={1}
          value={stepIndex}
          disabled={disabled}
          aria-valuemin={0}
          aria-valuemax={REASONING_EFFORT_SLIDER_STEPS.length - 1}
          aria-valuenow={stepIndex}
          aria-valuetext={t(stepLabelKey(currentStep))}
          aria-labelledby={`${labelId}-label`}
          onChange={(event) => {
            onChange(stepIndexToReasoningEffort(Number(event.target.value)));
          }}
          className={`absolute inset-0 h-control w-full cursor-pointer appearance-none rounded-md bg-transparent disabled:cursor-not-allowed [&::-webkit-slider-thumb]:size-3 [&::-webkit-slider-thumb]:appearance-none [&::-webkit-slider-thumb]:rounded-md [&::-webkit-slider-thumb]:border [&::-webkit-slider-thumb]:border-ring [&::-webkit-slider-thumb]:bg-background hover:[&::-webkit-slider-thumb]:bg-muted ${controlFocusClassName}`}
        />
      </div>
      <div className="relative min-h-5 text-caption" aria-hidden="true">
        {REASONING_EFFORT_SLIDER_STEPS.map((step, index) => (
          <span
            key={step}
            data-reasoning-step={step}
            className={`absolute whitespace-nowrap ${
              index === stepIndex
                ? "font-medium text-card-foreground"
                : "text-muted-foreground"
            }`}
            style={{
              left: `${(index / (REASONING_EFFORT_SLIDER_STEPS.length - 1)) * 100}%`,
              transform:
                index === 0
                  ? undefined
                  : index === REASONING_EFFORT_SLIDER_STEPS.length - 1
                    ? "translateX(-100%)"
                    : "translateX(-50%)",
            }}
          >
            {t(stepLabelKey(step))}
          </span>
        ))}
      </div>
    </div>
  );
};
