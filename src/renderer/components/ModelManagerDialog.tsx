import { Trash2, RotateCw, X } from "lucide-react";
import { Card, CardContent } from "./Card";
/**
 * @file ModelManagerDialog.tsx
 * @description Modal dialog for managing local LLM models
 */
import { useCallback, useEffect, useState } from "react";
import { Button } from "./Button";
import { Spinner } from "./Spinner";
import { useI18n } from "../i18n/useI18n";
import type { Model } from "~/features/providers/store/apiStore";

// Define the model installation status for UI feedback
type ModelInstallStatus = "idle" | "installing" | "success" | "error";

// Type for recommended models
type RecommendedModel = {
  name: string;
  description: string;
  size: number; // Size in bytes
  tags: string[];
  status?: ModelInstallStatus;
};

type ModelManagerProps = {
  isOpen: boolean;
  onClose: () => void;
};

export default function ModelManagerDialog({
  isOpen,
  onClose,
}: ModelManagerProps) {
  const { t } = useI18n();
  // State for installed local models
  const [localModels, setLocalModels] = useState<Model[]>([]);
  // State for recommended models
  const [recommendedModels, setRecommendedModels] = useState<
    RecommendedModel[]
  >([]);
  // State for the active tab
  const [activeTab, setActiveTab] = useState<"installed" | "recommended">(
    "installed",
  );
  // Deletion confirmation state
  const [deleteConfirmation, setDeleteConfirmation] = useState<{
    isOpen: boolean;
    modelName?: string;
  }>({ isOpen: false });
  // Loading states
  const [isLoading, setIsLoading] = useState(true);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [loadFailed, setLoadFailed] = useState(false);

  // Format file size to a human-readable string
  const formatSize = (size: number): string => {
    if (size >= 1_000_000_000) {
      return `${(size / 1_000_000_000).toFixed(1)} GB`;
    } else if (size >= 1_000_000) {
      return `${(size / 1_000_000).toFixed(1)} MB`;
    } else if (size >= 1_000) {
      return `${(size / 1_000).toFixed(1)} KB`;
    }
    return `${size} B`;
  };

  // Load models
  const loadModels = useCallback(async () => {
    try {
      setIsLoading(true);
      setLoadFailed(false);
      // Get installed models from the store
      const result = await window.electronAPI.fetchAIModels();

      // Handle different response formats
      if (result.success && result.models) {
        // New format with success property
        setLocalModels(result.models.filter((model: Model) => model.local));
      } else if (Array.isArray(result)) {
        // Old format returns array directly
        setLocalModels(result.filter((model: Model) => model.local));
      } else {
        console.error("Unexpected result format from fetchAIModels", result);
        setLocalModels([]);
        setLoadFailed(true);
      }

      // Get recommended models
      const recommended = await window.electronAPI.getRecommendedModels();
      setRecommendedModels(recommended);
    } catch (error) {
      console.error("Failed to load models:", error);
      setLoadFailed(true);
    } finally {
      setIsLoading(false);
    }
  }, []);

  // Refresh models list
  const refreshModels = async () => {
    setIsRefreshing(true);
    await loadModels();
    setIsRefreshing(false);
  };

  // Handle installing a model
  const installModel = async (modelName: string) => {
    try {
      // Update the status of the model being installed
      setRecommendedModels((prev) =>
        prev.map((model) =>
          model.name === modelName ? { ...model, status: "installing" } : model,
        ),
      );

      // Install the model
      const result = await window.electronAPI.pullLocalModel(modelName);

      // Update status based on result
      setRecommendedModels((prev) =>
        prev.map((model) =>
          model.name === modelName
            ? {
                ...model,
                status: result.success ? "success" : "error",
              }
            : model,
        ),
      );

      // Refresh models list if successful
      if (result.success) {
        // Give it a moment to complete registration
        setTimeout(() => {
          void refreshModels();
        }, 1000);
      }
    } catch (error) {
      console.error(`Failed to install model ${modelName}:`, error);
      setRecommendedModels((prev) =>
        prev.map((model) =>
          model.name === modelName
            ? {
                ...model,
                status: "error",
              }
            : model,
        ),
      );
    }
  };

  // Handle deleting a model
  const deleteModel = async (modelName: string) => {
    try {
      const result = await window.electronAPI.deleteLocalModel(modelName);
      if (result.success) {
        // Close the confirmation dialog
        setDeleteConfirmation({ isOpen: false });
        // Refresh the model list
        void refreshModels();
      } else {
        alert(t("models.manager.deleteFailedAlert"));
      }
    } catch (error) {
      console.error(`Failed to delete model ${modelName}:`, error);
      alert(t("models.manager.errorAlert"));
    }
  };

  // Load models when the dialog opens
  useEffect(() => {
    if (isOpen) {
      // oxlint-disable-next-line react/set-state-in-effect -- loading models on open is IPC synchronization; the hook owns its loading state
      void loadModels();
    }
  }, [isOpen, loadModels]);

  // Early return if dialog is not open
  if (!isOpen) return null;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-overlay px-lg pt-10 pb-lg window-no-drag">
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="model-manager-title"
        className="flex size-full max-h-200 max-w-4xl flex-col overflow-hidden rounded-lg bg-background text-body-sm shadow-popup"
      >
        {/* Header */}
        <div className="flex items-center justify-between px-lg pt-md window-drag">
          <h2 id="model-manager-title" className="heading-2">
            {t("models.manager.title")}
          </h2>
          <Button
            onClick={onClose}
            variant="ghost"
            size="icon"
            className="text-muted-foreground hover:text-foreground"
            aria-label={t("common.close")}
          >
            <X className="size-4" aria-hidden="true" />
          </Button>
        </div>

        {/* Tabs */}
        <div className="flex flex-wrap items-center gap-xxs px-lg py-sm">
          <Button
            variant="ghost"
            aria-pressed={activeTab === "installed"}
            className={
              activeTab === "installed"
                ? "bg-accent text-foreground"
                : "text-muted-foreground"
            }
            onClick={() => setActiveTab("installed")}
          >
            {t("models.manager.tabs.installed")}
          </Button>
          <Button
            variant="ghost"
            aria-pressed={activeTab === "recommended"}
            className={
              activeTab === "recommended"
                ? "bg-accent text-foreground"
                : "text-muted-foreground"
            }
            onClick={() => setActiveTab("recommended")}
          >
            {t("models.manager.tabs.recommended")}
          </Button>
          <div className="ml-auto">
            <Button
              onClick={refreshModels}
              variant="ghost"
              disabled={isRefreshing}
              className={`text-foreground hover:text-foreground ${
                isRefreshing ? "animate-spin" : ""
              }`}
              size="icon"
              aria-label={t("models.manager.refresh")}
              title={t("models.manager.refresh")}
            >
              <RotateCw aria-hidden="true" className="size-4" />
            </Button>
          </div>
        </div>

        {/* Content */}
        <div className="min-h-0 flex-1 overflow-auto px-lg pb-lg">
          {loadFailed && (
            <p
              role="alert"
              className="text-body-sm text-destructive-foreground"
            >
              {t("models.manager.loadFailed")}
            </p>
          )}
          {isLoading ? (
            <div className="flex h-full items-center justify-center">
              <Spinner className="size-5 text-muted-foreground" />
            </div>
          ) : activeTab === "installed" ? (
            /* Installed Models Tab */
            <div>
              {localModels.length === 0 && !loadFailed ? (
                <div className="py-xl text-center text-muted-foreground">
                  <p>{t("models.manager.installed.empty")}</p>
                  <Button
                    onClick={() => setActiveTab("recommended")}
                    variant="ghost"
                    className="mt-xs text-primary hover:underline"
                  >
                    {t("models.manager.installed.browseRecommended")}
                  </Button>
                </div>
              ) : (
                <div className="grid gap-md md:grid-cols-2">
                  {localModels.map((model) => (
                    <Card size="sm" key={model.id}>
                      <CardContent className="wrap-anywhere">
                        <div className="flex flex-wrap justify-between gap-sm">
                          <h3 className="heading-3">{model.name}</h3>
                          <div className="flex space-x-xs">
                            <Button
                              onClick={() =>
                                setDeleteConfirmation({
                                  isOpen: true,
                                  modelName: model.local?.path,
                                })
                              }
                              variant="destructive"
                              size="icon-sm"
                              aria-label={t("models.manager.deleteTitle", {
                                name: model.name,
                              })}
                              title={t("models.manager.deleteTitle", {
                                name: model.name,
                              })}
                            >
                              <Trash2 className="size-4" aria-hidden="true" />
                            </Button>
                          </div>
                        </div>
                        <div className="mt-xs text-body-sm text-muted-foreground">
                          <div>
                            {t("models.manager.pathLabel")}{" "}
                            <span className="text-foreground">
                              {model.local?.path}
                            </span>
                          </div>
                          {model.local?.size && (
                            <div>
                              {t("models.manager.sizeLabel")}{" "}
                              <span className="text-foreground">
                                {formatSize(model.local.size)}
                              </span>
                            </div>
                          )}
                        </div>
                      </CardContent>
                    </Card>
                  ))}
                </div>
              )}
            </div>
          ) : (
            /* Recommended Models Tab */
            <div>
              {recommendedModels.length === 0 && !loadFailed ? (
                <div className="py-xl text-center text-muted-foreground">
                  <p>{t("models.manager.recommended.empty")}</p>
                </div>
              ) : (
                <div className="grid grid-cols-1 gap-md">
                  {recommendedModels.map((model) => (
                    <Card size="sm" key={model.name}>
                      <CardContent className="wrap-anywhere">
                        <div className="flex flex-wrap justify-between gap-sm">
                          <h3 className="heading-3">{model.name}</h3>
                          <div>
                            <Button
                              onClick={() => installModel(model.name)}
                              variant={
                                model.status === "error"
                                  ? "destructive"
                                  : "primary"
                              }
                              disabled={model.status === "installing"}
                              className={
                                model.status === "installing"
                                  ? "cursor-wait"
                                  : undefined
                              }
                            >
                              {model.status === "success"
                                ? t("models.manager.install.installed")
                                : model.status === "installing"
                                  ? t("models.manager.install.installing")
                                  : model.status === "error"
                                    ? t("common.retry")
                                    : t("models.manager.install.install")}
                            </Button>
                          </div>
                        </div>
                        <p className="mt-xs text-foreground">
                          {model.description}
                        </p>
                        <div className="mt-xs flex flex-wrap gap-xs">
                          {model.tags.map((tag) => (
                            <span
                              key={tag}
                              className="rounded-sm bg-muted px-xs py-xxs text-caption"
                            >
                              {tag}
                            </span>
                          ))}
                        </div>
                        <div className="mt-xs text-body-sm text-muted-foreground">
                          <span>
                            {t("models.manager.sizeLabel")}{" "}
                            {formatSize(model.size)}
                          </span>
                        </div>
                        {model.status === "error" && (
                          <div
                            role="alert"
                            className="mt-xs text-body-sm text-destructive-foreground"
                          >
                            {t("models.manager.recommendedError")}
                          </div>
                        )}
                      </CardContent>
                    </Card>
                  ))}
                </div>
              )}
            </div>
          )}
        </div>

        {/* Delete Confirmation Dialog */}
        {deleteConfirmation.isOpen && (
          <div className="fixed inset-0 z-50 flex items-center justify-center bg-overlay px-lg pt-10 pb-lg window-no-drag">
            <div
              role="alertdialog"
              aria-modal="true"
              aria-labelledby="confirm-delete-title"
              aria-describedby="confirm-delete-message"
              className="w-full max-w-md rounded-lg bg-card p-lg shadow-popup"
            >
              <h3 id="confirm-delete-title" className="mb-md heading-2">
                {t("models.manager.confirmDelete.title")}
              </h3>
              <p
                id="confirm-delete-message"
                className="mb-lg wrap-anywhere text-foreground"
              >
                {t("models.manager.confirmDelete.message", {
                  modelName: deleteConfirmation.modelName ?? "",
                })}
              </p>
              <div className="flex justify-end space-x-sm">
                <Button
                  onClick={() => setDeleteConfirmation({ isOpen: false })}
                  variant="secondary"
                >
                  {t("common.cancel")}
                </Button>
                <Button
                  onClick={() =>
                    deleteModel(deleteConfirmation.modelName || "")
                  }
                  variant="destructive"
                >
                  {t("common.delete")}
                </Button>
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
