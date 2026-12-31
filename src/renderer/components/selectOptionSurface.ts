/**
 * @file selectOptionSurface.ts
 * @description The one menu-row palette every select control in the app draws
 * from, in BOTH representations a caller can need: CSS values for
 * react-select's own `Option` (emotion, no Tailwind) and Tailwind classes for a
 * custom `Option` renderer (`ModelSelect`) or a popover that is not a
 * react-select at all (`MultiSelect`).
 *
 * Type-only imports of react-select, so a control that merely wants the hover
 * pairing does not pull the library into its window's bundle.
 */
import type { CSSObjectWithLabel, Theme } from "react-select";

export type SelectOptionState = {
  isFocused: boolean;
  isSelected: boolean;
  isDisabled?: boolean;
};

export type SelectOptionSurface = {
  className: string;
  backgroundColor: string;
  color: string;
};

// Keep the current selection visible as keyboard or pointer focus moves.
const OPTION_SURFACES = {
  focused: {
    className: "bg-muted text-foreground",
    backgroundColor: "var(--muted)",
    color: "var(--foreground)",
  },
  selected: {
    className: "bg-accent text-accent-foreground",
    backgroundColor: "var(--accent)",
    color: "var(--accent-foreground)",
  },
  resting: {
    className: "bg-transparent text-popover-foreground",
    backgroundColor: "transparent",
    color: "var(--popover-foreground)",
  },
} as const;

export const selectOptionSurface = ({
  isSelected,
  isFocused,
}: SelectOptionState): SelectOptionSurface =>
  isSelected
    ? OPTION_SURFACES.selected
    : isFocused
      ? OPTION_SURFACES.focused
      : OPTION_SURFACES.resting;

const DISABLED_OPTION_SURFACE: SelectOptionSurface = {
  className: "bg-transparent text-muted-foreground",
  backgroundColor: "transparent",
  color: "var(--muted-foreground)",
};

/**
 * Tailwind classes for a custom `Option` renderer — the same pairing the
 * default `Option` gets from `selectOptionStyle`, so a bespoke row cannot drift
 * from the shared one.
 */
export const selectOptionClassName = (state: SelectOptionState): string =>
  (state.isDisabled ? DISABLED_OPTION_SURFACE : selectOptionSurface(state))
    .className;

/**
 * Hover pairing for an option row outside react-select (`MultiSelect`'s
 * checkbox popover), so its rows highlight like every menu row. Spelled out
 * rather than built from `OPTION_SURFACES` because Tailwind scans source text
 * and would never emit a class assembled at runtime — the tests assert the two
 * stay in step.
 */
export const selectOptionHoverClassName =
  "hover:bg-muted hover:text-foreground";

/** react-select `styles.option`, themed. */
export const selectOptionStyle = (
  base: CSSObjectWithLabel,
  state: SelectOptionState,
): CSSObjectWithLabel => {
  const surface = state.isDisabled
    ? DISABLED_OPTION_SURFACE
    : selectOptionSurface(state);
  const pressed = state.isDisabled
    ? DISABLED_OPTION_SURFACE
    : OPTION_SURFACES.selected;

  return {
    ...base,
    position: "relative",
    display: "flex",
    alignItems: "center",
    minHeight: "var(--spacing-control)",
    borderRadius: "var(--radius)",
    padding:
      "var(--spacing-xxs) var(--spacing-xl) var(--spacing-xxs) var(--spacing-sm)",
    backgroundColor: surface.backgroundColor,
    color: surface.color,
    cursor: state.isDisabled ? "not-allowed" : "pointer",
    // react-select's touch affordance re-introduces its own blue (`primary50`)
    // on press, so the pressed row is themed here too — and a disabled row must
    // not react to a press at all.
    ":active": state.isDisabled
      ? { backgroundColor: undefined }
      : { backgroundColor: pressed.backgroundColor, color: pressed.color },
  };
};

/**
 * react-select's palette drives anything not covered by an explicit `styles`
 * entry (and any sub-component a caller adds later). Its blues are remapped to
 * theme vars so no unthemed highlight can come back through that path.
 */
export const withThemeColors = (base: Theme): Theme => ({
  ...base,
  colors: {
    ...base.colors,
    primary: "var(--primary)",
    primary75: "var(--accent)",
    primary50: "var(--accent)",
    primary25: "var(--accent)",
    neutral0: "var(--popover)",
    danger: "var(--destructive)",
  },
});
