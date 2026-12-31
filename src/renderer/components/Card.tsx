import { cn } from "./controls/cn";
import type * as React from "react";

function Card({
  className,
  size = "default",
  inset = false,
  ...props
}: React.ComponentProps<"div"> & { size?: "default" | "sm"; inset?: boolean }) {
  return (
    <div
      data-slot="card"
      data-size={inset ? "inset" : size}
      className={cn(
        "group/card flex flex-col gap-card-spacing overflow-hidden py-card-spacing text-body-sm has-[>[data-slot=table-container]:first-child]:pt-0 has-[>[data-slot=table-container]:last-child]:pb-0 has-[>img:first-child]:pt-0",
        size === "sm" && "card-compact",
        inset
          ? "rounded-md bg-muted [--spacing-card-spacing:var(--spacing-sm)]"
          : "surface-card has-[>[data-slot=card-header]:first-child]:pt-0 has-[>[data-slot=card-header]:last-child]:pb-0 *:data-[slot=card-header]:bg-muted *:data-[slot=card-header]:py-card-header *:data-[slot=card-header]:first:rounded-t-lg *:data-[slot=card-header]:has-[+:is([data-slot=table-container],[data-edge])]:-mb-card-spacing",
        className,
      )}
      {...props}
    />
  );
}

function CardHeader({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="card-header"
      className={cn(
        "group/card-header @container/card-header grid auto-rows-min items-center gap-xxs px-card-spacing has-data-[slot=card-action]:grid-cols-[1fr_auto]",
        className,
      )}
      {...props}
    />
  );
}

function CardTitle({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="card-title"
      className={cn("heading-3", className)}
      {...props}
    />
  );
}

function CardDescription({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="card-description"
      className={cn("text-body-sm text-muted-foreground", className)}
      {...props}
    />
  );
}

function CardAction({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="card-action"
      className={cn("col-start-2 row-start-1 justify-self-end", className)}
      {...props}
    />
  );
}

function CardContent({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="card-content"
      className={cn("px-card-spacing", className)}
      {...props}
    />
  );
}

function CardFooter({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div
      data-slot="card-footer"
      className={cn("flex items-center px-card-spacing", className)}
      {...props}
    />
  );
}

export {
  Card,
  CardHeader,
  CardFooter,
  CardTitle,
  CardAction,
  CardDescription,
  CardContent,
};
