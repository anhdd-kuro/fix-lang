import { useSyncExternalStore, useMemo } from "react";

export const categoryToken = (index: number): string =>
  `--categorical-${(index % 20) + 1}`;

const subscribe = (notify: () => void) => {
  const observer = new MutationObserver(notify);
  observer.observe(document.documentElement, {
    attributeFilter: ["data-theme"],
  });
  return () => observer.disconnect();
};

const currentTheme = () => document.documentElement.dataset.theme;

/** Also repaint after the initial asynchronous theme load. */
export const useChartPalette = () => {
  const theme = useSyncExternalStore(subscribe, currentTheme, () => undefined);
  return useMemo(() => {
    const style = theme
      ? getComputedStyle(document.documentElement)
      : undefined;
    return (name: string, fallback: string) =>
      style?.getPropertyValue(name).trim() || fallback;
  }, [theme]);
};
