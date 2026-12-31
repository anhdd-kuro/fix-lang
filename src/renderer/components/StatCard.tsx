import type { LucideIcon } from "lucide-react";
import { Card, CardContent } from "./Card";

type StatCardProps = {
  label: string;
  value: string;
  hint?: string;
  icon?: LucideIcon;
};

export const StatCard = ({ label, value, hint, icon: Icon }: StatCardProps) => (
  <Card size="sm" className="min-w-0">
    <CardContent className="stack-xxs">
      <div className="flex items-center justify-between gap-xs text-body-sm text-muted-foreground">
        {label}
        {Icon && <Icon className="size-4 shrink-0" aria-hidden="true" />}
      </div>
      <div className="truncate text-title tabular-nums" title={value}>
        {value}
      </div>
      {hint && <div className="text-caption text-muted-foreground">{hint}</div>}
    </CardContent>
  </Card>
);
