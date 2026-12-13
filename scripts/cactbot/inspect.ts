import type * as ts from "typescript/ast";
import * as ast from "typescript/ast/is";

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
import { extractMessages } from "./trigger-messages";
import type { MessageExtraction } from "./trigger-messages";

type Field = SourceLocation & {
  name: string;
  source: string;
  implementation: string;
} & ExtractedValue;
type TriggerInspection = SourceLocation & { fields: Field[]; unresolved: string };
type TriggerSetInspection = { fields: Field[]; triggers: TriggerInspection[] };
type TimelineLine = SourceLocation & { source: string; status: "requires-conversion" };

const fieldGuidance = (name: string) => {
  switch (name) {
    case "id":
      return "Assign a stable encounter or trigger ID and preserve its source mapping; reject duplicate IDs.";
    case "zoneId":
      return "Resolve the source ZoneId constant against the source zone table; convert its numeric value to hexadecimal and verify territory routing.";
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
    !ast.isCallExpression(expression) ||
    expression.questionDotToken !== undefined ||
    !ast.isPropertyAccessExpression(expression.expression) ||
    expression.expression.questionDotToken !== undefined ||
    !ast.isIdentifier(expression.expression.expression) ||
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
  return `Recognized response factory: response: responses.${factory}(). Verify the imported Responses binding against the selected source, then use src/content/global/responses/. Preserve trigger filters, timing, audio policy and source defaults; this is guidance, not automatic callback conversion.`;
};

const inspectField = ({ name, value }: ReturnType<typeof properties>[number]): Field => ({
  name,
  ...location(value),
  source: value.getText(),
  ...inspectValue(value),
  implementation: name === "response" ? responseGuidance(value) : fieldGuidance(name),
});

const inspectTrigger = (node: ts.Node): TriggerInspection => {
  if (!ast.isObjectLiteralExpression(node)) {
    return { ...location(node), fields: [], unresolved: node.getText() };
  }
  return { ...location(node), fields: properties(node).map(inspectField), unresolved: "" };
};

const inspectTriggers = (file: ts.SourceFile): TriggerSetInspection => {
  const candidates = objects(file).filter((node) =>
    node.properties.some(
      (member) =>
        ast.isPropertyAssignment(member) &&
        (ast.isIdentifier(member.name) || ast.isStringLiteral(member.name)) &&
        member.name.text === "triggers",
    ),
  );
  if (candidates.length !== 1 || candidates[0] === undefined) {
    throw new Error(
      `Expected one literal trigger set in ${location(file).path}; found ${candidates.length}`,
    );
  }
  const fields = properties(candidates[0]),
    triggers = fields.find(({ name }) => name === "triggers")?.value;
  if (triggers === undefined || !ast.isArrayLiteralExpression(triggers)) {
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

const extractResources = (source: Source): MessageExtraction => {
  const file = parseSource(source),
    exported = file.statements.find((node) => ast.isExportAssignment(node));
  if (exported === undefined || !ast.isExportAssignment(exported)) {
    throw new Error("Global outputs must have a default object export");
  }
  const expression = unwrap(exported.expression);
  if (!ast.isObjectLiteralExpression(expression)) {
    throw new Error("Global outputs must have a default object export");
  }
  return extractMessages(properties(expression));
};
export { extractResources, inspectTimeline, inspectTriggers };
export type { Field, TimelineLine, TriggerInspection, TriggerSetInspection };
