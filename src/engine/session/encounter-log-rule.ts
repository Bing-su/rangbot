import { type ChatTextMode, chatRuleSchema } from "$src/engine/chat/chat-rule-schema";
import type { PositionOutcome } from "$src/engine/input/position-query";
import { type LogEvent, logEvent } from "$src/engine/log/log-event";
import type { world } from "$src/engine/world/world";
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
type LogMatcher = {
  [Kind in LogEvent["kind"]]: {
    eventKind: Kind;
    match?: Fields<Extract<LogEvent, { kind: Kind }>>;
    textMode?: Kind extends "gameLog" ? ChatTextMode : never;
  };
}[LogEvent["kind"]];
type RuleState = Readonly<Record<string, string | number>>;
type FightValue = Scalar | readonly FightValue[] | { readonly [key: string]: FightValue };
type FightState = Readonly<Record<string, FightValue>>;
type RuleContext<Kind extends LogEvent["kind"] = LogEvent["kind"]> = Readonly<{
  event: Immutable<Extract<LogEvent, { kind: Kind }>>;
  state: RuleState;
  fight: FightState;
  world: ReturnType<typeof world.queries>;
  nowMs: number;
}>;

type ContinuationContext<Kind extends LogEvent["kind"] = LogEvent["kind"]> = RuleContext<Kind> &
  Readonly<{
    capture: Readonly<Record<string, string | number | boolean>>;
    query?: PositionOutcome;
  }>;
type PostRunContext<Kind extends LogEvent["kind"] = LogEvent["kind"]> = ContinuationContext<Kind> &
  Readonly<{ values: RuleState | undefined; outputId: string | undefined }>;
type CancelContext = Readonly<{
  event: Immutable<LogEvent>;
  original: Immutable<LogEvent>;
  capture: ContinuationContext["capture"];
  key: string | undefined;
}>;

const scalar = z.union([z.string(), z.number().finite(), z.boolean(), z.null()]),
  alternatives = <Value>(value: Value | Value[]) => [value].flat(),
  matcherSchema = z
    .strictObject({
      eventKind: z.string(),
      textMode: chatRuleSchema.shape.mode.default("exact"),
      match: z.record(z.string(), z.union([scalar, z.array(scalar).nonempty()])).default({}),
    })
    .superRefine(({ eventKind, match, textMode }, context) => {
      if (textMode !== "exact" && eventKind !== "gameLog") {
        context.addIssue({
          code: "custom",
          message: "Prefix and suffix matching require GameLog",
          path: ["textMode"],
        });
      }
      const event = logEvent.schema.options.find(({ shape }) => shape.kind.value === eventKind);
      if (event === undefined) {
        context.addIssue({
          code: "custom",
          message: "Unknown log event kind",
          path: ["eventKind"],
        });
        return;
      }
      const fields: Readonly<Record<string, z.ZodType>> = event.shape;
      for (const [key, value] of Object.entries(match)) {
        if (
          key === "kind" ||
          !Object.hasOwn(fields, key) ||
          alternatives(value).some((item) => fields[key]?.safeParse(item).success !== true)
        ) {
          context.addIssue({
            code: "custom",
            message: "Invalid log match field or value",
            path: ["match", key],
          });
        }
      }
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
  matches = (event: Immutable<LogEvent>, matcher: z.output<typeof matcherSchema>) => {
    if (event.kind !== matcher.eventKind) {
      return false;
    }
    const fields: Readonly<Record<string, unknown>> = event;
    return Object.entries(matcher.match).every(([key, value]) =>
      alternatives(value).some((item) => {
        if (event.kind === "gameLog" && typeof item === "string") {
          if (key === "code") {
            return event.code.toUpperCase() === item.toUpperCase();
          }
          if (key === "text" && matcher.textMode === "prefix") {
            return event.text.startsWith(item);
          }
          if (key === "text" && matcher.textMode === "suffix") {
            return event.text.endsWith(item);
          }
        }
        return fields[key] === item;
      }),
    );
  },
  encounterLogRule = { chatSubscriptions, matcherSchema, matches };

export { encounterLogRule };
export type {
  CancelContext,
  ContinuationContext,
  Fields,
  LogMatcher,
  OneOrMany,
  PostRunContext,
  FightState,
  RuleContext,
  RuleState,
};
