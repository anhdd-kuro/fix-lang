import { forwardRef, type ButtonHTMLAttributes } from "react";
import { cn } from "./controls/cn";

const buttonVariants = {
  primary:
    "bg-primary text-primary-foreground [&:where(:enabled:hover)]:bg-primary-hover [&:where(:enabled:active)]:bg-primary-pressed",
  secondary: "bg-fill text-foreground [&:where(:enabled:hover)]:bg-accent",
  outline:
    "border border-border bg-card text-foreground [&:where(:enabled:hover)]:bg-hover aria-expanded:bg-hover aria-pressed:bg-accent",
  ghost:
    "bg-surface-button text-inherit [&:where(:enabled:hover)]:bg-hover [&:where(:enabled:hover)]:text-foreground aria-expanded:bg-hover aria-expanded:text-foreground aria-pressed:bg-accent aria-pressed:text-foreground",
  destructive:
    "bg-tint-destructive text-destructive-foreground [&:where(:enabled:hover)]:bg-destructive/20",
} as const;

// internal-agents/ui button sizes, with native button semantics for FixLang.
const buttonSizes = {
  default: "min-h-control gap-sm px-button-x",
  xs: "min-h-control-xs gap-xxs px-xs text-caption",
  sm: "min-h-control-sm gap-sm px-sm",
  lg: "min-h-control-lg gap-sm px-md",
  icon: "size-control",
  "icon-xs": "size-control-xs",
  "icon-sm": "size-control-sm",
  "icon-lg": "size-control-lg",
  custom: "",
} as const;

const buttonBase =
  "focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 focus-visible:ring-offset-background disabled:cursor-not-allowed disabled:opacity-50 transition-colors motion-reduce:transition-none";

export type ButtonVariant = keyof typeof buttonVariants;
export type ButtonSize = keyof typeof buttonSizes;

export type ButtonProps = ButtonHTMLAttributes<HTMLButtonElement> & {
  variant?: ButtonVariant;
  size?: ButtonSize;
};

export const Button = forwardRef<HTMLButtonElement, ButtonProps>(
  (
    {
      className,
      type = "button",
      variant = "primary",
      size = "default",
      ...props
    },
    ref,
  ) => (
    <button
      {...props}
      ref={ref}
      type={type}
      data-slot="button"
      data-variant={variant}
      className={cn(
        buttonBase,
        size !== "custom" &&
          "icon-slot inline-flex items-center justify-center rounded-md bg-clip-padding text-button font-medium",
        buttonSizes[size],
        buttonVariants[variant],
        className,
      )}
    />
  ),
);

Button.displayName = "Button";
