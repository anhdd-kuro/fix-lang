import { Check, Copy, CircleAlert } from "lucide-react";
import React from "react";
import { twJoin } from "tailwind-merge";
import { useI18n } from "../../i18n/useI18n";
import { Button, type ButtonVariant } from "../Button";

/** Icon footprint for copy/check glyphs. `sm` fits dense panels (About command blocks). */
type CopyButtonSize = "sm" | "md";

const SIZE_CLASSES = {
  sm: { button: "icon-xs", icon: "size-3" },
  md: { button: "icon-sm", icon: "size-4" },
} as const;

const CopyButton: React.FC<{
  value: string;
  label: string;
  className?: string;
  showLabel?: boolean;
  /** When `showLabel` is set, omit the clipboard/check icons. */
  hideIcon?: boolean;
  /** Visual size of the clipboard/check icons. Defaults to `md`. */
  size?: CopyButtonSize;
  variant?: ButtonVariant;
}> = ({
  value,
  label,
  className = "",
  showLabel = false,
  hideIcon = false,
  size = "md",
  variant = "ghost",
}) => {
  const { t } = useI18n();
  const [state, setState] = React.useState<"idle" | "copied" | "failed">(
    "idle",
  );
  const copied = state === "copied";
  const failed = state === "failed";
  const feedback = failed
    ? t("common.copyFailed")
    : copied
      ? t("common.copied")
      : "";
  const latestAttempt = React.useRef(0);
  const timer = React.useRef<ReturnType<typeof setTimeout> | undefined>(
    undefined,
  );

  React.useEffect(
    () => () => {
      latestAttempt.current++;
      clearTimeout(timer.current);
    },
    [],
  );

  const handleCopy = async () => {
    const attempt = ++latestAttempt.current;
    try {
      await navigator.clipboard.writeText(value);
      if (attempt !== latestAttempt.current) return;
      clearTimeout(timer.current);
      setState("copied");
      timer.current = setTimeout(() => setState("idle"), 1200);
    } catch {
      if (attempt !== latestAttempt.current) return;
      clearTimeout(timer.current);
      setState("failed");
    }
  };

  const { button, icon } = SIZE_CLASSES[size];

  return (
    <>
      <Button
        type="button"
        variant={variant}
        onClick={handleCopy}
        aria-label={label}
        title={feedback || label}
        size={showLabel ? "sm" : button}
        className={className}
      >
        {showLabel && <span className="whitespace-nowrap">{label}</span>}
        {failed ? (
          <CircleAlert
            aria-hidden="true"
            className="size-4 shrink-0 text-destructive-foreground"
          />
        ) : hideIcon ? null : (
          <span
            aria-hidden="true"
            data-copy-state={copied ? "copied" : "idle"}
            className={twJoin(
              "relative inline-flex shrink-0 items-center justify-center",
              icon,
            )}
          >
            <Copy
              className={twJoin(
                "absolute inset-0 size-full transition-[opacity,scale] duration-150 ease-out motion-reduce:transition-none",
                copied ? "scale-50 opacity-0" : "scale-100 opacity-100",
              )}
            />
            <Check
              className={twJoin(
                "absolute inset-0 size-full transition-[opacity,scale] duration-150 ease-out motion-reduce:transition-none",
                copied ? "scale-100 opacity-100" : "scale-50 opacity-0",
              )}
            />
          </span>
        )}
      </Button>
      <span role="status" className="sr-only">
        {feedback}
      </span>
    </>
  );
};

export default CopyButton;
