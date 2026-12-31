import { cn } from "./controls/cn";
import type { ReactNode } from "react";
export function PageHeader({
  title,
  description,
  heading: Heading = "h1",
  inline = false,
  className,
  titleClassName,
}: {
  title: ReactNode;
  description?: ReactNode;
  heading?: "h1" | "h2";
  inline?: boolean;
  className?: string;
  titleClassName?: string;
}) {
  if (inline)
    return (
      <div className={className} data-page-header="inline">
        <Heading
          className={cn(
            "inline",
            Heading === "h1" ? "heading-1" : "heading-2",
            titleClassName,
          )}
        >
          {title}
        </Heading>
        {description !== undefined && (
          <>
            <span aria-hidden="true" className="text-muted-foreground">
              {" - "}
            </span>
            <p className="inline text-body-sm text-muted-foreground">
              {description}
            </p>
          </>
        )}
      </div>
    );
  return (
    <div className={cn("flex flex-col gap-xxs", className)}>
      <Heading
        className={cn(
          Heading === "h1" ? "heading-1" : "heading-2",
          titleClassName,
        )}
      >
        {title}
      </Heading>
      {description !== undefined && (
        <p className="text-body-sm text-muted-foreground">{description}</p>
      )}
    </div>
  );
}
