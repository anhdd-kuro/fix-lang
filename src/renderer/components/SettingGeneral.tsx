import { SettingsSection } from "./SettingsSection";
import React, { useCallback, useEffect, useMemo, useState } from "react";
import {
  messageLabel,
  type Label,
  type Message,
} from "~/features/i18n/shared/message";
import { BEDROCK_DEFAULT_REGION } from "~/features/providers/shared/bedrockEndpoint";
import { LMSTUDIO_DEFAULT_ENDPOINT } from "~/features/providers/shared/lmstudioEndpoint";
import { OLLAMA_DEFAULT_ENDPOINT } from "~/features/providers/shared/ollamaEndpoint";
import { isMalformedOpenAIProjectId } from "~/features/providers/shared/openaiProject";
import { PROVIDER_ORDER } from "~/features/providers/shared/providers";
import { Button } from "./Button";
import { Input } from "./Input";
import { LanguageTabs } from "./LanguageTabs";
import { ModelSelect } from "./ModelSelect";
import { PROVIDER_LABEL_KEYS } from "./modelSelectOptions";
import { OutputModeTabs } from "./OutputModeTabs";
import {
  ADMIN_KEY_MESSAGE_KEYS,
  buildProviderCards,
  describeDisconnectImpact,
  OPENAI_PROJECT_SETTINGS_URL,
  type ProviderCardState,
  type ProviderConnectionState,
  type TypedProviderKeys,
} from "./providerCards";
import { ProviderTabs } from "./ProviderTabs";
import { ReasoningEffortSlider } from "./ReasoningEffortSlider";
import {
  plainStatus,
  wrappedError,
  resolveStatus as resolveStatusDescriptor,
  type StatusDescriptor,
} from "./statusDescriptor";
import { useI18n } from "../i18n/useI18n";
import type { ReasoningEffort } from "~/features/correction/shared/reasoningEffort";
import type { ProviderId } from "~/features/providers/store/apiStore";

type ProviderStatus = {
  status?: StatusDescriptor;
  /**
   * A success-path advisory (Ollama reachable, nothing pulled), rendered
   * verbatim. Never route it through `wrappedError`, which would announce a
   * successful connect as "Error: …".
   */
  note?: Label;
  isError: boolean;
};

export const SettingGeneral: React.FC = () => {
  const { t, tm, tl } = useI18n();

  // Descriptors, never resolved strings — see `StatusDescriptor` above for why.
  const [resetStatus, setResetStatus] = useState<StatusDescriptor | null>(null);
  const [resetIsError, setResetIsError] = useState<boolean>(false);
  const [activeProvider, setActiveProvider] = useState<ProviderId>(
    PROVIDER_ORDER[0],
  );
  const [defaultReasoningEffort, setDefaultReasoningEffort] =
    useState<ReasoningEffort>("none");
  const [savingReasoning, setSavingReasoning] = useState(false);

  const [providerStates, setProviderStates] = useState<
    Partial<Record<ProviderId, ProviderConnectionState>>
  >({});
  // Write-only, and per provider so one card's key can never be submitted for another.
  const [typedKeys, setTypedKeys] = useState<TypedProviderKeys>({});
  const [typedEndpoints, setTypedEndpoints] = useState<
    Partial<Record<ProviderId, { host: string; port: string }>>
  >({
    ollama: {
      host: OLLAMA_DEFAULT_ENDPOINT.host,
      port: String(OLLAMA_DEFAULT_ENDPOINT.port),
    },
    lmstudio: {
      host: LMSTUDIO_DEFAULT_ENDPOINT.host,
      port: String(LMSTUDIO_DEFAULT_ENDPOINT.port),
    },
    bedrock: {
      host: BEDROCK_DEFAULT_REGION,
      port: "0",
    },
  });
  // Non-secret, so unlike a key it is read back and shown. `undefined` means the
  // stored value has not been read yet, and is NOT the same as "".
  //
  // Load-bearing: main treats a submitted `""` as a deliberate clear. Connecting
  // while the read was still in flight would therefore WIPE a stored project id,
  // and after a profile switch a retained value would be written into the profile
  // just switched to. Both are silent. The connect omits the field entirely until
  // this resolves, and a profile change resets it to `undefined` synchronously.
  const [typedOpenAIProjectId, setTypedOpenAIProjectId] = useState<
    string | undefined
  >(undefined);
  // Per provider, not one slot: concurrent connects would otherwise clear each
  // other's flag and re-enable a button whose request is still running.
  const [busyProviders, setBusyProviders] = useState<
    Partial<Record<ProviderId, boolean>>
  >({});
  const [providerStatus, setProviderStatus] = useState<
    Partial<Record<ProviderId, ProviderStatus>>
  >({});

  const [confirmDisconnect, setConfirmDisconnect] = useState<ProviderId | null>(
    null,
  );
  const [disconnectReport, setDisconnectReport] = useState<{
    provider: ProviderId;
    lines: Message[];
  } | null>(null);

  // Deliberately not memoized — invoked only during render, so it always
  // sees the current `t`/`tm`/`tl` for the active locale.
  const resolveStatus = (status: StatusDescriptor | null): string =>
    resolveStatusDescriptor(status, t, tm, tl);

  const providerName = (provider: ProviderId): string =>
    t(PROVIDER_LABEL_KEYS[provider]);

  const refreshProviderStates = useCallback(async () => {
    try {
      const states = await window.electronAPI?.getProviderStates?.();
      if (states) setProviderStates(states);

      const profileResult = await window.electronAPI?.getCurrentProfile?.();
      setTypedOpenAIProjectId(
        profileResult?.currentProfile?.settings?.openaiProjectId ?? "",
      );
      const endpoints =
        profileResult?.currentProfile?.settings?.providerEndpoints;
      setTypedEndpoints((current) => {
        const next = { ...current };
        const lmstudio = endpoints?.lmstudio;
        if (lmstudio?.host && lmstudio?.port) {
          next.lmstudio = {
            host: lmstudio.host,
            port: String(lmstudio.port),
          };
        }
        const ollama = endpoints?.ollama;
        if (ollama?.host && ollama?.port) {
          next.ollama = {
            host: ollama.host,
            port: String(ollama.port),
          };
        }
        const bedrock = endpoints?.bedrock;
        if (bedrock?.host) {
          next.bedrock = {
            host: bedrock.host,
            port: "0",
          };
        }
        return next;
      });
    } catch (error) {
      console.error("SettingGeneral: Error reading provider states:", error);
    }
  }, []);

  // Reload on profile change so the cards never describe another profile's
  // connections.
  useEffect(() => {
    // Reading main's state is the external-system sync the rule carves out.
    // oxlint-disable-next-line react/set-state-in-effect
    void refreshProviderStates();
    const reloadReasoningEffort = (): void => {
      window.electronAPI
        ?.getDefaultReasoningEffort?.()
        .then((effort) => {
          if (effort) setDefaultReasoningEffort(effort);
        })
        .catch((cause: unknown) => {
          console.error(
            "SettingGeneral: Error reloading default reasoning on profile switch:",
            cause,
          );
        });
    };
    const offProfile = window.electronAPI?.onProfileUpdated?.(() => {
      setTypedKeys({});
      // Before the async re-read below: holding the previous profile's id across
      // the gap would let a Connect write it into the profile just switched to.
      setTypedOpenAIProjectId(undefined);
      setProviderStatus({});
      setConfirmDisconnect(null);
      setDisconnectReport(null);
      void refreshProviderStates();
      reloadReasoningEffort();
    });
    const offActiveProfile = window.electronAPI?.onActiveProfileChanged?.(
      () => {
        setTypedOpenAIProjectId(undefined);
        void refreshProviderStates();
        reloadReasoningEffort();
      },
    );
    // Another window's connect/disconnect broadcasts `settings-updated`;
    // without this the cards keep showing stale connection state. The tray's
    // global reasoning select also broadcasts on save — reload the slider so
    // an open Settings window does not keep a stale effort.
    const offSettings = window.electronAPI?.onSettingsUpdated?.(() => {
      void refreshProviderStates();
      reloadReasoningEffort();
    });
    return () => {
      offProfile?.();
      offActiveProfile?.();
      offSettings?.();
    };
  }, [refreshProviderStates]);

  useEffect(() => {
    window.electronAPI
      ?.getDefaultReasoningEffort?.()
      .then((effort) => {
        if (effort) setDefaultReasoningEffort(effort);
      })
      .catch((cause: unknown) => {
        console.error(
          "SettingGeneral: Error loading default reasoning:",
          cause,
        );
      });
  }, []);

  const handleDefaultReasoningChange = async (effort: ReasoningEffort) => {
    if (!window.electronAPI?.setDefaultReasoningEffort) return;
    const previous = defaultReasoningEffort;
    setDefaultReasoningEffort(effort);
    setSavingReasoning(true);
    try {
      const result = await window.electronAPI.setDefaultReasoningEffort(effort);
      if (!result.success) setDefaultReasoningEffort(previous);
    } catch (error) {
      console.error("SettingGeneral: Error saving default reasoning:", error);
      setDefaultReasoningEffort(previous);
    } finally {
      setSavingReasoning(false);
    }
  };

  const cards = useMemo<ProviderCardState[]>(
    () => buildProviderCards(providerStates, typedKeys),
    [providerStates, typedKeys],
  );

  const setTypedKey = (
    provider: ProviderId,
    field: "apiKey" | "secretKey" | "provisioningKey",
    value: string,
  ): void => {
    setTypedKeys((current) => ({
      ...current,
      [provider]: { ...current[provider], [field]: value },
    }));
  };

  const reportProvider = (
    provider: ProviderId,
    status: StatusDescriptor,
    isError: boolean,
  ): void => {
    setProviderStatus((current) => ({
      ...current,
      [provider]: { status, isError },
    }));
  };

  const handleConnect = async (provider: ProviderId) => {
    if (!window.electronAPI?.connectProvider) {
      reportProvider(
        provider,
        wrappedError(messageLabel("models.providerSetup.error.invalidSetup")),
        true,
      );
      return;
    }
    setBusyProviders((current) => ({ ...current, [provider]: true }));
    setDisconnectReport(null);
    setProviderStatus((current) => ({ ...current, [provider]: undefined }));
    try {
      const typed = typedKeys[provider];
      const endpoint = typedEndpoints[provider];
      const portRaw = endpoint?.port?.trim();
      const port =
        portRaw && Number.isInteger(Number(portRaw))
          ? Number(portRaw)
          : undefined;
      const connectInput: Parameters<
        typeof window.electronAPI.connectProvider
      >[0] = {
        provider,
        apiKey: typed?.apiKey || undefined,
        secretKey: typed?.secretKey || undefined,
        provisioningKey: typed?.provisioningKey || undefined,
      };
      // Sent even when empty — clearing the field must clear the stored id —
      // but only once the stored value has been read; see the state comment.
      if (provider === "openai" && typedOpenAIProjectId !== undefined) {
        connectInput.projectId = typedOpenAIProjectId;
      }
      if (provider === "lmstudio" || provider === "ollama") {
        connectInput.host = endpoint?.host?.trim() || undefined;
        if (port !== undefined) connectInput.port = port;
      } else if (provider === "bedrock") {
        connectInput.region = endpoint?.host?.trim() || undefined;
      }
      const result = await window.electronAPI.connectProvider(connectInput);
      if (result.success) {
        // Never keep a credential around after main has stored it.
        setTypedKeys((current) => ({ ...current, [provider]: {} }));
        if (result.note) {
          setProviderStatus((current) => ({
            ...current,
            [provider]: { note: result.note, isError: false },
          }));
        } else {
          reportProvider(
            provider,
            plainStatus("settings.general.providers.card.connected"),
            false,
          );
        }
        await refreshProviderStates();
      } else {
        reportProvider(
          provider,
          wrappedError(
            result.error ??
              messageLabel("models.providerSetup.error.invalidSetup"),
          ),
          true,
        );
      }
    } catch (error) {
      console.error("SettingGeneral: Error connecting provider:", error);
      reportProvider(
        provider,
        wrappedError(messageLabel("models.providerSetup.error.invalidSetup")),
        true,
      );
    } finally {
      setBusyProviders((current) => ({ ...current, [provider]: false }));
    }
  };

  const handleDisconnect = async (provider: ProviderId) => {
    setConfirmDisconnect(null);
    if (!window.electronAPI?.disconnectProvider) {
      reportProvider(
        provider,
        wrappedError(messageLabel("models.providerSetup.error.invalidSetup")),
        true,
      );
      return;
    }
    setBusyProviders((current) => ({ ...current, [provider]: true }));
    setProviderStatus((current) => ({ ...current, [provider]: undefined }));
    try {
      const result = await window.electronAPI.disconnectProvider(provider);
      if (result.success) {
        setDisconnectReport({
          provider,
          lines: describeDisconnectImpact(
            provider,
            result.cleared ?? {
              selectedModel: false,
              presetIds: [],
              features: [],
            },
            // Read BEFORE the refresh below, which zeroes these.
            {
              apiKeySet: Boolean(
                providerStates[provider]?.apiKeySet ||
                providerStates[provider]?.accessKeySet ||
                providerStates[provider]?.secretKeySet,
              ),
              provisioningKeySet:
                providerStates[provider]?.provisioningKeySet ?? false,
            },
          ),
        });
        setTypedKeys((current) => ({ ...current, [provider]: {} }));
        await refreshProviderStates();
      } else {
        reportProvider(
          provider,
          wrappedError(
            result.error ??
              messageLabel("models.providerSetup.error.invalidSetup"),
          ),
          true,
        );
      }
    } catch (error) {
      console.error("SettingGeneral: Error disconnecting provider:", error);
      reportProvider(
        provider,
        wrappedError(messageLabel("models.providerSetup.error.invalidSetup")),
        true,
      );
    } finally {
      setBusyProviders((current) => ({ ...current, [provider]: false }));
    }
  };

  // Reset the current profile's settings to defaults (keeps the API key).
  const handleResetDefaults = async () => {
    const confirmed = window.confirm(t("settings.general.reset.confirm"));
    if (!confirmed) {
      return;
    }

    if (!window.electronAPI?.resetProfileSettings) {
      setResetIsError(true);
      setResetStatus(
        wrappedError(messageLabel("settings.general.reset.unavailable")),
      );
      return;
    }

    setResetIsError(false);
    setResetStatus(plainStatus("settings.general.reset.inProgress"));
    try {
      const result = await window.electronAPI.resetProfileSettings();
      if (result.success) {
        setResetIsError(false);
        setResetStatus(plainStatus("settings.general.reset.success"));
        setTypedKeys({});
        setProviderStatus({});
        setDisconnectReport(null);
        await refreshProviderStates();
        setTimeout(() => setResetStatus(null), 2500);
      } else {
        setResetIsError(true);
        setResetStatus(
          wrappedError(
            result.error ?? messageLabel("settings.general.reset.failed"),
          ),
        );
      }
    } catch (error) {
      console.error("SettingGeneral: Error resetting settings:", error);
      setResetIsError(true);
      setResetStatus(plainStatus("settings.general.reset.error"));
    }
  };

  const renderProviderCard = (card: ProviderCardState): React.ReactElement => {
    const { provider } = card;
    const name = providerName(provider);
    const typed = typedKeys[provider] ?? {};
    const busy = busyProviders[provider] === true;
    const status = providerStatus[provider];
    const adminKeyMessages = ADMIN_KEY_MESSAGE_KEYS.get(provider);

    return (
      <div
        key={provider}
        data-slot="provider-card"
        className="rounded-md bg-muted p-md"
      >
        <div className="flex items-center justify-between gap-xs">
          <span className="text-body-sm font-medium text-foreground">
            {name}
          </span>
          <span
            className={`text-caption ${card.connected ? "text-success-ink" : "text-muted-foreground"}`}
            role="status"
          >
            {card.connected
              ? t("settings.general.providers.card.connected")
              : t("settings.general.providers.card.notConnected")}
          </span>
        </div>

        {card.connected && (
          <p className="mt-xxs text-caption text-muted-foreground">
            {t("settings.general.providers.card.modelCount", {
              count: card.modelCount,
            })}
          </p>
        )}

        {(provider === "lmstudio" || provider === "ollama") &&
          (() => {
            const defaults =
              provider === "ollama"
                ? OLLAMA_DEFAULT_ENDPOINT
                : LMSTUDIO_DEFAULT_ENDPOINT;
            const hostKey =
              provider === "ollama"
                ? "settings.general.providers.ollama.host"
                : "settings.general.providers.lmstudio.host";
            const portKey =
              provider === "ollama"
                ? "settings.general.providers.ollama.port"
                : "settings.general.providers.lmstudio.port";
            const endpoint = typedEndpoints[provider];
            return (
              <div className="mt-xs grid grid-cols-2 gap-xs">
                <div>
                  <label
                    htmlFor={`${provider}-host`}
                    className="mb-xxs block text-caption font-medium text-foreground"
                  >
                    {t(hostKey)}
                  </label>
                  <Input
                    id={`${provider}-host`}
                    type="text"
                    autoComplete="off"
                    className="w-full"
                    value={endpoint?.host ?? defaults.host}
                    onChange={(event) =>
                      setTypedEndpoints((current) => ({
                        ...current,
                        [provider]: {
                          host: event.target.value,
                          port:
                            current[provider]?.port ?? String(defaults.port),
                        },
                      }))
                    }
                    aria-label={t(hostKey)}
                  />
                </div>
                <div>
                  <label
                    htmlFor={`${provider}-port`}
                    className="mb-xxs block text-caption font-medium text-foreground"
                  >
                    {t(portKey)}
                  </label>
                  <Input
                    id={`${provider}-port`}
                    type="text"
                    inputMode="numeric"
                    autoComplete="off"
                    className="w-full"
                    value={endpoint?.port ?? String(defaults.port)}
                    onChange={(event) =>
                      setTypedEndpoints((current) => ({
                        ...current,
                        [provider]: {
                          host: current[provider]?.host ?? defaults.host,
                          port: event.target.value,
                        },
                      }))
                    }
                    aria-label={t(portKey)}
                  />
                </div>
              </div>
            );
          })()}

        {provider === "bedrock" && (
          <div className="mt-xs">
            <label
              htmlFor="bedrock-region"
              className="mb-xxs block text-caption font-medium text-foreground"
            >
              {t("settings.general.providers.bedrock.region")}
            </label>
            <Input
              id="bedrock-region"
              type="text"
              autoComplete="off"
              className="w-full"
              value={typedEndpoints.bedrock?.host ?? BEDROCK_DEFAULT_REGION}
              onChange={(event) =>
                setTypedEndpoints((current) => ({
                  ...current,
                  bedrock: {
                    host: event.target.value,
                    port: "0",
                  },
                }))
              }
              aria-label={t("settings.general.providers.bedrock.region")}
            />
          </div>
        )}

        {card.supportsApiKey ? (
          <div className="mt-xs">
            <label
              htmlFor={`api-key-${provider}`}
              className="mb-xxs block text-caption font-medium text-foreground"
            >
              {provider === "bedrock"
                ? t("settings.general.providers.bedrock.accessKeyId")
                : card.requiresApiKey
                  ? t("settings.general.apiKey.label", { provider: name })
                  : t("settings.general.providers.lmstudio.apiKeyOptional")}
            </label>
            <p
              className={`mb-xxs text-caption ${(provider === "bedrock" ? card.apiKeySet || (providerStates[provider]?.accessKeySet ?? false) : card.apiKeySet) ? "text-success-ink" : "text-muted-foreground"}`}
              role="status"
            >
              {(
                provider === "bedrock"
                  ? (providerStates[provider]?.accessKeySet ?? false)
                  : card.apiKeySet
              )
                ? t("settings.general.secret.set")
                : t("settings.general.secret.unset")}
            </p>
            <Input
              id={`api-key-${provider}`}
              type="password"
              autoComplete="off"
              className="w-full"
              value={typed.apiKey ?? ""}
              onChange={(event) =>
                setTypedKey(provider, "apiKey", event.target.value)
              }
              placeholder={
                card.apiKeySet || providerStates[provider]?.accessKeySet
                  ? t("settings.general.secret.placeholderReplace")
                  : provider === "bedrock"
                    ? t(
                        "settings.general.providers.bedrock.accessKeyPlaceholder",
                      )
                    : t("settings.general.apiKey.placeholderNew", {
                        provider: name,
                      })
              }
              aria-label={
                provider === "bedrock"
                  ? t("settings.general.providers.bedrock.accessKeyId")
                  : card.requiresApiKey
                    ? t("settings.general.apiKey.label", { provider: name })
                    : t("settings.general.providers.lmstudio.apiKeyOptional")
              }
            />
          </div>
        ) : provider === "ollama" ? null : (
          <p className="mt-xs text-caption text-muted-foreground">
            {t("settings.general.providers.lmstudio.hint")}
          </p>
        )}

        {provider === "bedrock" && (
          <div className="mt-xs">
            <label
              htmlFor="bedrock-secret-key"
              className="mb-xxs block text-caption font-medium text-foreground"
            >
              {t("settings.general.providers.bedrock.secretAccessKey")}
            </label>
            <p
              className={`mb-xxs text-caption ${providerStates[provider]?.secretKeySet ? "text-success-ink" : "text-muted-foreground"}`}
              role="status"
            >
              {providerStates[provider]?.secretKeySet
                ? t("settings.general.secret.set")
                : t("settings.general.secret.unset")}
            </p>
            <Input
              id="bedrock-secret-key"
              type="password"
              autoComplete="off"
              className="w-full"
              value={typed.secretKey ?? ""}
              onChange={(event) =>
                setTypedKey(provider, "secretKey", event.target.value)
              }
              placeholder={t(
                "settings.general.providers.bedrock.secretAccessKeyPlaceholder",
              )}
              aria-label={t(
                "settings.general.providers.bedrock.secretAccessKey",
              )}
            />
          </div>
        )}

        {(provider === "lmstudio" || provider === "ollama") && (
          <p className="mt-xs text-caption text-muted-foreground">
            {t(
              provider === "ollama"
                ? "settings.general.providers.ollama.hint"
                : "settings.general.providers.lmstudio.hint",
            )}
          </p>
        )}

        {card.supportsProvisioningKey && adminKeyMessages && (
          <div className="mt-xs">
            <label
              htmlFor={`provisioning-key-${provider}`}
              className="mb-xxs block text-caption font-medium text-foreground"
            >
              {t(adminKeyMessages.label)}
            </label>
            <p
              className={`mb-xxs text-caption ${card.provisioningKeySet ? "text-success-ink" : "text-muted-foreground"}`}
              role="status"
            >
              {card.provisioningKeySet
                ? t("settings.general.secret.adminConnected")
                : t("settings.general.secret.unset")}
            </p>
            <Input
              id={`provisioning-key-${provider}`}
              type="password"
              autoComplete="off"
              className="w-full"
              value={typed.provisioningKey ?? ""}
              onChange={(event) =>
                setTypedKey(provider, "provisioningKey", event.target.value)
              }
              placeholder={
                card.provisioningKeySet
                  ? t("settings.general.secret.placeholderReplace")
                  : t(adminKeyMessages.placeholderNew)
              }
              aria-label={t(adminKeyMessages.label)}
            />
            {/*
              Opened in the real browser, never in-app: these consoles carry the
              user's provider session, and the key is minted on their side.
              Main validates the scheme before shell.openExternal.
            */}
            <a
              href={adminKeyMessages.helpUrl}
              onClick={(event) => {
                event.preventDefault();
                void window.electronAPI.openExternalLink(
                  adminKeyMessages.helpUrl,
                );
              }}
              className="mt-xxs inline-block text-caption text-muted-foreground underline underline-offset-2 transition-colors hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring focus-visible:outline-none"
            >
              {t(adminKeyMessages.help)}
            </a>
          </div>
        )}

        {/* OpenAI only, and directly under the admin key it depends on: the key
            is organization-scoped, so nothing in it names a project. */}
        {provider === "openai" && (
          <div className="mt-xs">
            <label
              htmlFor="openai-project-id"
              className="mb-xxs block text-caption font-medium text-foreground"
            >
              {t("settings.general.providers.openai.projectId.label")}
            </label>
            <Input
              id="openai-project-id"
              type="text"
              autoComplete="off"
              spellCheck={false}
              className="w-full"
              value={typedOpenAIProjectId ?? ""}
              disabled={typedOpenAIProjectId === undefined}
              onChange={(event) => setTypedOpenAIProjectId(event.target.value)}
              placeholder={t(
                "settings.general.providers.openai.projectId.placeholder",
              )}
              aria-label={t(
                "settings.general.providers.openai.projectId.label",
              )}
              aria-invalid={isMalformedOpenAIProjectId(
                typedOpenAIProjectId ?? "",
              )}
            />
            {/* Shown while typing, not only after a rejected Connect: the id is
                pasted, and a wrong paste is silent until spend reads as $0. */}
            {isMalformedOpenAIProjectId(typedOpenAIProjectId ?? "") ? (
              <p
                className="mt-xxs text-caption text-destructive-foreground"
                role="status"
              >
                {t("settings.general.providers.openai.projectId.invalid")}
              </p>
            ) : (
              <p className="mt-xxs text-caption text-muted-foreground">
                {t("settings.general.providers.openai.projectId.hint")}
              </p>
            )}
            <a
              href={OPENAI_PROJECT_SETTINGS_URL}
              onClick={(event) => {
                event.preventDefault();
                void window.electronAPI.openExternalLink(
                  OPENAI_PROJECT_SETTINGS_URL,
                );
              }}
              className="mt-xxs inline-block text-caption text-muted-foreground underline underline-offset-2 transition-colors hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring focus-visible:outline-none"
            >
              {t("settings.general.providers.openai.projectId.help")}
            </a>
          </div>
        )}

        <div className="mt-md flex flex-wrap justify-end gap-xs">
          <Button
            type="button"
            onClick={() => void handleConnect(provider)}
            disabled={busy || !card.canConnect}
          >
            {busy
              ? t("settings.general.providers.card.testing")
              : t("settings.general.providers.card.connect")}
          </Button>
          {/* Hidden while its confirmation is open, so Disconnect is never
              one of two identically-named controls. */}
          {card.connected && confirmDisconnect !== provider && (
            <Button
              type="button"
              onClick={() => setConfirmDisconnect(provider)}
              disabled={busy}
              variant="destructive"
            >
              {t("settings.general.providers.card.disconnect")}
            </Button>
          )}
        </div>

        {confirmDisconnect === provider && (
          <div
            role="alertdialog"
            aria-labelledby={`disconnect-title-${provider}`}
            className="mt-xs rounded-md bg-tint-destructive p-xs"
          >
            <p
              id={`disconnect-title-${provider}`}
              className="text-caption font-semibold text-destructive-foreground"
            >
              {t("settings.general.providers.disconnect.warning.title", {
                provider: name,
              })}
            </p>
            <p className="mt-xxs text-caption text-foreground">
              {t("settings.general.providers.disconnect.warning.impact")}
            </p>
            {provider === "openai" && (
              <p className="mt-xxs text-caption text-foreground">
                {t("settings.general.providers.disconnect.warning.project")}
              </p>
            )}
            {/* Gated on a key actually being on disk, not on the provider
                merely supporting one. */}
            {(card.apiKeySet ||
              card.provisioningKeySet ||
              providerStates[provider]?.accessKeySet ||
              providerStates[provider]?.secretKeySet) && (
              <p className="mt-xxs text-caption text-foreground">
                {t("settings.general.providers.disconnect.warning.savedKeys")}
              </p>
            )}
            <div className="mt-xs flex gap-xs">
              <Button
                type="button"
                onClick={() => void handleDisconnect(provider)}
                variant="destructive"
              >
                {t("settings.general.providers.card.disconnect")}
              </Button>
              <Button
                type="button"
                onClick={() => setConfirmDisconnect(null)}
                variant="outline"
              >
                {t("common.cancel")}
              </Button>
            </div>
          </div>
        )}

        {disconnectReport?.provider === provider && (
          <div className="mt-xs rounded-md bg-background p-sm" role="status">
            <p className="text-caption font-semibold text-foreground">
              {t("settings.general.providers.disconnect.warning.done", {
                provider: name,
              })}
            </p>
            {disconnectReport.lines.map((line) => (
              <p
                key={line.key}
                className="mt-xxs text-caption text-muted-foreground"
              >
                {tm(line)}
              </p>
            ))}
          </div>
        )}

        {status && (
          <p
            className={`mt-xs text-caption ${status.isError ? "text-destructive-foreground" : "text-success-ink"}`}
            role={status.isError ? "alert" : "status"}
          >
            {status.note
              ? tl(status.note)
              : resolveStatus(status.status ?? null)}
          </p>
        )}
      </div>
    );
  };

  return (
    <div className="flex flex-col gap-lg">
      {/* Interface language — global, applies to every window instantly. */}
      <SettingsSection title={t("settings.general.language.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.general.language.description")}
        </p>
        <div>
          <LanguageTabs size="md" className="w-full" />
        </div>
      </SettingsSection>

      <SettingsSection title={t("settings.general.correctionOutput.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.general.correctionOutput.description")}
        </p>
        <div>
          <OutputModeTabs size="md" className="w-full" showSaveStatus />
        </div>
      </SettingsSection>

      <SettingsSection title={t("settings.general.reasoning.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.general.reasoning.description")}
        </p>
        <div>
          <ReasoningEffortSlider
            value={defaultReasoningEffort}
            onChange={(effort) => void handleDefaultReasoningChange(effort)}
            disabled={savingReasoning}
          />
        </div>
      </SettingsSection>

      <SettingsSection>
        <ModelSelect
          saveOnChange
          showAdditionalInfo
          labelKey="settings.general.defaultModel.label"
          descriptionKey="settings.general.defaultModel.description"
        />
      </SettingsSection>

      <SettingsSection title={t("settings.general.providers.title")}>
        <p className="text-body-sm text-muted-foreground">
          {t("settings.general.providers.description")}
        </p>
        <div className="flex flex-col gap-sm">
          <ProviderTabs
            value={activeProvider}
            onChange={setActiveProvider}
            className="w-full"
          />
          {(() => {
            const card = cards.find(
              ({ provider }) => provider === activeProvider,
            );
            return card ? renderProviderCard(card) : null;
          })()}
        </div>
      </SettingsSection>

      {/* Reset to defaults */}
      <div className="flex flex-col items-start gap-xs">
        <Button
          type="button"
          onClick={() => void handleResetDefaults()}
          variant="destructive"
        >
          {t("settings.general.reset.button")}
        </Button>
        {resetStatus && (
          <p
            className={`mt-xxs text-caption ${resetIsError ? "text-destructive-foreground" : "text-success-ink"}`}
            role="status"
          >
            {resolveStatus(resetStatus)}
          </p>
        )}
        <p className="text-body-sm text-muted-foreground">
          {t("settings.general.reset.description")}
        </p>
      </div>
    </div>
  );
};
