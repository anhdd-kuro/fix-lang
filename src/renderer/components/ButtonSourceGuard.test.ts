import { createHash } from "node:crypto";
import { readdir, readFile } from "node:fs/promises";
import path from "node:path";
import ts from "typescript";
import { describe, expect, it } from "vitest";

const repositoryRoot = process.cwd();
const rendererRoot = path.join(repositoryRoot, "src/renderer");
const buttonLeafPath = "src/renderer/components/Button.tsx";
const nativeButtonTag = ["<", "button", ">"].join("");

type FindingKind =
  | "native JSX"
  | "native JSX alias"
  | "namespaced native JSX"
  | 'createElement("button")'
  | "PrimaryButton";

type Finding = {
  file: string;
  line: number;
  kind: FindingKind;
  detail: string;
};

type ScanResult = {
  buttonConsumers: ButtonConsumer[];
  findings: Finding[];
  nativeLeaves: Finding[];
  sourceFiles: string[];
};

type SourceScanResult = Omit<ScanResult, "sourceFiles">;

type ButtonConsumer = {
  column: number;
  file: string;
  line: number;
  semanticId: string;
};

type ChecklistConsumer = ButtonConsumer & {
  id: string;
  stableId: string;
};

type StableSiteFingerprintInput = {
  currentElement: string;
  disabledRule: string | null;
  file: string;
  forwarding: {
    aria: string[];
    ref: string | null;
    spreadProps: string[];
    title: string | null;
  };
  geometryClasses: string | null;
  handlers: { name: string; value: string }[];
  kind: string;
  sourcePreview: string;
  wrapperIdentity: string;
};

const sha256 = (value: string): string =>
  createHash("sha256").update(value).digest("hex");

const stableSiteFingerprint = (site: StableSiteFingerprintInput): string =>
  sha256(
    JSON.stringify({
      file: site.file,
      kind: site.kind,
      currentElement: site.currentElement,
      wrapperIdentity: site.wrapperIdentity,
      handlers: site.handlers,
      disabledRule: site.disabledRule,
      forwarding: site.forwarding,
      geometryClasses: site.geometryClasses,
      sourcePreview: site.sourcePreview,
    }),
  );

const sourceFileFor = (fileName: string, source: string): ts.SourceFile =>
  ts.createSourceFile(
    fileName,
    source,
    ts.ScriptTarget.Latest,
    true,
    fileName.endsWith(".tsx") ? ts.ScriptKind.TSX : ts.ScriptKind.TS,
  );

const lineOf = (sourceFile: ts.SourceFile, node: ts.Node): number =>
  sourceFile.getLineAndCharacterOfPosition(node.getStart(sourceFile)).line + 1;

const isButtonModule = (moduleName: string): boolean =>
  /(?:^|\/)Button(?:\.tsx?)?$/.test(moduleName);

const isPrimaryButtonModule = (moduleName: string): boolean => {
  const baseName = path.posix.basename(moduleName.replaceAll("\\", "/"));
  return baseName === "PrimaryButton" || baseName.startsWith("PrimaryButton.");
};

type ImportedKind =
  | "button-component"
  | "button-namespace"
  | "create-element"
  | "primary-button-component"
  | "primary-button-namespace"
  | "react-namespace"
  | null;

type BindingSource =
  | {
      expression: ts.Expression;
      kind: "expression";
    }
  | {
      initializer: ts.Expression;
      kind: "default";
      source: BindingSource | null;
    }
  | {
      kind: "property";
      propertyName: string;
      source: BindingSource;
    }
  | {
      excludedPropertyNames: string[];
      kind: "object-rest";
      source: BindingSource;
    };

type AliasBinding = {
  assignments: {
    bindingSource: BindingSource;
    node: ts.BinaryExpression;
  }[];
  bindingSource: BindingSource | null;
  declaration: ts.Node;
  importedKind: ImportedKind;
};

type AliasScope = {
  bindings: Map<string, AliasBinding>;
  isFunctionScope: boolean;
  parent: AliasScope | null;
};

const isFunctionScopeNode = (node: ts.Node): node is ts.SignatureDeclaration =>
  ts.isFunctionLike(node);

const isLoopScopeNode = (
  node: ts.Node,
): node is ts.ForStatement | ts.ForInStatement | ts.ForOfStatement =>
  ts.isForStatement(node) ||
  ts.isForInStatement(node) ||
  ts.isForOfStatement(node);

const unwrapExpression = (expression: ts.Expression): ts.Expression => {
  let current = expression;
  while (
    ts.isParenthesizedExpression(current) ||
    ts.isAsExpression(current) ||
    ts.isTypeAssertionExpression(current) ||
    ts.isNonNullExpression(current) ||
    ts.isSatisfiesExpression(current)
  ) {
    current = current.expression;
  }
  return current;
};

type LexicalAliasResolver = {
  resolvesToButton: (
    expression: ts.JsxTagNameExpression,
    atNode: ts.Node,
  ) => boolean;
  resolvesToCreateElement: (
    expression: ts.LeftHandSideExpression,
    atNode: ts.Node,
  ) => boolean;
  resolvesToNativeProperty: (
    expression: ts.JsxTagNameExpression,
    atNode: ts.Node,
  ) => boolean;
  resolvesToNativeExpression: (
    expression: ts.Expression,
    atNode: ts.Node,
  ) => boolean;
  resolvesToNativeTag: (name: string, atNode: ts.Node) => boolean;
  resolvesToPrimaryButton: (
    expression: ts.JsxTagNameExpression,
    atNode: ts.Node,
  ) => boolean;
};

type BindingState = {
  bindingSource: BindingSource | null;
  evaluationNode: ts.Node;
  importedKind: ImportedKind;
};

const buildLexicalAliasResolver = (
  sourceFile: ts.SourceFile,
): LexicalAliasResolver => {
  const rootScope: AliasScope = {
    bindings: new Map(),
    isFunctionScope: true,
    parent: null,
  };
  const scopeByNode = new WeakMap<ts.Node, AliasScope>();

  const staticPropertyName = (name: ts.PropertyName): string | null => {
    if (
      ts.isIdentifier(name) ||
      ts.isStringLiteral(name) ||
      ts.isNumericLiteral(name) ||
      ts.isNoSubstitutionTemplateLiteral(name)
    ) {
      return name.text;
    }
    if (ts.isComputedPropertyName(name)) {
      const expression = unwrapExpression(name.expression);
      return ts.isStringLiteral(expression) ||
        ts.isNumericLiteral(expression) ||
        ts.isNoSubstitutionTemplateLiteral(expression)
        ? expression.text
        : null;
    }
    return null;
  };

  const addBinding = (
    scope: AliasScope,
    name: string,
    declaration: ts.Node,
    bindingSource: BindingSource | null = null,
    importedKind: ImportedKind = null,
    preserveExisting = false,
  ): void => {
    if (preserveExisting && scope.bindings.has(name)) {
      return;
    }
    scope.bindings.set(name, {
      assignments: [],
      bindingSource,
      declaration,
      importedKind,
    });
  };

  const addBindingName = (
    scope: AliasScope,
    name: ts.BindingName,
    declaration: ts.Node,
    bindingSource: BindingSource | null = null,
    preserveExisting = false,
  ): void => {
    if (ts.isIdentifier(name)) {
      addBinding(
        scope,
        name.text,
        declaration,
        bindingSource,
        null,
        preserveExisting,
      );
      return;
    }
    const excludedPropertyNames: string[] = [];
    for (const [index, element] of name.elements.entries()) {
      if (ts.isBindingElement(element)) {
        const propertyNameNode =
          element.propertyName ??
          (ts.isIdentifier(element.name) ? element.name : null);
        const propertyName = ts.isArrayBindingPattern(name)
          ? String(index)
          : propertyNameNode
            ? staticPropertyName(propertyNameNode)
            : null;
        const propertySource =
          bindingSource &&
          element.dotDotDotToken &&
          ts.isObjectBindingPattern(name)
            ? {
                excludedPropertyNames: [...excludedPropertyNames],
                kind: "object-rest" as const,
                source: bindingSource,
              }
            : bindingSource && propertyName !== null
              ? {
                  kind: "property" as const,
                  propertyName,
                  source: bindingSource,
                }
              : null;
        if (!element.dotDotDotToken && propertyName !== null) {
          excludedPropertyNames.push(propertyName);
        }
        addBindingName(
          scope,
          element.name,
          element,
          element.initializer
            ? {
                initializer: element.initializer,
                kind: "default",
                source: propertySource,
              }
            : propertySource,
          preserveExisting,
        );
      }
    }
  };

  const nearestFunctionScope = (scope: AliasScope): AliasScope => {
    let currentScope: AliasScope | null = scope;
    while (currentScope && !currentScope.isFunctionScope) {
      currentScope = currentScope.parent;
    }
    return currentScope ?? rootScope;
  };

  const isVarDeclaration = (node: ts.VariableDeclaration): boolean =>
    ts.isVariableDeclarationList(node.parent) &&
    (node.parent.flags & ts.NodeFlags.BlockScoped) === 0;

  const collectBindings = (node: ts.Node, inheritedScope: AliasScope): void => {
    if (
      (ts.isClassDeclaration(node) ||
        ts.isEnumDeclaration(node) ||
        ts.isFunctionDeclaration(node)) &&
      node.name
    ) {
      addBinding(inheritedScope, node.name.text, node);
    }

    let currentScope = inheritedScope;
    if (
      node !== sourceFile &&
      (isFunctionScopeNode(node) ||
        ts.isClassExpression(node) ||
        ts.isBlock(node) ||
        ts.isCatchClause(node) ||
        isLoopScopeNode(node) ||
        ts.isSwitchStatement(node))
    ) {
      currentScope = {
        bindings: new Map(),
        isFunctionScope: isFunctionScopeNode(node),
        parent: inheritedScope,
      };
    }
    scopeByNode.set(node, currentScope);

    if (ts.isClassExpression(node) && node.name) {
      addBinding(currentScope, node.name.text, node.name);
    }

    if (ts.isImportDeclaration(node) && node.importClause) {
      const moduleName = ts.isStringLiteral(node.moduleSpecifier)
        ? node.moduleSpecifier.text
        : "";
      const { importClause } = node;
      if (importClause.name) {
        addBinding(
          currentScope,
          importClause.name.text,
          importClause.name,
          null,
          moduleName === "react"
            ? "react-namespace"
            : isButtonModule(moduleName)
              ? "button-component"
              : isPrimaryButtonModule(moduleName)
                ? "primary-button-component"
                : null,
        );
      }
      const bindings = importClause.namedBindings;
      if (bindings && ts.isNamespaceImport(bindings)) {
        addBinding(
          currentScope,
          bindings.name.text,
          bindings.name,
          null,
          moduleName === "react"
            ? "react-namespace"
            : isButtonModule(moduleName)
              ? "button-namespace"
              : isPrimaryButtonModule(moduleName)
                ? "primary-button-namespace"
                : null,
        );
      } else if (bindings && ts.isNamedImports(bindings)) {
        for (const element of bindings.elements) {
          const importedName = element.propertyName?.text ?? element.name.text;
          addBinding(
            currentScope,
            element.name.text,
            element,
            null,
            moduleName === "react" && importedName === "createElement"
              ? "create-element"
              : isButtonModule(moduleName) && importedName === "Button"
                ? "button-component"
                : isPrimaryButtonModule(moduleName) &&
                    importedName === "PrimaryButton"
                  ? "primary-button-component"
                  : null,
          );
        }
      }
    }

    if (isFunctionScopeNode(node)) {
      if (ts.isFunctionExpression(node) && node.name) {
        addBinding(currentScope, node.name.text, node.name);
      }
      for (const parameter of node.parameters) {
        addBindingName(
          currentScope,
          parameter.name,
          parameter,
          parameter.initializer
            ? {
                initializer: parameter.initializer,
                kind: "default",
                source: null,
              }
            : null,
        );
      }
    }

    if (ts.isVariableDeclaration(node)) {
      const varDeclaration = isVarDeclaration(node);
      addBindingName(
        varDeclaration ? nearestFunctionScope(currentScope) : currentScope,
        node.name,
        node,
        node.initializer
          ? { expression: node.initializer, kind: "expression" }
          : null,
        varDeclaration && !node.initializer,
      );
    }

    if (ts.isCatchClause(node) && node.variableDeclaration) {
      addBindingName(
        currentScope,
        node.variableDeclaration.name,
        node.variableDeclaration,
      );
    }

    if (
      ts.isBinaryExpression(node) &&
      node.operatorToken.kind === ts.SyntaxKind.EqualsToken
    ) {
      const assignmentTarget = unwrapExpression(node.left);
      if (ts.isIdentifier(assignmentTarget)) {
        let targetScope: AliasScope | null = currentScope;
        while (targetScope) {
          const binding = targetScope.bindings.get(assignmentTarget.text);
          if (binding) {
            binding.assignments.push({
              bindingSource: {
                expression: node.right,
                kind: "expression",
              },
              node,
            });
            break;
          }
          targetScope = targetScope.parent;
        }
      }
    }

    ts.forEachChild(node, (child) => collectBindings(child, currentScope));
  };
  collectBindings(sourceFile, rootScope);

  const bindingAt = (name: string, atNode: ts.Node): AliasBinding | null => {
    let scope: AliasScope | null = scopeByNode.get(atNode) ?? rootScope;
    while (scope) {
      const binding = scope.bindings.get(name);
      if (binding) {
        return binding;
      }
      scope = scope.parent;
    }
    return null;
  };

  const bindingStateAt = (
    binding: AliasBinding,
    atNode: ts.Node,
  ): BindingState => {
    const readPosition = atNode.getStart(sourceFile);
    let bindingSource = binding.bindingSource;
    let evaluationNode = binding.declaration;
    let importedKind = binding.importedKind;
    for (const assignment of binding.assignments) {
      if (assignment.node.getStart(sourceFile) >= readPosition) {
        continue;
      }
      bindingSource = assignment.bindingSource;
      evaluationNode = assignment.node;
      importedKind = null;
    }
    return { bindingSource, evaluationNode, importedKind };
  };

  function resolvesIdentifierToKind(
    name: string,
    atNode: ts.Node,
    importedKind: Exclude<ImportedKind, null>,
    visited = new Set<ts.Node>(),
  ): boolean {
    const binding = bindingAt(name, atNode);
    if (!binding || visited.has(binding.declaration)) {
      return false;
    }
    const bindingState = bindingStateAt(binding, atNode);
    if (bindingState.importedKind === importedKind) {
      return true;
    }
    visited.add(binding.declaration);
    return Boolean(
      bindingState.bindingSource &&
      resolvesBindingSourceToKind(
        bindingState.bindingSource,
        bindingState.evaluationNode,
        importedKind,
        visited,
      ),
    );
  }

  const namespaceKindFor = (
    importedKind: Exclude<ImportedKind, null>,
    propertyName: string,
  ): Exclude<ImportedKind, null> | null => {
    if (importedKind === "button-component" && propertyName === "Button") {
      return "button-namespace";
    }
    if (
      importedKind === "primary-button-component" &&
      propertyName === "PrimaryButton"
    ) {
      return "primary-button-namespace";
    }
    if (importedKind === "create-element" && propertyName === "createElement") {
      return "react-namespace";
    }
    return null;
  };

  const staticPropertyAccess = (
    expression: ts.Expression,
  ): { propertyName: string; source: ts.Expression } | null => {
    const unwrappedExpression = unwrapExpression(expression);
    if (ts.isPropertyAccessExpression(unwrappedExpression)) {
      return {
        propertyName: unwrappedExpression.name.text,
        source: unwrappedExpression.expression,
      };
    }
    if (ts.isElementAccessExpression(unwrappedExpression)) {
      const argument = unwrappedExpression.argumentExpression
        ? unwrapExpression(unwrappedExpression.argumentExpression)
        : null;
      if (
        argument &&
        (ts.isStringLiteral(argument) || ts.isNumericLiteral(argument))
      ) {
        return {
          propertyName: argument.text,
          source: unwrappedExpression.expression,
        };
      }
    }
    return null;
  };

  function resolvesExpressionToKind(
    expression: ts.Expression,
    atNode: ts.Node,
    importedKind: Exclude<ImportedKind, null>,
    visited: Set<ts.Node>,
  ): boolean {
    const unwrappedExpression = unwrapExpression(expression);
    if (ts.isIdentifier(unwrappedExpression)) {
      return resolvesIdentifierToKind(
        unwrappedExpression.text,
        atNode,
        importedKind,
        visited,
      );
    }
    const propertyAccess = staticPropertyAccess(unwrappedExpression);
    if (!propertyAccess) {
      return false;
    }
    const namespaceKind = namespaceKindFor(
      importedKind,
      propertyAccess.propertyName,
    );
    if (
      namespaceKind &&
      resolvesExpressionToKind(
        propertyAccess.source,
        propertyAccess.source,
        namespaceKind,
        new Set(visited),
      )
    ) {
      return true;
    }
    const propertyValue = resolveExpressionPropertyToBindingValue(
      propertyAccess.source,
      propertyAccess.propertyName,
      atNode,
      new Set(visited),
    );
    return Boolean(
      propertyValue &&
      resolvesExpressionToKind(
        propertyValue,
        propertyValue,
        importedKind,
        visited,
      ),
    );
  }

  function resolvesBindingSourceToKind(
    bindingSource: BindingSource,
    atNode: ts.Node,
    importedKind: Exclude<ImportedKind, null>,
    visited: Set<ts.Node>,
  ): boolean {
    if (bindingSource.kind === "expression") {
      return resolvesExpressionToKind(
        bindingSource.expression,
        atNode,
        importedKind,
        visited,
      );
    }
    if (bindingSource.kind === "default") {
      const sourceExpression = resolveBindingSourceToExpression(
        bindingSource,
        atNode,
        new Set(visited),
      );
      return Boolean(
        sourceExpression &&
        resolvesExpressionToKind(
          sourceExpression,
          sourceExpression,
          importedKind,
          visited,
        ),
      );
    }
    if (bindingSource.kind === "object-rest") {
      return false;
    }
    const namespaceKind = namespaceKindFor(
      importedKind,
      bindingSource.propertyName,
    );
    if (
      namespaceKind &&
      resolvesBindingSourceToKind(
        bindingSource.source,
        atNode,
        namespaceKind,
        new Set(visited),
      )
    ) {
      return true;
    }
    const sourceExpression = resolveBindingSourceToExpression(
      bindingSource,
      atNode,
      new Set(visited),
    );
    return Boolean(
      sourceExpression &&
      resolvesExpressionToKind(
        sourceExpression,
        sourceExpression,
        importedKind,
        visited,
      ),
    );
  }

  function propertyValueExpression(
    expression: ts.Expression,
    propertyName: string,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): ts.Expression | null {
    const unwrappedExpression = unwrapExpression(expression);
    if (ts.isObjectLiteralExpression(unwrappedExpression)) {
      for (const candidate of [...unwrappedExpression.properties].reverse()) {
        if (
          (ts.isPropertyAssignment(candidate) ||
            ts.isShorthandPropertyAssignment(candidate)) &&
          staticPropertyName(candidate.name) === propertyName
        ) {
          return ts.isPropertyAssignment(candidate)
            ? candidate.initializer
            : candidate.name;
        }
        if (ts.isSpreadAssignment(candidate)) {
          const spreadValue = resolveExpressionPropertyToBindingValue(
            candidate.expression,
            propertyName,
            atNode,
            new Set(visited),
          );
          if (spreadValue) {
            return spreadValue;
          }
        }
      }
      return null;
    }
    if (ts.isArrayLiteralExpression(unwrappedExpression)) {
      const index = Number(propertyName);
      if (!Number.isInteger(index) || index < 0) {
        return null;
      }
      const element = unwrappedExpression.elements[index];
      return element &&
        !ts.isOmittedExpression(element) &&
        !ts.isSpreadElement(element)
        ? element
        : null;
    }
    return null;
  }

  function resolveExpressionToBindingValue(
    expression: ts.Expression,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): ts.Expression | null {
    const unwrappedExpression = unwrapExpression(expression);
    const propertyAccess = staticPropertyAccess(unwrappedExpression);
    if (propertyAccess) {
      return (
        resolveExpressionPropertyToBindingValue(
          propertyAccess.source,
          propertyAccess.propertyName,
          atNode,
          visited,
        ) ?? unwrappedExpression
      );
    }
    if (!ts.isIdentifier(unwrappedExpression)) {
      return unwrappedExpression;
    }
    const binding = bindingAt(unwrappedExpression.text, atNode);
    if (!binding) {
      return unwrappedExpression;
    }
    const bindingState = bindingStateAt(binding, atNode);
    if (bindingState.importedKind || visited.has(binding.declaration)) {
      return bindingState.importedKind ? unwrappedExpression : null;
    }
    if (!bindingState.bindingSource) {
      return null;
    }
    visited.add(binding.declaration);
    return resolveBindingSourceToExpression(
      bindingState.bindingSource,
      bindingState.evaluationNode,
      visited,
    );
  }

  function resolveExpressionPropertyToBindingValue(
    expression: ts.Expression,
    propertyName: string,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): ts.Expression | null {
    const unwrappedExpression = unwrapExpression(expression);
    if (ts.isIdentifier(unwrappedExpression)) {
      const binding = bindingAt(unwrappedExpression.text, atNode);
      const bindingState = binding ? bindingStateAt(binding, atNode) : null;
      if (
        binding &&
        bindingState &&
        !bindingState.importedKind &&
        bindingState.bindingSource &&
        !visited.has(binding.declaration)
      ) {
        visited.add(binding.declaration);
        return resolveBindingSourcePropertyToExpression(
          bindingState.bindingSource,
          propertyName,
          bindingState.evaluationNode,
          visited,
        );
      }
    }
    const containingExpression = resolveExpressionToBindingValue(
      unwrappedExpression,
      atNode,
      visited,
    );
    if (!containingExpression) {
      return null;
    }
    const propertyValue = propertyValueExpression(
      containingExpression,
      propertyName,
      atNode,
      visited,
    );
    return propertyValue
      ? resolveExpressionToBindingValue(propertyValue, propertyValue, visited)
      : null;
  }

  function resolveBindingSourcePropertyToExpression(
    bindingSource: BindingSource,
    propertyName: string,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): ts.Expression | null {
    if (bindingSource.kind === "object-rest") {
      if (bindingSource.excludedPropertyNames.includes(propertyName)) {
        return null;
      }
      return resolveBindingSourcePropertyToExpression(
        bindingSource.source,
        propertyName,
        atNode,
        visited,
      );
    }
    const containingExpression = resolveBindingSourceToExpression(
      bindingSource,
      atNode,
      visited,
    );
    if (!containingExpression) {
      return null;
    }
    const propertyValue = propertyValueExpression(
      containingExpression,
      propertyName,
      atNode,
      visited,
    );
    return propertyValue
      ? resolveExpressionToBindingValue(propertyValue, propertyValue, visited)
      : null;
  }

  const isExplicitUndefinedExpression = (
    expression: ts.Expression,
    atNode: ts.Node,
  ): boolean => {
    const unwrappedExpression = unwrapExpression(expression);
    return (
      ts.isVoidExpression(unwrappedExpression) ||
      (ts.isIdentifier(unwrappedExpression) &&
        unwrappedExpression.text === "undefined" &&
        bindingAt(unwrappedExpression.text, atNode) === null)
    );
  };

  function resolveBindingSourceToExpression(
    bindingSource: BindingSource,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): ts.Expression | null {
    if (bindingSource.kind === "expression") {
      return resolveExpressionToBindingValue(
        bindingSource.expression,
        atNode,
        visited,
      );
    }
    if (bindingSource.kind === "default") {
      const sourceExpression = bindingSource.source
        ? resolveBindingSourceToExpression(
            bindingSource.source,
            atNode,
            new Set(visited),
          )
        : null;
      return !sourceExpression ||
        isExplicitUndefinedExpression(sourceExpression, sourceExpression)
        ? resolveExpressionToBindingValue(
            bindingSource.initializer,
            bindingSource.initializer,
            visited,
          )
        : sourceExpression;
    }
    if (bindingSource.kind === "object-rest") {
      return resolveBindingSourceToExpression(
        bindingSource.source,
        atNode,
        visited,
      );
    }
    return resolveBindingSourcePropertyToExpression(
      bindingSource.source,
      bindingSource.propertyName,
      atNode,
      visited,
    );
  }

  function resolvesBindingSourceToNativeTag(
    bindingSource: BindingSource,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): boolean {
    const sourceExpression = resolveBindingSourceToExpression(
      bindingSource,
      atNode,
      visited,
    );
    return Boolean(
      sourceExpression &&
      resolvesToNativeExpression(sourceExpression, sourceExpression, visited),
    );
  }

  function resolvesToNativeTag(
    name: string,
    atNode: ts.Node,
    visited = new Set<ts.Node>(),
  ): boolean {
    const binding = bindingAt(name, atNode);
    if (!binding || visited.has(binding.declaration)) {
      return false;
    }
    const bindingState = bindingStateAt(binding, atNode);
    visited.add(binding.declaration);
    return Boolean(
      bindingState.bindingSource &&
      resolvesBindingSourceToNativeTag(
        bindingState.bindingSource,
        bindingState.evaluationNode,
        visited,
      ),
    );
  }

  function resolvesObjectPropertyToNativeTag(
    expression: ts.Expression,
    propertyName: string,
    atNode: ts.Node,
    visited = new Set<ts.Node>(),
  ): boolean {
    return resolvesBindingSourceToNativeTag(
      {
        kind: "property",
        propertyName,
        source: { expression, kind: "expression" },
      },
      atNode,
      visited,
    );
  }

  const resolvesToReactNamespace = (
    name: string,
    atNode: ts.Node,
    visited = new Set<ts.Node>(),
  ): boolean => {
    const binding = bindingAt(name, atNode);
    if (!binding) {
      return name === "React";
    }
    if (visited.has(binding.declaration)) {
      return false;
    }
    const bindingState = bindingStateAt(binding, atNode);
    if (bindingState.importedKind === "react-namespace") {
      return true;
    }
    visited.add(binding.declaration);
    const sourceExpression = bindingState.bindingSource
      ? resolveBindingSourceToExpression(
          bindingState.bindingSource,
          bindingState.evaluationNode,
          visited,
        )
      : null;
    return Boolean(
      sourceExpression &&
      ts.isIdentifier(sourceExpression) &&
      resolvesToReactNamespace(
        sourceExpression.text,
        sourceExpression,
        visited,
      ),
    );
  };

  function resolvesBindingSourceToCreateElement(
    bindingSource: BindingSource,
    atNode: ts.Node,
    visited: Set<ts.Node>,
  ): boolean {
    if (bindingSource.kind === "expression") {
      return resolvesToCreateElement(
        bindingSource.expression,
        bindingSource.expression,
        visited,
      );
    }
    if (bindingSource.kind === "default") {
      return (
        Boolean(
          bindingSource.source &&
          resolvesBindingSourceToCreateElement(
            bindingSource.source,
            atNode,
            new Set(visited),
          ),
        ) ||
        resolvesToCreateElement(
          bindingSource.initializer,
          bindingSource.initializer,
          visited,
        )
      );
    }
    if (bindingSource.kind === "object-rest") {
      return false;
    }
    if (bindingSource.propertyName === "createElement") {
      const namespaceExpression = resolveBindingSourceToExpression(
        bindingSource.source,
        atNode,
        new Set(visited),
      );
      if (
        namespaceExpression &&
        ts.isIdentifier(namespaceExpression) &&
        resolvesToReactNamespace(
          namespaceExpression.text,
          namespaceExpression,
          new Set(visited),
        )
      ) {
        return true;
      }
    }
    const sourceExpression = resolveBindingSourceToExpression(
      bindingSource,
      atNode,
      new Set(visited),
    );
    return Boolean(
      sourceExpression &&
      resolvesToCreateElement(sourceExpression, sourceExpression, visited),
    );
  }

  function resolvesToCreateElement(
    expression: ts.Expression,
    atNode: ts.Node,
    visited = new Set<ts.Node>(),
  ): boolean {
    const unwrappedExpression = unwrapExpression(expression);
    if (ts.isIdentifier(unwrappedExpression)) {
      const binding = bindingAt(unwrappedExpression.text, atNode);
      if (!binding) {
        return unwrappedExpression.text === "createElement";
      }
      if (visited.has(binding.declaration)) {
        return false;
      }
      const bindingState = bindingStateAt(binding, atNode);
      if (bindingState.importedKind === "create-element") {
        return true;
      }
      visited.add(binding.declaration);
      return Boolean(
        bindingState.bindingSource &&
        resolvesBindingSourceToCreateElement(
          bindingState.bindingSource,
          bindingState.evaluationNode,
          visited,
        ),
      );
    }
    if (
      ts.isPropertyAccessExpression(unwrappedExpression) &&
      unwrappedExpression.name.text === "createElement"
    ) {
      const namespace = unwrapExpression(unwrappedExpression.expression);
      if (
        ts.isIdentifier(namespace) &&
        resolvesToReactNamespace(namespace.text, atNode, visited)
      ) {
        return true;
      }
    }
    if (ts.isElementAccessExpression(unwrappedExpression)) {
      const namespace = unwrapExpression(unwrappedExpression.expression);
      const property = unwrappedExpression.argumentExpression
        ? unwrapExpression(unwrappedExpression.argumentExpression)
        : null;
      if (
        ts.isIdentifier(namespace) &&
        property &&
        ts.isStringLiteral(property) &&
        property.text === "createElement" &&
        resolvesToReactNamespace(namespace.text, atNode, visited)
      ) {
        return true;
      }
    }
    const propertyAccess = staticPropertyAccess(unwrappedExpression);
    if (propertyAccess) {
      const propertyValue = resolveExpressionPropertyToBindingValue(
        propertyAccess.source,
        propertyAccess.propertyName,
        atNode,
        new Set(visited),
      );
      return Boolean(
        propertyValue &&
        resolvesToCreateElement(propertyValue, propertyValue, visited),
      );
    }
    return false;
  }

  function resolvesToNativeExpression(
    expression: ts.Expression,
    atNode: ts.Node,
    visited = new Set<ts.Node>(),
  ): boolean {
    const unwrappedExpression = unwrapExpression(expression);
    if (ts.isStringLiteralLike(unwrappedExpression)) {
      return unwrappedExpression.text === "button";
    }
    if (ts.isIdentifier(unwrappedExpression)) {
      return resolvesToNativeTag(
        unwrappedExpression.text,
        unwrappedExpression,
        visited,
      );
    }
    if (ts.isPropertyAccessExpression(unwrappedExpression)) {
      return resolvesObjectPropertyToNativeTag(
        unwrappedExpression.expression,
        unwrappedExpression.name.text,
        atNode,
      );
    }
    if (ts.isElementAccessExpression(unwrappedExpression)) {
      const argument = unwrappedExpression.argumentExpression
        ? unwrapExpression(unwrappedExpression.argumentExpression)
        : null;
      return Boolean(
        argument &&
        (ts.isStringLiteral(argument) || ts.isNumericLiteral(argument)) &&
        resolvesObjectPropertyToNativeTag(
          unwrappedExpression.expression,
          argument.text,
          atNode,
          visited,
        ),
      );
    }
    return false;
  }

  const resolvesComponent = (
    expression: ts.JsxTagNameExpression,
    atNode: ts.Node,
    componentKind: "button-component" | "primary-button-component",
  ): boolean => {
    if (
      !ts.isIdentifier(expression) &&
      !ts.isPropertyAccessExpression(expression)
    ) {
      return false;
    }
    return resolvesExpressionToKind(
      expression,
      atNode,
      componentKind,
      new Set(),
    );
  };

  return {
    resolvesToButton: (expression, atNode) =>
      resolvesComponent(expression, atNode, "button-component"),
    resolvesToCreateElement,
    resolvesToNativeProperty: (expression, atNode) =>
      ts.isPropertyAccessExpression(expression) &&
      resolvesObjectPropertyToNativeTag(
        expression.expression,
        expression.name.text,
        atNode,
      ),
    resolvesToNativeExpression,
    resolvesToNativeTag,
    resolvesToPrimaryButton: (expression, atNode) =>
      resolvesComponent(expression, atNode, "primary-button-component"),
  };
};

const normalizedSourceText = (
  sourceFile: ts.SourceFile,
  node: ts.Node,
): string => node.getText(sourceFile).replace(/\s+/g, " ").trim();

const componentIdentity = (node: ts.Node): string => {
  let current: ts.Node | undefined = node;
  while (current) {
    if (ts.isFunctionDeclaration(current) && current.name) {
      return current.name.text;
    }
    if (
      ts.isVariableDeclaration(current) &&
      ts.isIdentifier(current.name) &&
      current.initializer &&
      (ts.isArrowFunction(current.initializer) ||
        ts.isFunctionExpression(current.initializer))
    ) {
      return current.name.text;
    }
    current = current.parent;
  }
  return "(module)";
};

const attributeValue = (
  sourceFile: ts.SourceFile,
  attribute: ts.JsxAttribute,
): string => {
  if (!attribute.initializer) {
    return "true";
  }
  if (ts.isStringLiteral(attribute.initializer)) {
    return JSON.stringify(attribute.initializer.text);
  }
  if (!ts.isJsxExpression(attribute.initializer)) {
    return normalizedSourceText(sourceFile, attribute.initializer);
  }
  const expression = attribute.initializer.expression;
  if (expression && ts.isStringLiteral(expression)) {
    return JSON.stringify(expression.text);
  }
  return normalizedSourceText(sourceFile, attribute.initializer);
};

const semanticIdentityFor = (
  sourceFile: ts.SourceFile,
  node: ts.JsxElement | ts.JsxSelfClosingElement,
  opening: ts.JsxOpeningElement | ts.JsxSelfClosingElement,
  file: string,
): string => {
  const attributes = opening.attributes.properties.map((property) =>
    ts.isJsxSpreadAttribute(property)
      ? {
          kind: "spread",
          value: normalizedSourceText(sourceFile, property.expression),
        }
      : {
          kind: "attribute",
          name: property.name.getText(sourceFile),
          value: attributeValue(sourceFile, property),
        },
  );
  const namedAttributes = opening.attributes.properties.filter(
    ts.isJsxAttribute,
  );
  const findAttribute = (name: string): ts.JsxAttribute | undefined =>
    namedAttributes.find(
      (attribute) => attribute.name.getText(sourceFile) === name,
    );
  const readAttribute = (name: string): string | null => {
    const attribute = findAttribute(name);
    return attribute ? attributeValue(sourceFile, attribute) : null;
  };
  const handlers = namedAttributes
    .filter((attribute) => /^on[A-Z]/.test(attribute.name.getText(sourceFile)))
    .map((attribute) => ({
      name: attribute.name.getText(sourceFile),
      value: attributeValue(sourceFile, attribute),
    }));
  const aria = namedAttributes
    .filter((attribute) =>
      attribute.name.getText(sourceFile).startsWith("aria-"),
    )
    .map(
      (attribute) =>
        `${attribute.name.getText(sourceFile)}=${attributeValue(sourceFile, attribute)}`,
    );
  const semanticContract = {
    attributes,
    children: ts.isJsxElement(node)
      ? node.children.map((child) => normalizedSourceText(sourceFile, child))
      : [],
    resolvedType: readAttribute("type") ?? '"button"',
    resolvedVariant: readAttribute("variant") ?? '"primary"',
  };

  return `LIVE-${stableSiteFingerprint({
    file,
    kind: "shared-button-jsx",
    currentElement: "Button",
    wrapperIdentity: componentIdentity(node),
    handlers,
    disabledRule: readAttribute("disabled"),
    forwarding: {
      aria,
      title: readAttribute("title"),
      ref: readAttribute("ref"),
      spreadProps: opening.attributes.properties
        .filter(ts.isJsxSpreadAttribute)
        .map((property) =>
          normalizedSourceText(sourceFile, property.expression),
        ),
    },
    geometryClasses: readAttribute("className"),
    sourcePreview: JSON.stringify(semanticContract),
  }).slice(0, 16)}`;
};

const scanSource = (file: string, source: string): SourceScanResult => {
  const sourceFile = sourceFileFor(file, source);
  const findings: Finding[] = [];
  const nativeLeaves: Finding[] = [];
  const buttonConsumers: ButtonConsumer[] = [];
  const aliasResolver = buildLexicalAliasResolver(sourceFile);

  const addFinding = (
    node: ts.Node,
    kind: FindingKind,
    detail: string,
  ): void => {
    findings.push({ file, line: lineOf(sourceFile, node), kind, detail });
  };

  const addButtonConsumer = (
    node: ts.JsxElement | ts.JsxSelfClosingElement,
    opening: ts.JsxOpeningElement | ts.JsxSelfClosingElement,
  ): void => {
    const position = sourceFile.getLineAndCharacterOfPosition(
      opening.getStart(sourceFile),
    );
    buttonConsumers.push({
      column: position.character + 1,
      file,
      line: position.line + 1,
      semanticId: semanticIdentityFor(sourceFile, node, opening, file),
    });
  };

  for (const statement of sourceFile.statements) {
    if (
      ts.isExportDeclaration(statement) &&
      statement.moduleSpecifier &&
      ts.isStringLiteral(statement.moduleSpecifier) &&
      isPrimaryButtonModule(statement.moduleSpecifier.text)
    ) {
      addFinding(
        statement,
        "PrimaryButton",
        `export from ${statement.moduleSpecifier.text}`,
      );
    }
    if (!ts.isImportDeclaration(statement)) {
      continue;
    }

    const moduleName = ts.isStringLiteral(statement.moduleSpecifier)
      ? statement.moduleSpecifier.text
      : "";
    if (isPrimaryButtonModule(moduleName)) {
      addFinding(statement, "PrimaryButton", `import from ${moduleName}`);
    }
    if (!statement.importClause) {
      continue;
    }

    const bindings = statement.importClause.namedBindings;
    if (bindings && ts.isNamedImports(bindings)) {
      for (const element of bindings.elements) {
        if (
          (element.propertyName?.text ?? element.name.text) === "PrimaryButton"
        ) {
          addFinding(element, "PrimaryButton", "PrimaryButton import");
        }
      }
    }
  }

  const visit = (node: ts.Node): void => {
    if (ts.isIdentifier(node) && node.text === "PrimaryButton") {
      addFinding(node, "PrimaryButton", "PrimaryButton definition or use");
    }

    if (ts.isJsxElement(node) || ts.isJsxSelfClosingElement(node)) {
      const opening = ts.isJsxElement(node) ? node.openingElement : node;
      const tagName = opening.tagName;
      if (ts.isIdentifier(tagName)) {
        if (tagName.text === "button") {
          const leaf = {
            file,
            line: lineOf(sourceFile, opening),
            kind: "native JSX" as const,
            detail: nativeButtonTag,
          };
          if (file === buttonLeafPath) {
            nativeLeaves.push(leaf);
          } else {
            findings.push(leaf);
          }
        } else if (aliasResolver.resolvesToNativeTag(tagName.text, opening)) {
          addFinding(opening, "native JSX alias", `<${tagName.text}>`);
        }
      } else if (aliasResolver.resolvesToNativeProperty(tagName, opening)) {
        addFinding(
          opening,
          "namespaced native JSX",
          `<${tagName.getText(sourceFile)}>`,
        );
      }
      if (aliasResolver.resolvesToButton(tagName, opening)) {
        addButtonConsumer(node, opening);
      }
      if (aliasResolver.resolvesToPrimaryButton(tagName, opening)) {
        addFinding(
          opening,
          "PrimaryButton",
          `<${tagName.getText(sourceFile)}>`,
        );
      }
    }

    if (ts.isCallExpression(node) && node.arguments.length > 0) {
      const moduleName = ts.isStringLiteralLike(node.arguments[0])
        ? node.arguments[0].text
        : "";
      const isPrimaryButtonLoad =
        isPrimaryButtonModule(moduleName) &&
        (node.expression.kind === ts.SyntaxKind.ImportKeyword ||
          (ts.isIdentifier(node.expression) &&
            node.expression.text === "require"));
      if (isPrimaryButtonLoad) {
        addFinding(node, "PrimaryButton", `load from ${moduleName}`);
      }

      const isCreateElement = aliasResolver.resolvesToCreateElement(
        node.expression,
        node,
      );
      const nativeArgument = aliasResolver.resolvesToNativeExpression(
        node.arguments[0],
        node.arguments[0],
      );
      if (isCreateElement && nativeArgument) {
        addFinding(node, 'createElement("button")', node.getText(sourceFile));
      }
    }

    ts.forEachChild(node, visit);
  };
  visit(sourceFile);

  return { buttonConsumers, findings, nativeLeaves };
};

const listRendererSources = async (directory: string): Promise<string[]> => {
  const entries = await readdir(directory, { withFileTypes: true });
  const files = await Promise.all(
    entries.map(async (entry) => {
      const absolutePath = path.join(directory, entry.name);
      if (entry.isDirectory()) {
        return listRendererSources(absolutePath);
      }
      return /\.(?:ts|tsx)$/.test(entry.name) ? [absolutePath] : [];
    }),
  );
  return files.flat().sort((left, right) => left.localeCompare(right));
};

const scanRenderer = async (): Promise<ScanResult> => {
  const files = await listRendererSources(rendererRoot);
  const results = await Promise.all(
    files.map(async (absolutePath) => {
      const source = await readFile(absolutePath, "utf8");
      return scanSource(path.relative(repositoryRoot, absolutePath), source);
    }),
  );
  const aggregate = results.reduce<SourceScanResult>(
    (aggregate, result) => ({
      buttonConsumers: [
        ...aggregate.buttonConsumers,
        ...result.buttonConsumers,
      ],
      findings: [...aggregate.findings, ...result.findings],
      nativeLeaves: [...aggregate.nativeLeaves, ...result.nativeLeaves],
    }),
    { buttonConsumers: [], findings: [], nativeLeaves: [] },
  );

  return {
    ...aggregate,
    sourceFiles: files.map((file) => path.relative(repositoryRoot, file)),
  };
};

const consumerContractRows = [
  [
    "BTN-001",
    "SITE-44d5c8f120f36687-01",
    "LIVE-44d5c8f120f36687",
    "src/renderer/AskResultWindow/index.tsx",
    114,
    9,
  ],
  [
    "BTN-002",
    "SITE-7f86226ebfa05f0e-01",
    "LIVE-7f86226ebfa05f0e",
    "src/renderer/components/about/AboutPanel.tsx",
    47,
    13,
  ],
  [
    "BTN-003",
    "SITE-f9e52a1e550a353c-01",
    "LIVE-f9e52a1e550a353c",
    "src/renderer/components/about/UserGuidePanel.tsx",
    247,
    9,
  ],
  [
    "BTN-004",
    "SITE-48107064fd3f2c5c-01",
    "LIVE-48107064fd3f2c5c",
    "src/renderer/components/about/UserGuidePanel.tsx",
    324,
    11,
  ],
  [
    "BTN-005",
    "SITE-eb41b506f774b1ef-01",
    "LIVE-eb41b506f774b1ef",
    "src/renderer/components/about/UserGuidePanel.tsx",
    327,
    11,
  ],
  [
    "BTN-006",
    "SITE-d625f04039490f68-01",
    "LIVE-d625f04039490f68",
    "src/renderer/components/about/UserGuidePanel.tsx",
    342,
    17,
  ],
  [
    "BTN-007",
    "SITE-b3521eab8d34cca7-01",
    "LIVE-b3521eab8d34cca7",
    "src/renderer/components/about/UserGuidePanel.tsx",
    360,
    17,
  ],
  [
    "BTN-008",
    "SITE-d29b2d638d60e13e-01",
    "LIVE-d29b2d638d60e13e",
    "src/renderer/components/about/UserGuidePanel.tsx",
    389,
    17,
  ],
  [
    "BTN-009",
    "SITE-9aa3f39802caf3ae-01",
    "LIVE-9aa3f39802caf3ae",
    "src/renderer/components/CopyButton/index.tsx",
    77,
    7,
  ],
  [
    "BTN-010",
    "SITE-682cb13bf81b8335-01",
    "LIVE-682cb13bf81b8335",
    "src/renderer/components/Dialog.tsx",
    43,
    11,
  ],
  [
    "BTN-011",
    "SITE-347e39a985358d88-01",
    "LIVE-347e39a985358d88",
    "src/renderer/components/HistoryEntryItem.tsx",
    82,
    17,
  ],
  [
    "BTN-012",
    "SITE-e843f855355686de-01",
    "LIVE-e843f855355686de",
    "src/renderer/components/HistoryPanel.tsx",
    109,
    11,
  ],
  [
    "BTN-013",
    "SITE-08af07ced3d4dbf9-01",
    "LIVE-08af07ced3d4dbf9",
    "src/renderer/components/HistoryPanel.tsx",
    119,
    13,
  ],
  [
    "BTN-014",
    "SITE-db1c9e08ed71afae-01",
    "LIVE-db1c9e08ed71afae",
    "src/renderer/components/HistoryReviewModal.tsx",
    89,
    11,
  ],
  [
    "BTN-015",
    "SITE-befc66e921c59788-01",
    "LIVE-befc66e921c59788",
    "src/renderer/components/HistorySessionDetailsModal.tsx",
    109,
    15,
  ],
  [
    "BTN-016",
    "SITE-79c7e704a1f18529-01",
    "LIVE-79c7e704a1f18529",
    "src/renderer/components/HistorySessionDetailsModal.tsx",
    160,
    11,
  ],
  [
    "BTN-017",
    "SITE-280eb4af821facb6-01",
    "LIVE-280eb4af821facb6",
    "src/renderer/components/HotkeyInput.tsx",
    236,
    9,
  ],
  [
    "BTN-018",
    "SITE-87619ea6d07f3f71-01",
    "LIVE-87619ea6d07f3f71",
    "src/renderer/components/KeyBinding.tsx",
    28,
    7,
  ],
  [
    "BTN-019",
    "SITE-651199d237ffba30-01",
    "LIVE-651199d237ffba30",
    "src/renderer/components/LogsPanel.tsx",
    332,
    9,
  ],
  [
    "BTN-020",
    "SITE-ee68f019086fec13-01",
    "LIVE-ee68f019086fec13",
    "src/renderer/components/LogsPanel.tsx",
    339,
    9,
  ],
  [
    "BTN-021",
    "SITE-160562f415b027b0-01",
    "LIVE-160562f415b027b0",
    "src/renderer/components/LogsPanel.tsx",
    346,
    9,
  ],
  [
    "BTN-022",
    "SITE-d65007f448e319e3-01",
    "LIVE-d65007f448e319e3",
    "src/renderer/components/ModelManagerDialog.tsx",
    195,
    11,
  ],
  [
    "BTN-023",
    "SITE-8efd38ea1923b96e-01",
    "LIVE-8efd38ea1923b96e",
    "src/renderer/components/ModelManagerDialog.tsx",
    208,
    11,
  ],
  [
    "BTN-024",
    "SITE-127de3fe78ab5130-01",
    "LIVE-127de3fe78ab5130",
    "src/renderer/components/ModelManagerDialog.tsx",
    220,
    11,
  ],
  [
    "BTN-025",
    "SITE-f60eff411c364b35-01",
    "LIVE-f60eff411c364b35",
    "src/renderer/components/ModelManagerDialog.tsx",
    233,
    13,
  ],
  [
    "BTN-026",
    "SITE-0746a7b30965f495-01",
    "LIVE-0746a7b30965f495",
    "src/renderer/components/ModelManagerDialog.tsx",
    269,
    19,
  ],
  [
    "BTN-027",
    "SITE-633f1fd0251401b0-01",
    "LIVE-633f1fd0251401b0",
    "src/renderer/components/ModelManagerDialog.tsx",
    285,
    29,
  ],
  [
    "BTN-028",
    "SITE-9f21d55c7f505842-01",
    "LIVE-9f21d55c7f505842",
    "src/renderer/components/ModelManagerDialog.tsx",
    342,
    29,
  ],
  [
    "BTN-029",
    "SITE-9002026bc34ffa46-01",
    "LIVE-9002026bc34ffa46",
    "src/renderer/components/ModelManagerDialog.tsx",
    424,
    17,
  ],
  [
    "BTN-030",
    "SITE-1e3298d4f9266486-01",
    "LIVE-1e3298d4f9266486",
    "src/renderer/components/ModelManagerDialog.tsx",
    430,
    17,
  ],
  [
    "BTN-031",
    "SITE-c5cf43d6355831cd-01",
    "LIVE-c5cf43d6355831cd",
    "src/renderer/components/ModelSelect.tsx",
    401,
    9,
  ],
  [
    "BTN-032",
    "SITE-b090e2e06d563ca1-01",
    "LIVE-b090e2e06d563ca1",
    "src/renderer/components/ModelSelect.tsx",
    430,
    11,
  ],
  [
    "BTN-033",
    "SITE-2a08bab807f4827c-01",
    "LIVE-2a08bab807f4827c",
    "src/renderer/components/ModelsPanel.tsx",
    145,
    15,
  ],
  [
    "BTN-034",
    "SITE-11c5b2991ad3b51c-01",
    "LIVE-11c5b2991ad3b51c",
    "src/renderer/components/MultiSelect/MultiSelect.tsx",
    97,
    7,
  ],
  [
    "BTN-035",
    "SITE-ccf412d5f92edaa5-01",
    "LIVE-ccf412d5f92edaa5",
    "src/renderer/components/ProfileManager.tsx",
    302,
    11,
  ],
  [
    "BTN-036",
    "SITE-1043b879f04ed634-01",
    "LIVE-1043b879f04ed634",
    "src/renderer/components/ProfileManager.tsx",
    313,
    11,
  ],
  [
    "BTN-037",
    "SITE-c294846159b41243-01",
    "LIVE-c294846159b41243",
    "src/renderer/components/ProfileManager.tsx",
    394,
    25,
  ],
  [
    "BTN-038",
    "SITE-d91594e76c50748b-01",
    "LIVE-d91594e76c50748b",
    "src/renderer/components/ProfileManager.tsx",
    403,
    23,
  ],
  [
    "BTN-039",
    "SITE-cc5a99cdd0e4e083-01",
    "LIVE-cc5a99cdd0e4e083",
    "src/renderer/components/ProfileManager.tsx",
    412,
    25,
  ],
  [
    "BTN-040",
    "SITE-44ec98a1456c2e2b-01",
    "LIVE-44ec98a1456c2e2b",
    "src/renderer/components/ProfileManager.tsx",
    473,
    13,
  ],
  [
    "BTN-041",
    "SITE-683af99c8cb20055-01",
    "LIVE-683af99c8cb20055",
    "src/renderer/components/ProfileManager.tsx",
    476,
    13,
  ],
  [
    "BTN-042",
    "SITE-ad2edd019e60a0d6-01",
    "LIVE-ad2edd019e60a0d6",
    "src/renderer/components/ProfileManager.tsx",
    517,
    13,
  ],
  [
    "BTN-043",
    "SITE-0af3b87cd5bb8153-01",
    "LIVE-0af3b87cd5bb8153",
    "src/renderer/components/ProfileManager.tsx",
    520,
    13,
  ],
  [
    "BTN-044",
    "SITE-44ec98a1456c2e2b-02",
    "LIVE-44ec98a1456c2e2b",
    "src/renderer/components/ProfileManager.tsx",
    559,
    13,
  ],
  [
    "BTN-045",
    "SITE-2e3deea96eeab13e-01",
    "LIVE-2e3deea96eeab13e",
    "src/renderer/components/ProfileManager.tsx",
    562,
    13,
  ],
  [
    "BTN-046",
    "SITE-714422f655317798-01",
    "LIVE-714422f655317798",
    "src/renderer/components/SearchInput.tsx",
    97,
    9,
  ],
  [
    "BTN-047",
    "SITE-7a0eeb22f487e232-01",
    "LIVE-7a0eeb22f487e232",
    "src/renderer/components/security/SettingSecurity.tsx",
    783,
    19,
  ],
  [
    "BTN-048",
    "SITE-a07754dc46b151d7-01",
    "LIVE-a07754dc46b151d7",
    "src/renderer/components/security/SettingSecurity.tsx",
    818,
    15,
  ],
  [
    "BTN-049",
    "SITE-cb0db4e945a10075-01",
    "LIVE-cb0db4e945a10075",
    "src/renderer/components/security/SettingSecurity.tsx",
    827,
    15,
  ],
  [
    "BTN-050",
    "SITE-bbae41b9c6f1244c-01",
    "LIVE-bbae41b9c6f1244c",
    "src/renderer/components/security/SettingSecurity.tsx",
    855,
    19,
  ],
  [
    "BTN-051",
    "SITE-7298c1eabb47d575-01",
    "LIVE-7298c1eabb47d575",
    "src/renderer/components/security/SettingSecurity.tsx",
    964,
    9,
  ],
  [
    "BTN-052",
    "SITE-5ed76a3061abfe96-01",
    "LIVE-5ed76a3061abfe96",
    "src/renderer/components/SegmentedControl.tsx",
    59,
    11,
  ],
  [
    "BTN-053",
    "SITE-88ae742d8852bef0-01",
    "LIVE-88ae742d8852bef0",
    "src/renderer/components/SettingAppearance.tsx",
    218,
    19,
  ],
  [
    "BTN-054",
    "SITE-55f9f9261938811f-01",
    "LIVE-55f9f9261938811f",
    "src/renderer/components/SettingCombos.tsx",
    596,
    11,
  ],
  [
    "BTN-055",
    "SITE-b4d6498956db6e60-01",
    "LIVE-b4d6498956db6e60",
    "src/renderer/components/SettingCombos.tsx",
    619,
    19,
  ],
  [
    "BTN-056",
    "SITE-6f3df21ff75ed986-01",
    "LIVE-6f3df21ff75ed986",
    "src/renderer/components/SettingCombos.tsx",
    766,
    23,
  ],
  [
    "BTN-057",
    "SITE-0ad396b763c76526-01",
    "LIVE-0ad396b763c76526",
    "src/renderer/components/SettingCombos.tsx",
    805,
    25,
  ],
  [
    "BTN-058",
    "SITE-e91f79a1dc111b76-01",
    "LIVE-e91f79a1dc111b76",
    "src/renderer/components/SettingCombos.tsx",
    991,
    33,
  ],
  [
    "BTN-059",
    "SITE-0a0f4fe3d0a20ff3-01",
    "LIVE-0a0f4fe3d0a20ff3",
    "src/renderer/components/SettingCombos.tsx",
    1056,
    33,
  ],
  [
    "BTN-060",
    "SITE-8f7b579c9d73d0b8-01",
    "LIVE-8f7b579c9d73d0b8",
    "src/renderer/components/SettingCombos.tsx",
    1116,
    23,
  ],
  [
    "BTN-061",
    "SITE-926fa004e42b7a00-01",
    "LIVE-926fa004e42b7a00",
    "src/renderer/components/SettingCombos.tsx",
    1134,
    9,
  ],
  [
    "BTN-062",
    "SITE-06215a210bdd05e2-01",
    "LIVE-06215a210bdd05e2",
    "src/renderer/components/SettingCorrection.tsx",
    566,
    17,
  ],
  [
    "BTN-063",
    "SITE-f5402dfcf4fee3a5-01",
    "LIVE-f5402dfcf4fee3a5",
    "src/renderer/components/SettingCorrection.tsx",
    577,
    23,
  ],
  [
    "BTN-064",
    "SITE-bde9549af4a350c5-01",
    "LIVE-bde9549af4a350c5",
    "src/renderer/components/SettingCorrection.tsx",
    632,
    17,
  ],
  [
    "BTN-065",
    "SITE-08e44d45436b3756-01",
    "LIVE-08e44d45436b3756",
    "src/renderer/components/SettingCorrection.tsx",
    640,
    17,
  ],
  [
    "BTN-066",
    "SITE-e63782ceff911c3b-01",
    "LIVE-e63782ceff911c3b",
    "src/renderer/components/SettingCorrection.tsx",
    649,
    17,
  ],
  [
    "BTN-067",
    "SITE-9db7368fb64abbde-01",
    "LIVE-9db7368fb64abbde",
    "src/renderer/components/SettingCorrection.tsx",
    706,
    17,
  ],
  [
    "BTN-068",
    "SITE-e39b3edae2c49a06-01",
    "LIVE-e39b3edae2c49a06",
    "src/renderer/components/SettingCorrection.tsx",
    740,
    17,
  ],
  [
    "BTN-069",
    "SITE-734dca00fcfe6f2b-01",
    "LIVE-734dca00fcfe6f2b",
    "src/renderer/components/SettingCorrection.tsx",
    891,
    9,
  ],
  [
    "BTN-070",
    "SITE-8786a1d170bd7f9e-01",
    "LIVE-8786a1d170bd7f9e",
    "src/renderer/components/SettingGeneral.tsx",
    803,
    11,
  ],
  [
    "BTN-071",
    "SITE-ab3464966ef4fd6f-01",
    "LIVE-ab3464966ef4fd6f",
    "src/renderer/components/SettingGeneral.tsx",
    815,
    13,
  ],
  [
    "BTN-072",
    "SITE-ec23b97a33501d22-01",
    "LIVE-ec23b97a33501d22",
    "src/renderer/components/SettingGeneral.tsx",
    859,
    15,
  ],
  [
    "BTN-073",
    "SITE-256e5d83c8301cab-01",
    "LIVE-256e5d83c8301cab",
    "src/renderer/components/SettingGeneral.tsx",
    866,
    15,
  ],
  [
    "BTN-074",
    "SITE-9247482e3cdb7e60-01",
    "LIVE-9247482e3cdb7e60",
    "src/renderer/components/SettingGeneral.tsx",
    973,
    9,
  ],
  [
    "BTN-075",
    "SITE-f3c8ca23590954fc-01",
    "LIVE-f3c8ca23590954fc",
    "src/renderer/components/SettingPromptGen.tsx",
    277,
    17,
  ],
  [
    "BTN-076",
    "SITE-f3f343d2e0482049-01",
    "LIVE-f3f343d2e0482049",
    "src/renderer/components/SettingPromptGen.tsx",
    297,
    17,
  ],
  [
    "BTN-077",
    "SITE-9a95b2a0a2976ea2-01",
    "LIVE-9a95b2a0a2976ea2",
    "src/renderer/components/SettingPromptGen.tsx",
    375,
    9,
  ],
  [
    "BTN-078",
    "SITE-7a4d7f0c17930e52-01",
    "LIVE-7a4d7f0c17930e52",
    "src/renderer/components/SettingPromptGen.tsx",
    376,
    9,
  ],
  [
    "BTN-079",
    "SITE-51fa2209ce726901-01",
    "LIVE-51fa2209ce726901",
    "src/renderer/components/SettingsIcon.tsx",
    29,
    5,
  ],
  [
    "BTN-080",
    "SITE-6cdab9131694974b-01",
    "LIVE-6cdab9131694974b",
    "src/renderer/components/SettingsModal.tsx",
    237,
    17,
  ],
  [
    "BTN-081",
    "SITE-9d17cded211ec092-01",
    "LIVE-9d17cded211ec092",
    "src/renderer/components/SettingsModal.tsx",
    269,
    13,
  ],
  [
    "BTN-082",
    "SITE-9c54ed42200fe3d9-01",
    "LIVE-9c54ed42200fe3d9",
    "src/renderer/components/SettingTabBtn.tsx",
    31,
    5,
  ],
  [
    "BTN-083",
    "SITE-74f31be94cd6762e-01",
    "LIVE-74f31be94cd6762e",
    "src/renderer/components/SettingUpdates.tsx",
    290,
    11,
  ],
  [
    "BTN-084",
    "SITE-e61938bf5f5c4c72-01",
    "LIVE-e61938bf5f5c4c72",
    "src/renderer/components/SettingUpdates.tsx",
    315,
    11,
  ],
  [
    "BTN-085",
    "SITE-6287809958da4329-01",
    "LIVE-6287809958da4329",
    "src/renderer/components/SettingUpdates.tsx",
    343,
    13,
  ],
  [
    "BTN-086",
    "SITE-b63147011cdd7d95-01",
    "LIVE-b63147011cdd7d95",
    "src/renderer/components/SettingUpdates.tsx",
    360,
    15,
  ],
  [
    "BTN-087",
    "SITE-a26b7fe139c9d84f-01",
    "LIVE-a26b7fe139c9d84f",
    "src/renderer/components/SettingUpdates.tsx",
    408,
    15,
  ],
  [
    "BTN-088",
    "SITE-80ffd1dc8ad54d44-01",
    "LIVE-80ffd1dc8ad54d44",
    "src/renderer/components/SettingUpdates.tsx",
    422,
    15,
  ],
  [
    "BTN-089",
    "SITE-9c585d8d9f18a3c9-01",
    "LIVE-9c585d8d9f18a3c9",
    "src/renderer/components/SettingUpdates.tsx",
    436,
    15,
  ],
  [
    "BTN-090",
    "SITE-ddaf1f50cb9096b7-01",
    "LIVE-ddaf1f50cb9096b7",
    "src/renderer/components/SettingUpdates.tsx",
    448,
    13,
  ],
  [
    "BTN-091",
    "SITE-10ab31c36b6ab05f-01",
    "LIVE-10ab31c36b6ab05f",
    "src/renderer/components/SettingUpdates.tsx",
    463,
    13,
  ],
  [
    "BTN-092",
    "SITE-eace093c7b210e01-01",
    "LIVE-eace093c7b210e01",
    "src/renderer/components/SettingUpdates.tsx",
    559,
    13,
  ],
  [
    "BTN-093",
    "SITE-48692e6a224877eb-01",
    "LIVE-48692e6a224877eb",
    "src/renderer/components/SettingUpdates.tsx",
    590,
    13,
  ],
  [
    "BTN-094",
    "SITE-dd99bd06677258d9-01",
    "LIVE-dd99bd06677258d9",
    "src/renderer/components/SettingUpdates.tsx",
    601,
    13,
  ],
  [
    "BTN-095",
    "SITE-b7321e620d7c0818-01",
    "LIVE-b7321e620d7c0818",
    "src/renderer/components/Tooltip.tsx",
    126,
    5,
  ],
  [
    "BTN-096",
    "SITE-c58b9c9b309ad842-01",
    "LIVE-c58b9c9b309ad842",
    "src/renderer/components/TrashButton.tsx",
    27,
    5,
  ],
  [
    "BTN-097",
    "SITE-27a25e9d6f4be04e-01",
    "LIVE-27a25e9d6f4be04e",
    "src/renderer/components/usage/OpenAIUsagePanel.tsx",
    136,
    11,
  ],
  [
    "BTN-098",
    "SITE-97dc80e57cb0f60d-01",
    "LIVE-97dc80e57cb0f60d",
    "src/renderer/components/usage/OpenAIUsagePanel.tsx",
    169,
    9,
  ],
  [
    "BTN-099",
    "SITE-76af85c45e62ce78-01",
    "LIVE-76af85c45e62ce78",
    "src/renderer/components/usage/OpenRouterUsagePanel.tsx",
    101,
    11,
  ],
  [
    "BTN-100",
    "SITE-912a00c5d8482e2d-01",
    "LIVE-912a00c5d8482e2d",
    "src/renderer/components/usage/OpenRouterUsagePanel.tsx",
    135,
    9,
  ],
  [
    "BTN-101",
    "SITE-778b2742a9160e21-01",
    "LIVE-778b2742a9160e21",
    "src/renderer/components/usage/UsagePanel.tsx",
    117,
    13,
  ],
  [
    "BTN-102",
    "SITE-644914ca3cd89152-01",
    "LIVE-644914ca3cd89152",
    "src/renderer/components/usage/UsagePanel.tsx",
    165,
    19,
  ],
  [
    "BTN-103",
    "SITE-dd52646c1df92f43-01",
    "LIVE-dd52646c1df92f43",
    "src/renderer/CorrectionResultWindow/index.tsx",
    62,
    9,
  ],
  [
    "BTN-104",
    "SITE-c578bab3921699b6-01",
    "LIVE-c578bab3921699b6",
    "src/renderer/MainWindow/PageRail.tsx",
    55,
    13,
  ],
  [
    "BTN-105",
    "SITE-6f09565f12836af0-01",
    "LIVE-6f09565f12836af0",
    "src/renderer/MainWindow/PageRail.tsx",
    79,
    7,
  ],
  [
    "BTN-106",
    "SITE-4fb2c8e65fa0cb81-01",
    "LIVE-4fb2c8e65fa0cb81",
    "src/renderer/TrayWindow/components/TrayProviderSummary.tsx",
    214,
    17,
  ],
  [
    "BTN-107",
    "SITE-d416430380d4193d-01",
    "LIVE-d416430380d4193d",
    "src/renderer/TrayWindow/components/TrayProviderSummary.tsx",
    240,
    13,
  ],
  [
    "BTN-108",
    "SITE-b1110c865d47f47f-01",
    "LIVE-b1110c865d47f47f",
    "src/renderer/TrayWindow/components/TrayToolbar.tsx",
    23,
    3,
  ],
] as const;

const contractConsumer = ([
  id,
  stableId,
  semanticId,
  file,
  line,
  column,
]: readonly [
  string,
  string,
  string,
  string,
  number,
  number,
]): ChecklistConsumer => ({
  column,
  file,
  id,
  line,
  semanticId,
  stableId,
});
const expectedButtonConsumers = consumerContractRows.map(contractConsumer);
const consumerContractSha256 =
  "3fe7fc2c774f3de41aac1f83104feff24e1c45992a86e021791aa4bac8f2e911";

const compareConsumers = (
  left: ButtonConsumer,
  right: ButtonConsumer,
): number =>
  left.file.localeCompare(right.file) ||
  left.line - right.line ||
  left.column - right.column;

export { scanRenderer, sha256 };

describe("renderer Button source guard", () => {
  it("rejects native button evasions and every PrimaryButton reference", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import { createElement as h } from "react";',
        'import { PrimaryButton as Legacy } from "./PrimaryButton";',
        'const Native = "button";',
        "const Alias = Native;",
        "const render = h;",
        'const Elements = { button: "button" };',
        "const Example = () => <><Alias /><Elements.button /><Legacy /></>;",
        'render("button", null);',
      ].join("\n"),
    );

    expect(result.findings.map(({ kind }) => kind)).toEqual(
      expect.arrayContaining([
        "native JSX alias",
        "namespaced native JSX",
        'createElement("button")',
        "PrimaryButton",
      ]),
    );
    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("detects proven JSX property aliases using TypeScript property-access syntax", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Elements = { button: "button" };',
        "const Example = () => <Elements.button />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "namespaced native JSX"),
    ).toHaveLength(1);
    expect(result.findings[0]?.detail).toBe("<Elements.button>");
  });

  it("resolves native-tag and createElement aliases in their lexical scope", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import { createElement as h } from "react";',
        'const Native = "button";',
        "const NativeFactory = h;",
        "const Outer = () => <Native />;",
        "const Inner = () => {",
        "  const Native = () => <span />;",
        "  const NativeFactory = () => null;",
        '  return <>{<Native />}{NativeFactory("button", null)}</>;',
        "};",
      ].join("\n"),
    );

    expect(
      result.findings.filter(
        ({ kind }) =>
          kind === "native JSX alias" || kind === 'createElement("button")',
      ),
    ).toHaveLength(1);
    expect(result.findings[0]?.detail).toBe("<Native>");
  });

  it("rejects native-tag aliases passed to createElement", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import { createElement } from "react";',
        'const Native = "button";',
        "createElement(Native, null);",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("normalizes TypeScript wrappers and computed createElement aliases", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import * as React from "react";',
        'const Elements = { button: "button" } as const;',
        'const Native = "button" as const;',
        'const h = React["createElement"] as typeof React.createElement;',
        "const Example = () => <><Elements.button /><Native /></>;",
        "h(Native, null);",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "namespaced native JSX"),
    ).toHaveLength(1);
    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("keeps loop bindings in their lexical scope", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Native = "button";',
        "const Before = () => <Native />;",
        "for (const Native of components) {",
        "  const InsideLoop = () => <Native />;",
        "}",
        "const After = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(2);
    expect(result.findings.map(({ detail }) => detail)).toEqual([
      "<Native>",
      "<Native>",
    ]);
  });

  it("treats destructured parameters as shadowing bindings", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Native = "button";',
        "const WithObjectParameter = ({ Native }) => <Native />;",
        "const WithArrayParameter = ([Native]) => <Native />;",
        "const Outer = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
    expect(result.findings[0]?.detail).toBe("<Native>");
  });

  it("hoists var bindings to their containing function scope", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Native = "button";',
        "function Example() {",
        "  if (enabled) {",
        "    var Native = Span;",
        "  }",
        "  return <Native />;",
        "}",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toEqual([]);
  });

  it("keeps switch lexical bindings out of their parent scope", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Native = "button";',
        "const Before = () => <Native />;",
        "switch (value) {",
        "  case 1:",
        "    const Native = Span;",
        "    const Inside = () => <Native />;",
        "    break;",
        "}",
        "const After = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(2);
  });

  it("resolves destructured native-tag value aliases", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Elements = { button: "button" } as const;',
        "const { button: Native } = Elements;",
        "const Example = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
  });

  it("resolves array-destructured native-tag value aliases", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const [Native] = ["button"] as const;',
        "const Example = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
  });

  it("resolves computed native-tag values passed to createElement", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import * as React from "react";',
        'const Elements = { button: "button" } as const;',
        'React.createElement(Elements["button"], null);',
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("resolves object-destructured createElement factory aliases", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import * as React from "react";',
        "const { createElement: h } = React;",
        'h("button", null);',
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("resolves BindingElement defaults and nested native property chains", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const [Native = "button"] = [];',
        'const Elements = { controls: { button: "button" } } as const;',
        "const Example = () => <><Native /><Elements.controls.button /></>;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
    expect(
      result.findings.filter(({ kind }) => kind === "namespaced native JSX"),
    ).toHaveLength(1);
  });

  it("uses BindingElement defaults for explicitly undefined values", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const [Native = "button"] = [undefined];',
        'const { button: AlsoNative = "button" } = { button: undefined };',
        "const Example = () => <><Native /><AlsoNative /></>;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(2);
  });

  it("resolves computed literal and object-rest native properties", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Elements = { ["button"]: "button" } as const;',
        'const { ...Rest } = { button: "button" } as const;',
        "const Example = () => <><Elements.button /><Rest.button /></>;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "namespaced native JSX"),
    ).toHaveLength(2);
  });

  it("counts arbitrary object values and nested member aliases to Button", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import { Button } from "./Button";',
        "const Controls = { save: Button };",
        "const { save: Shared } = Controls;",
        "const UI = { Controls: { Button } };",
        "const Example = () => <><Shared /><UI.Controls.Button /></>;",
      ].join("\n"),
    );

    expect(result.buttonConsumers).toHaveLength(2);
    expect(result.buttonConsumers.map(({ line }) => line)).toEqual([5, 5]);
  });

  it("preserves an initialized var binding across initializer-free redeclarations", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'var Native = "button";',
        "var Native;",
        "const Example = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
  });

  it("counts Button destructured from a proven namespace as a consumer", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import * as UI from "./Button";',
        "const { Button: Shared } = UI;",
        "const Extra = () => <Shared />;",
      ].join("\n"),
    );

    expect(result.buttonConsumers).toHaveLength(1);
    expect(result.buttonConsumers[0]).toMatchObject({
      file: "fixture.tsx",
      line: 3,
    });
  });

  it("rejects dynamic import and CommonJS require PrimaryButton paths", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'void import("./PrimaryButton.test");',
        'require("./PrimaryButton.test");',
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "PrimaryButton"),
    ).toHaveLength(2);
  });

  it("keeps a named class expression binding inside the class scope", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Native = "button";',
        "const Example = class Native {",
        "  render() {",
        "    return <Native />;",
        "  }",
        "};",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toEqual([]);
  });

  it("recognizes dotted PrimaryButton paths and imports", () => {
    expect(
      isPrimaryButtonModule("src/renderer/components/PrimaryButton.test.ts"),
    ).toBe(true);
    expect(
      isPrimaryButtonModule(String.raw`src\renderer\PrimaryButton.test.tsx`),
    ).toBe(true);
    expect(
      isPrimaryButtonModule("src/renderer/components/NotPrimaryButton.test.ts"),
    ).toBe(false);

    const result = scanSource("fixture.tsx", 'import "./PrimaryButton.test";');
    expect(
      result.findings.filter(({ kind }) => kind === "PrimaryButton"),
    ).toHaveLength(1);
  });

  it("resolves native tags from parameter defaults", () => {
    const result = scanSource(
      "fixture.tsx",
      'const Example = (Native = "button") => <Native />;',
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
  });

  it("uses the latest assignment when resolving native-tag aliases", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        "let Native = Span;",
        'Native = "button";',
        "const Example = () => <Native />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
  });

  it("uses last-write object spread properties for native JSX aliases", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'const Elements = { button: Span, ...{ button: "button" } };',
        "const Example = () => <Elements.button />;",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "namespaced native JSX"),
    ).toHaveLength(1);
  });

  it("treats static template literals as native button values", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import * as React from "react";',
        "const Native = `button`;",
        "const Example = () => <Native />;",
        "React.createElement(`button`, null);",
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "native JSX alias"),
    ).toHaveLength(1);
    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("resolves createElement factories stored under object properties", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'import * as React from "react";',
        "const Factories = { render: React.createElement };",
        'Factories.render("button", null);',
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === 'createElement("button")'),
    ).toHaveLength(1);
  });

  it("rejects PrimaryButton re-export module paths", () => {
    const result = scanSource(
      "fixture.tsx",
      [
        'export * from "./PrimaryButton";',
        'export { default as Legacy } from "./PrimaryButton.test";',
      ].join("\n"),
    );

    expect(
      result.findings.filter(({ kind }) => kind === "PrimaryButton"),
    ).toHaveLength(2);
  });

  it("changes a consumer identity for semantic substitutions at a stable location", () => {
    const scanConsumer = (attributes: string): ButtonConsumer | undefined =>
      scanSource(
        "fixture.tsx",
        [
          'import { Button } from "./Button";',
          `const Example = () => <Button ${attributes}>Save</Button>;`,
        ].join("\n"),
      ).buttonConsumers[0];
    const baseline = scanConsumer(
      'variant="primary" type="button" onClick={save} aria-label="Save" disabled={busy} className="h-8"',
    );

    expect(baseline).toHaveProperty("semanticId");
    for (const mutation of [
      'variant="primary" type="button" onClick={remove} aria-label="Save" disabled={busy} className="h-8"',
      'variant="destructive" type="button" onClick={save} aria-label="Save" disabled={busy} className="h-8"',
      'variant="primary" type="button" onClick={save} aria-label="Remove" disabled={busy} className="h-8"',
      'variant="primary" type="submit" onClick={save} aria-label="Save" disabled={busy} className="h-8"',
      'variant="primary" type="button" onClick={save} aria-label="Save" disabled={ready} className="h-8"',
      'variant="primary" type="button" onClick={save} aria-label="Save" disabled={busy} className="w-8"',
    ]) {
      expect(scanConsumer(mutation)).not.toEqual(baseline);
    }
  });

  it("changes every one of the 108 live identities under a stable-coordinate mutation", async () => {
    const sourceByFile = new Map<string, string>();
    let mutatedIdentityCount = 0;

    for (const expected of expectedButtonConsumers) {
      let source = sourceByFile.get(expected.file);
      if (!source) {
        source = await readFile(
          path.join(repositoryRoot, expected.file),
          "utf8",
        );
        sourceByFile.set(expected.file, source);
      }
      const lines = source.split("\n");
      const precedingLines = lines.slice(0, expected.line - 1);
      const offset =
        precedingLines.reduce((total, line) => total + line.length + 1, 0) +
        expected.column -
        1;
      expect(source.slice(offset, offset + "<Button".length)).toBe("<Button");

      const mutatedSource =
        source.slice(0, offset + "<Button".length) +
        ` data-card08-mutation="${expected.id}"` +
        source.slice(offset + "<Button".length);
      const mutatedConsumer = scanSource(
        expected.file,
        mutatedSource,
      ).buttonConsumers.find(
        ({ column, file, line }) =>
          file === expected.file &&
          line === expected.line &&
          column === expected.column,
      );

      expect(mutatedConsumer).toBeDefined();
      expect(mutatedConsumer?.semanticId).not.toBe(expected.semanticId);
      mutatedIdentityCount += 1;
    }

    expect(mutatedIdentityCount).toBe(108);
  });

  it("allows the shared native leaf and the exact 108-consumer migration inventory", async () => {
    const result = await scanRenderer();
    const locations = expectedButtonConsumers.map(
      ({ file, line, column }) => `${file}:${line}:${column}`,
    );

    expect(expectedButtonConsumers).toHaveLength(108);
    expect(sha256(JSON.stringify(expectedButtonConsumers))).toBe(
      consumerContractSha256,
    );
    expect(expectedButtonConsumers.map(({ id }) => id)).toEqual(
      Array.from(
        { length: 108 },
        (_, index) => `BTN-${String(index + 1).padStart(3, "0")}`,
      ),
    );
    expect(
      new Set(expectedButtonConsumers.map(({ stableId }) => stableId)).size,
    ).toBe(108);
    expect(new Set(locations).size).toBe(108);
    expect(result.findings).toEqual([]);
    expect(result.sourceFiles.filter(isPrimaryButtonModule)).toEqual([]);
    expect(result.nativeLeaves).toHaveLength(1);
    expect(result.nativeLeaves[0]).toMatchObject({
      file: buttonLeafPath,
      kind: "native JSX",
      detail: nativeButtonTag,
    });
    expect([...result.buttonConsumers].sort(compareConsumers)).toEqual(
      [...expectedButtonConsumers]
        .sort(compareConsumers)
        .map(({ file, line, column, semanticId }) => ({
          column,
          file,
          line,
          semanticId,
        })),
    );
  });

  it.runIf(process.env.REGEN_BUTTON_CONTRACT === "1")(
    "regenerates consumer contract artifact",
    async () => {
      const { writeFile, mkdir } = await import("node:fs/promises");
      const result = await scanRenderer();
      const sorted = [...result.buttonConsumers].sort(compareConsumers);
      // Different dialogs can share the exact same Cancel button props.
      const occurrences = new Map<string, number>();
      const rows = sorted.map((consumer, index) => {
        const hash = consumer.semanticId.replace(/^LIVE-/, "");
        const occurrence = (occurrences.get(hash) ?? 0) + 1;
        occurrences.set(hash, occurrence);
        return [
          `BTN-${String(index + 1).padStart(3, "0")}`,
          `SITE-${hash}-${String(occurrence).padStart(2, "0")}`,
          consumer.semanticId,
          consumer.file,
          consumer.line,
          consumer.column,
        ] as const;
      });
      const consumers = rows.map(contractConsumer);
      await mkdir(".scratch", { recursive: true });
      await writeFile(
        ".scratch/button-contract.json",
        JSON.stringify(
          { rows, sha256: sha256(JSON.stringify(consumers)) },
          null,
          2,
        ),
      );
      expect(rows.length).toBeGreaterThan(0);
    },
  );
});
