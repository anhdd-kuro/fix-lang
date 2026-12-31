import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { colord, extend } from "colord";
import a11yPlugin from "colord/plugins/a11y";
import ts from "typescript";
import { describe, expect, it } from "vitest";
import { THEME_IDS } from "~/features/theme/store/themeIds.generated";

type ButtonElement = {
  opening: string;
  element: string;
  attributes: Readonly<Record<string, string | true>>;
};

type ConsumerContract = {
  id: string;
  file: string;
  elementIndex: number;
  resolvedType: "button";
  resolvedVariant: string;
  attributes: Readonly<Record<string, string | true>>;
};

const normalizeSource = (source: string): string =>
  source.replace(/\s+/g, " ").trim();

const normalizeSyntax = (source: string): string => {
  const scanner = ts.createScanner(
    ts.ScriptTarget.Latest,
    true,
    ts.LanguageVariant.JSX,
    source,
  );
  const tokens: string[] = [];
  let token = scanner.scan();

  while (token !== ts.SyntaxKind.EndOfFileToken) {
    tokens.push(scanner.getTokenText());
    token = scanner.scan();
  }

  return tokens.join(" ");
};

const attributesForElement = (
  element: ts.JsxOpeningLikeElement,
  sourceFile: ts.SourceFile,
): Readonly<Record<string, string | true>> =>
  Object.fromEntries(
    element.attributes.properties.map((property) => {
      if (ts.isJsxSpreadAttribute(property)) {
        return ["...", normalizeSyntax(property.getText(sourceFile))];
      }
      return [
        property.name.getText(sourceFile),
        property.initializer === undefined
          ? true
          : normalizeSyntax(property.initializer.getText(sourceFile)),
      ];
    }),
  );

const buttonElementsInSource = (
  source: string,
  fileName = "consumer.tsx",
): ButtonElement[] => {
  const sourceFile = ts.createSourceFile(
    fileName,
    source,
    ts.ScriptTarget.Latest,
    true,
    ts.ScriptKind.TSX,
  );
  const elements: ButtonElement[] = [];

  const visit = (node: ts.Node): void => {
    if (
      ts.isJsxElement(node) &&
      node.openingElement.tagName.getText(sourceFile) === "Button"
    ) {
      elements.push({
        opening: normalizeSource(node.openingElement.getText(sourceFile)),
        element: normalizeSource(node.getText(sourceFile)),
        attributes: attributesForElement(node.openingElement, sourceFile),
      });
    } else if (
      ts.isJsxSelfClosingElement(node) &&
      node.tagName.getText(sourceFile) === "Button"
    ) {
      const element = normalizeSource(node.getText(sourceFile));
      elements.push({
        opening: element,
        element,
        attributes: attributesForElement(node, sourceFile),
      });
    }
    ts.forEachChild(node, visit);
  };

  visit(sourceFile);
  return elements;
};

const consumers = [
  {
    id: "BTN-003",
    file: "src/renderer/components/HistoryPanel.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '{activeFilter === null ? "primary" : "ghost"}',
    attributes: {
      "aria-pressed": "{activeFilter === null}",
      size: '"xs"',
      variant: '{activeFilter === null ? "primary" : "ghost"}',
      onClick: "{() => setActiveFilter(null)}",
      className: '"max-w-full wrap-anywhere"',
    },
  },
  {
    id: "BTN-004",
    file: "src/renderer/components/HistoryPanel.tsx",
    elementIndex: 1,
    resolvedType: "button",
    resolvedVariant: '{activeFilter === name ? "primary" : "ghost"}',
    attributes: {
      key: "{name}",
      "aria-pressed": "{activeFilter === name}",
      size: '"xs"',
      variant: '{activeFilter === name ? "primary" : "ghost"}',
      onClick: "{() => setActiveFilter(toggleFilter(activeFilter, name))}",
      className: '"max-w-full wrap-anywhere"',
    },
  },
  {
    id: "BTN-006",
    file: "src/renderer/components/HotkeyInput.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"primary"',
    attributes: {
      type: '"button"',
      onClick: "{handleApply}",
      disabled: "{!pendingCombo || !!fieldError}",
    },
  },
  {
    id: "BTN-007",
    file: "src/renderer/components/KeyBinding.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"primary"',
    attributes: {
      type: '"button"',
      className: '"ml-auto px-2 py-1.5 text-caption font-semibold rounded-lg"',
      onClick: "{() => onChange([])}",
    },
  },
  {
    id: "BTN-008",
    file: "src/renderer/components/SegmentedControl.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '{isActive ? "primary" : "ghost"}',
    attributes: {
      key: "{option.value}",
      variant: '{isActive ? "primary" : "ghost"}',
      type: '"button"',
      lang: "{option.lang}",
      "aria-pressed": "{isActive}",
      size: '{size === "sm" ? "xs" : "default"}',
      disabled: "{option.disabled}",
      onClick: "{() => { if (isActive) return; onChange(option.value); }}",
      className:
        '{twJoin("whitespace-nowrap", equalWidth && "flex-1", isActive ? "hover:bg-primary active:bg-primary" : "text-muted-foreground hover:text-foreground",)}',
    },
  },
  {
    id: "BTN-009",
    file: "src/renderer/components/LogsPanel.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"destructive"',
    attributes: {
      variant: '"destructive"',
      "aria-describedby": '"logs-scope"',
      onClick: "{() => void handleClear()}",
    },
  },
  {
    id: "BTN-010",
    file: "src/renderer/components/LogsPanel.tsx",
    elementIndex: 1,
    resolvedType: "button",
    resolvedVariant: '"secondary"',
    attributes: {
      variant: '"secondary"',
      "aria-describedby": '"logs-scope"',
      onClick: "{() => void handleCopy()}",
    },
  },
  {
    id: "BTN-011",
    file: "src/renderer/components/LogsPanel.tsx",
    elementIndex: 2,
    resolvedType: "button",
    resolvedVariant: '"primary"',
    attributes: {
      variant: '"primary"',
      "aria-describedby": '"logs-scope"',
      onClick: "{() => void handleExport()}",
    },
  },
  {
    id: "BTN-021",
    file: "src/renderer/components/ModelSelect.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"ghost"',
    attributes: {
      variant: '"ghost"',
      "aria-label": '{t("models.select.refetch")}',
      title: '{t("models.select.refetch")}',
      size: '"icon"',
      className: '"shrink-0 text-muted-foreground"',
      onClick: "{() => fetchModels(true)}",
      disabled: "{modelsLoading}",
    },
  },
  {
    id: "BTN-022",
    file: "src/renderer/components/ModelSelect.tsx",
    elementIndex: 1,
    resolvedType: "button",
    resolvedVariant: '"ghost"',
    attributes: {
      variant: '"ghost"',
      "aria-label": '{t("models.select.resetToDefault")}',
      title: '{t("models.select.resetToDefault")}',
      className: '"shrink-0 px-xs"',
      onClick:
        '{async () => { if (window.electronAPI?.setFeatureModel) { try { await window.electronAPI.setFeatureModel(featureId, ""); setSavedFeatureModel(""); setSelectedModel(""); if (onChange) onChange(""); } catch (err) { console.error("Error resetting to default model:", err); } } }}',
      disabled: "{!savedFeatureModel}",
    },
  },
  {
    id: "BTN-023",
    file: "src/renderer/components/ModelsPanel.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"ghost"',
    attributes: {
      variant: '"ghost"',
      "aria-expanded": "{expanded}",
      onClick: "{() => setExpanded((v) => !v)}",
      className:
        '"mt-1 w-full rounded-md px-2 py-1.5 text-caption text-primary"',
    },
  },
  {
    id: "BTN-024",
    file: "src/renderer/components/MultiSelect/MultiSelect.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"outline"',
    attributes: {
      ref: "{triggerRef}",
      variant: '"outline"',
      "aria-label": "{ariaLabel}",
      "aria-expanded": "{isOpen}",
      "aria-haspopup": '"true"',
      "aria-controls": "{isOpen ? listId : undefined}",
      onClick: "{() => setIsOpen((open) => !open)}",
      className:
        '{cn(selectControlClassName, "flex w-full items-center justify-between gap-xs font-normal hover:bg-background aria-expanded:border-ring aria-expanded:bg-background",)}',
    },
  },
  {
    id: "BTN-025",
    file: "src/renderer/components/usage/OpenRouterUsagePanel.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"primary"',
    attributes: {
      onClick: "{onOpenSettings}",
    },
  },
  {
    id: "BTN-027",
    file: "src/renderer/components/usage/OpenRouterUsagePanel.tsx",
    elementIndex: 1,
    resolvedType: "button",
    resolvedVariant: '"secondary"',
    attributes: {
      variant: '"secondary"',
      onClick: "{debouncedRefresh}",
      disabled: "{loading}",
      className: '"ml-auto rounded-sm px-2 py-0.5 text-caption"',
    },
  },
  {
    id: "BTN-040",
    file: "src/renderer/components/SearchInput.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"ghost"',
    attributes: {
      type: '"button"',
      variant: '"ghost"',
      size: '"icon-xs"',
      onClick: '{() => { setInputValue(""); onSearch(""); }}',
      className:
        '"absolute right-xxs top-1/2 -translate-y-1/2 text-muted-foreground hover:text-foreground"',
      "aria-label": '{t("common.searchInput.clearAriaLabel")}',
    },
  },
  {
    id: "BTN-041",
    file: "src/renderer/components/SettingAppearance.tsx",
    elementIndex: 0,
    resolvedType: "button",
    resolvedVariant: '"ghost"',
    attributes: {
      key: "{preset.id}",
      size: '"custom"',
      type: '"button"',
      variant: '"ghost"',
      role: '"radio"',
      "aria-checked": "{isSelected}",
      disabled: "{isLoading}",
      onClick: "{() => { void handleSelect(preset.id); }}",
      style: "{{ maxWidth: THEME_CARD_MAX }}",
      className:
        '{twJoin("group mx-auto flex w-full min-w-0 flex-col overflow-hidden rounded-md text-left", isSelected ? "bg-accent ring-2 ring-ring" : "bg-muted hover:bg-accent",)}',
    },
  },
] as const satisfies readonly ConsumerContract[];

const contractsByFile = new Map<string, ConsumerContract[]>();
for (const consumer of consumers) {
  const contracts = contractsByFile.get(consumer.file) ?? [];
  contracts.push(consumer);
  contractsByFile.set(consumer.file, contracts);
}
const cardFiles = [...contractsByFile.keys()];

extend([a11yPlugin]);

describe("Card 05 Button consumer contracts", () => {
  it.each(consumers)(
    "preserves the exact native and visual contract for $id",
    ({ id, file, elementIndex, resolvedType, resolvedVariant, attributes }) => {
      const source = readFileSync(path.join(process.cwd(), file), "utf8");
      const element = buttonElementsInSource(source, file)[elementIndex];
      const expectedAttributes = Object.fromEntries(
        Object.entries(attributes).map(([name, value]) => [
          name,
          typeof value === "string" ? normalizeSyntax(value) : value,
        ]),
      );

      expect(source).not.toContain("<button");
      expect(element, id).toBeDefined();
      expect(element?.attributes, id).toEqual(expectedAttributes);
      expect(element?.attributes.type ?? normalizeSyntax('"button"'), id).toBe(
        normalizeSyntax(`"${resolvedType}"`),
      );
      expect(
        element?.attributes.variant ?? normalizeSyntax('"primary"'),
        id,
      ).toBe(normalizeSyntax(resolvedVariant));
      expect(element?.attributes.type, id).not.toBe(
        normalizeSyntax('"submit"'),
      );
    },
  );

  it("accounts for every Button element in each owned file", () => {
    for (const [file, fileContracts] of contractsByFile) {
      const source = readFileSync(path.join(process.cwd(), file), "utf8");
      expect(buttonElementsInSource(source, file), file).toHaveLength(
        fileContracts.length,
      );
    }
  });

  it("does not recombine fragments from different Button elements", () => {
    const elements = buttonElementsInSource(`
      <div>
        <Button variant="primary" onClick={save}>Save</Button>
        <Button variant="ghost" onClick={cancel}>Cancel</Button>
      </div>
    `);
    const splitContract = ['variant="primary"', "onClick={cancel}"].map(
      normalizeSource,
    );

    expect(
      elements.some(({ element }) =>
        splitContract.every((fragment) => element.includes(fragment)),
      ),
    ).toBe(false);
  });

  it("leaves shared focus and transition behavior owned by Button", () => {
    const sharedStateClasses = [
      "focus-visible:outline-none",
      "focus-visible:ring-2",
      "focus-visible:ring-ring",
      "focus-visible:ring-offset-2",
      "focus-visible:ring-offset-background",
      "transition-colors",
      "motion-reduce:transition-none",
    ];

    for (const file of cardFiles) {
      const source = readFileSync(path.join(process.cwd(), file), "utf8");
      for (const { opening } of buttonElementsInSource(source, file)) {
        for (const className of sharedStateClasses) {
          expect(opening, `${file} duplicates ${className}`).not.toContain(
            className,
          );
        }
      }
    }
  });

  it("preserves readable primary action labels for all legacy theme colors", () => {
    const generatedDir = path.join(
      process.cwd(),
      "src/renderer/themes/generated",
    );
    const presetFiles = THEME_IDS.map((themeId) => `preset-${themeId}.css`);
    const ratios: number[] = [];

    expect(THEME_IDS).toHaveLength(149);
    for (const file of presetFiles) {
      expect(existsSync(path.join(generatedDir, file)), file).toBe(true);
      const css = readFileSync(path.join(generatedDir, file), "utf8");
      const primary = css.match(/\s--primary:\s*([^;]+);/)?.[1];
      const primaryForeground = css.match(
        /\s--primary-foreground:\s*([^;]+);/,
      )?.[1];

      if (!primary || !primaryForeground)
        throw new Error(`Missing primary color pair in ${file}`);
      ratios.push(colord(primaryForeground).contrast(colord(primary)));
    }

    expect(ratios).toHaveLength(149);
    expect(Math.min(...ratios)).toBeGreaterThanOrEqual(4.5);
  });
});
