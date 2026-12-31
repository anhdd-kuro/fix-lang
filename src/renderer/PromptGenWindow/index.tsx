import React, { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import "../main.css";
import CopyButton from "../components/CopyButton";
import { formatModelLineage } from "../components/historyModel";
import { PopupHeader } from "../components/PopupHeader";
import { useAppearanceTypography } from "../hooks/useAppearanceTypography";
import { useTheme } from "../hooks/useTheme";
import { I18nProvider } from "../i18n/I18nProvider";
import { useI18n } from "../i18n/useI18n";

type PromptGenData = {
  prompts: string[];
  promptTokens: number | null;
  completionTokens: number | null;
  autoCopy?: boolean;
  x: number;
  y: number;
  model?: string;
  resolvedModel?: string;
};

const PromptGenWindow: React.FC = () => {
  useTheme();
  useAppearanceTypography();
  const { t } = useI18n();
  const [data, setData] = useState<PromptGenData | null>(null);

  useEffect(() => {
    window.electronAPI.onPromptGenData((payload) => {
      console.log(
        `🚀 \n - window.electronAPI.onPromptGenData \n - payload:`,
        payload,
      );
      setData(payload);

      if (payload.autoCopy && payload.prompts.length > 0) {
        const allPrompts = payload.prompts.join("\n\n");
        void window.electronAPI.copyToClipboard(allPrompts);
      }
    });
    return () => {
      window.electronAPI.removePromptGenDataListener();
    };
  }, []);

  if (!data) return null;

  return (
    <main className="flex h-screen flex-col bg-background text-foreground">
      <PopupHeader
        title={t("common.generatedPromptsTitle", {
          count: data.prompts.length,
        })}
      />

      <div className="flex min-h-0 flex-1 flex-col gap-sm overflow-auto px-md py-xs">
        {data.prompts.map((prompt, index) => (
          <div
            key={index}
            className="flex items-start gap-xs rounded-lg bg-card p-sm"
          >
            <p className="min-w-0 flex-1 font-mono text-mono wrap-anywhere whitespace-pre-wrap">
              {prompt}
            </p>
            <CopyButton
              value={prompt}
              label={t("notifications.window.promptGen.copyPrompt", {
                number: index + 1,
              })}
              className="shrink-0"
            />
          </div>
        ))}
      </div>

      <footer className="flex shrink-0 items-center justify-between gap-sm border-t border-border px-md py-sm">
        <div className="flex min-w-0 flex-wrap gap-x-md gap-y-xxs text-caption text-muted-foreground tabular-nums">
          {data.promptTokens !== null && (
            <span>
              {t("common.promptTokens", { count: data.promptTokens })}
            </span>
          )}
          {data.completionTokens !== null && (
            <span>
              {t("common.completionTokens", { count: data.completionTokens })}
            </span>
          )}
          {data.model && (
            <span className="wrap-anywhere">
              {t("common.modelLabel", {
                model: formatModelLineage(data.model, data.resolvedModel),
              })}
            </span>
          )}
        </div>
        <CopyButton
          value={data.prompts.join("\n\n")}
          label={t("common.copyAll")}
          variant="primary"
          className="h-8 shrink-0 px-sm"
          showLabel
        />
      </footer>
    </main>
  );
};

const container = document.getElementById("root");
if (container) {
  const root = createRoot(container);
  root.render(
    <I18nProvider>
      <PromptGenWindow />
    </I18nProvider>,
  );
}
