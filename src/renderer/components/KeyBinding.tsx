import { Button } from "./Button";
import { useI18n } from "../i18n/useI18n";

export const KeyBinding = ({
  label,
  keysBinding,
  onChange,
}: {
  label: string;
  keysBinding: string[];
  onChange: (keysBinding: string[]) => void;
}) => {
  const { t } = useI18n();
  return (
    <div className="flex gap-2 text-body-sm text-muted-foreground">
      <span>{label}:</span>
      <ul className="inline-flex gap-1">
        {keysBinding.map((key, index) => (
          <li
            key={index}
            className="inline-block px-2 py-1.5 text-caption font-semibold text-foreground bg-muted border border-input rounded-lg"
          >
            {key}
          </li>
        ))}
      </ul>
      {/* TODO: Add functionality to change key bindings */}
      <Button
        type="button"
        className="ml-auto px-2 py-1.5 text-caption font-semibold rounded-lg"
        onClick={() => onChange([])}
      >
        {t("common.keyBinding.changeButton")}
      </Button>
    </div>
  );
};
