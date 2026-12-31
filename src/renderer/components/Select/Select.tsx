import { forwardRef, type SelectHTMLAttributes } from "react";
import { cn } from "../controls/cn";
import { inputControlClassName } from "../Input";

export const selectControlClassName = inputControlClassName;

export type SelectProps = SelectHTMLAttributes<HTMLSelectElement>;

export const Select = forwardRef<HTMLSelectElement, SelectProps>(
  ({ className, ...props }, ref) => (
    <select
      {...props}
      ref={ref}
      data-slot="select"
      className={cn(selectControlClassName, className)}
    />
  ),
);

Select.displayName = "Select";
