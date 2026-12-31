import React, { useEffect, useState } from "react";
import { Select } from "./Select";
import { useI18n } from "../i18n/useI18n";
import type { Profile } from "~/features/providers/store/apiStore";

type ProfileSelectorProps = {
  className?: string;
  size?: "sm" | "md" | "lg";
  onChange?: (profileId: string) => void;
};

/**
 * A dropdown component for selecting and switching between profiles
 */
const ProfileSelector: React.FC<ProfileSelectorProps> = ({
  className = "",
  size = "md",
  onChange,
}) => {
  const { t } = useI18n();
  const [profiles, setProfiles] = useState<Profile[]>([]);
  const [currentProfileId, setCurrentProfileId] = useState<string>("");
  const [isLoading, setIsLoading] = useState(true);

  // Size-based styles
  const sizeStyles = {
    sm: "text-caption py-xxs px-xs",
    md: "text-body-sm py-xxs px-sm",
    lg: "text-body py-xs px-md",
  };

  const fetchProfiles = async () => {
    try {
      setIsLoading(true);
      const result = await window.electronAPI.getProfiles();

      if (result.profiles) {
        setProfiles(result.profiles);
        setCurrentProfileId(result.currentProfileId || "");
      }
    } catch (err) {
      console.error("Failed to fetch profiles:", err);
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

  const handleChange = async (e: React.ChangeEvent<HTMLSelectElement>) => {
    const newProfileId = e.target.value;
    try {
      const result = await window.electronAPI.applyProfile({
        profileId: newProfileId,
      });

      if (result.success) {
        setCurrentProfileId(newProfileId);
        onChange?.(newProfileId);
      } else {
        console.error("Failed to apply profile:", result.error);
      }
    } catch (err) {
      console.error("Error applying profile:", err);
    }
  };

  if (profiles.length <= 1) {
    return null; // Don't show selector if there's only one profile
  }

  return (
    <div className={`${className} flex items-center gap-xs`}>
      <label
        htmlFor="profile-selector"
        className="flex items-center gap-xs text-foreground"
      >
        <span className="hidden sm:inline">{t("profiles.selector.label")}</span>
        {isLoading && (
          <span className="size-3.5 animate-spin rounded-full border-t-2 border-r-2 border-primary"></span>
        )}
      </label>
      <Select
        id="profile-selector"
        value={currentProfileId}
        onChange={handleChange}
        disabled={isLoading}
        className={sizeStyles[size]}
        aria-label={t("profiles.selector.ariaLabel")}
      >
        {profiles.map((profile) => (
          <option key={profile.id} value={profile.id}>
            {profile.name}
          </option>
        ))}
      </Select>
    </div>
  );
};

export default ProfileSelector;
