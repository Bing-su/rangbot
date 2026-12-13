import { stringify } from "smol-toml";
import type { SourceFile } from "typescript/ast";
import * as ast from "typescript/ast/is";
import { z } from "zod";

import {
  type Property,
  type SourceLocation,
  inspectValue,
  location,
  objects,
  properties,
} from "./static-source";

type MessageDraft = SourceLocation & {
  key: string;
  original: string;
  translations: Record<string, string>;
  variables: string[];
};
type MessageDiagnostic = SourceLocation & { key: string; original: string; reason: string };
type MessageExtraction = { messages: MessageDraft[]; diagnostics: MessageDiagnostic[] };

const translationsSchema = z.record(z.string(), z.string().min(1)),
  convertInterpolation = (message: string): string | undefined => {
    const converted = message.replaceAll(/\$\{(?<name>[A-Za-z][A-Za-z0-9_]*)\}/g, "{{$<name>}}");
    return converted.includes("${") ? undefined : converted;
  };

// Preserve original text and unresolved expressions; e.g. ${player.name} needs an author's decision.
const extractMessages = (entries: readonly Property[]): MessageExtraction => {
  const messages: MessageDraft[] = [],
    diagnostics: MessageDiagnostic[] = [];
  for (const { name: key, value } of entries) {
    const origin = { ...location(value), key, original: value.getText() },
      inspected = inspectValue(value),
      parsed = translationsSchema.safeParse(
        inspected.kind === "literal" ? inspected.value : undefined,
      );
    if (!parsed.success) {
      diagnostics.push({
        ...origin,
        reason: inspected.kind === "code" ? inspected.reason : "Expected literal locale strings",
      });
      continue;
    }
    const variables = [
      ...new Set(
        Object.values(parsed.data).flatMap((text) =>
          [...text.matchAll(/\$\{([^}]+)\}/g)].map((match) => match[1] ?? ""),
        ),
      ),
    ];
    messages.push({ ...origin, translations: parsed.data, variables });
    for (const locale of ["en", "ko"]) {
      const text = parsed.data[locale];
      if (text === undefined || convertInterpolation(text) === undefined) {
        diagnostics.push({
          ...origin,
          reason:
            text === undefined
              ? `Missing ${locale} text`
              : `Review ${locale} interpolation before catalog use`,
        });
      }
    }
  }
  return { messages, diagnostics };
};

const extractTriggerMessages = (file: SourceFile): MessageExtraction => {
  const messages: MessageDraft[] = [],
    diagnostics: MessageDiagnostic[] = [];
  for (const node of objects(file)) {
    const output = node.properties.find(
      (member) =>
        ast.isPropertyAssignment(member) &&
        (ast.isIdentifier(member.name) || ast.isStringLiteral(member.name)) &&
        member.name.text === "outputStrings",
    );
    if (output === undefined) {
      continue;
    }
    try {
      const fields = properties(node),
        id = fields.find(({ name }) => name === "id"),
        identity = id === undefined ? undefined : inspectValue(id.value),
        expression = fields.find(({ name }) => name === "outputStrings")?.value,
        triggerId =
          identity?.kind === "literal" ? z.string().safeParse(identity.value).data : undefined;
      if (
        triggerId === undefined ||
        expression === undefined ||
        !ast.isObjectLiteralExpression(expression)
      ) {
        throw new Error("Trigger id and outputStrings must be literal");
      }
      const extracted = extractMessages(
        properties(expression).map(({ name, value }) => ({
          name: `${triggerId}.${name}`,
          value,
        })),
      );
      messages.push(...extracted.messages);
      diagnostics.push(...extracted.diagnostics);
    } catch (error) {
      diagnostics.push({
        ...location(output),
        key: "outputStrings",
        original: output.getText(),
        reason: error instanceof Error ? error.message : String(error),
      });
    }
  }
  return { messages, diagnostics };
};

const resourceCatalog = (messages: readonly MessageDraft[], locale: "en" | "ko"): string => {
  const entries = messages.flatMap(({ key, translations }) => {
    const original = translations[locale],
      text = original === undefined ? undefined : convertInterpolation(original);
    return text === undefined ? [] : [[key, text] as const];
  });
  return stringify({ messages: Object.fromEntries(entries) });
};

export { extractMessages, extractTriggerMessages, resourceCatalog };
export type { MessageDraft, MessageExtraction };
