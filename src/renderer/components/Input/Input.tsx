import {
  forwardRef,
  type InputHTMLAttributes,
  type TextareaHTMLAttributes,
} from "react";
import { cn } from "../controls/cn";

/**
 * Keyboard focus ring shared by Input, Textarea, and native Select.
 * Always includes `outline-none` (UA outline is `:focus`, not `:focus-visible`).
 */
export const controlFocusClassName =
  "outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 focus-visible:ring-offset-background";

/**
 * CSS box-shadow equivalent of `controlFocusClassName` for emotion/react-select,
 * where Tailwind ring utilities cannot apply.
 */
export const controlFocusBoxShadow =
  "0 0 0 2px var(--background), 0 0 0 4px var(--ring)";

/** Shared field-control surface for native inputs, selects and textareas. */
export const fieldControlClassName = [
  "min-w-0 rounded-md border border-input bg-background px-sm text-body-sm text-foreground placeholder:text-placeholder",
  "transition-colors enabled:hover:not-aria-invalid:border-ring contrast-more:border-control-edge aria-invalid:border-destructive disabled:cursor-not-allowed disabled:opacity-50 motion-reduce:transition-none",
  controlFocusClassName,
].join(" ");

export const inputControlClassName = cn(
  fieldControlClassName,
  "h-control py-xxs",
);

export type InputProps = InputHTMLAttributes<HTMLInputElement>;

export const Input = forwardRef<HTMLInputElement, InputProps>(
  ({ className, type = "text", ...props }, ref) => (
    <input
      {...props}
      ref={ref}
      type={type}
      data-slot="input"
      className={cn(inputControlClassName, className)}
    />
  ),
);

Input.displayName = "Input";

export type TextareaProps = TextareaHTMLAttributes<HTMLTextAreaElement>;

export const Textarea = forwardRef<HTMLTextAreaElement, TextareaProps>(
  ({ className, ...props }, ref) => (
    <textarea
      {...props}
      ref={ref}
      data-slot="textarea"
      className={cn(fieldControlClassName, "py-xs", className)}
    />
  ),
);

Textarea.displayName = "Textarea";
