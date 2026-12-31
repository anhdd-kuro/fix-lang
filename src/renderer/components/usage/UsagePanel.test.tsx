import { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { afterEach, expect, it, vi } from "vitest";
import { I18nProvider } from "../../i18n/I18nProvider";
import { createTranslator } from "~/features/i18n/shared/translate";
import { UsagePanel } from "./UsagePanel";

const t = createTranslator("en");
let root: Root;

afterEach(async () => {
  await act(async () => root.unmount());
  vi.unstubAllGlobals();
});

const mount = async () => {
  let resolvePending!: (value: Record<string, never>) => void;
  let rejectPending!: (error: Error) => void;
  const promise = new Promise<Record<string, never>>((resolve, reject) => {
    resolvePending = resolve;
    rejectPending = reject;
  });
  const pending = { promise, resolve: resolvePending, reject: rejectPending };
  const onOpenSettings = vi.fn();
  vi.stubGlobal("electronAPI", {
    getProviderStates: () => pending.promise,
    getLocale: async () => ({ locale: "en" }),
    onLocaleChanged: () => vi.fn(),
    onSettingsUpdated: () => vi.fn(),
  });
  const container = document.createElement("div");
  root = createRoot(container);
  await act(async () => {
    root.render(
      <I18nProvider>
        <UsagePanel onOpenSettings={onOpenSettings} />
      </I18nProvider>,
    );
  });
  return { container, pending, onOpenSettings };
};

it("shows provider setup only after a successful empty response", async () => {
  const { container, pending, onOpenSettings } = await mount();
  expect(container.querySelector('[role="status"]')?.textContent).toBe(
    t("usage.loading"),
  );
  expect(container.querySelector('[role="tabpanel"] button')).toBeNull();
  await act(async () => pending.resolve({}));
  expect(container.textContent).toContain(t("usage.emptyState.description"));
  container
    .querySelector<HTMLButtonElement>('[role="tabpanel"] button')
    ?.click();
  expect(onOpenSettings).toHaveBeenCalledOnce();
});

it("reports a failed provider lookup without exposing the exception or hiding Autocomplete", async () => {
  const { container, pending } = await mount();
  await act(async () => pending.reject(new Error("private endpoint")));
  expect(container.querySelector('[role="alert"]')?.textContent).toBe(
    t("usage.providers.loadFailed"),
  );
  expect(container.textContent).not.toContain("private endpoint");
  expect(container.textContent).not.toContain(
    t("usage.emptyState.description"),
  );
  expect(container.textContent).toContain(t("usage.subTab.autocomplete"));
});

it.each([0, 1, 2, 12345])(
  "localizes the enabled key count and total together for %i keys",
  (count) => {
    const total = 12345;
    expect(t("models.openrouter.enabledKeys.of", { count, total })).toBe(
      `${count.toLocaleString("en-US")} of 12,345`,
    );
    expect(
      createTranslator("ja")("models.openrouter.enabledKeys.of", {
        count,
        total,
      }),
    ).toBe(`全 12,345 件中 ${count.toLocaleString("ja-JP")} 件`);
  },
);
