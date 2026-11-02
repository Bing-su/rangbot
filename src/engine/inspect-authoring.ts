/* oxlint-disable one-var, no-continue, max-statements -- Keep diagnostics attached to the author's trigger and field. */
import { z } from "zod";

import content from "./content";
import authoring from "./trigger-authoring";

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

// Inspect declarations without invoking author callbacks; dynamic outputs belong in replay checks.
const inspect = (raw: unknown, sources: Sources): readonly Diagnostic[] => {
  const result = declarationSchema.safeParse(raw),
    diagnostics: Diagnostic[] = [],
    report = (path: string, error: z.ZodError) => {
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
  if (!result.success) {
    report("encounter", result.error);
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
    const clauses = [trigger.on].flat();
    if (clauses.length === 0) {
      diagnostics.push({ message: "Expected at least one matching clause", path: `${path}.on` });
    }
    for (const [clauseIndex, rawClause] of clauses.entries()) {
      const clause = clauseSchema.safeParse(rawClause),
        onPath = `${path}.on[${clauseIndex}]`;
      if (!clause.success) {
        report(onPath, clause.error);
        continue;
      }
      const kinds = [clause.data.kind].flat();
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
          match = z.strictObject(fields).safeParse({ ...clause.data, kind });
        if (!match.success) {
          report(onPath, match.error);
        }
      }
      if (kinds.includes("timelineCue")) {
        for (const id of [clause.data.eventId].flat()) {
          if (typeof id === "string" && !sources.eventIds.includes(id)) {
            diagnostics.push({
              message: `Unknown KDL event ID: ${id}`,
              path: `${onPath}.eventId`,
            });
          }
        }
      }
    }
    if (trigger.alert === undefined) {
      continue;
    }
    try {
      const outcome = authoring.normalize(trigger.alert, trigger.id, result.data.outputDefaults);
      if (outcome.kind !== "resolved") {
        continue;
      }
      for (const alert of outcome.alerts) {
        for (const { locale, messages } of catalogs) {
          const message = messages[alert.messageKey],
            alertPath = `${path}.alert(${alert.id}).${locale}`;
          if (message === undefined) {
            diagnostics.push({
              message: `Unknown message key: ${alert.messageKey}`,
              path: alertPath,
            });
            continue;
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
        }
      }
    } catch (error) {
      if (!(error instanceof z.ZodError)) {
        throw error;
      }
      report(`${path}.alert`, error);
    }
  }
  return diagnostics;
};

export default inspect;
