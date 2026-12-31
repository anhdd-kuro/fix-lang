/**
 * @file MultiSelect/MultiSelect.tsx
 * @description Checkbox dropdown for "pick any subset" filters. A native
 * `<select multiple>` needs modifier-clicks and cannot be themed, so this is a
 * button + popover of `Checkbox` rows instead.
 *
 * Presentational and locale-free — every string (`triggerLabel`, option labels,
 * `ariaLabel`) arrives already resolved through `t()`, matching
 * `SearchableSelect.tsx`. All selection state stays with the caller.
 */
import { ChevronDown } from "lucide-react";
import { useEffect, useId, useRef, useState } from "react";
import { cn } from "../controls/cn";
import { Button } from "../Button";
import { Checkbox } from "../Checkbox";
import { selectControlClassName } from "../Select";
import { selectOptionHoverClassName } from "../selectOptionSurface";

export type MultiSelectOption = {
  value: string;
  label: string;
};

export type MultiSelectProps = {
  options: readonly MultiSelectOption[];
  /** Currently checked option values. */
  selected: readonly string[];
  /** Receives the next selection, in `options` order. */
  onChange: (values: string[]) => void;
  /** Resolved summary text for the closed trigger (e.g. "All levels"). */
  triggerLabel: string;
  /** Accessible name for the trigger and the option group. */
  ariaLabel: string;
  className?: string;
};

/** Returns `values` with `value` toggled, ordered to match `options`. */
export const toggleSelection = (
  options: readonly MultiSelectOption[],
  values: readonly string[],
  value: string,
): string[] => {
  const next = new Set(values);
  if (next.has(value)) {
    next.delete(value);
  } else {
    next.add(value);
  }
  return options
    .map((option) => option.value)
    .filter((candidate) => next.has(candidate));
};

/** Dropdown of checkboxes; closes on outside pointerdown or Escape. */
export const MultiSelect = ({
  options,
  selected,
  onChange,
  triggerLabel,
  ariaLabel,
  className,
}: MultiSelectProps) => {
  const [isOpen, setIsOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const triggerRef = useRef<HTMLButtonElement>(null);
  const listId = useId();

  useEffect(() => {
    if (!isOpen) {
      return;
    }
    const onPointerDown = (event: PointerEvent): void => {
      const target = event.target;
      if (target instanceof Node && rootRef.current?.contains(target)) {
        return;
      }
      setIsOpen(false);
    };
    const onKeyDown = (event: KeyboardEvent): void => {
      if (event.key !== "Escape") {
        return;
      }
      setIsOpen(false);
      // Escape must not leave focus stranded inside a removed popover.
      triggerRef.current?.focus();
    };
    document.addEventListener("pointerdown", onPointerDown);
    document.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("pointerdown", onPointerDown);
      document.removeEventListener("keydown", onKeyDown);
    };
  }, [isOpen]);

  return (
    <div ref={rootRef} className={cn("relative", className)}>
      <Button
        ref={triggerRef}
        variant="outline"
        aria-label={ariaLabel}
        aria-expanded={isOpen}
        aria-haspopup="true"
        aria-controls={isOpen ? listId : undefined}
        onClick={() => setIsOpen((open) => !open)}
        className={cn(
          selectControlClassName,
          "flex w-full items-center justify-between gap-xs font-normal hover:bg-background aria-expanded:border-ring aria-expanded:bg-background",
        )}
      >
        <span className="truncate">{triggerLabel}</span>
        <ChevronDown
          aria-hidden="true"
          className="size-4 shrink-0 text-muted-foreground"
        />
      </Button>

      {isOpen ? (
        <div
          id={listId}
          role="group"
          aria-label={ariaLabel}
          className="absolute right-0 z-20 mt-xxs flex min-w-full flex-col surface-popup p-xxs"
        >
          {options.map((option) => (
            <Checkbox
              key={option.value}
              checked={selected.includes(option.value)}
              onChange={() =>
                onChange(toggleSelection(options, selected, option.value))
              }
              label={option.label}
              className={cn(
                "min-h-control w-full rounded-md px-xs whitespace-nowrap",
                selectOptionHoverClassName,
              )}
            />
          ))}
        </div>
      ) : null}
    </div>
  );
};
