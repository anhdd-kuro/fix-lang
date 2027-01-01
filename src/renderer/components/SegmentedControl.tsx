import React from "react";
import { twJoin } from "tailwind-merge";
import { Button } from "./Button";
import { cn } from "./controls/cn";

/**
 * Mutually-exclusive option picker rendered as a segmented control ("pills").
 * Use for choices that can wrap, such as dashboard ranges and provider names.
 * For joined, equal-width options like language and output, use SegmentedSwitch.
 *
 * ARIA: `role="group"` + `aria-pressed` — the established idiom in this
 * codebase for "pick one of N" controls that do not swap tab panels.
 */

export type SegmentedControlSize = "sm" | "md";

export type SegmentedControlOption<T extends string> = {
  value: T;
  label: React.ReactNode;
  /** Sets the language of the option label for screen readers. */
  lang?: string;
  disabled?: boolean;
};

export type SegmentedControlProps<T extends string> = {
  value: T;
  onChange: (value: T) => void;
  options: readonly SegmentedControlOption<T>[];
  /** Accessible name for the `role="group"` container. */
  ariaLabel: string;
  size?: SegmentedControlSize;
  /** When true, each option grows equally to fill the container. */
  equalWidth?: boolean;
  className?: string;
};

export function SegmentedControl<T extends string>({
  value,
  onChange,
  options,
  ariaLabel,
  size = "sm",
  equalWidth = false,
  className,
}: SegmentedControlProps<T>) {
  return (
    <div
      data-slot="segmented-control"
      role="group"
      aria-label={ariaLabel}
      className={cn(
        "flex max-w-full flex-wrap items-center gap-xxs",
        className,
      )}
    >
      {options.map((option) => {
        const isActive = option.value === value;
        return (
          <Button
            key={option.value}
            variant={isActive ? "primary" : "ghost"}
            size={size === "sm" ? "xs" : "default"}
            type="button"
            lang={option.lang}
            aria-pressed={isActive}
            disabled={option.disabled}
            onClick={() => {
              if (isActive) return;
              onChange(option.value);
            }}
            className={twJoin(
              "whitespace-nowrap",
              equalWidth && "flex-1",
              isActive
                ? "hover:bg-primary active:bg-primary"
                : "text-muted-foreground hover:text-foreground",
            )}
          >
            {option.label}
          </Button>
        );
      })}
    </div>
  );
}
