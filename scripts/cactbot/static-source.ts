import path from "node:path";

import type * as ts from "typescript/ast";
import { ScriptTarget, SyntaxKind } from "typescript/ast";
import * as ast from "typescript/ast/is";
import { createFileSystem } from "typescript/fs";
import { API, ModuleKind, flattenDiagnosticMessage } from "typescript/sync";
import { z } from "zod";

type Source = { path: string; source: string };
type SourceLocation = { path: string; line: number };
type Property = { name: string; value: ts.Expression };
type StaticLiteral = string | number | boolean | StaticLiteral[] | { [key: string]: StaticLiteral };
type ExtractedValue = { kind: "literal"; value: StaticLiteral } | { kind: "code"; reason: string };

const numericLiteral = z.number();
const sourcePaths = new WeakMap<ts.SourceFile, string>();

const unwrap = (node: ts.Expression): ts.Expression => {
  if (
    ast.isParenthesizedExpression(node) ||
    ast.isAsExpression(node) ||
    ast.isSatisfiesExpression(node)
  ) {
    return unwrap(node.expression);
  }
  return node;
};

const parseSources = (sources: ReadonlyMap<string, string>): Map<string, ts.SourceFile | Error> => {
  if (sources.size === 0) {
    return new Map();
  }
  const files = [...sources].map(([sourcePath, source], index) => ({
    sourcePath,
    source,
    fileName: path.resolve(`cactbot-source-${index}.ts`),
  }));
  using api = new API();
  // Supply only the requested text. The importer reports syntax errors and never emits or runs it.
  using snapshot = api.createSnapshot({
    fileSystem: createFileSystem(files.map(({ fileName, source }) => [fileName, source])),
    createPrograms: [
      {
        rootFiles: files.map(({ fileName }) => fileName),
        compilerOptions: {
          target: ScriptTarget.ES2022,
          module: ModuleKind.ESNext,
          noLib: true,
          noResolve: true,
          noEmit: true,
          types: [],
        },
      },
    ],
  });
  using program = snapshot.operation.createdPrograms[0];
  return new Map(
    files.map(({ sourcePath, fileName }): [string, ts.SourceFile | Error] => {
      const error = program.getSyntacticDiagnostics(fileName)[0];
      if (error !== undefined) {
        return [sourcePath, new Error(flattenDiagnosticMessage(error, "\n"))];
      }
      const file = program.getSourceFile(fileName);
      if (file === undefined) {
        throw new Error(`TypeScript did not return the source for ${sourcePath}`);
      }
      sourcePaths.set(file, sourcePath);
      return [sourcePath, file];
    }),
  );
};

const parseSource = (source: Source): ts.SourceFile => {
  const file = parseSources(new Map([[source.path, source.source]])).get(source.path);
  if (file === undefined || file instanceof Error) {
    throw file ?? new Error(`TypeScript did not parse ${source.path}`);
  }
  return file;
};

const propertyName = (name: ts.PropertyName): string => {
  if (ast.isIdentifier(name) || ast.isStringLiteral(name) || ast.isNumericLiteral(name)) {
    return name.text;
  }
  throw new Error("Computed property names require an explicit implementation");
};

const properties = (node: ts.ObjectLiteralExpression): Property[] => {
  const entries = node.properties.map((property) => {
    if (!ast.isPropertyAssignment(property)) {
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
    ast.isParenthesizedExpression(node) ||
    ast.isAsExpression(node) ||
    ast.isSatisfiesExpression(node)
  ) {
    return literal(node.expression);
  }
  if (ast.isStringLiteral(node) || ast.isNoSubstitutionTemplateLiteral(node)) {
    return node.text;
  }
  if (ast.isNumericLiteral(node)) {
    return Number(node.text);
  }
  if (node.kind === SyntaxKind.TrueKeyword || node.kind === SyntaxKind.FalseKeyword) {
    return node.kind === SyntaxKind.TrueKeyword;
  }
  if (ast.isPrefixUnaryExpression(node) && node.operator === SyntaxKind.MinusToken) {
    const operand = numericLiteral.safeParse(literal(node.operand));
    if (operand.success) {
      return -operand.data;
    }
  }
  if (ast.isArrayLiteralExpression(node)) {
    return node.elements.map(literal);
  }
  if (ast.isObjectLiteralExpression(node)) {
    return Object.fromEntries(properties(node).map(({ name, value }) => [name, literal(value)]));
  }
  throw new Error(`Static extraction cannot evaluate ${SyntaxKind[node.kind]}`);
};

const objects = (file: ts.SourceFile): ts.ObjectLiteralExpression[] => {
  const found: ts.ObjectLiteralExpression[] = [];
  const visit = (node: ts.Node) => {
    if (ast.isObjectLiteralExpression(node)) {
      found.push(node);
    }
    node.forEachChild(visit);
  };
  visit(file);
  return found;
};

const location = (node: ts.Node): SourceLocation => {
  const file = node.getSourceFile();
  return {
    path: sourcePaths.get(file) ?? file.fileName,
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

export { inspectValue, literal, location, objects, parseSource, parseSources, properties, unwrap };
export type { ExtractedValue, Property, Source, SourceLocation, StaticLiteral };
