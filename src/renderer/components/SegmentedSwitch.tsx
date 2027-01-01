import { useId } from "react";
import { twJoin } from "tailwind-merge";
import { cn } from "./controls/cn";
import type { SegmentedControlProps } from "./SegmentedControl";

type SegmentedSwitchProps<T extends string> = Omit<
  SegmentedControlProps<T>,
  "equalWidth"
>;

// Joined internal-agents switch, using native radios for arrow keys and focus.
export function SegmentedSwitch<T extends string>({
  value,
  onChange,
  options,
  ariaLabel,
  size = "sm",
  className,
}: SegmentedSwitchProps<T>) {
  const name = useId();
  const index = options.findIndex((option) => option.value === value);

  return (
    <div
      role="radiogroup"
      aria-label={ariaLabel}
      data-slot="segmented-switch"
      className={cn(
        "inline-grid min-h-fit max-w-full min-w-0 overflow-x-auto rounded-md bg-fill p-xxs",
        className,
      )}
    >
      <div className="relative isolate grid min-w-max auto-cols-fr grid-flow-col gap-xxs">
        {index >= 0 && (
          <span
            aria-hidden="true"
            data-slot="segmented-switch-thumb"
            className="absolute inset-y-0 left-0 -z-10 rounded-sm bg-card shadow-card ring-1 ring-border transition-transform duration-200 ease-out motion-reduce:transition-none"
            style={{
              width: `calc((100% - ${options.length - 1} * var(--spacing-xxs)) / ${options.length})`,
              transform: `translateX(calc(${index} * (100% + var(--spacing-xxs))))`,
            }}
          />
        )}
        {options.map((option) => (
          <label
            key={option.value}
            lang={option.lang}
            data-slot="segmented-switch-item"
            className="relative"
          >
            <input
              type="radio"
              name={name}
              value={option.value}
              checked={option.value === value}
              disabled={option.disabled}
              onChange={() => onChange(option.value)}
              className="peer sr-only"
            />
            <span
              className={twJoin(
                "flex h-full cursor-pointer items-center justify-center gap-sm rounded-sm px-xs text-button whitespace-nowrap text-muted-foreground transition-colors duration-200 select-none peer-checked:text-foreground peer-focus-visible:ring-2 peer-focus-visible:ring-ring peer-disabled:cursor-default peer-disabled:opacity-60 hover:text-foreground motion-reduce:transition-none",
                size === "sm" ? "min-h-control-xs" : "min-h-control-sm",
              )}
            >
              {option.label}
            </span>
          </label>
        ))}
      </div>
    </div>
  );
}
