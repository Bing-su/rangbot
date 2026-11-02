/* oxlint-disable no-ternary, one-var, typescript/no-generated-empty-object-type -- Optional rule data annotations keep object order irrelevant; absent query plans intentionally have no keys. */
import type { Immutable } from "immer";
import { z } from "zod";

const text = z.string().nonempty(),
  valueSchema = z.union([z.string(), z.number().finite()]),
  outputDefaultsSchema = z.strictObject({
    durationMs: z.number().int().nonnegative().safe().optional(),
    severity: z.enum(["info", "alert", "alarm"]).optional(),
    sound: z.enum(["powerUp"]).nullable().optional(),
    speech: z.boolean().optional(),
  }),
  alertSchema = z.strictObject({
    ...outputDefaultsSchema.shape,
    id: text.optional(),
    messageKey: text,
    values: z.record(text, valueSchema).optional(),
  }),
  namedAlertSchema = alertSchema.extend({ id: text }),
  alertsSchema = z
    .array(namedAlertSchema)
    .refine(
      (alerts) => new Set(alerts.map((alert) => alert.id)).size === alerts.length,
      "Concurrent output IDs must be unique",
    ),
  outcomeSchema = z.discriminatedUnion("kind", [
    z.strictObject({ alerts: alertsSchema, kind: z.literal("resolved") }),
    z.strictObject({ alert: alertSchema.optional(), kind: z.literal("unknown"), reason: text }),
    z.strictObject({ kind: z.literal("none") }),
  ]),
  resolutionSchema = z.union([alertSchema, alertsSchema, outcomeSchema, z.undefined()]);

// This module checks authored declarations; it does not execute hooks or extend the log parser.
type Scalar = string | number | boolean | null;
type OneOrMany<Value> = Value | readonly [Value, ...Value[]];
type Json = Scalar | readonly Json[] | { readonly [key: string]: Json };
type EventBase = Readonly<{ kind: string }>;
// Keep event-family discrimination while exposing immutable source facts to author callbacks.
type Observed<Event> = Event extends EventBase ? Immutable<Event> : never;
type QueryCatalog = Readonly<Record<string, Readonly<{ input: object; value: unknown }>>>;
type Query<Catalog extends QueryCatalog> = {
  [Kind in keyof Catalog]: Readonly<{ kind: Kind }> & Catalog[Kind]["input"];
}[keyof Catalog];
type Plan<Catalog extends QueryCatalog> = Readonly<
  Record<string, Readonly<{ query: Query<Catalog>; timeoutMs: number }>>
>;
type QueryOutcome<Value> =
  | Readonly<{ kind: "available"; sampledAtMs: number; value: Immutable<Value> }>
  | Readonly<{ kind: "unavailable" | "failed" | "timedOut"; reason: string }>;
type Results<Catalog extends QueryCatalog, Requested extends Plan<Catalog>> = {
  readonly [Key in keyof Requested]: QueryOutcome<
    Catalog[Requested[Key]["query"]["kind"]]["value"]
  >;
};
type Message = Readonly<{ messageKey: string; values?: Readonly<Record<string, string | number>> }>;
type Alert = Readonly<z.output<typeof alertSchema>>;
type OutputDefaults = Readonly<z.output<typeof outputDefaultsSchema>>;
type Outcome = Immutable<
  | Exclude<z.output<typeof outcomeSchema>, { kind: "unknown" }>
  | {
      alert?: z.output<typeof namedAlertSchema>;
      kind: "unknown";
      reason: string;
    }
>;
type Resolution = Alert | readonly (Alert & { readonly id: string })[] | Outcome | undefined;
type Selection<Event extends EventBase> = Readonly<{ kind: OneOrMany<Event["kind"]> }>;
type On<Event extends EventBase> =
  | Selection<Event>
  | readonly [Selection<Event>, ...Selection<Event>[]];
type Members<Value> = Value extends readonly (infer Item)[] ? Item : Value;
type Selected<Event extends EventBase, Clause> = Clause extends { readonly kind: infer Kind }
  ? Extract<Event, { kind: Members<Kind> }>
  : never;
type Matched<Event extends EventBase, Clauses> = Selected<Event, Members<Clauses>>;
type Fields<Event, Keys extends keyof Event = keyof Event> = {
  readonly [Key in Keys as Exclude<Event[Key], undefined> extends Scalar ? Key : never]?: OneOrMany<
    Exclude<Event[Key], undefined>
  >;
};
type CheckedClause<Event extends EventBase, Clause> = Fields<Selected<Event, Clause>> &
  Record<Exclude<keyof Clause, keyof Fields<Selected<Event, Clause>>>, never>;
type CheckedOn<Event extends EventBase, Clauses> = Clauses extends readonly unknown[]
  ? { readonly [Index in keyof Clauses]: CheckedClause<Event, Clauses[Index]> }
  : CheckedClause<Event, Clauses>;
type ChoiceKeys<Value> = Value extends unknown ? keyof Value : never;
// Exclude fields from other union branches so a kind array cannot borrow a single-kind field.
type ExactChoice<Value, All = Value> = Value extends unknown
  ? Value & Partial<Record<Exclude<ChoiceKeys<All>, keyof Value>, never>>
  : never;
type DeclaredClause<Event extends EventBase, Kind extends Event["kind"]> = ExactChoice<
  | (Readonly<{ kind: OneOrMany<Kind> }> & Fields<Extract<Event, { kind: Kind }>>)
  | { [One in Kind]: Readonly<{ kind: One }> & Fields<Extract<Event, { kind: One }>> }[Kind]
>;
type DeclaredOn<Event extends EventBase, Kind extends Event["kind"]> =
  | DeclaredClause<Event, Kind>
  | readonly [DeclaredClause<Event, Kind>, ...DeclaredClause<Event, Kind>[]];
type Transition<State, Effect> = Readonly<{
  effects?: readonly Effect[];
  state?: Immutable<State>;
}>;
type CaptureData<Value> = [Value] extends [undefined]
  ? Readonly<{ capture?: never }>
  : Readonly<{ capture: Value }>;
type Identity = Readonly<{ instanceId: string; invocationId: string; sourceId: string }>;
type BaseContext<Event, State> = Readonly<{
  event: Observed<Event>;
  identity: Identity;
  nowMs: number;
  state: Immutable<State>;
}>;
type CapturedContext<Event, State, Capture> = BaseContext<Event, State> &
  Readonly<{ capture: Immutable<Capture> }>;
type ResolveContext<
  Event,
  State,
  Capture,
  Catalog extends QueryCatalog,
  Requested extends Plan<Catalog>,
  RequestCapture,
> = CapturedContext<Event, State, Capture> &
  Readonly<{
    requestCapture: Immutable<RequestCapture>;
    results: Results<Catalog, Requested>;
  }>;
type Output<Context> =
  | Readonly<{ alert: Alert; resolve?: never }>
  | Readonly<{ alert?: never; resolve: (context: Context) => Resolution }>
  | Readonly<{ alert?: never; resolve?: never }>;
type TimelineLead<Event> = [Event] extends [Readonly<{ kind: "timelineCue" }>]
  ? Readonly<{ beforeMs?: number }>
  : Readonly<{ beforeMs?: never }>;
type Definition<
  Event extends EventBase,
  State,
  Clauses,
  Capture,
  Catalog extends QueryCatalog,
  Requested extends Plan<Catalog>,
  RequestCapture,
  Effect,
> = Readonly<{
  condition?: (context: BaseContext<Matched<Event, Clauses>, State>) => boolean;
  delayMs?:
    | number
    | ((context: CapturedContext<Matched<Event, Clauses>, State, NoInfer<Capture>>) => number);
  guard?: (context: CapturedContext<Matched<Event, Clauses>, State, NoInfer<Capture>>) => boolean;
  id: string;
  on: Clauses & CheckedOn<Event, Clauses>;
  onCancel?: (
    context: CapturedContext<Matched<Event, Clauses>, State, NoInfer<Capture>> &
      Readonly<{ reason: string }>,
  ) => Transition<State, Effect> | undefined;
  onError?: (
    context: BaseContext<Matched<Event, Clauses>, State> &
      Readonly<{
        capture: Immutable<NoInfer<Capture>> | undefined;
        error: Readonly<{
          message: string;
          stage:
            | "condition"
            | "preRun"
            | "timing"
            | "guard"
            | "request"
            | "resolve"
            | "postRun"
            | "commit";
        }>;
        requestCapture: Immutable<NoInfer<RequestCapture>> | undefined;
      }>,
  ) => Transition<State, Effect> | undefined;
  postRun?: (
    context: ResolveContext<
      Matched<Event, Clauses>,
      State,
      NoInfer<Capture>,
      Catalog,
      NoInfer<Requested>,
      NoInfer<RequestCapture>
    > &
      Readonly<{ outcome: Outcome }>,
  ) => Transition<State, Effect> | undefined;
  preRun?: (
    context: BaseContext<Matched<Event, Clauses>, State>,
  ) => Transition<State, Effect> & CaptureData<Capture>;
  request?: (
    context: CapturedContext<Matched<Event, Clauses>, State, NoInfer<Capture>>,
  ) => Transition<State, Effect> & CaptureData<RequestCapture> & Readonly<{ queries: Requested }>;
  suppressMs?: number;
  task?: Readonly<{
    key?:
      | string
      | ((context: CapturedContext<Matched<Event, Clauses>, State, NoInfer<Capture>>) => string);
    mode?: "once" | "replace";
  }>;
}> &
  TimelineLead<Matched<Event, Clauses>> &
  Output<
    ResolveContext<
      Matched<Event, Clauses>,
      State,
      NoInfer<Capture>,
      Catalog,
      NoInfer<Requested>,
      NoInfer<RequestCapture>
    >
  >;
type MessageParameters<Values> =
  Values extends Readonly<Record<string, never>> ? readonly [] : readonly [values: Values];
type RuleData<Catalog extends QueryCatalog> = Readonly<{
  capture?: Json;
  queries?: Readonly<Record<string, keyof Catalog>>;
  requestCapture?: Json;
}>;
type RequiredHooks<Value extends { preRun?: unknown; request?: unknown }, Data> = Value &
  Required<
    Pick<
      Value,
      | (Data extends { capture: unknown } ? "preRun" : never)
      | (Data extends { queries: unknown } | { requestCapture: unknown } ? "request" : never)
    >
  >;
type WithMatcher<Value, Matcher> = Value extends unknown
  ? Omit<Value, "on"> & Readonly<{ on: Matcher }>
  : never;
type Rule<
  Event extends EventBase,
  State,
  Kind extends Event["kind"],
  Catalog extends QueryCatalog,
  Data extends RuleData<Catalog> = Record<never, never>,
  Effect = never,
> = RequiredHooks<
  WithMatcher<
    Definition<
      Event,
      State,
      { kind: OneOrMany<Kind> },
      Data extends { capture: infer Capture } ? Capture : undefined,
      Catalog,
      Data extends { queries: infer Slots extends Readonly<Record<string, keyof Catalog>> }
        ? {
            readonly [Slot in keyof Slots]: Readonly<{
              query: Readonly<{ kind: Slots[Slot] }> & Catalog[Slots[Slot]]["input"];
              timeoutMs: number;
            }>;
          }
        : Record<never, never>,
      Data extends { requestCapture: infer Capture } ? Capture : undefined,
      Effect
    >,
    DeclaredOn<Event, Kind>
  >,
  Data
>;

// The SDK binds its event/query/effect catalogs once; encounter authors infer state from this factory.
const forEvents = <
    Event extends EventBase,
    Catalog extends QueryCatalog = Record<never, never>,
    Effect = never,
  >() => {
    const mechanic = <State>(initialState: () => State) => {
      const rule = <const Clauses extends On<Event>>(
        definition: Definition<
          Event,
          State,
          Clauses,
          undefined,
          Catalog,
          Record<never, never>,
          undefined,
          Effect
        > & { readonly request?: never },
      ) => definition;
      return { initialState, rule };
    };
    return { ...mechanic(() => undefined), mechanic };
  },
  messages =
    <Arguments extends { [Key in keyof Arguments]: Readonly<Record<string, string | number>> }>() =>
    <Key extends Extract<keyof Arguments, string>>(
      messageKey: Key,
      ...parameters: MessageParameters<Arguments[Key]>
    ): Message & Readonly<{ messageKey: Key }> => {
      const [values] = parameters;
      return { messageKey, ...(values === undefined ? {} : { values }) };
    },
  // oxlint-disable-next-line max-statements -- Preserve the explicit output variants at this boundary.
  normalize = (raw: unknown, defaultId: string, defaults: OutputDefaults = {}): Outcome => {
    const result = resolutionSchema.parse(raw),
      id = text.parse(defaultId),
      parsedDefaults = outputDefaultsSchema.parse(defaults),
      fields = ["durationMs", "severity", "sound", "speech"] as const,
      // Merge field by field: omitted overrides inherit; false, null and zero remain deliberate.
      applyDefaults = (alert: Alert) => ({
        ...alert,
        ...Object.fromEntries(
          fields
            .filter((key) => alert[key] === undefined && parsedDefaults[key] !== undefined)
            .map((key) => [key, parsedDefaults[key]]),
        ),
        id: alert.id ?? id,
      });
    if (result === undefined) {
      return { kind: "none" };
    }
    if (Array.isArray(result)) {
      return { alerts: result.map(applyDefaults), kind: "resolved" };
    }
    if ("messageKey" in result) {
      return { alerts: [applyDefaults(result)], kind: "resolved" };
    }
    if (result.kind === "unknown") {
      return {
        kind: "unknown",
        reason: result.reason,
        ...(result.alert === undefined ? {} : { alert: applyDefaults(result.alert) }),
      };
    }
    if (result.kind === "resolved") {
      return { ...result, alerts: result.alerts.map(applyDefaults) };
    }
    return result;
  },
  authoring = { forEvents, messages, normalize, outputDefaultsSchema };

// oxlint-disable-next-line import/no-named-export -- SDK adapters share the checked declaration and outcome contracts.
export type { Alert, Message, Outcome, OutputDefaults, QueryOutcome, Resolution, Rule, RuleData };
export default authoring;
