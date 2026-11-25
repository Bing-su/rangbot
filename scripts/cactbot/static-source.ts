import ts from "typescript";
import { z } from "zod";

type Source = { path: string; source: string };
type SourceLocation = { path: string; line: number };
type Property = { name: string; value: ts.Expression };
type StaticLiteral = string | number | boolean | StaticLiteral[] | { [key: string]: StaticLiteral };
type ExtractedValue = { kind: "literal"; value: StaticLiteral } | { kind: "code"; reason: string };

const numericLiteral = z.number();

const unwrap = (node: ts.Expression): ts.Expression => {
  if (
    ts.isParenthesizedExpression(node) ||
    ts.isAsExpression(node) ||
    ts.isSatisfiesExpression(node)
  ) {
    return unwrap(node.expression);
  }
  return node;
};

const parseSource = ({ path, source }: Source): ts.SourceFile => {
  const file = ts.createSourceFile(path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS),
    options = {
      target: ts.ScriptTarget.ES2022,
      module: ts.ModuleKind.ESNext,
      noLib: true,
      noResolve: true,
      noEmit: true,
    },
    // Inspect one in-memory source without resolving imports or emitting unused JavaScript.
    host = { ...ts.createCompilerHost(options), getSourceFile: () => file },
    program = ts.createProgram([path], options, host),
    errors = program.getSyntacticDiagnostics(file);
  if (errors.length > 0) {
    throw new Error(
      ts.flattenDiagnosticMessageText(errors[0]?.messageText ?? "Invalid TypeScript", "\n"),
    );
  }
  return file;
};

const propertyName = (name: ts.PropertyName): string => {
  if (ts.isIdentifier(name) || ts.isStringLiteral(name) || ts.isNumericLiteral(name)) {
    return name.text;
  }
  throw new Error("Computed property names require an explicit implementation");
};

const properties = (node: ts.ObjectLiteralExpression): Property[] => {
  const entries = node.properties.map((property) => {
    if (!ts.isPropertyAssignment(property)) {
      throw new Error(`Object member requires review: ${property.getText()}`);
    }
    return { name: propertyName(property.name), value: property.initializer };
  });
  if (new Set(entries.map(({ name }) => name)).size !== entries.length) {
    throw new Error("Duplicate object properties cannot be extracted without losing meaning");
  }
  return entries;
};

// Evaluate literals only; imported modules and callbacks must never run during inspection.
const literal = (node: ts.Node): StaticLiteral => {
  if (
    ts.isParenthesizedExpression(node) ||
    ts.isAsExpression(node) ||
    ts.isSatisfiesExpression(node)
  ) {
    return literal(node.expression);
  }
  if (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) {
    return node.text;
  }
  if (ts.isNumericLiteral(node)) {
    return Number(node.text);
  }
  if (node.kind === ts.SyntaxKind.TrueKeyword || node.kind === ts.SyntaxKind.FalseKeyword) {
    return node.kind === ts.SyntaxKind.TrueKeyword;
  }
  if (ts.isPrefixUnaryExpression(node) && node.operator === ts.SyntaxKind.MinusToken) {
    const operand = numericLiteral.safeParse(literal(node.operand));
    if (operand.success) {
      return -operand.data;
    }
  }
  if (ts.isArrayLiteralExpression(node)) {
    return node.elements.map(literal);
  }
  if (ts.isObjectLiteralExpression(node)) {
    return Object.fromEntries(properties(node).map(({ name, value }) => [name, literal(value)]));
  }
  throw new Error(`Static extraction cannot evaluate ${ts.SyntaxKind[node.kind]}`);
};

const objects = (file: ts.SourceFile): ts.ObjectLiteralExpression[] => {
  const found: ts.ObjectLiteralExpression[] = [];
  const visit = (node: ts.Node) => {
    if (ts.isObjectLiteralExpression(node)) {
      found.push(node);
    }
    ts.forEachChild(node, visit);
  };
  visit(file);
  return found;
};

const location = (node: ts.Node): SourceLocation => {
  const file = node.getSourceFile();
  return {
    path: file.fileName,
    line: file.getLineAndCharacterOfPosition(node.getStart()).line + 1,
  };
};

const inspectValue = (node: ts.Node): ExtractedValue => {
  try {
    return { kind: "literal" as const, value: literal(node) };
  } catch (error) {
    return {
      kind: "code" as const,
      reason: error instanceof Error ? error.message : String(error),
    };
  }
};

export { inspectValue, literal, location, objects, parseSource, properties, unwrap };
export type { ExtractedValue, Property, Source, SourceLocation, StaticLiteral };
