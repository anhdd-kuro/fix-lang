import type { ReactNode } from "react";

export function SettingsHeader({
  title,
  description,
  titleId,
}: {
  title: ReactNode;
  description?: ReactNode;
  titleId?: string;
}) {
  return (
    <div
      data-slot="settings-header"
      className="flex flex-col gap-xxs sm:flex-row sm:items-baseline sm:gap-x-sm"
    >
      <h2
        id={titleId}
        data-slot="settings-header-title"
        className="shrink-0 heading-2"
      >
        {title}
      </h2>
      {description !== undefined && description !== null && (
        <>
          <span
            data-slot="settings-header-separator"
            aria-hidden="true"
            className="hidden shrink-0 text-body-sm text-muted-foreground sm:inline"
          >
            -
          </span>
          <p
            data-slot="settings-header-description"
            className="min-w-0 text-body-sm text-muted-foreground"
          >
            {description}
          </p>
        </>
      )}
    </div>
  );
}
