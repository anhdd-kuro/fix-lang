import { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import { Button } from "../components/Button";
import {
  ChatTranscript,
  type ChatTranscriptMessage,
} from "../components/ChatTranscript";
import CopyButton from "../components/CopyButton";
import { MarkdownView } from "../components/MarkdownView";
import { PopupHeader } from "../components/PopupHeader";
import { useAppearanceTypography } from "../hooks/useAppearanceTypography";
import { useTheme } from "../hooks/useTheme";
import { I18nProvider } from "../i18n/I18nProvider";
import { useI18n } from "../i18n/useI18n";
import "../main.css";
import type { AskResultPayload } from "~/features/ask/shared/ask";

/**
 * Exported (not just used below for the entry-point auto-render) so
 * `index.test.ts` can mount it directly via `react-dom/client` + `act`,
 * bypassing the `document.getElementById("root")` side effect at the bottom
 * of this file — mirrors `CorrectionResultWindow/index.tsx:19`.
 */
export const AskResultWindow = () => {
  useTheme();
  useAppearanceTypography();
  const { t } = useI18n();
  const [payload, setPayload] = useState<AskResultPayload | null>(null);

  useEffect(() => {
    const unsubscribe = window.electronAPI.onAskResultData(setPayload);
    // Signal after the listener is installed so the first payload is not lost.
    window.electronAPI.signalAskResultReady();
    return unsubscribe;
  }, []);

  // Bound at the document level, not on a specific element, so ESC closes
  // this popup regardless of which element inside it currently has focus.
  // Main resolves which window sent the close via `event.sender`, so no id
  // is needed here.
  useEffect(() => {
    const handleGlobalKeyDown = (event: globalThis.KeyboardEvent) => {
      if (event.key === "Escape") {
        window.electronAPI.closeAskResultWindow();
      }
    };
    document.addEventListener("keydown", handleGlobalKeyDown);
    return () => document.removeEventListener("keydown", handleGlobalKeyDown);
  }, []);

  if (!payload) return null;

  /*
    The same transcript the history modal shows for a stored session, so an
    answer looks the same wherever the user reads it.

    The attached selection keeps the FOLDED treatment it had before the move —
    it is context the user may not want expanded, and the popup exists to show
    the answer, not its inputs. In the chat view the fold is what a `system`
    message gets, so that is the role it is mapped to. The question is a `user`
    bubble and the answer an `assistant` one.

    The answer alone overrides the body renderer, because `payload.markdown` was
    snapshotted at request time and is the only thing that decides whether this
    text goes through `MarkdownView`. `renderContent` returning `undefined` is
    not an option — the field is read as "is a renderer present" — so the plain
    branch names its own element.
  */
  const messages: ChatTranscriptMessage[] = [
    ...(payload.input?.trim()
      ? [
          {
            role: "system",
            sectionId: "input",
            label: t("notifications.window.askResult.inputLabel"),
            content: payload.input,
          },
        ]
      : []),
    {
      role: "user",
      sectionId: "question",
      label: t("notifications.window.askResult.questionLabel"),
      content: payload.question,
    },
    {
      role: "assistant",
      sectionId: "answer",
      label: t("notifications.window.askResult.answerLabel"),
      content: payload.answer,
      renderContent: (answer: string) =>
        payload.markdown ? (
          <MarkdownView markdown={answer} />
        ) : (
          <p className="text-body wrap-anywhere whitespace-pre-wrap">
            {answer}
          </p>
        ),
    },
  ];

  return (
    <main className="flex h-screen flex-col bg-background text-foreground">
      <PopupHeader title={t("notifications.window.askResult.header")} />

      <section className="min-h-0 flex-1 overflow-auto px-md py-xs">
        <ChatTranscript
          ariaLabel={t("notifications.window.askResult.chatAriaLabel")}
          messages={messages}
        />
      </section>

      <footer className="flex shrink-0 items-center justify-end gap-xs border-t border-border px-md py-sm">
        <Button
          type="button"
          variant="outline"
          className="h-8 shrink-0 px-sm"
          onClick={() => window.electronAPI.closeAskResultWindow()}
        >
          {t("common.close")}
        </Button>
        <CopyButton
          value={payload.answer}
          label={t("notifications.window.askResult.copyAnswer")}
          variant="primary"
          className="h-8 shrink-0 px-sm"
          showLabel
          hideIcon
        />
      </footer>
    </main>
  );
};

const container = document.getElementById("root");
if (container) {
  createRoot(container).render(
    <I18nProvider>
      <AskResultWindow />
    </I18nProvider>,
  );
}
