/**
 * @file Checkbox.tsx
 * @description Shared theme-aware checkbox. The native input stays in the DOM
 * (keyboard, form semantics, and tests all rely on it) but is visually hidden;
 * the visible box is a sibling `<span>` styled off `peer-checked`, so the
 * checked state uses `--primary` instead of the platform accent color.
 *
 * Presentational and locale-free — callers pass already-`t()`-resolved text,
 * matching `SearchableSelect.tsx`.
 */
import { twJoin } from "tailwind-merge";
import { cn } from "./controls/cn";
import type { ReactNode } from "react";

export type CheckboxProps = {
  checked: boolean;
  onChange: (checked: boolean) => void;
  /** Visible label. Omit for a bare box and pass `ariaLabel` instead. */
  label?: ReactNode;
  /** Accessible name when there is no visible `label`. */
  ariaLabel?: string;
  name?: string;
  disabled?: boolean;
  /** Extra classes for the wrapping `<label>`. */
  className?: string;
};

/** Checkbox with a `--primary` checked state and a visible focus ring. */
export const Checkbox = ({
  checked,
  onChange,
  label,
  ariaLabel,
  name,
  disabled = false,
  className,
}: CheckboxProps) => (
  <label
    className={cn(
      "group/checkbox inline-flex items-center gap-xs text-body-sm",
      disabled ? "cursor-not-allowed opacity-50" : "cursor-pointer",
      className,
    )}
  >
    <input
      type="checkbox"
      data-slot="checkbox"
      name={name}
      checked={checked}
      disabled={disabled}
      aria-label={label === undefined ? ariaLabel : undefined}
      onChange={(event) => onChange(event.target.checked)}
      className="peer sr-only"
    />
    <span
      aria-hidden="true"
      className={twJoin(
        "flex size-4 shrink-0 items-center justify-center rounded-xs border transition-colors motion-reduce:transition-none",
        "border-control-edge bg-card text-primary-foreground",
        "peer-checked:border-primary peer-checked:bg-primary",
        !disabled &&
          (checked
            ? "group-hover/checkbox:peer-checked:bg-primary-hover"
            : "group-hover/checkbox:border-ring"),
        "peer-focus-visible:ring-2 peer-focus-visible:ring-ring peer-focus-visible:ring-offset-2 peer-focus-visible:ring-offset-background",
      )}
    >
      <svg
        viewBox="0 0 24 24"
        data-slot="check-tick"
        className={twJoin("size-full", checked ? "opacity-100" : "opacity-0")}
        fill="none"
        stroke="currentColor"
        strokeWidth={5 / 3}
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d="M6 12.25L10 16.25L18 8.25" vectorEffect="non-scaling-stroke" />
      </svg>
    </span>
    {label === undefined ? null : <span>{label}</span>}
  </label>
);
