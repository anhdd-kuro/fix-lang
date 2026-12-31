import { Check } from "lucide-react";
import React from "react";
import Select, { components as reactSelectComponents } from "react-select";
import { normalizeForSearch } from "~/const";
import { controlFocusBoxShadow } from "./Input";
import { selectOptionStyle, withThemeColors } from "./selectOptionSurface";
import type {
  CSSObjectWithLabel,
  GroupBase,
  GroupHeadingProps,
  OptionProps,
  SelectComponentsConfig,
} from "react-select";

/** Minimum shape every searchable option must satisfy. */
export type SearchableOption = {
  value: string;
  label: string;
};

export type SearchableSelectProps<Option extends SearchableOption> = {
  /**
   * Flat, grouped, or mixed — `filterOption` needs no group handling because
   * react-select flattens groups before filtering and hides emptied groups.
   */
  options: readonly (Option | GroupBase<Option>)[];
  value: Option | null;
  onChange: (option: Option | null) => void;
  /** DOM id of the select container (react-select's `id`). */
  id?: string;
  /** DOM id of the inner text input — point `<label htmlFor>` at this. */
  inputId?: string;
  ariaLabel?: string;
  className?: string;
  placeholder?: string;
  /**
   * Text shown when the filter matches nothing. Required (no hardcoded
   * default) so every caller supplies an already-`t()`-resolved string —
   * this component has no `useI18n()` access of its own, matching the
   * locale-free presentational pattern used by `dashboardTabs.ts`.
   */
  noOptionsMessage: string;
  isDisabled?: boolean;
  /** Render the menu in a portal on document.body with fixed positioning. */
  menuPortal?: boolean;
  /** Max menu height, applied only when portalled. Defaults to 200. */
  menuMaxHeight?: number;
  /** Pin the portalled menu to this pixel width (e.g. a measured row width). */
  menuWidth?: number;
  /** Custom sub-components, e.g. a bespoke Option renderer. */
  components?: SelectComponentsConfig<Option, false, GroupBase<Option>>;
};

const DEFAULT_MENU_MAX_HEIGHT = 200;

const indicatorStyle = (base: CSSObjectWithLabel): CSSObjectWithLabel => ({
  ...base,
  color: "var(--muted-foreground)",
  padding: "var(--spacing-xxs)",
  "&:hover": { color: "var(--foreground)", backgroundColor: "var(--muted)" },
  borderRadius: "var(--radius)",
  marginRight: "var(--spacing-xxs)",
  "& svg": { width: "var(--icon-size)", height: "var(--icon-size)" },
});

/** Replaces react-select's own heading, which ignores the theme CSS vars. */
export const DefaultGroupHeading = <Option extends SearchableOption>({
  data,
}: GroupHeadingProps<
  Option,
  false,
  GroupBase<Option>
>): React.ReactElement | null => {
  const label = data.label ?? "";
  if (label === "") return null;
  return (
    <div className="px-xs pt-xs pb-xxs text-caption font-medium text-popover-foreground">
      {label}
    </div>
  );
};

/**
 * Flexible match: normalize both sides (lowercase + strip every non-alphanumeric
 * char) so "gpt 5" matches "openai/gpt-5".
 */
export const matchesSearch = (
  option: { value: string; label: string },
  rawInput: string,
): boolean => {
  const query = normalizeForSearch(rawInput);
  if (!query) return true;
  const haystack = normalizeForSearch(`${option.value} ${option.label}`);
  // Never filter out an option with no searchable text: `<ModelSelect>`'s
  // inherit row is one, and would vanish the moment a user typed anything.
  if (!haystack) return true;
  return haystack.includes(query);
};

export function SelectOption<Option extends SearchableOption>(
  props: OptionProps<Option, false, GroupBase<Option>>,
) {
  return (
    <reactSelectComponents.Option {...props}>
      {props.isFocused && !props.isDisabled && (
        <span
          aria-hidden="true"
          data-slot="combobox-highlight-marker"
          className="pointer-events-none absolute inset-y-xxs left-xxs w-0.5 rounded-full bg-ring"
        />
      )}
      {props.children}
      {props.isSelected && !props.isDisabled && (
        <Check
          aria-hidden="true"
          data-slot="combobox-check"
          className="pointer-events-none absolute right-xs size-4"
        />
      )}
    </reactSelectComponents.Option>
  );
}

/** Caller entries win over the defaults. */
export const withDefaultComponents = <Option extends SearchableOption>(
  components?: SelectComponentsConfig<Option, false, GroupBase<Option>>,
): SelectComponentsConfig<Option, false, GroupBase<Option>> => ({
  GroupHeading: DefaultGroupHeading,
  Option: SelectOption,
  ...components,
});

/**
 * Presentational wrapper around react-select that owns the theme CSS-var
 * styling, the normalized search filter, and portal/menu sizing. Callers keep
 * all state and may override sub-components (e.g. a custom Option renderer).
 */
export const SearchableSelect = <Option extends SearchableOption>({
  options,
  value,
  onChange,
  id,
  inputId,
  ariaLabel,
  className = "w-full",
  placeholder,
  noOptionsMessage,
  isDisabled = false,
  menuPortal = false,
  menuMaxHeight,
  menuWidth,
  components,
}: SearchableSelectProps<Option>): React.ReactElement => {
  const resolvedMaxHeight = menuMaxHeight ?? DEFAULT_MENU_MAX_HEIGHT;

  return (
    <Select<Option, false, GroupBase<Option>>
      id={id}
      inputId={inputId}
      className={className}
      aria-label={ariaLabel}
      value={value}
      onChange={(option) => onChange(option ?? null)}
      options={options}
      filterOption={(option, rawInput) => matchesSearch(option, rawInput)}
      isDisabled={isDisabled}
      placeholder={placeholder}
      noOptionsMessage={() => noOptionsMessage}
      menuPortalTarget={menuPortal ? document.body : undefined}
      menuPosition={menuPortal ? "fixed" : "absolute"}
      menuShouldScrollIntoView={false}
      maxMenuHeight={menuPortal ? resolvedMaxHeight : undefined}
      theme={withThemeColors}
      styles={{
        option: selectOptionStyle,
        placeholder: (base) => ({
          ...base,
          color: "var(--placeholder)",
          whiteSpace: "nowrap",
          overflow: "hidden",
          textOverflow: "ellipsis",
        }),
        noOptionsMessage: (base) => ({
          ...base,
          color: "var(--popover-foreground)",
        }),
        dropdownIndicator: indicatorStyle,
        clearIndicator: indicatorStyle,
        indicatorSeparator: () => ({ display: "none" }),
        valueContainer: (base) => ({ ...base, padding: "0 var(--spacing-sm)" }),
        control: (base, state) => ({
          ...base,
          backgroundColor: "var(--background)",
          borderColor: "var(--input)",
          borderRadius: "var(--radius)",
          minHeight: "var(--spacing-control)",
          fontSize: "var(--text-body-sm)",
          outline: "none",
          boxShadow: state.isFocused ? controlFocusBoxShadow : "none",
          "&:hover": {
            borderColor: state.isDisabled ? "var(--input)" : "var(--ring)",
          },
        }),
        menu: (base) => {
          const menuStyle: CSSObjectWithLabel = {
            ...base,
            backgroundColor: "var(--popover)",
            zIndex: menuPortal ? 9999 : 10,
            borderRadius: "calc(var(--radius) * 1.5)",
            boxShadow: "var(--shadow-popup)",
            fontSize: "var(--text-body-sm)",
            marginBlock: "var(--spacing-xxs)",
          };
          if (menuPortal && menuWidth) {
            menuStyle.width = menuWidth;
            menuStyle.minWidth = menuWidth;
          }
          return menuStyle;
        },
        menuList: (base) => ({
          ...base,
          maxHeight: menuPortal ? resolvedMaxHeight : base.maxHeight,
          overflowY: "auto",
          padding: "var(--spacing-xxs)",
        }),
        singleValue: (base) => ({
          ...base,
          color: "var(--foreground)",
        }),
        input: (base) => ({
          ...base,
          color: "var(--foreground)",
          padding: 0,
          margin: 0,
          outline: "none",
          boxShadow: "none",
        }),
        group: (base) => ({
          ...base,
          paddingTop: 0,
          paddingBottom: "var(--spacing-xxs)",
        }),
        groupHeading: (base) => ({
          ...base,
          color: "var(--muted-foreground)",
          backgroundColor: "var(--popover)",
        }),
      }}
      components={withDefaultComponents(components)}
    />
  );
};
