import { type ChatTextMode, chatRuleSchema, chatTextMode } from "$src/engine/chat/chat-rule-schema";
import type { PositionOutcome } from "$src/engine/input/position-query";
import type { ActionExecution } from "$src/engine/log/action-execution";
import { hexLiteralSchema } from "$src/engine/log/hex-field";
import type { LogEvent } from "$src/engine/log/log-event";
import { fieldOf, fieldsOf, sameLiteral } from "$src/engine/log/log-field";
import { translationRules } from "$src/engine/translation-rules";
import type { world } from "$src/engine/world/world";
import type { ContentOptions } from "$src/settings/content-options";
import type { Immutable } from "immer";
import { z } from "zod";

type Scalar = string | number | boolean | null;
type OneOrMany<Value> = Value | readonly [Value, ...Value[]];
type Fields<Event> = {
  [
    Field in keyof Omit<Event, "kind"> as Extract<Event[Field], Scalar> extends never
      ? never
      : Field
  ]?: OneOrMany<Extract<Event[Field], Scalar>>;
};
type RuleEvent = LogEvent | ActionExecution;
type LogMatcher = {
  [Kind in RuleEvent["kind"]]: {
    eventKind: Kind;
    match?: Fields<Extract<RuleEvent, { kind: Kind }>>;
    textMode?: Kind extends "gameLog" ? ChatTextMode : never;
  };
}[RuleEvent["kind"]];
type RuleState = Readonly<Record<string, string | number>>;
type SharedValue = Scalar | readonly SharedValue[] | { readonly [key: string]: SharedValue };
type SharedState = Readonly<Record<string, SharedValue>>;
type TriggerContext<Options extends ContentOptions> = Readonly<{
  logLanguage: string;
  options: Options;
}>;
type RuleContext<
  Kind extends RuleEvent["kind"] = RuleEvent["kind"],
  Options extends ContentOptions = ContentOptions,
> = Readonly<{
  context: TriggerContext<Options>;
  event: Immutable<Extract<RuleEvent, { kind: Kind }>>;
  localState: RuleState;
  state: SharedState | undefined;
  world: ReturnType<typeof world.queries>;
  nowMs: number;
}>;

type ContinuationContext<
  Kind extends RuleEvent["kind"] = RuleEvent["kind"],
  Options extends ContentOptions = ContentOptions,
> = RuleContext<Kind, Options> &
  Readonly<{
    capture: SharedState;
    query?: PositionOutcome;
  }>;
type PostRunContext<
  Kind extends RuleEvent["kind"] = RuleEvent["kind"],
  Options extends ContentOptions = ContentOptions,
> = ContinuationContext<Kind, Options> &
  Readonly<{ values: RuleState | undefined; outputId: string | undefined }>;
type WatchExpiryContext<
  Kind extends RuleEvent["kind"] = RuleEvent["kind"],
  Options extends ContentOptions = ContentOptions,
> = Omit<ContinuationContext<Kind, Options>, "query"> &
  Readonly<{ lastQuery: PositionOutcome | undefined }>;
type CancelContext = Readonly<{
  event: Immutable<RuleEvent>;
  original: Immutable<RuleEvent>;
  capture: ContinuationContext["capture"];
  key: string | undefined;
}>;

const stringValue = z.string(),
  scalar = z.union([stringValue, z.number().finite(), z.boolean(), z.null()]),
  nameFields = new Set(["source", "target", "name", "ability", "effect"]),
  patternGroups = z
    .strictObject({ patterns: z.array(z.array(z.string().nonempty()).nonempty()).nonempty() })
    .superRefine(({ patterns }, context) => {
      for (const group of patterns) {
        for (const source of group) {
          try {
            translationRules.wholePattern(source);
          } catch {
            context.addIssue({ code: "custom", message: "Invalid name match pattern" });
          }
        }
      }
    }),
  alternatives = <Value>(value: Value | Value[]) => [value].flat(),
  parseMatchValue = (
    field: z.ZodType | undefined,
    value: Scalar | Scalar[] | z.infer<typeof patternGroups>,
  ) => {
    if (field === undefined) {
      return undefined;
    }
    if (value instanceof Object && !Array.isArray(value)) {
      // matcherSchema already validated pattern groups; only scalar values need field normalization.
      return { success: true as const, data: value };
    }
    const literal = hexLiteralSchema(field).pipe(scalar);
    const schema = Array.isArray(value) ? z.array(literal) : literal;
    return schema.safeParse(value);
  },
  matcherSchema = z
    .strictObject({
      eventKind: z.string(),
      textMode: chatTextMode.default("exact"),
      match: z
        .record(z.string(), z.union([scalar, z.array(scalar).nonempty(), patternGroups]))
        .default({}),
    })
    .transform(({ eventKind, match, textMode }, context) => {
      const normalized: Record<string, Scalar | Scalar[] | z.infer<typeof patternGroups>> = {};
      if (textMode !== "exact" && eventKind !== "gameLog") {
        context.addIssue({
          code: "custom",
          message: "Prefix and suffix matching require GameLog",
          path: ["textMode"],
        });
      }
      const fields = fieldsOf(eventKind);
      if (fields === undefined) {
        context.addIssue({
          code: "custom",
          message: "Unknown log event kind",
          path: ["eventKind"],
        });
        return z.NEVER;
      }
      for (const [key, value] of Object.entries(match)) {
        const isPattern = value instanceof Object && !Array.isArray(value),
          field =
            Object.hasOwn(fields, key) && key !== "kind" && (!isPattern || nameFields.has(key))
              ? fields[key]
              : undefined,
          result = parseMatchValue(field, value);
        if (result?.success !== true) {
          context.addIssue({
            code: "custom",
            message: "Invalid log match field or value",
            path: ["match", key],
          });
        } else {
          // Match authored conditions in the same representation as parsed observations.
          normalized[key] = result.data;
        }
      }
      return { eventKind, match: normalized, textMode };
    }),
  chatSubscriptions = ({ eventKind, match, textMode }: z.output<typeof matcherSchema>) => {
    if (eventKind !== "gameLog") {
      return [];
    }
    // A GameLog rule must enumerate the same bounded filters at the host and in replay.
    const { code, text } = match;
    if (code === undefined || text === undefined) {
      throw new Error("GameLog rules require code and bounded text alternatives");
    }
    return alternatives(code).flatMap((chatCode) =>
      alternatives(text).map((line) =>
        chatRuleSchema.parse({ code: chatCode, mode: textMode, text: line }),
      ),
    );
  },
  compiledGroups = new WeakMap<object, readonly (readonly RegExp[])[]>(),
  matchesPatterns = (
    condition: { readonly patterns: readonly (readonly string[])[] },
    candidate: string,
  ): boolean => {
    let compiled = compiledGroups.get(condition);
    if (compiled === undefined) {
      compiled = condition.patterns.map((group) => group.map(translationRules.wholePattern));
      compiledGroups.set(condition, compiled);
    }
    return compiled.every((group) => group.some((pattern) => pattern.test(candidate)));
  },
  matches = (event: Immutable<RuleEvent>, matcher: z.output<typeof matcherSchema>) => {
    if (event.kind !== matcher.eventKind) {
      return false;
    }
    return Object.entries(matcher.match).every(([key, value]) => {
      const candidate: unknown = Object.getOwnPropertyDescriptor(event, key)?.value;
      if (value instanceof Object && !Array.isArray(value)) {
        const text = stringValue.safeParse(candidate);
        return text.success && matchesPatterns(value, text.data);
      }
      const field = fieldOf(event.kind, key);
      return alternatives(value).some((item) => {
        const term = event.kind === "gameLog" ? stringValue.safeParse(item).data : undefined;
        if (event.kind === "gameLog" && term !== undefined) {
          if (key === "code") {
            return event.code.toUpperCase() === term.toUpperCase();
          }
          if (key === "text" && matcher.textMode === "prefix") {
            return event.text.startsWith(term);
          }
          if (key === "text" && matcher.textMode === "suffix") {
            return event.text.endsWith(term);
          }
        }
        return sameLiteral(field, candidate, item);
      });
    });
  },
  matchingEvent = (
    log: Readonly<LogEvent> | undefined,
    execution: Readonly<ActionExecution> | undefined,
    matcher: z.output<typeof matcherSchema>,
  ) => {
    const event = matcher.eventKind === "ActionExecution" ? execution : log;
    return event !== undefined && matches(event, matcher) ? event : undefined;
  },
  encounterLogRule = { chatSubscriptions, matcherSchema, matches, matchingEvent };

type PatternGroups = z.infer<typeof patternGroups>;

export { encounterLogRule };
export type {
  WatchExpiryContext,
  CancelContext,
  ContinuationContext,
  Fields,
  LogMatcher,
  OneOrMany,
  PatternGroups,
  PostRunContext,
  SharedState,
  RuleContext,
  RuleEvent,
  RuleState,
};
