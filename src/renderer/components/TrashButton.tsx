import { Trash2 } from "lucide-react";
import React from "react";
import { twJoin } from "tailwind-merge";
import { Button } from "./Button";
import { useI18n } from "../i18n/useI18n";

type TrashButtonProps = {
  onClick: (e: React.MouseEvent<HTMLButtonElement>) => void;
  className?: string;
  label?: string;
  descriptionId?: string;
  size?: "sm" | "md";
};

export const TrashButton: React.FC<TrashButtonProps> = ({
  onClick,
  className = "",
  label,
  descriptionId,
  size = "sm",
}) => {
  const { t } = useI18n();

  const showLabel = Boolean(label);
  const accessibleName = label ?? t("common.trashButton.ariaLabel");
  return (
    <Button
      type="button"
      variant={showLabel ? "destructive" : "ghost"}
      size={showLabel ? (size === "md" ? "default" : "sm") : "icon-xs"}
      onClick={onClick}
      className={twJoin(
        !showLabel && "text-muted-foreground hover:text-destructive-foreground",
        className,
      )}
      aria-label={accessibleName}
      aria-describedby={descriptionId}
      title={showLabel ? undefined : accessibleName}
    >
      <Trash2 className="size-4" aria-hidden="true" />
      {label && <span>{label}</span>}
    </Button>
  );
};

export default TrashButton;
