import React from "react";
import { Button } from "./Button";
import CopyButton from "./CopyButton";
import { formatCostLabel } from "./historyCost";
import { Textarea } from "./Input";
import { useI18n } from "../i18n/useI18n";
import type { HistoryEntry } from "~/features/history/store/historyStore";

type HistoryReviewModalProps = {
  isOpen: boolean;
  data: {
    original: string;
    corrected: string;
    modelId?: string;
  } & Pick<HistoryEntry, "costStatus" | "estimatedCostUsd">;
  onClose: () => void;
};

const HistoryReviewModal: React.FC<HistoryReviewModalProps> = ({
  isOpen,
  data,
  onClose,
}) => {
  const { t, formatNumber } = useI18n();

  if (!isOpen) return null;
  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-overlay window-no-drag">
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="review-title"
        className="surface-dialog w-2/3 max-w-2xl max-h-[90vh] overflow-auto"
      >
        <div className="flex justify-between items-center mb-4">
          <h2 id="review-title" className="heading-2">
            {t("history.reviewModal.title")}
          </h2>
          <div className="flex items-center gap-sm text-body-sm text-muted-foreground">
            {data.modelId && (
              <span>
                {t("history.reviewModal.modelLabel", { modelId: data.modelId })}
              </span>
            )}
            <span title={t("history.cost.tooltip")}>
              {t("history.reviewModal.costLabel", {
                cost: formatCostLabel(data, t, formatNumber),
              })}
            </span>
          </div>
        </div>
        <div className="flex flex-col md:flex-row gap-md">
          <div className="stack-xs min-w-0 flex-1">
            <div className="flex items-center justify-between gap-xs">
              <h3 className="heading-3">
                {t("history.reviewModal.originalHeading")}
              </h3>
              <CopyButton
                value={data.original}
                label={t("history.reviewModal.copyOriginal")}
              />
            </div>
            <Textarea
              readOnly
              value={data.original}
              className="h-48 w-full resize-none"
              aria-label={t("history.reviewModal.originalTextArea")}
            />
          </div>
          <div className="stack-xs min-w-0 flex-1">
            <div className="flex items-center justify-between gap-xs">
              <h3 className="heading-3">
                {t("history.reviewModal.correctedHeading")}
              </h3>
              <CopyButton
                value={data.corrected}
                label={t("history.reviewModal.copyCorrected")}
              />
            </div>
            <Textarea
              readOnly
              value={data.corrected}
              className="h-48 w-full resize-none"
              aria-label={t("history.reviewModal.correctedTextArea")}
            />
          </div>
        </div>
        <div className="mt-4 text-right">
          <Button
            type="button"
            variant="primary"
            onClick={onClose}
            aria-label={t("history.reviewModal.closeAriaLabel")}
          >
            {t("common.close")}
          </Button>
        </div>
      </div>
    </div>
  );
};

export default HistoryReviewModal;
