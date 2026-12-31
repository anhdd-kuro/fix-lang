/**
 * Shared by Ask and History. Callers own translated labels and can supply
 * a renderer for answers. Everything else stays plain text, including the
 * selection and the exact prompts sent to the provider.
 */
import type { ReactNode } from "react";

/**
 * One entry of the optional strip above the transcript. `term` is the
 * screen-reader-only `<dt>`; `description` is what is actually shown. Optional
 * as a whole: the Ask windows have no token counts to state.
 */
export type ChatTranscriptMetaItem = {
  term: string;
  description: string;
};

export type ChatTranscriptMessage = {
  /**
   * Drives the layout, not the wording: `system` folds, `user` is a right-hand
   * bubble, anything else is a left-hand one. Free-form because history carries
   * roles this component has no opinion about (`reasoning`, `tool`).
   */
  role: string;
  /** Already translated by the caller — see the file header. */
  label: string;
  content: string;
  /**
   * Renders the message body instead of the default `<pre>`. Returns the WHOLE
   * body node, its own styling included, so a markdown consumer is not left
   * fighting a `<pre>` wrapper it never wanted.
   */
  renderContent?: (content: string) => ReactNode;
  /**
   * Emitted as `data-chat-section` when present, so a consumer whose messages
   * have distinct jobs (Ask's selection / question / answer) can address them.
   * Absent renders no attribute at all, which is what keeps the history modal's
   * DOM unchanged.
   */
  sectionId?: string;
};

type ChatTranscriptProps = {
  messages: readonly ChatTranscriptMessage[];
  /** Names the `<ol>` for assistive tech; translated by the caller. */
  ariaLabel: string;
  meta?: readonly ChatTranscriptMetaItem[];
  /** Show system text immediately when a consumer needs the full prompt. */
  unfoldSystemMessages?: boolean;
};

const messageBody = (
  message: ChatTranscriptMessage,
  fallbackClassName: string,
): ReactNode =>
  message.renderContent ? (
    message.renderContent(message.content)
  ) : (
    <pre className={fallbackClassName}>{message.content}</pre>
  );

const SYSTEM_CARD_CLASS = "rounded-md bg-card px-sm py-xs";
const SYSTEM_LABEL_CLASS = "text-body-sm font-medium text-foreground";
const SYSTEM_BODY_CLASS =
  "mt-xs font-mono text-mono text-foreground whitespace-pre-wrap wrap-anywhere";

export const ChatTranscript = ({
  messages,
  ariaLabel,
  meta,
  unfoldSystemMessages = false,
}: ChatTranscriptProps) => (
  <div className="flex min-w-0 flex-col gap-xs">
    {meta && meta.length > 0 ? (
      <dl className="flex flex-wrap gap-x-md gap-y-xxs text-caption text-muted-foreground tabular-nums">
        {meta.map((item) => (
          <div key={item.term}>
            <dt className="sr-only">{item.term}</dt>
            <dd>{item.description}</dd>
          </div>
        ))}
      </dl>
    ) : null}
    <ol className="flex min-w-0 flex-col gap-xs" aria-label={ariaLabel}>
      {messages.map((message, index) => {
        const sectionAttribute = message.sectionId
          ? { "data-chat-section": message.sectionId }
          : {};

        if (message.role === "system") {
          return (
            <li key={`${message.role}-${index}`} {...sectionAttribute}>
              {unfoldSystemMessages ? (
                <div className={SYSTEM_CARD_CLASS}>
                  <h3 className={SYSTEM_LABEL_CLASS}>{message.label}</h3>
                  {messageBody(message, SYSTEM_BODY_CLASS)}
                </div>
              ) : (
                <details className={SYSTEM_CARD_CLASS}>
                  <summary
                    className={`cursor-pointer rounded-xs marker:text-muted-foreground focus-visible:outline-2 focus-visible:outline-ring ${SYSTEM_LABEL_CLASS}`}
                  >
                    {message.label} …
                  </summary>
                  {messageBody(message, SYSTEM_BODY_CLASS)}
                </details>
              )}
            </li>
          );
        }

        const isUser = message.role === "user";
        return (
          <li
            key={`${message.role}-${index}`}
            className={`flex ${isUser ? "justify-end" : "justify-start"}`}
            {...sectionAttribute}
          >
            <div
              className={
                isUser
                  ? "max-w-[80%] min-w-0 rounded-lg bg-muted p-sm"
                  : "w-full min-w-0 py-xs"
              }
            >
              <h3 className="mb-xxs text-caption font-medium text-muted-foreground">
                {message.label}
              </h3>
              {messageBody(
                message,
                "font-sans text-body whitespace-pre-wrap wrap-anywhere",
              )}
            </div>
          </li>
        );
      })}
    </ol>
  </div>
);
