import ts from "typescript";
import { z } from "zod";

import {
  type ExtractedValue,
  type Source,
  type SourceLocation,
  inspectValue,
  location,
  objects,
  parseSource,
  properties,
  unwrap,
} from "./static-source";

type Field = SourceLocation & {
  name: string;
  source: string;
  implementation: string;
} & ExtractedValue;
type TriggerInspection = SourceLocation & { fields: Field[]; unresolved: string };
type TriggerSetInspection = { fields: Field[]; triggers: TriggerInspection[] };
type TimelineLine = SourceLocation & { source: string; status: "requires-conversion" };
type Resource = SourceLocation & { key: string; upstreamKey: string; en: string; ko: string };

const fieldGuidance = (name: string) => {
  switch (name) {
    case "id":
      return "Assign a stable encounter or trigger ID and preserve its source mapping; reject duplicate IDs.";
    case "zoneId":
      return "Resolve the source ZoneId constant against the pinned zone table; convert its numeric value to hexadecimal and verify territory routing.";
    case "type":
      return "Map the exact upstream event kind through the public authoring and parser contracts; verify producer field availability independently.";
    case "timelineFile":
      return "Resolve this path relative to the trigger module and account for every active timeline line in the KDL conversion.";
    case "delaySeconds":
    case "durationSeconds":
    case "suppressSeconds":
      return "Convert seconds to milliseconds without rounding away behavior; preserve default timing and test boundary instants and cancellation.";
    case "condition":
      return "Implement a pure condition with canonical event fields and explicit player identity; test self, other and unavailable identity.";
    case "run":
    case "preRun":
    case "initData":
      return "Keep mechanic state in the encounter; translate mutation to initialState/updateState/postRun and test reset, input order and incomplete evidence.";
    case "promise":
      return "Replace host calls with the public request/continuation contract; document required producer fields, timeout and missing-data behavior.";
    case "netRegex":
      return "Resolve referenced constants and expand finite ID alternatives; preserve source predicates and reject unavailable fields instead of dropping them.";
    case "timelineReplace":
      return "Apply ordered display replacements to catalog labels; keep log-name aliases separate and test regex semantics and language independence.";
    case "outputStrings":
      return "Extract literal locale entries and resolve shared Outputs/Directions references; convert interpolation and verify bilingual parameter parity.";
    default:
      return "Translate this callback using the public authoring contract; record its inputs, timing and output branches and add an independent behavior test.";
  }
};

const responseFactories = new Map([
  ["aoe", "aoe"],
  ["knockback", "knockback"],
  ["goLeftThenRight", "leftThenRight"],
  ["goRightThenLeft", "rightThenLeft"],
  ["tankBuster", "tankBuster"],
  ["stackMarkerOn", "stack"],
]);

// Recognize syntax only; even a familiar name needs its imported binding and source reviewed.
const responseGuidance = (value: ts.Expression): string => {
  const expression = unwrap(value);
  if (
    !ts.isCallExpression(expression) ||
    expression.questionDotToken !== undefined ||
    !ts.isPropertyAccessExpression(expression.expression) ||
    expression.expression.questionDotToken !== undefined ||
    !ts.isIdentifier(expression.expression.expression) ||
    expression.expression.expression.text !== "Responses"
  ) {
    return "Unsupported response expression. Review its inputs and output branches, then author a local ResponseDefinition or extend src/content/global/responses/. Do not execute upstream callbacks during conversion.";
  }
  const name = expression.expression.name.text,
    factory = responseFactories.get(name);
  if (factory === undefined) {
    return `Unsupported Responses.${name} factory. Implement and test its observed evidence, severity and speech policy in src/content/global/responses/ before adoption.`;
  }
  if (expression.arguments.length > 0) {
    return `Recognized Responses.${name} family; arguments require reviewed adaptation before using responses.${factory}. Preserve branch-specific overrides (tankBuster accepts separate target/other severities upstream); do not treat one argument as a blanket severity override.`;
  }
  return `Recognized response factory: response: responses.${factory}(). Verify the imported Responses binding against the pinned source, then use src/content/global/responses/. Preserve trigger filters, timing, audio policy and source defaults; this is guidance, not automatic callback conversion.`;
};

const inspectField = ({ name, value }: ReturnType<typeof properties>[number]): Field => ({
  name,
  ...location(value),
  source: value.getText(),
  ...inspectValue(value),
  implementation: name === "response" ? responseGuidance(value) : fieldGuidance(name),
});

const inspectTrigger = (node: ts.Node): TriggerInspection => {
  if (!ts.isObjectLiteralExpression(node)) {
    return { ...location(node), fields: [], unresolved: node.getText() };
  }
  return { ...location(node), fields: properties(node).map(inspectField), unresolved: "" };
};

const inspectTriggers = (source: Source): TriggerSetInspection => {
  const file = parseSource(source),
    candidates = objects(file).filter((node) =>
      node.properties.some(
        (member) =>
          ts.isPropertyAssignment(member) &&
          (ts.isIdentifier(member.name) || ts.isStringLiteral(member.name)) &&
          member.name.text === "triggers",
      ),
    );
  if (candidates.length !== 1 || candidates[0] === undefined) {
    throw new Error(
      `Expected one literal trigger set in ${source.path}; found ${candidates.length}`,
    );
  }
  const fields = properties(candidates[0]),
    triggers = fields.find(({ name }) => name === "triggers")?.value;
  if (triggers === undefined || !ts.isArrayLiteralExpression(triggers)) {
    throw new Error(
      "The trigger list must be a literal array; computed lists require a new extractor",
    );
  }
  return {
    fields: fields.filter(({ name }) => name !== "triggers").map(inspectField),
    triggers: triggers.elements.map(inspectTrigger),
  };
};

const inspectTimeline = ({ path, source }: Source): TimelineLine[] =>
  source.split(/\r?\n/).flatMap((text, index) => {
    const active = text.trim();
    if (active === "" || active.startsWith("#")) {
      return [];
    }
    // Every active line remains accountable, including syntax the converter cannot yet lower.
    return [{ path, line: index + 1, source: text, status: "requires-conversion" as const }];
  });

const localeEntry = z.object({ en: z.string().min(1), ko: z.string().min(1) }),
  resourceSelection = z.record(z.string().min(1), z.string().min(1));

const extractResources = (source: Source, selection: unknown): Resource[] => {
  const requested = resourceSelection.parse(selection),
    file = parseSource(source),
    exported = file.statements.find((node) => ts.isExportAssignment(node));
  if (exported === undefined || !ts.isExportAssignment(exported)) {
    throw new Error("Global outputs must have a default object export");
  }
  const expression = unwrap(exported.expression);
  if (!ts.isObjectLiteralExpression(expression)) {
    throw new Error("Global outputs must have a default object export");
  }
  const entries = properties(expression);
  return Object.entries(requested).map(([key, upstreamKey]) => {
    const entry = entries.find(({ name }) => name === upstreamKey);
    if (entry === undefined) {
      throw new Error(`Missing global output: ${upstreamKey}`);
    }
    const extracted = inspectValue(entry.value);
    if (extracted.kind !== "literal") {
      throw new Error(`${upstreamKey}: ${extracted.reason}`);
    }
    return Object.assign(
      { key, upstreamKey },
      localeEntry.parse(extracted.value),
      location(entry.value),
    );
  });
};

const convertInterpolation = (message: string) => {
  const converted = message.replaceAll(/\$\{(?<name>[A-Za-z][A-Za-z0-9_]*)\}/g, "{{$<name>}}");
  if (converted.includes("${")) {
    throw new Error(`Unsupported interpolation: ${message}`);
  }
  return converted;
};

const resourceCatalog = (entries: Resource[], language: "en" | "ko"): string =>
  [
    "# Generated from pinned cactbot global outputs; see import.toml and docs/content-provenance.md.",
    "[messages]",
    ...entries.map(
      (entry) =>
        `${JSON.stringify(entry.key)} = ${JSON.stringify(convertInterpolation(entry[language]))}`,
    ),
    "",
  ].join("\n");

export { extractResources, inspectTimeline, inspectTriggers, resourceCatalog };
export type { Field, Resource, TimelineLine, TriggerInspection, TriggerSetInspection };
