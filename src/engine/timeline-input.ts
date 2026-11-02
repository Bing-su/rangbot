/* oxlint-disable no-ternary -- Map parser families and own-property availability explicitly. */
import type { Immutable } from "immer";

import chatRuleSchema from "./chat-rule-schema";
import chatRulesSchema from "./chat-rules-schema";
import type parseLine from "./parsed-log";
import type timelineDocument from "./timeline-document";
import timelinePlan from "./timeline-plan";

type Event = Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"];
interface Observation {
  readonly kind: string;
  readonly fields: Readonly<Record<string, string>>;
}
interface Diagnostic {
  readonly kind: string;
  readonly field: string | undefined;
  readonly reason: "unsupported-kind" | "unsupported-field" | "unsupported-chat-filter";
}

// This profile maps only fields the existing parser actually returns; actor state is unavailable.
const actorFields = ["id", "sourceId", "source", "targetId", "target"],
  fields: Readonly<Record<string, readonly string[]>> = {
    Ability: actorFields,
    GameLog: ["code", "line"],
    HeadMarker: ["id", "targetId", "target"],
    StartsUsing: actorFields,
  },
  observation = (event: Event): Observation | undefined => {
    if (event.kind === "cast" || (event.kind === "ability" && event.targetIndex === 0)) {
      return {
        fields: {
          id: event.abilityId.toUpperCase(),
          source: event.source,
          sourceId: event.sourceId.toUpperCase(),
          target: event.target,
          targetId: event.targetId.toUpperCase(),
        },
        kind: event.kind === "cast" ? "StartsUsing" : "Ability",
      };
    }
    if (event.kind === "headMarker") {
      return {
        fields: {
          id: event.markerId.toUpperCase(),
          target: event.target,
          targetId: event.targetId.toUpperCase(),
        },
        kind: "HeadMarker",
      };
    }
    if (event.kind === "gameLog") {
      return { fields: { code: event.code.toUpperCase(), line: event.text }, kind: "GameLog" };
    }
    return undefined;
  },
  // Inspect the complete tree before exposing subscriptions; an unsupported alternative blocks the bundle.
  // oxlint-disable-next-line max-statements
  inspect = (document: Immutable<ReturnType<typeof timelineDocument.read>>) => {
    const diagnostics: Diagnostic[] = [],
      rules = new Map<string, ReturnType<typeof chatRuleSchema.parse>>();
    for (const signal of timelinePlan.signals(document)) {
      const available = Object.hasOwn(fields, signal.kind) ? fields[signal.kind] : undefined;
      if (available === undefined) {
        diagnostics.push({ field: undefined, kind: signal.kind, reason: "unsupported-kind" });
      } else {
        for (const field of Object.keys(signal.fields)) {
          if (!available.includes(field)) {
            diagnostics.push({ field, kind: signal.kind, reason: "unsupported-field" });
          }
        }
      }
      if (signal.kind === "GameLog") {
        const { code, line } = signal.fields;
        if (code?.kind !== "literal" || line?.kind !== "literal") {
          diagnostics.push({ field: "line", kind: signal.kind, reason: "unsupported-chat-filter" });
        } else {
          for (const value of code.values) {
            for (const text of line.values) {
              const result = chatRuleSchema.safeParse({ code: value, mode: "exact", text });
              if (!result.success || result.data.code !== value) {
                diagnostics.push({
                  field: "line",
                  kind: signal.kind,
                  reason: "unsupported-chat-filter",
                });
              } else {
                rules.set(JSON.stringify(result.data), result.data);
              }
            }
          }
        }
      }
    }
    // Validate the final deduplicated list, e.g. repeated syncs must not consume extra host slots.
    // oxlint-disable-next-line one-var
    const result = chatRulesSchema.safeParse([...rules.values()]);
    if (!result.success) {
      diagnostics.push({ field: undefined, kind: "GameLog", reason: "unsupported-chat-filter" });
    }
    return {
      chatRules: result.success && diagnostics.length === 0 ? result.data : [],
      diagnostics,
    };
  },
  timelineInput = { inspect, observation };

export default timelineInput;
