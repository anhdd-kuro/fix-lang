import { Check, Plus, Upload } from "lucide-react";
import { SettingsSection } from "./SettingsSection";
import React, { useEffect, useState } from "react";
import {
  messageLabel,
  type Label,
  type MessageKey,
} from "~/features/i18n/shared/message";
import { Button } from "./Button";
import { Spinner } from "./Spinner";
import { Dialog } from "./Dialog";
import { HotkeyInput } from "./HotkeyInput";
import { Input, Textarea } from "./Input";
import { useI18n } from "../i18n/useI18n";
import type { Profile } from "~/features/providers/store/apiStore";

type ProfileManagerProps = {
  className?: string;
};

const profileError = (error: Label | undefined, fallback: MessageKey): Label =>
  error?.kind === "message" ? error : messageLabel(fallback);

const ProfileManager: React.FC<ProfileManagerProps> = ({ className = "" }) => {
  const { t, tl, formatDateTime } = useI18n();
  const [profiles, setProfiles] = useState<Profile[]>([]);
  const [currentProfileId, setCurrentProfileId] = useState<string>("");
  const [isLoading, setIsLoading] = useState(true);
  const [newProfileName, setNewProfileName] = useState("");
  const [newProfileDescription, setNewProfileDescription] = useState("");
  const [isCreateDialogOpen, setIsCreateDialogOpen] = useState(false);
  const [isExportDialogOpen, setIsExportDialogOpen] = useState(false);
  const [isImportDialogOpen, setIsImportDialogOpen] = useState(false);
  const [importProfileJson, setImportProfileJson] = useState("");
  const [isDragOver, setIsDragOver] = useState(false);
  const [exportProfileJson, setExportProfileJson] = useState("");
  const [exportProfileName, setExportProfileName] = useState("");
  // Error state is a locale-free `Label` (a translation key + params, or
  // verbatim text) rather than an already-resolved string: `fetchProfiles`
  // is called from an effect with an empty dep array, and if it called `t()`
  // directly, the effect would need `t` in its deps (`t`'s identity changes
  // per locale) — an honest dep array would then re-fetch on every locale
  // switch just to keep the closure fresh. Deferring resolution to render
  // time via `tl()` keeps `fetchProfiles` free of any reactive closure.
  const [error, setError] = useState<Label | null>(null);

  const fetchProfiles = async () => {
    try {
      setIsLoading(true);
      setError(null);

      const result = await window.electronAPI.getProfiles();

      if (result.error) {
        setError(
          profileError(result.error, "profiles.manager.error.fetchFailed"),
        );
        return;
      }

      setProfiles(result.profiles || []);
      setCurrentProfileId(result.currentProfileId || "");
    } catch {
      setError(messageLabel("profiles.manager.error.fetchFailed"));
    } finally {
      setIsLoading(false);
    }
  };

  // Fetch profiles on component mount
  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect
    void fetchProfiles();

    // Set up listener for profile updates
    const cleanup = window.electronAPI.onProfileUpdated?.(() => {
      void fetchProfiles();
    });

    return () => {
      cleanup?.();
    };
  }, []);

  const handleCreateProfile = async () => {
    if (!newProfileName.trim()) {
      setError(messageLabel("profiles.manager.error.nameRequired"));
      return;
    }

    try {
      setIsLoading(true);
      setError(null);

      const result = await window.electronAPI.createProfile({
        name: newProfileName.trim(),
        description: newProfileDescription.trim() || undefined,
      });

      if (!result.success) {
        setError(
          profileError(result.error, "profiles.manager.error.createFailed"),
        );
        return;
      }

      await fetchProfiles();
      setIsCreateDialogOpen(false);
      setNewProfileName("");
      setNewProfileDescription("");
    } catch {
      setError(messageLabel("profiles.manager.error.createFailed"));
    } finally {
      setIsLoading(false);
    }
  };

  const handleApplyProfile = async (profileId: string) => {
    try {
      setIsLoading(true);
      setError(null);

      const result = await window.electronAPI.applyProfile({ profileId });

      if (!result.success) {
        setError(
          profileError(result.error, "profiles.manager.error.applyFailed"),
        );
        return;
      }

      setCurrentProfileId(profileId);
    } catch {
      setError(messageLabel("profiles.manager.error.applyFailed"));
    } finally {
      setIsLoading(false);
    }
  };

  const handleDeleteProfile = async ({ id: profileId, name }: Profile) => {
    if (profiles.length <= 1) {
      setError(messageLabel("profiles.manager.error.cannotDeleteLast"));
      return;
    }

    const next = profiles.find((profile) => profile.id !== profileId);
    const confirmation =
      currentProfileId === profileId && next
        ? t("profiles.manager.confirmDeleteActive", { name, next: next.name })
        : t("profiles.manager.confirmDelete", { name });
    if (window.confirm(confirmation)) {
      try {
        setIsLoading(true);
        setError(null);

        const result = await window.electronAPI.deleteProfile({ profileId });

        if (!result.success) {
          setError(
            profileError(result.error, "profiles.manager.error.deleteFailed"),
          );
          return;
        }

        await fetchProfiles();
      } catch {
        setError(messageLabel("profiles.manager.error.deleteFailed"));
      } finally {
        setIsLoading(false);
      }
    }
  };

  const handleExportProfile = async (profileId: string) => {
    try {
      setIsLoading(true);
      setError(null);

      const result = await window.electronAPI.exportProfile({ profileId });

      if (!result.success) {
        setError(
          profileError(result.error, "profiles.manager.error.exportFailed"),
        );
        return;
      }

      const profile = profiles.find((p) => p.id === profileId);

      if (profile) {
        setExportProfileJson(result.profileJson || "");
        setExportProfileName(profile.name);
        setIsExportDialogOpen(true);
      }
    } catch {
      setError(messageLabel("profiles.manager.error.exportFailed"));
    } finally {
      setIsLoading(false);
    }
  };

  const importProfileFromJson = async (profileJson: string): Promise<void> => {
    try {
      setIsLoading(true);
      setError(null);

      const trimmed = profileJson.trim();
      if (!trimmed) {
        setError(messageLabel("profiles.manager.error.noData"));
        return;
      }

      try {
        JSON.parse(trimmed);
      } catch {
        setError(messageLabel("profiles.manager.error.invalidJson"));
        return;
      }

      const result = await window.electronAPI.importProfile({
        profileJson: trimmed,
      });

      if (!result.success) {
        setError(
          profileError(result.error, "profiles.manager.error.importFailed"),
        );
        return;
      }

      await fetchProfiles();
      setIsImportDialogOpen(false);
      setImportProfileJson("");
    } catch {
      setError(messageLabel("profiles.manager.error.importFailed"));
    } finally {
      setIsLoading(false);
    }
  };

  const handleImportProfile = async (): Promise<void> => {
    await importProfileFromJson(importProfileJson);
  };

  const handleProfileDrop = async (
    event: React.DragEvent<HTMLDivElement>,
  ): Promise<void> => {
    event.preventDefault();
    setIsDragOver(false);
    const file = event.dataTransfer.files[0];
    if (!file) {
      return;
    }
    if (
      !file.name.toLowerCase().endsWith(".json") &&
      file.type !== "application/json"
    ) {
      setError(messageLabel("profiles.manager.error.invalidJson"));
      return;
    }
    try {
      const profileJson = await file.text();
      setImportProfileJson(profileJson);
      await importProfileFromJson(profileJson);
    } catch {
      setError(messageLabel("profiles.manager.error.readFailed"));
    }
  };

  const handleCopyToClipboard = (text: string) => {
    navigator.clipboard
      .writeText(text)
      .then(() => {
        alert(t("profiles.manager.copiedAlert"));
      })
      .catch((err) => {
        console.error("Failed to copy to clipboard:", err);
        setError(messageLabel("profiles.manager.error.copyFailed"));
      });
  };

  const closeDialogs = () => {
    setError(null);
    setIsCreateDialogOpen(false);
    setIsExportDialogOpen(false);
    setIsImportDialogOpen(false);
  };

  const errorNotice = error && (
    <div
      role="alert"
      className="rounded-md bg-tint-destructive p-sm text-destructive-foreground"
    >
      {tl(error)}
    </div>
  );

  return (
    <div className={`flex flex-col gap-lg ${className}`}>
      <SettingsSection>
        <div className="flex flex-wrap justify-end gap-xs">
          <Button
            type="button"
            onClick={() => {
              setError(null);
              setIsCreateDialogOpen(true);
            }}
            disabled={isLoading}
          >
            <Plus className="size-4" aria-hidden="true" />
            {t("profiles.manager.newProfile")}
          </Button>
          <Button
            type="button"
            onClick={() => {
              setError(null);
              setIsImportDialogOpen(true);
            }}
            variant="secondary"
            disabled={isLoading}
          >
            <Upload className="size-4" aria-hidden="true" />
            {t("profiles.manager.import")}
          </Button>
        </div>

        {!isCreateDialogOpen &&
          !isExportDialogOpen &&
          !isImportDialogOpen &&
          errorNotice}

        {isLoading ? (
          <div className="flex h-24 items-center justify-center">
            <Spinner className="size-5 text-muted-foreground" />
          </div>
        ) : (
          <div
            className={`flex flex-col gap-xxs rounded-md transition-colors ${
              isDragOver ? "bg-muted ring-2 ring-ring" : ""
            }`}
            onDragOver={(event) => {
              event.preventDefault();
              setIsDragOver(true);
            }}
            onDragLeave={() => setIsDragOver(false)}
            onDrop={(event) => {
              void handleProfileDrop(event);
            }}
          >
            {isDragOver ? (
              <p className="py-xs text-center text-body-sm text-primary">
                {t("profiles.manager.dropHint")}
              </p>
            ) : null}
            {!error && profiles.length === 0 ? (
              <div className="py-xl text-center text-muted-foreground">
                {t("profiles.manager.empty")}
              </div>
            ) : (
              profiles.map((profile) => (
                <div
                  key={profile.id}
                  aria-current={
                    profile.id === currentProfileId ? "true" : undefined
                  }
                  className={`rounded-md p-sm ${
                    profile.id === currentProfileId ? "bg-accent" : ""
                  }`}
                >
                  <div className="flex flex-wrap items-center justify-between gap-sm">
                    <div className="min-w-0 flex-1 basis-48 wrap-anywhere">
                      <h3 className="flex items-center gap-xs heading-3">
                        {profile.id === currentProfileId && (
                          <Check
                            className="size-4 shrink-0"
                            aria-hidden="true"
                          />
                        )}
                        {profile.name}
                      </h3>
                      {profile.description && (
                        <p className="mt-xxs text-body-sm text-muted-foreground">
                          {profile.description}
                        </p>
                      )}
                      <div className="mt-xxs text-caption text-muted-foreground">
                        {t("profiles.manager.updatedLabel", {
                          date: formatDateTime(profile.updatedAt),
                        })}
                      </div>
                    </div>
                    <div className="flex flex-wrap gap-xs">
                      {profile.id !== currentProfileId && (
                        <Button
                          type="button"
                          variant="outline"
                          onClick={() => handleApplyProfile(profile.id)}
                          size="sm"
                        >
                          {t("profiles.manager.apply")}
                        </Button>
                      )}
                      <Button
                        type="button"
                        onClick={() => handleExportProfile(profile.id)}
                        variant="outline"
                        size="sm"
                      >
                        {t("profiles.manager.export")}
                      </Button>
                      {profiles.length > 1 && (
                        <Button
                          type="button"
                          onClick={() => handleDeleteProfile(profile)}
                          variant="destructive"
                          size="sm"
                        >
                          {t("common.delete")}
                        </Button>
                      )}
                    </div>
                  </div>
                </div>
              ))
            )}
          </div>
        )}
      </SettingsSection>
      {/* Create Profile Dialog */}
      <Dialog
        isOpen={isCreateDialogOpen}
        onClose={closeDialogs}
        title={t("profiles.manager.createDialogTitle")}
      >
        <div className="space-y-md">
          <div>
            <label
              htmlFor="profileName"
              className="mb-xxs block text-body-sm font-medium text-foreground"
            >
              {t("profiles.manager.nameLabel")}
            </label>
            <Input
              id="profileName"
              type="text"
              value={newProfileName}
              onChange={(e) => setNewProfileName(e.target.value)}
              placeholder={t("profiles.manager.namePlaceholder")}
              className="w-full"
              required
            />
          </div>

          <div>
            <label
              htmlFor="profileDescription"
              className="mb-xxs block text-body-sm font-medium text-foreground"
            >
              {t("profiles.manager.descriptionLabel")}
            </label>
            <Textarea
              id="profileDescription"
              value={newProfileDescription}
              onChange={(e) => setNewProfileDescription(e.target.value)}
              placeholder={t("profiles.manager.descriptionPlaceholder")}
              className="w-full"
              rows={3}
            />
          </div>

          {errorNotice}
          <div className="flex justify-end gap-xs pt-xs">
            <Button type="button" onClick={closeDialogs} variant="secondary">
              {t("common.cancel")}
            </Button>
            <Button
              type="button"
              onClick={handleCreateProfile}
              disabled={!newProfileName.trim()}
            >
              {t("profiles.manager.create")}
            </Button>
          </div>
        </div>
      </Dialog>

      {/* Export Profile Dialog */}
      <Dialog
        isOpen={isExportDialogOpen}
        onClose={closeDialogs}
        title={t("profiles.manager.exportDialogTitle", {
          name: exportProfileName,
        })}
      >
        <div className="space-y-md">
          <p className="text-body-sm text-muted-foreground">
            {t("profiles.manager.exportHint")}
          </p>
          <div>
            <label
              htmlFor="exportJson"
              className="mb-xxs block text-body-sm font-medium text-foreground"
            >
              {t("profiles.manager.jsonLabel")}
            </label>
            <Textarea
              id="exportJson"
              value={exportProfileJson}
              readOnly
              className="w-full"
              rows={10}
            />
          </div>

          {errorNotice}
          <div className="flex justify-end gap-xs pt-xs">
            <Button type="button" onClick={closeDialogs} variant="secondary">
              {t("common.close")}
            </Button>
            <Button
              type="button"
              onClick={() => handleCopyToClipboard(exportProfileJson)}
            >
              {t("profiles.manager.copyToClipboard")}
            </Button>
          </div>
        </div>
      </Dialog>

      {/* Import Profile Dialog */}
      <Dialog
        isOpen={isImportDialogOpen}
        onClose={closeDialogs}
        title={t("profiles.manager.importDialogTitle")}
      >
        <div className="space-y-md">
          <p className="text-body-sm text-muted-foreground">
            {t("profiles.manager.importHint")}
          </p>
          <div>
            <label
              htmlFor="importJson"
              className="mb-xxs block text-body-sm font-medium text-foreground"
            >
              {t("profiles.manager.pasteJsonLabel")}
            </label>
            <Textarea
              id="importJson"
              value={importProfileJson}
              onChange={(e) => setImportProfileJson(e.target.value)}
              placeholder={t("profiles.manager.pasteJsonPlaceholder")}
              className="w-full"
              rows={10}
            />
          </div>

          {errorNotice}
          <div className="flex justify-end gap-xs pt-xs">
            <Button type="button" onClick={closeDialogs} variant="secondary">
              {t("common.cancel")}
            </Button>
            <Button
              type="button"
              onClick={handleImportProfile}
              disabled={!importProfileJson.trim()}
            >
              <Upload className="size-4" aria-hidden="true" />
              {t("profiles.manager.import")}
            </Button>
          </div>
        </div>
      </Dialog>

      {/* Profile Switch Shortcut — co-located per issue #45 */}
      <SettingsSection title={t("profiles.manager.shortcutHeading")}>
        <HotkeyInput
          hotkeyKey="profileSwitch"
          label={t("profiles.manager.shortcutLabel")}
        />
      </SettingsSection>
    </div>
  );
};

export default ProfileManager;
