import { useId } from "react";
import CopyButton from "./CopyButton";
import { Textarea } from "./Input";
import { useI18n } from "../i18n/useI18n";

export const TextAreaBox = ({
  label,
  value,
  onChange,
  textCount,
  kind,
  className,
  placeholder,
  rows,
  readOnly,
  model,
}: {
  label: string;
  value: string;
  textCount?: number | null;
  kind: "original" | "result";
  onChange?: (value: string) => void;
  className?: string;
  placeholder?: string;
  rows?: number;
  readOnly?: boolean;
  model?: string;
}) => {
  const id = useId();
  const original = kind === "original";
  const { t } = useI18n();

  const tokens =
    textCount == null
      ? t(
          original
            ? "history.details.promptTokens.na"
            : "history.details.completionTokens.na",
        )
      : t(original ? "common.promptTokens" : "common.completionTokens", {
          count: textCount,
        });
  return (
    <div className={`surface-card stack-xs min-h-48 p-sm ${className}`}>
      <div className="flex justify-between items-center">
        <label htmlFor={id} className="heading-3">
          {label}
        </label>
        <CopyButton
          value={value}
          label={t(
            original
              ? "common.textAreaBox.copyOriginalText"
              : "common.textAreaBox.copyResultText",
          )}
        />
      </div>
      <Textarea
        id={id}
        rows={rows ?? 4}
        className="w-full flex-1 resize-none"
        placeholder={placeholder}
        value={value}
        readOnly={readOnly}
        aria-label={label}
        onChange={(e) => onChange?.(e.target.value)}
      />
      <div className="flex justify-between items-center text-caption text-muted-foreground">
        {model && (
          <p className="min-w-0 wrap-anywhere">
            {t("common.modelLabel", { model })}
          </p>
        )}

        <span
          className="ml-auto shrink-0"
          title={
            original ? t("common.textAreaBox.promptTokensTitle") : undefined
          }
        >
          {tokens}
        </span>
      </div>
    </div>
  );
};
