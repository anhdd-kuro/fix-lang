import type { KeyboardEvent, ReactNode } from "react";

type TabListProps = {
  children: ReactNode;
  label: string;
  vertical?: boolean;
};

/** Focus activates the next tab, including when navigation wraps. */
export function TabList({ children, label, vertical = false }: TabListProps) {
  function moveFocus(event: KeyboardEvent<HTMLDivElement>) {
    const tabs = Array.from(
      event.currentTarget.querySelectorAll<HTMLButtonElement>(
        ':scope > [role="tab"]:enabled',
      ),
    );
    const current = tabs.findIndex((tab) => tab === event.target);
    if (current === -1) return;
    const previous = vertical ? "ArrowUp" : "ArrowLeft";
    const next = vertical ? "ArrowDown" : "ArrowRight";
    let target: number;
    switch (event.key) {
      case "Home":
        target = 0;
        break;
      case "End":
        target = tabs.length - 1;
        break;
      case previous:
        target = (current + tabs.length - 1) % tabs.length;
        break;
      case next:
        target = (current + 1) % tabs.length;
        break;
      default:
        return;
    }
    event.preventDefault();
    tabs[target].focus();
    tabs[target].click();
  }

  return (
    <div
      role="tablist"
      aria-label={label}
      aria-orientation={vertical ? "vertical" : "horizontal"}
      onKeyDown={moveFocus}
      className={vertical ? "stack-xxs min-h-0 overflow-y-auto" : "cluster-xxs"}
    >
      {children}
    </div>
  );
}
