import { X } from "lucide-react";
import React from "react";
import { Button } from "./Button";
import { useModalDismiss } from "../hooks/useModalDismiss";
import { useI18n } from "../i18n/useI18n";

type DialogProps = {
  isOpen: boolean;
  onClose: () => void;
  title: string;
  children: React.ReactNode;
};

export const Dialog: React.FC<DialogProps> = ({
  isOpen,
  onClose,
  title,
  children,
}) => {
  const { t } = useI18n();
  const titleId = React.useId();
  const dialogRef = useModalDismiss<HTMLDivElement>(isOpen, onClose);

  if (!isOpen) return null;

  return (
    <div
      data-slot="dialog-overlay"
      className="fixed inset-0 z-50 flex items-center justify-center bg-overlay px-md pt-10 pb-md"
    >
      <div
        ref={dialogRef}
        data-slot="dialog-content"
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        className="grid max-h-full w-full max-w-md gap-md overflow-y-auto overscroll-contain surface-dialog text-body-sm"
      >
        <div className="flex items-center justify-between gap-sm">
          <h2 id={titleId} className="heading-2">
            {title}
          </h2>
          <Button
            type="button"
            variant="ghost"
            size="icon-sm"
            className="text-muted-foreground hover:text-foreground"
            onClick={onClose}
            aria-label={t("common.close")}
            title={t("common.close")}
          >
            <X aria-hidden="true" className="size-4" />
          </Button>
        </div>
        <div className="min-w-0">{children}</div>
      </div>
    </div>
  );
};
