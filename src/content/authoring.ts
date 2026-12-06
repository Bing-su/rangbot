import type { ChatTextMode } from "$src/engine/chat/chat-rule-schema";
import { content } from "$src/engine/content";
import type { PositionRequest } from "$src/engine/input/position-query";
import type { LogEvent } from "$src/engine/log/log-event";
import type {
  CancelContext,
  ContinuationContext,
  RuleContext as EngineRuleContext,
  Fields,
  LogMatcher,
  OneOrMany,
  PostRunContext,
  RuleEvent,
  RuleState,
  SharedState,
  WatchExpiryContext,
} from "$src/engine/session/encounter-log-rule";
import type { sessionSchemas } from "$src/engine/session/session-schema";
import type {
  ContentOptionValues,
  ContentSettingsDefinition,
  NoContentOptions,
} from "$src/settings/content-options";
import type { Immutable } from "immer";
import type { z } from "zod";

type SessionCue = z.input<typeof sessionSchemas.encounterSchema>["timelineTriggers"];
type LogAlert = NonNullable<
  NonNullable<z.input<typeof sessionSchemas.encounterSchema>["encounterLogRules"]>[number]["alert"]
>;
type SessionCueAlert = NonNullable<SessionCue>[number];
type CueResolver = NonNullable<SessionCueAlert["resolve"]>;
export type CueAlert<State extends SharedState = SharedState> = Omit<
  SessionCueAlert,
  "beforeMs" | "condition" | "entryId" | "order" | "resolve" | "resolveParameters" | "suppression"
> & {
  readonly resolve?: (
    world: Parameters<CueResolver>[0],
    state: StateSnapshot<State> | undefined,
  ) => ReturnType<CueResolver>;
};
type CueRule<State extends SharedState> = {
  // Cues inherit KDL ownership; declaring absence also preserves default-scope hook inference.
  readonly scope?: never;
  readonly eventKind?: never;
  readonly eventGroup?: never;
  readonly id: string;
  readonly on: {
    readonly kind: "timelineCue";
    readonly eventId: OneOrMany<string>;
    readonly beforeMs?: number;
    readonly suppressMs?: number;
  };
  readonly condition?: (context: { readonly state: StateSnapshot<State> }) => boolean;
  readonly alert: CueAlert<State>;
};
type GameLog = Extract<LogEvent, { kind: "gameLog" }>;
type ChatFields = Fields<GameLog>;
type GameLogText =
  | OneOrMany<string>
  | ({
      mode?: ChatTextMode;
    } & ({ logText: string; value?: never } | { value: OneOrMany<string>; logText?: never }));
type AuthoredMatcher =
  | Exclude<LogMatcher, { eventKind: "gameLog" }>
  | {
      eventKind: "ActionEffect";
      match?: Fields<Extract<LogEvent, { kind: "Ability" | "NetworkAOEAbility" }>>;
    }
  | {
      eventKind: "gameLog";
      match: Omit<ChatFields, "text"> &
        Required<Pick<ChatFields, "code">> & {
          text: GameLogText;
        };
    };
type Kind = RuleEvent["kind"] | "ActionEffect";
type ObservedKind<K extends Kind> = K extends "ActionEffect" ? "Ability" | "NetworkAOEAbility" : K;
type SettingsDefinition = ContentSettingsDefinition | undefined;
type SettingsOptions<Settings extends SettingsDefinition> =
  Settings extends ContentSettingsDefinition ? ContentOptionValues<Settings> : NoContentOptions;
type RuleContext<
  K extends Kind = Kind,
  State extends SharedState | undefined = SharedState | undefined,
  Settings extends SettingsDefinition = undefined,
> = Omit<EngineRuleContext<ObservedKind<K>, SettingsOptions<Settings>>, "state"> & {
  readonly state: StateSnapshot<State>;
};
type MatchPhase = { phase?: OneOrMany<string> };
// SharedState is already recursively read-only; convert concrete content records only.
type StateSnapshot<State extends SharedState | undefined> = State extends undefined
  ? undefined
  : SharedState extends State
    ? SharedState
    : Immutable<State>;
// The generic JSON record is already readonly; only concrete capture shapes need conversion.
type IsSharedCapture<Capture extends SharedState> = string extends keyof Capture
  ? SharedState extends Capture
    ? true
    : false
  : false;
type CaptureSnapshot<Capture extends SharedState> =
  IsSharedCapture<Capture> extends true ? SharedState : Immutable<Capture>;
type Continuation<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState,
  Settings extends SettingsDefinition,
> = Omit<ContinuationContext<ObservedKind<K>, SettingsOptions<Settings>>, "state" | "capture"> & {
  readonly state: StateSnapshot<State>;
  readonly capture: CaptureSnapshot<Capture>;
};
type Decision = z.input<typeof sessionSchemas.postRunSchema>;
type PostRunResult<State extends SharedState | undefined> = Omit<Decision, "state"> & {
  state?: State extends SharedState
    ? SharedState extends State
      ? never
      : Immutable<State>
    : never;
};
type ResponseContext<
  Event,
  State extends SharedState | undefined,
  Capture extends SharedState,
  Settings extends SettingsDefinition,
> = Omit<
  ContinuationContext<RuleEvent["kind"], SettingsOptions<Settings>>,
  "event" | "state" | "capture"
> & {
  readonly event: Immutable<Event>;
  readonly capture: CaptureSnapshot<Capture>;
  readonly state: StateSnapshot<State>;
};
type ResponseDefinition<
  Event = unknown,
  State extends SharedState | undefined = SharedState | undefined,
  Capture extends SharedState = SharedState,
  Settings extends SettingsDefinition = undefined,
> = {
  readonly evaluate: (context: ResponseContext<Event, State, Capture, Settings>) => Pick<
    Decision,
    "alerts" | "diagnostic"
  > & {
    localState?: never;
    state?: never;
    retract?: never;
    cancelTasks?: never;
  };
};
type CompletionResult<State extends SharedState | undefined> = Omit<
  PostRunResult<State>,
  "alerts"
> & { alerts?: never };
type PostRunInput<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState,
  Settings extends SettingsDefinition,
> = Omit<PostRunContext<ObservedKind<K>, SettingsOptions<Settings>>, "state" | "capture"> & {
  readonly state: StateSnapshot<State>;
  readonly capture: CaptureSnapshot<Capture>;
};
export type AuthoredTask<Schedule, Cancellation> = (
  | {
      readonly key?: (context: Schedule) => string;
      readonly policy?: z.input<typeof sessionSchemas.taskPolicySchema>;
      readonly oncePerRound?: never;
    }
  | {
      readonly key: (context: Schedule) => string;
      readonly oncePerRound: true;
      readonly policy?: never;
    }
) & {
  readonly cancelOn?:
    | { readonly triggerId: string | readonly string[] }
    | { readonly on: LogMatcher; readonly matches: (context: Cancellation) => boolean };
};

type Hooks<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState,
  Settings extends SettingsDefinition,
> = {
  readonly condition?: (context: RuleContext<K, State, Settings>) => boolean;
  readonly delayMs?: number | ((context: Continuation<State, K, Capture, Settings>) => number);
  readonly request?: (
    context: Continuation<State, K, Capture, Settings>,
  ) => PositionRequest | undefined;
  readonly watch?: {
    readonly intervalMs: number;
    readonly timeoutMs: number;
    readonly until: (context: Continuation<State, K, Capture, Settings>) => boolean;
    readonly onExpire?: (
      context: Omit<
        WatchExpiryContext<ObservedKind<K>, SettingsOptions<Settings>>,
        "state" | "capture"
      > & {
        readonly state: StateSnapshot<State>;
        readonly capture: CaptureSnapshot<Capture>;
      },
    ) => PostRunResult<State> | undefined;
  };
  readonly guard?: (context: Continuation<State, K, Capture, Settings>) => boolean;
  readonly instance?: (event: RuleContext<K>["event"]) => string;
  readonly task?: AuthoredTask<
    Continuation<State, K, Capture, Settings>,
    Omit<CancelContext, "capture"> & { readonly capture: CaptureSnapshot<Capture> }
  >;
  readonly initialLocalState?: () => RuleState;
  readonly preRun?: (context: RuleContext<K, State, Settings>) => RuleState;
} & (State extends SharedState
  ? SharedState extends State
    ? { readonly updateState?: never }
    : { readonly updateState?: (context: RuleContext<K, State, Settings>) => Immutable<State> }
  : { readonly updateState?: never }) &
  (
    | {
        readonly response: ResponseDefinition<
          Extract<RuleEvent, { kind: ObservedKind<K> }>,
          State,
          Capture,
          Settings
        >;
        readonly alert?: never;
        readonly resolve?: never;
        readonly outputId?: never;
        readonly postRun?: (
          context: PostRunInput<State, K, Capture, Settings>,
        ) => CompletionResult<State> | undefined;
      }
    | ({
        readonly response?: never;
        readonly postRun?: (
          context: PostRunInput<State, K, Capture, Settings>,
        ) => PostRunResult<State> | undefined;
      } & (
        | {
            readonly alert: LogAlert;
            readonly resolve?: (context: Continuation<State, K, Capture, Settings>) => RuleState;
            readonly outputId?: (context: Continuation<State, K, Capture, Settings>) => string;
          }
        | { readonly alert?: never; readonly resolve?: never; readonly outputId?: never }
      ))
  );
type Ownership = {
  readonly id: string;
  readonly scope?: "encounter" | "phase";
};
type RuleHooks<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState,
  Settings extends SettingsDefinition,
> = Hooks<State, K, Capture, Settings> & {
  readonly suppressMs?: number | ((context: RuleContext<K, State, Settings>) => number);
} & ([Capture] extends [never]
    ? { readonly capture?: (context: RuleContext<K, State, Settings>) => SharedState }
    : IsSharedCapture<Capture> extends true
      ? {
          readonly capture?: (
            context: RuleContext<K, State, Settings>,
          ) => CaptureSnapshot<Capture> & SharedState;
        }
      : {
          readonly capture: (
            context: RuleContext<K, State, Settings>,
          ) => CaptureSnapshot<Capture> & SharedState;
        });
type TerritoryOwnership = Omit<Ownership, "scope"> & { readonly scope: "territory" };
type LogRule<
  State extends SharedState | undefined,
  Owner extends Ownership | TerritoryOwnership,
  Capture extends SharedState,
  Settings extends SettingsDefinition,
> = {
  [K in Kind]: Owner &
    RuleHooks<State, K, Capture, Settings> & { readonly eventGroup?: never } & Extract<
      AuthoredMatcher,
      { eventKind: K }
    > & { readonly match?: MatchPhase };
}[Kind];

type HandlerMatcher<Matcher> = Matcher extends AuthoredMatcher
  ? Omit<Matcher, "eventKind"> & { readonly match?: MatchPhase }
  : never;

type GroupHooks<
  State extends SharedState | undefined,
  Kinds extends Kind,
  Settings extends SettingsDefinition,
> = {
  readonly suppressMs?: number | ((context: RuleContext<Kinds, State, Settings>) => number);
  readonly condition?: (context: RuleContext<Kinds, State, Settings>) => boolean;
  readonly events: {
    readonly [K in Kinds]: OneOrMany<EncounterHandler<State, K, never, Settings>>;
  };
};
type GroupRule<
  State extends SharedState | undefined,
  Groups extends Record<string, Kind>,
  Owner extends Ownership | TerritoryOwnership,
  Settings extends SettingsDefinition,
> = {
  [Name in keyof Groups]: Owner &
    GroupHooks<State, Groups[Name], Settings> & {
      readonly eventGroup: Name;
      readonly eventKind?: never;
      readonly round?: Owner extends TerritoryOwnership
        ? never
        : { readonly startOn: OneOrMany<string>; readonly endOn?: OneOrMany<string> };
      readonly match?: Fields<Extract<RuleEvent, { kind: ObservedKind<Groups[Name]> }>> &
        MatchPhase;
    };
}[keyof Groups];

export type EncounterTrigger<
  State extends SharedState = SharedState,
  Capture extends SharedState = SharedState,
  Settings extends SettingsDefinition = undefined,
> =
  | LogRule<State, Ownership, Capture, Settings>
  | LogRule<undefined, TerritoryOwnership, Capture, Settings>;

type CastTrigger = Extract<EncounterTrigger, { eventKind: "StartsUsing" }>;
type CastMatch = NonNullable<CastTrigger["match"]>;
type CastResponse = NonNullable<CastTrigger["response"]>;
type EncounterCastResponse = NonNullable<Exclude<CastTrigger, TerritoryOwnership>["response"]>;
type CastOptions = {
  readonly condition?: (context: RuleContext<"StartsUsing">) => boolean;
};
type CastRule = CastOptions & {
  id: string;
  eventKind: "StartsUsing";
  match: CastMatch;
};
type SimpleCast<Response extends CastResponse> = CastRule &
  ({ response: Response } | { alert: LogAlert });

export function onCast<Response extends CastResponse>(
  id: string,
  match: CastMatch,
  response: Response,
  options?: CastOptions,
): CastRule & { response: Response };
export function onCast(
  id: string,
  match: CastMatch,
  alert: LogAlert,
  options?: CastOptions,
): CastRule & { alert: LogAlert };
export function onCast<Response extends CastResponse>(
  id: string,
  match: CastMatch,
  output: Response | LogAlert,
  options?: CastOptions,
): SimpleCast<Response>;
export function onCast(
  id: string,
  match: CastMatch,
  output: CastResponse | LogAlert,
  options?: CastOptions,
): SimpleCast<CastResponse> {
  const base: CastRule = { id, eventKind: "StartsUsing", match };
  const condition = options?.condition;
  const rule = condition === undefined ? base : { ...base, condition };
  return "evaluate" in output ? { ...rule, response: output } : { ...rule, alert: output };
}

export function castsFrom(
  source: NonNullable<CastMatch["source"]>,
  options: CastOptions,
): (
  id: string,
  abilityId: NonNullable<CastMatch["abilityId"]>,
  output: EncounterCastResponse | LogAlert,
) => SimpleCast<EncounterCastResponse> {
  return (id, abilityId, output) => onCast(id, { source, abilityId }, output, options);
}

export type EncounterHandler<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState = SharedState,
  Settings extends SettingsDefinition = undefined,
> = RuleHooks<State, K, Capture, Settings> &
  HandlerMatcher<Extract<AuthoredMatcher, { eventKind: K }>>;

const { hasJobLabel } = content;
export { hasJobLabel };
export type { ResponseDefinition, RuleContext, SharedState };

export type EncounterTriggers<
  State extends SharedState = SharedState,
  Groups extends Record<string, Kind> = never,
  Settings extends SettingsDefinition = undefined,
> = NonNullable<EncounterDefinition<State, Groups, Settings>["triggers"]>;

// Collections store independently checked captures; never prevents invoking their callbacks here.
export type EncounterDefinition<
  State extends SharedState = SharedState,
  Groups extends Record<string, Kind> = never,
  Settings extends SettingsDefinition = undefined,
> = {
  readonly id: string;
  readonly zoneId: string | readonly [string, ...string[]];
  readonly rootActor?: (event: LogEvent) => string | undefined;
  readonly resetOn?: readonly (
    | AuthoredMatcher
    | z.input<typeof sessionSchemas.combatResetSchema>
  )[];
  readonly triggers?: readonly (
    | CueRule<State>
    | EncounterTrigger<State, never, Settings>
    | ([Groups] extends [never] ? never : GroupRule<State, Groups, Ownership, Settings>)
    | ([Groups] extends [never]
        ? never
        : GroupRule<undefined, Groups, TerritoryOwnership, Settings>)
  )[];
} & (SharedState extends State
  ? { readonly initialState?: () => State }
  : { readonly initialState: () => State }) &
  (Settings extends ContentSettingsDefinition
    ? { readonly settings: Settings }
    : { readonly settings?: ContentSettingsDefinition });
