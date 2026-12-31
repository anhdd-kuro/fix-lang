import { twJoin } from "tailwind-merge";
import { Button } from "./Button";

export type SettingTabBtnProps = {
  icon: React.ReactNode;
  label: string;
  active: boolean;
  ariaControls: string;
  tabIndex: number;
  id: string;
  onClick: (event: React.MouseEvent<HTMLButtonElement>) => void;
};

export const SettingTabBtn = ({
  icon,
  label,
  active,
  ariaControls,
  tabIndex,
  id,
  onClick,
}: SettingTabBtnProps) => {
  const className = twJoin(
    "h-control justify-start gap-sm px-sm",
    active
      ? "bg-accent font-medium hover:bg-accent"
      : "font-normal hover:bg-muted",
  );

  return (
    <Button
      variant="ghost"
      role="tab"
      aria-selected={active ? "true" : "false"}
      aria-controls={ariaControls}
      tabIndex={tabIndex}
      className={className}
      onClick={onClick}
      type="button"
      id={id}
    >
      {icon}
      <span className="whitespace-nowrap">{label}</span>
    </Button>
  );
};
