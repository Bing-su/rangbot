import ts from "typescript";
import { z } from "zod";

import { type Source, literal, location, objects, parseSource, properties } from "./static-source";

const triggerMessageSchema = z.strictObject({
  trigger: z.string().min(1),
  output: z.string().min(1),
  values: z.record(z.string(), z.strictObject({ en: z.string(), ko: z.string() })).default({}),
});

type TriggerMessage = { key: string; en: string; ko: string; path: string; line: number };

const selectedOutput = (output: ts.ObjectLiteralExpression, key: string): ts.Expression => {
  let selected: ts.Expression | undefined;
  for (const property of output.properties) {
    if (ts.isSpreadAssignment(property)) {
      // A later spread could overwrite the selected value; an earlier one cannot.
      if (selected !== undefined) {
        throw new Error(`Spread may shadow ${key}`);
      }
      continue;
    }
    if (!ts.isPropertyAssignment(property) || ts.isComputedPropertyName(property.name)) {
      throw new Error("Computed output members require an explicit implementation");
    }
    const name = ts.isIdentifier(property.name) ? property.name.text : literal(property.name);
    if (name === key) {
      if (selected !== undefined) {
        throw new Error(`Duplicate output: ${key}`);
      }
      selected = property.initializer;
    }
  }
  if (selected === undefined) {
    throw new Error(`Missing output: ${key}`);
  }
  return selected;
};

// Extract selected literals without evaluating callbacks or imported output-string spreads.
const extractTriggerMessages = (
  source: Source,
  selections: Record<string, z.infer<typeof triggerMessageSchema>>,
): TriggerMessage[] => {
  const candidates = objects(parseSource(source)),
    entries = Object.entries(selections).map(([key, selection]) => {
      const matches = candidates.filter((node) =>
        node.properties.some(
          (property) =>
            ts.isPropertyAssignment(property) &&
            (ts.isIdentifier(property.name) || ts.isStringLiteral(property.name)) &&
            property.name.text === "id" &&
            ts.isStringLiteral(property.initializer) &&
            property.initializer.text === selection.trigger,
        ),
      );
      const [trigger] = matches;
      if (matches.length !== 1 || trigger === undefined) {
        throw new Error(`Expected one trigger: ${selection.trigger}`);
      }
      const output = properties(trigger).find(({ name }) => name === "outputStrings")?.value;
      if (output === undefined || !ts.isObjectLiteralExpression(output)) {
        throw new Error(`${selection.trigger}: outputStrings must be a literal object`);
      }
      const selected = selectedOutput(output, selection.output),
        texts = z.object({ en: z.string().min(1), ko: z.string().min(1) }).parse(literal(selected)),
        render = (locale: "en" | "ko") => {
          const converted = texts[locale].replaceAll(/\$\{([^}]+)\}/g, (_, name: string) => {
            if (!/^[A-Za-z][A-Za-z0-9]*$/.test(name)) {
              throw new Error(`Computed interpolation: ${name}`);
            }
            return selection.values[name]?.[locale] ?? `{{${name}}}`;
          });
          if (converted.includes("${")) {
            throw new Error(`Unsupported interpolation: ${texts[locale]}`);
          }
          return converted;
        };
      const origin = location(selected);
      return { key, en: render("en"), ko: render("ko"), path: origin.path, line: origin.line };
    });
  return entries;
};

export { extractTriggerMessages, triggerMessageSchema };
