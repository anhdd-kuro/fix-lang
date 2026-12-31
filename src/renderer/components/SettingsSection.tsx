import type { ReactNode } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "./Card";

export const SettingsSection = ({
  title,
  children,
}: {
  title?: ReactNode;
  children: ReactNode;
}) => (
  <Card size="sm" className="shrink-0 overflow-visible">
    {title && (
      <CardHeader>
        <CardTitle>
          <h3>{title}</h3>
        </CardTitle>
      </CardHeader>
    )}
    <CardContent className="flex flex-col gap-sm">{children}</CardContent>
  </Card>
);
