import { Settings } from "lucide-react";
import React from "react";
import { twJoin } from "tailwind-merge";
import { Button } from "./Button";
import { useI18n } from "../i18n/useI18n";

// ---------- SettingsButton Component ----------
type SettingsButtonProps = {
  className?: string;
  iconClassName?: string;
  onClick?: () => void;
  title?: string;
};

/**
 * Shared settings button component for tray and model controls.
 * Provides a consistent button wrapper with appropriate aria labels and styling
 */
export const SettingsButton: React.FC<SettingsButtonProps> = ({
  className = "",
  iconClassName = "size-4",
  onClick,
  title,
}) => {
  const { t } = useI18n();
  const resolvedTitle = title ?? t("settings.icon.defaultTitle");

  return (
    <Button
      type="button"
      variant="ghost"
      size="icon"
      onClick={onClick}
      className={twJoin(
        "text-card-foreground hover:text-foreground focus:outline-none focus:ring-2 focus:ring-ring rounded-md cursor-pointer",
        className,
      )}
      aria-label={resolvedTitle}
      title={resolvedTitle}
    >
      <Settings className={iconClassName} aria-hidden="true" />
    </Button>
  );
};

export default SettingsButton;
