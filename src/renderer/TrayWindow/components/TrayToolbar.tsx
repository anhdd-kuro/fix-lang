import React, { useState } from "react";
import { Download, LayoutDashboard, Power, RotateCw } from "lucide-react";
import { Button } from "../../components/Button";
import { SettingsButton } from "../../components/SettingsIcon";
import { Spinner } from "../../components/Spinner";
import { useI18n } from "../../i18n/useI18n";

type TrayIconButtonProps = {
  onClick: () => void;
  title: string;
  disabled?: boolean;
  showLabel?: boolean;
  children: React.ReactNode;
};

const TrayIconButton: React.FC<TrayIconButtonProps> = ({
  onClick,
  title,
  disabled = false,
  showLabel = false,
  children,
}) => (
  <Button
    type="button"
    variant="ghost"
    onClick={onClick}
    disabled={disabled}
    title={title}
    aria-label={title}
    size={showLabel ? "default" : "icon"}
    className={
      showLabel
        ? "mr-auto min-w-0 px-xs"
        : "shrink-0 text-muted-foreground hover:text-foreground"
    }
  >
    {children}
  </Button>
);

const openDashboard = (): void => {
  window.electronAPI.hideTray();
  window.electronAPI.showMainWindowTab("overview");
};

const openAboutAndInstallUpdate = (): void => {
  window.electronAPI.hideTray();
  window.electronAPI.showMainWindowTab("about");
  void window.electronAPI.installUpdate();
};

export const TrayToolbar: React.FC = () => {
  const { t, tm } = useI18n();
  const [checkingForUpdates, setCheckingForUpdates] = useState(false);

  const handleQuit = async (): Promise<void> => {
    const { response } = await window.electronAPI.showMessageBox({
      type: "question",
      buttons: [
        t("common.cancel"),
        t("tray.toolbar.quitConfirm.confirmButton"),
      ],
      defaultId: 0,
      cancelId: 0,
      message: t("tray.toolbar.quitConfirm.message"),
      detail: t("tray.toolbar.quitConfirm.detail"),
    });
    if (response === 1) {
      window.electronAPI.quitApp();
    }
  };

  const showUpdateMessage = async (
    message: string,
    type: "info" | "error" = "info",
  ) => {
    await window.electronAPI.showMessageBox({
      type,
      buttons: [t("common.close")],
      defaultId: 0,
      cancelId: 0,
      message,
    });
  };

  const openRelease = async () => {
    const result = await window.electronAPI
      .openUpdateRelease()
      .catch(() => null);
    if (!result?.success) {
      await showUpdateMessage(
        result ? tm(result.error) : t("settings.updates.openReleaseFailed"),
        "error",
      );
    }
  };

  const handleCheckForUpdates = async (): Promise<void> => {
    if (checkingForUpdates) return;

    setCheckingForUpdates(true);
    try {
      const state = await window.electronAPI.checkForUpdates();

      switch (state.phase) {
        case "up-to-date":
          if (state.message) {
            const { response } = await window.electronAPI.showMessageBox({
              type: "info",
              buttons: [
                t("tray.toolbar.updateCheck.viewRelease"),
                t("common.close"),
              ],
              defaultId: 1,
              cancelId: 1,
              message: tm(state.message),
            });
            if (response === 0) await openRelease();
          } else {
            await showUpdateMessage(
              t("tray.toolbar.updateCheck.upToDate", {
                version: state.currentVersion,
              }),
            );
          }
          break;

        case "available": {
          const availableVersion =
            state.availableVersion ?? t("common.unknown");
          const buttons = state.canInstall
            ? [
                t("settings.updates.installNow"),
                t("tray.toolbar.updateCheck.viewRelease"),
                t("common.close"),
              ]
            : [t("tray.toolbar.updateCheck.viewRelease"), t("common.close")];
          const { response } = await window.electronAPI.showMessageBox({
            type: "info",
            buttons,
            defaultId: 0,
            cancelId: buttons.length - 1,
            detail: state.canInstall
              ? t("settings.updates.canInstallDescription")
              : undefined,
            message: t("tray.toolbar.updateCheck.available", {
              availableVersion,
              currentVersion: state.currentVersion,
            }),
          });
          if (state.canInstall && response === 0) {
            openAboutAndInstallUpdate();
          } else if (
            (state.canInstall && response === 1) ||
            (!state.canInstall && response === 0)
          ) {
            await openRelease();
          }
          break;
        }

        case "error":
          await showUpdateMessage(
            state.message
              ? tm(state.message)
              : t("settings.updates.checkErrorMessage"),
            "error",
          );
          break;
        case "unsupported":
          await showUpdateMessage(t("tray.toolbar.updateCheck.unsupported"));
          break;
        case "checking":
          await showUpdateMessage(t("tray.toolbar.checkingForUpdates"));
          break;
        case "installing":
        case "downloading":
        case "restart-required":
          await showUpdateMessage(
            state.message
              ? tm(state.message)
              : t("tray.toolbar.updateCheck.inProgress"),
          );
          break;
        case "idle":
          break;
      }
    } catch {
      await showUpdateMessage(t("settings.updates.checkErrorMessage"), "error");
    } finally {
      setCheckingForUpdates(false);
    }
  };

  return (
    <header className="flex shrink-0 items-center gap-xxs border-b border-border p-xs">
      <TrayIconButton
        showLabel
        onClick={openDashboard}
        title={t("tray.toolbar.openDashboard")}
      >
        <LayoutDashboard className="size-4 shrink-0" aria-hidden="true" />
        <span className="truncate">{t("dashboard.tab.overview")}</span>
      </TrayIconButton>
      <TrayIconButton
        onClick={() => {
          void handleCheckForUpdates();
        }}
        title={
          checkingForUpdates
            ? t("tray.toolbar.checkingForUpdates")
            : t("tray.toolbar.checkForUpdates")
        }
        disabled={checkingForUpdates}
      >
        {checkingForUpdates ? (
          <Spinner className="size-4 text-foreground" />
        ) : (
          <Download className="size-4" aria-hidden="true" />
        )}
      </TrayIconButton>
      <SettingsButton
        onClick={() => window.electronAPI.showMainWindowSettings()}
        className="size-control shrink-0 p-0 text-muted-foreground hover:text-foreground"
        iconClassName="size-4"
        title={t("tray.toolbar.openSettings")}
      />
      <TrayIconButton
        onClick={() => window.electronAPI.restartApp()}
        title={t("tray.toolbar.restartApp")}
      >
        <RotateCw className="size-4" aria-hidden="true" />
      </TrayIconButton>
      <TrayIconButton
        onClick={() => {
          void handleQuit();
        }}
        title={t("tray.toolbar.quitApp")}
      >
        <Power className="size-4" aria-hidden="true" />
      </TrayIconButton>
    </header>
  );
};
