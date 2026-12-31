export const SPACING_TOKENS = [
  "xxs",
  "xs",
  "sm",
  "md",
  "lg",
  "xl",
  "xxl",
  "section",
  "control-xs",
  "control-sm",
  "control",
  "control-lg",
  "topbar",
  "button-x",
  "tab-y",
  "badge-y",
  "card-spacing",
  "card-header",
  "dialog",
  "pane",
  "cell",
  "rail",
  "mobile-rail",
  "sidebar",
  "sidebar-icon",
  "widget",
] as const;

export const TEXT_TOKENS = [
  "heading-1",
  "heading-2",
  "heading-3",
  "heading-4",
  "display",
  "title",
  "body-lg",
  "body",
  "body-sm",
  "button",
  "caption",
  "mono",
] as const;

export const CHAT_TEXT_TOKENS = ["chat", "chat-lg", "chat-caption"] as const;

export const RADIUS_TOKENS = ["xs", "sm", "md", "lg", "xl", "xxl"] as const;

export const SHADOW_TOKENS = ["card", "popup"] as const;

export const THEME_COLOR_TOKENS = [
  "background",
  "foreground",
  "card",
  "card-foreground",
  "popover",
  "popover-foreground",
  "primary",
  "primary-foreground",
  "secondary",
  "secondary-foreground",
  "muted",
  "muted-foreground",
  "accent",
  "accent-foreground",
  "destructive-foreground",
  "border",
  "input",
  "ring",
  "selection",
  "selection-foreground",
  "chart-1",
  "chart-2",
  "chart-3",
  "chart-4",
  "chart-5",
  "sidebar",
  "sidebar-foreground",
  "sidebar-primary",
  "sidebar-primary-foreground",
  "sidebar-accent",
  "sidebar-accent-foreground",
  "sidebar-border",
  "sidebar-ring",
] as const;

export const DERIVED_COLOR_TOKENS = [
  "link",
  "control-edge",
  "ink-muted",
  "ink-tertiary",
  "sidebar-muted",
  "sidebar-rail",
  "sidebar-rail-accent",
  "placeholder",
  "hairline-tertiary",
  "primary-hover",
  "primary-pressed",
  "overlay",
  "success",
  "success-foreground",
  "success-ink",
  "tint-success",
  "tint-warning",
  "tint-destructive",
  "tint-info",
  "warning",
  "warning-foreground",
  "destructive",
  "destructive-solid-foreground",
  "info",
  "info-foreground",
  "info-ink",
  "processing",
  "processing-foreground",
  "status-solid-foreground",
  "day-sunday",
  "day-saturday",
] as const;

export type ThemeToken =
  | `--${(typeof THEME_COLOR_TOKENS)[number]}`
  | "--ink-lightness"
  | "--placeholder"
  | "--placeholder-share"
  | "--placeholder-min-share"
  | "--placeholder-max-share"
  | "--placeholder-contrast-share"
  | "--link"
  | "--radius";

export type DesignToken =
  | `spacing-${(typeof SPACING_TOKENS)[number]}`
  | `text-${(typeof TEXT_TOKENS | typeof CHAT_TEXT_TOKENS)[number]}`
  | `radius-${(typeof RADIUS_TOKENS)[number]}`
  | `shadow-${(typeof SHADOW_TOKENS)[number]}`
  | (typeof THEME_COLOR_TOKENS)[number]
  | (typeof DERIVED_COLOR_TOKENS)[number];

export function tokenVar(token: DesignToken) {
  return `var(--${token})`;
}

export function tokenPx(
  token:
    | `spacing-${(typeof SPACING_TOKENS)[number]}`
    | `text-${(typeof TEXT_TOKENS)[number]}`,
) {
  const probe = document.createElement("div");
  probe.style.cssText = `position:absolute;visibility:hidden;width:var(--${token})`;
  document.body.append(probe);
  const width = Number.parseFloat(getComputedStyle(probe).width);
  probe.remove();
  return width;
}
