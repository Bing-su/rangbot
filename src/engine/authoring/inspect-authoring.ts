import { content } from "$src/engine/content";
import { z } from "zod";

import { authoring } from "./trigger-authoring";

const clauseSchema = z.record(z.string(), z.unknown()),
  triggerSchema = z.object({
    alert: z.unknown().optional(),
    id: z.string().nonempty(),
    on: z.unknown(),
  }),
  declarationSchema = z.object({
    outputDefaults: authoring.outputDefaultsSchema.optional(),
    triggers: z.array(triggerSchema),
  });

interface Sources {
  readonly catalogs: Readonly<Record<string, string>>;
  readonly eventIds: readonly string[];
  readonly eventSchemas: readonly z.ZodObject<Record<string, z.ZodType>>[];
}
interface Diagnostic {
  readonly path: string;
  readonly message: string;
}

type Alert = Extract<
  ReturnType<typeof authoring.normalize>,
  { kind: "resolved" }
>["alerts"][number];
interface Catalog {
  readonly locale: string;
  readonly messages: ReturnType<typeof content.readCatalog>["messages"];
}

// Check each localized alternative independently so diagnostics preserve the original variable order.
const inspectAlert = (alert: Alert, catalog: Catalog, path: string): Diagnostic[] => {
  const message = catalog.messages[alert.messageKey],
    alertPath = `${path}.alert(${alert.id}).${catalog.locale}`,
    diagnostics: Diagnostic[] = [];
  if (message === undefined) {
    return [{ message: `Unknown message key: ${alert.messageKey}`, path: alertPath }];
  }
  for (const alternative of [message].flat()) {
    const expected = content.parameters(alternative),
      actual = Object.keys(alert.values ?? {});
    for (const key of new Set([...expected, ...actual])) {
      if (expected.includes(key) !== actual.includes(key)) {
        diagnostics.push({
          message: `Unexpected or missing message variable: ${key}`,
          path: `${alertPath}.values.${key}`,
        });
      }
    }
  }
  return diagnostics;
};

const report = (diagnostics: Diagnostic[], path: string, error: z.ZodError): void => {
  for (const issue of error.issues) {
    const location = [path, ...issue.path].join(".");
    if (issue.code === "unrecognized_keys") {
      for (const key of issue.keys) {
        diagnostics.push({ message: "Unknown field", path: `${location}.${key}` });
      }
    } else {
      diagnostics.push({ message: issue.message, path: location });
    }
  }
};

const inspectMatch = (
  clause: z.output<typeof clauseSchema>,
  sources: Sources,
  onPath: string,
  diagnostics: Diagnostic[],
): void => {
  const kinds = [clause.kind].flat();
  if (kinds.length === 0) {
    diagnostics.push({ message: "Expected at least one event kind", path: `${onPath}.kind` });
  }
  for (const kind of kinds) {
    const event = sources.eventSchemas.find(
      (schema) => schema.shape.kind?.safeParse(kind).success ?? false,
    );
    if (event === undefined) {
      diagnostics.push({
        message: "Unknown event kind",
        path: `${onPath}.kind`,
      });
      continue;
    }
    // Validate every selected family: a multi-kind clause can constrain only common fields.
    const fields = Object.fromEntries(
        Object.entries(event.shape).map(([key, schema]) => [
          key,
          z.union([schema, z.array(schema).nonempty()]).optional(),
        ]),
      ),
      match = z.strictObject(fields).safeParse({ ...clause, kind });
    if (!match.success) {
      report(diagnostics, onPath, match.error);
    }
  }
  if (!kinds.includes("timelineCue")) {
    return;
  }
  for (const id of [clause.eventId].flat()) {
    if (typeof id === "string" && !sources.eventIds.includes(id)) {
      diagnostics.push({
        message: `Unknown KDL event ID: ${id}`,
        path: `${onPath}.eventId`,
      });
    }
  }
};

const inspectClauses = (
  on: unknown,
  sources: Sources,
  path: string,
  diagnostics: Diagnostic[],
): void => {
  const clauses = [on].flat();
  if (clauses.length === 0) {
    diagnostics.push({ message: "Expected at least one matching clause", path: `${path}.on` });
  }
  for (const [clauseIndex, rawClause] of clauses.entries()) {
    const clause = clauseSchema.safeParse(rawClause),
      onPath = `${path}.on[${clauseIndex}]`;
    if (!clause.success) {
      report(diagnostics, onPath, clause.error);
      continue;
    }
    inspectMatch(clause.data, sources, onPath, diagnostics);
  }
};

const inspectStaticAlert = (
  trigger: z.output<typeof triggerSchema>,
  defaults: z.output<typeof authoring.outputDefaultsSchema> | undefined,
  { catalogs, diagnostics, path }: { catalogs: Catalog[]; diagnostics: Diagnostic[]; path: string },
): void => {
  if (trigger.alert === undefined) {
    return;
  }
  try {
    const outcome = authoring.normalize(trigger.alert, trigger.id, defaults);
    if (outcome.kind !== "resolved") {
      return;
    }
    for (const alert of outcome.alerts) {
      for (const catalog of catalogs) {
        diagnostics.push(...inspectAlert(alert, catalog, path));
      }
    }
  } catch (error) {
    if (!(error instanceof z.ZodError)) {
      throw error;
    }
    report(diagnostics, `${path}.alert`, error);
  }
};

// Inspect declarations without invoking author callbacks; dynamic outputs belong in replay checks.
const inspect = (raw: unknown, sources: Sources): readonly Diagnostic[] => {
  const result = declarationSchema.safeParse(raw),
    diagnostics: Diagnostic[] = [];
  if (!result.success) {
    report(diagnostics, "encounter", result.error);
    return diagnostics;
  }
  const seen = new Set<string>(),
    catalogs = Object.entries(sources.catalogs).map(([locale, source]) => ({
      locale,
      messages: content.readCatalog(source).messages,
    }));
  for (const [index, trigger] of result.data.triggers.entries()) {
    const path = `triggers[${index}](${trigger.id})`;
    if (seen.has(trigger.id)) {
      diagnostics.push({ message: "Duplicate trigger ID", path: `${path}.id` });
    }
    seen.add(trigger.id);
    inspectClauses(trigger.on, sources, path, diagnostics);
    inspectStaticAlert(trigger, result.data.outputDefaults, { catalogs, diagnostics, path });
  }
  return diagnostics;
};

export { inspect };
