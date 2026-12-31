import { useEffect, useState } from "react";
import ReactMarkdown, { type Components } from "react-markdown";
import remarkGfm from "remark-gfm";
import { z } from "zod";
import { msg, type Message } from "~/features/i18n/shared/message";
import { Button } from "./Button";
import CopyButton from "./CopyButton";
import { Spinner } from "./Spinner";
import { useI18n } from "../i18n/useI18n";
import type {
  UpdateActionResult,
  UpdateState,
} from "~/features/update/shared/update";

/** Author GitHub profile — opened from the About tab header icon. */
const GITHUB_PROFILE_URL = "https://github.com/anhdd-kuro";

/**
 * Compact Octocat mark used as the About-tab profile link.
 */
const GitHubProfileIcon = ({ className }: { className?: string }) => (
  <svg
    viewBox="0 0 16 16"
    fill="currentColor"
    aria-hidden="true"
    className={className}
  >
    <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27s1.36.09 2 .27c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0016 8c0-4.42-3.58-8-8-8z" />
  </svg>
);

/**
 * A shell command shown as a copyable code block. The command text is the
 * single source of truth for both the display and the clipboard value, so the
 * user always copies exactly what they see.
 */
const CommandBlock = ({ command }: { command: string }) => {
  const { t } = useI18n();
  return (
    <div className="relative mt-xs rounded-md bg-muted">
      <pre className="overflow-x-auto px-xs py-1.5 pr-6 font-mono text-body-sm break-all whitespace-pre-wrap text-foreground">
        {command}
      </pre>
      <CopyButton
        value={command}
        label={t("settings.updates.copyCommand", { command })}
        size="sm"
        className="absolute top-1 right-1"
      />
    </div>
  );
};

/**
 * Compact markdown component overrides so GitHub release notes fit the
 * About panel and match its muted styling. No raw HTML is enabled —
 * react-markdown escapes it by default, which keeps untrusted release-note
 * content XSS-safe.
 */
const releaseNotesComponents: Components = {
  h1: ({ children }) => <h1 className="mt-xs heading-4">{children}</h1>,
  h2: ({ children }) => <h2 className="mt-xs heading-4">{children}</h2>,
  h3: ({ children }) => <h3 className="mt-xs heading-4">{children}</h3>,
  p: ({ children }) => (
    <p className="mt-xxs text-body-sm text-muted-foreground">{children}</p>
  ),
  ul: ({ children }) => (
    <ul className="mt-xxs list-disc space-y-0.5 pl-4 text-body-sm text-muted-foreground">
      {children}
    </ul>
  ),
  ol: ({ children }) => (
    <ol className="mt-xxs list-decimal space-y-0.5 pl-4 text-body-sm text-muted-foreground">
      {children}
    </ol>
  ),
  li: ({ children }) => (
    <li className="text-body-sm text-muted-foreground">{children}</li>
  ),
  code: ({ children }) => (
    <code className="rounded-sm bg-muted px-xxs py-0.5 font-mono text-body-sm">
      {children}
    </code>
  ),
  strong: ({ children }) => (
    <strong className="font-semibold text-foreground">{children}</strong>
  ),
  em: ({ children }) => <em className="italic">{children}</em>,
  a: ({ href, children }) => (
    <a
      href={href}
      onClick={(e) => {
        e.preventDefault();
        if (href && /^https?:\/\//i.test(href)) {
          void window.electronAPI.openExternalLink(href);
        }
      }}
      className="text-primary underline hover:no-underline"
    >
      {children}
    </a>
  ),
  // Release notes are untrusted GitHub content; never auto-load remote
  // images (would leak the user's IP / act as a tracking pixel).
  img: () => null,
};

/**
 * GitHub release notes. Shown both for an offered update and for a release
 * Homebrew has not synced yet — in either case the user is deciding whether
 * they want that version.
 */
const ReleaseNotes = ({ notes }: { notes: string }) => (
  <div className="mt-xxs text-body-sm text-muted-foreground">
    <ReactMarkdown
      remarkPlugins={[remarkGfm]}
      components={releaseNotesComponents}
    >
      {notes}
    </ReactMarkdown>
  </div>
);

const initialState: UpdateState = {
  phase: "unsupported",
  currentVersion: "",
};

const updateApi = () => window.electronAPI;

/** A resolved action that main reported as failed (`{ success: false }`). */
const FailedActionResultSchema = z.object({ success: z.literal(false) });

const BYTES_PER_MEBIBYTE = 1024 * 1024;

const displayVersion = (version: string | undefined): string =>
  version?.startsWith("v") ? version : `v${version ?? ""}`;

/**
 * App-update controls for Settings → General. The main process validates
 * GitHub metadata; this component only renders safe state and opens releases.
 */
export const SettingUpdates = () => {
  const { t, tm, formatNumber } = useI18n();
  const formatMebibytes = (bytes: number): string =>
    `${formatNumber(bytes / BYTES_PER_MEBIBYTE, { minimumFractionDigits: 1, maximumFractionDigits: 1 })} MiB`;
  const [state, setState] = useState<UpdateState>(initialState);
  const [actionPending, setActionPending] = useState(false);
  // Locale-free descriptor for the ONE error message the mount effect below
  // can produce (`getUpdateState()` rejecting before any live event arrives).
  // Kept as separate state from `state.message` (also a `Message` descriptor
  // on the shared `UpdateState` type from `~/features/update/shared/update`, but one only
  // ever set by `run()` below or a live broadcast) so a mount-time IPC
  // failure is never confused with a service-reported error state. Cleared
  // whenever fresher state arrives (a live broadcast, the initial snapshot,
  // or a later `run()` failure) so it can never shadow newer information.
  const [mountLoadError, setMountLoadError] = useState<Message | null>(null);

  useEffect(() => {
    const api = updateApi();
    let mounted = true;
    let receivedLiveState = false;

    // Subscribe before requesting the snapshot so a newer event cannot be
    // overwritten if the initial IPC response arrives later.
    const unsubscribe = api.onUpdateStateChanged((nextState) => {
      receivedLiveState = true;
      if (mounted) {
        setActionPending(false);
        setMountLoadError(null);
        setState(nextState);
      }
    });

    void api
      .getUpdateState()
      .then((nextState) => {
        if (mounted && !receivedLiveState) {
          setMountLoadError(null);
          setState(nextState);
        }
      })
      .catch(() => {
        if (mounted && !receivedLiveState) {
          setMountLoadError(msg("settings.updates.loadFailed"));
          setState((current) => ({ ...current, phase: "error" }));
        }
      });

    return () => {
      mounted = false;
      unsubscribe();
    };
  }, []);

  const run = async (
    request: () => Promise<UpdateState | UpdateActionResult>,
    failureMessage: Message,
  ) => {
    if (actionPending) return;

    // Shared by both failure paths below (a rejected request and a
    // resolved-but-`success: false` result) so a translation key never has to
    // be smuggled through as an `Error` message just to reach one handler.
    const reportFailure = () => {
      setMountLoadError(null);
      setState((current) => ({
        ...current,
        phase: "error",
        message: failureMessage,
      }));
    };

    setActionPending(true);
    try {
      const result = await request();
      if (FailedActionResultSchema.safeParse(result).success) {
        reportFailure();
        return;
      }
    } catch {
      reportFailure();
    } finally {
      setActionPending(false);
    }
  };

  const isBusy =
    actionPending ||
    state.phase === "checking" ||
    state.phase === "downloading" ||
    state.phase === "installing";
  const latestVersion = displayVersion(state.availableVersion);
  const downloadedBytes = state.downloadedBytes ?? 0;
  // Absent when the release metadata carried no usable asset size; the bar
  // then runs indeterminate rather than inventing a denominator.
  const downloadTotal =
    state.totalBytes !== undefined && state.totalBytes > 0
      ? state.totalBytes
      : null;
  const downloadPercent =
    downloadTotal === null
      ? null
      : Math.min(100, Math.round((downloadedBytes / downloadTotal) * 100));

  return (
    <section aria-labelledby="app-updates-heading">
      <div className="flex items-start justify-between gap-sm">
        <div className="min-w-0">
          <h2 id="app-updates-heading" className="heading-3">
            {t("settings.updates.title")}
          </h2>
          {state.currentVersion && (
            <p className="mt-xxs text-body-sm text-muted-foreground">
              {t("settings.updates.versionLabel", {
                version: state.currentVersion,
              })}
            </p>
          )}
        </div>
        <a
          href={GITHUB_PROFILE_URL}
          onClick={(event) => {
            event.preventDefault();
            void window.electronAPI.openExternalLink(GITHUB_PROFILE_URL);
          }}
          className="shrink-0 rounded-md p-xxs text-muted-foreground transition-colors hover:bg-hover hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring focus-visible:outline-none"
          aria-label={t("settings.updates.githubLinkLabel")}
          title={t("settings.updates.githubLinkLabel")}
        >
          <GitHubProfileIcon className="size-5" />
        </a>
      </div>

      {state.phase === "unsupported" && (
        <p
          className="mt-xxs text-body-sm text-muted-foreground"
          role="status"
          aria-live="polite"
        >
          {t("settings.updates.unsupported")}
        </p>
      )}

      {state.phase === "idle" && (
        <>
          <p className="mt-xxs text-body-sm text-muted-foreground">
            {t("settings.updates.idleDescription")}
          </p>
          <Button
            onClick={() =>
              void run(
                () => updateApi().checkForUpdates(),
                msg("settings.updates.checkFailed"),
              )
            }
            disabled={isBusy}
            className="mt-xs"
          >
            {isBusy && <Spinner className="inline size-4 align-[-2px]" />}
            {t("settings.updates.checkButton")}
          </Button>
        </>
      )}

      {state.phase === "checking" && (
        <>
          <p
            className="mt-xxs text-body-sm text-muted-foreground"
            role="status"
            aria-live="polite"
          >
            {t("settings.updates.checking")}
          </p>
          <Button disabled className="mt-xs">
            <Spinner className="inline size-4 align-[-2px]" />
            {t("settings.updates.checkButton")}
          </Button>
        </>
      )}

      {state.phase === "up-to-date" && (
        <>
          <p
            className="mt-xxs text-body-sm text-success-ink"
            role="status"
            aria-live="polite"
          >
            {t("settings.updates.upToDate")}
          </p>
          {/* A release exists that Homebrew cannot install yet. Reported here
              rather than as an offer, because the button would have nothing
              to do. */}
          {state.message && (
            <p className="mt-xxs text-body-sm text-muted-foreground">
              {tm(state.message)}
            </p>
          )}
          {state.message && state.releaseNotes && (
            <ReleaseNotes notes={state.releaseNotes} />
          )}
          <div className="mt-xs flex flex-wrap gap-xs">
            <Button
              onClick={() =>
                void run(
                  () => updateApi().checkForUpdates(),
                  msg("settings.updates.checkFailed"),
                )
              }
              disabled={isBusy}
            >
              {isBusy && <Spinner className="inline size-4 align-[-2px]" />}
              {t("settings.updates.checkButton")}
            </Button>
            {/* Only alongside the tap-pending notice: main has pointed the
                release URL at that published tag, and the message itself tells
                the user the DMG is the way to get it now. Without a message
                there is nothing newer on GitHub to open. */}
            {state.message && (
              <Button
                variant="outline"
                onClick={() =>
                  void run(
                    () => updateApi().openUpdateRelease(),
                    msg("settings.updates.openReleaseFailed"),
                  )
                }
                disabled={isBusy}
              >
                {t("settings.updates.downloadButton")}
              </Button>
            )}
          </div>
        </>
      )}

      {state.phase === "available" && (
        <>
          <p
            className="mt-xxs text-body-sm text-success-ink"
            role="status"
            aria-live="polite"
          >
            {t("settings.updates.available", {
              version: latestVersion,
              currentVersion: state.currentVersion,
            })}
          </p>
          {state.releaseNotes && <ReleaseNotes notes={state.releaseNotes} />}
          {state.canInstall ? (
            <p className="mt-xxs text-body-sm text-muted-foreground">
              {t("settings.updates.canInstallDescription")}
            </p>
          ) : (
            <>
              <p className="mt-xxs text-body-sm text-muted-foreground">
                {t("settings.updates.installInstructions")}
              </p>
              <CommandBlock
                command={
                  'xattr -dr com.apple.quarantine "/Applications/FixLang.app"'
                }
              />
            </>
          )}
          <div className="mt-xs flex flex-wrap gap-xs">
            {state.canInstall && (
              <Button
                onClick={() =>
                  void run(
                    () => updateApi().installUpdate(),
                    msg("settings.updates.installFailed"),
                  )
                }
                disabled={isBusy}
              >
                {isBusy && <Spinner className="inline size-4 align-[-2px]" />}
                {t("settings.updates.installNow")}
              </Button>
            )}
            {state.canInstall ? (
              <Button
                variant="outline"
                onClick={() =>
                  void run(
                    () => updateApi().openUpdateRelease(),
                    msg("settings.updates.openReleaseFailed"),
                  )
                }
                disabled={isBusy}
                aria-label={t("settings.updates.downloadButton")}
              >
                {t("settings.updates.downloadButton")}
              </Button>
            ) : (
              <Button
                onClick={() =>
                  void run(
                    () => updateApi().openUpdateRelease(),
                    msg("settings.updates.openReleaseFailed"),
                  )
                }
                disabled={isBusy}
              >
                {t("settings.updates.downloadButton")}
              </Button>
            )}
            <Button
              variant="outline"
              onClick={() =>
                void run(
                  () => updateApi().openUpdateRelease(),
                  msg("settings.updates.openReleaseFailed"),
                )
              }
              disabled={isBusy}
            >
              {t("settings.updates.viewReleases")}
            </Button>
            {/* Still offered here: a newer release can land while this panel
                sits on an older "available" result, and re-checking is also
                the way out of a stale offer after a manual install. */}
            <Button
              variant="outline"
              onClick={() =>
                void run(
                  () => updateApi().checkForUpdates(),
                  msg("settings.updates.checkFailed"),
                )
              }
              disabled={isBusy}
            >
              {t("settings.updates.checkButton")}
            </Button>
          </div>
        </>
      )}

      {state.phase === "downloading" && (
        <div className="mt-xxs">
          <p
            className="text-body-sm text-muted-foreground"
            role="status"
            aria-live="polite"
          >
            <Spinner className="inline size-4 align-[-2px]" />
            {downloadTotal === null ? (
              t("settings.updates.downloadingUnknownSize", {
                version: latestVersion,
              })
            ) : (
              <>
                {t("settings.updates.downloadingDescriptionPrefix", {
                  version: latestVersion,
                })}
                <span className="text-primary">
                  {t("settings.updates.downloadingSize", {
                    downloaded: formatMebibytes(downloadedBytes),
                    total: formatMebibytes(downloadTotal),
                  })}
                </span>
                {t("settings.updates.downloadingDescriptionSuffix")}
              </>
            )}
          </p>
          {/* Indeterminate until the release asset size is known, so the bar
              never implies precision the byte counts do not have. */}
          <div
            role="progressbar"
            aria-label={t("settings.updates.downloadProgressLabel")}
            aria-valuemin={0}
            aria-valuemax={100}
            {...(downloadPercent === null
              ? {}
              : { "aria-valuenow": downloadPercent })}
            className="mt-xs h-1.5 w-full overflow-hidden rounded-sm bg-muted"
          >
            <div
              className="h-full rounded-sm bg-primary transition-[width] duration-300"
              style={{ width: `${downloadPercent ?? 100}%` }}
            />
          </div>
        </div>
      )}

      {state.phase === "installing" && (
        <p
          className="mt-xxs text-body-sm text-muted-foreground"
          role="status"
          aria-live="polite"
        >
          <Spinner className="inline size-4 align-[-2px]" />
          {/* Reopened mid-upgrade: main sends the "still working" text so the
              default "quits and reopens" copy cannot contradict what is
              actually happening. */}
          {state.message
            ? tm(state.message)
            : t("settings.updates.installingDescription", {
                version: latestVersion,
              })}
        </p>
      )}

      {state.phase === "restart-required" && (
        <>
          <p
            className="mt-xxs text-body-sm text-success-ink"
            role="status"
            aria-live="polite"
          >
            {state.message
              ? tm(state.message)
              : t("settings.updates.restartRequiredMessage", {
                  targetVersion:
                    state.availableVersion?.replace(/^v/, "") ?? "",
                })}
          </p>
          <div className="mt-xs flex flex-wrap gap-xs">
            <Button
              onClick={() =>
                void run(
                  () => updateApi().restartForUpdate(),
                  msg("settings.updates.restartErrorMessage"),
                )
              }
              disabled={actionPending}
            >
              {actionPending && (
                <Spinner className="inline size-4 align-[-2px]" />
              )}
              {t("settings.updates.restartButton")}
            </Button>
          </div>
        </>
      )}

      {state.phase === "error" && (
        <>
          <p
            className="mt-xxs text-body-sm text-destructive-foreground"
            role="alert"
          >
            {mountLoadError
              ? tm(mountLoadError)
              : state.message
                ? tm(state.message)
                : t("settings.updates.genericError")}
          </p>
          <div className="mt-xs flex flex-wrap gap-xs">
            <Button
              onClick={() =>
                void run(
                  () => updateApi().checkForUpdates(),
                  msg("settings.updates.checkFailed"),
                )
              }
              disabled={isBusy}
            >
              {t("settings.updates.tryAgain")}
            </Button>
            <Button
              variant="outline"
              onClick={() =>
                void run(
                  () => updateApi().openUpdateRelease(),
                  msg("settings.updates.openReleaseFailed"),
                )
              }
              disabled={isBusy}
              aria-label={t("settings.updates.viewReleases")}
            >
              {t("settings.updates.viewReleases")}
            </Button>
          </div>
        </>
      )}

      <div className="mt-md">
        <h3 className="heading-3">{t("settings.updates.howToTitle")}</h3>

        <h4 className="mt-xs heading-4">
          {t("settings.updates.homebrewTitle")}
        </h4>
        <p className="mt-xxs text-body-sm text-muted-foreground">
          {t("settings.updates.homebrewUpdateHint")}
        </p>
        <CommandBlock command="brew update && brew upgrade --cask fixlang" />

        {/* Two independent sentences bracket the literal Homebrew output
            (never translated — it's what the user's terminal actually shows)
            instead of interpolating it mid-sentence, so JA word order isn't
            forced to match the EN clause order. */}
        <p className="mt-xs text-body-sm text-muted-foreground">
          {t("settings.updates.tapMissingIntro")}
        </p>
        <code className="mt-xxs block rounded-sm bg-muted px-xs py-xxs font-mono text-body-sm text-foreground">
          No Cask with this name exists
        </code>
        <p className="mt-xs text-body-sm text-muted-foreground">
          {t("settings.updates.tapMissingAction")}
        </p>
        <CommandBlock command="brew tap anhdd-kuro/tap" />
        <CommandBlock command="brew install --cask anhdd-kuro/tap/fixlang" />
        <p className="mt-xs text-body-sm text-muted-foreground">
          {t("settings.updates.adoptExistingIntro")}
        </p>
        <code className="mt-xxs block rounded-sm bg-muted px-xs py-xxs font-mono text-body-sm text-foreground">
          --force
        </code>
        <CommandBlock command="brew install --cask --force anhdd-kuro/tap/fixlang" />
        <p className="mt-xs text-body-sm text-muted-foreground">
          {t("settings.updates.futureUpgrades")}
        </p>
        <CommandBlock command="brew upgrade --cask anhdd-kuro/tap/fixlang" />

        <h4 className="mt-sm heading-4">{t("settings.updates.manualTitle")}</h4>
        <p className="mt-xxs text-body-sm text-muted-foreground">
          {t("settings.updates.manualInstructionsIntro")}
        </p>
        <code className="mt-xxs block rounded-sm bg-muted px-xs py-xxs font-mono text-body-sm text-foreground">
          /Applications
        </code>
        <p className="mt-xs text-body-sm text-muted-foreground">
          {t("settings.updates.manualBlockedNotice")}
        </p>
        <CommandBlock
          command={'xattr -dr com.apple.quarantine "/Applications/FixLang.app"'}
        />

        <p className="mt-xs text-body-sm text-muted-foreground">
          {t("settings.updates.unsignedNotice")}
        </p>
      </div>
    </section>
  );
};
