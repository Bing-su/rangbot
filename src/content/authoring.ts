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
  RuleState,
  SharedState,
  WatchExpiryContext,
} from "$src/engine/session/encounter-log-rule";
import type { sessionSchemas } from "$src/engine/session/session-schema";
import type { ContentSettingsDefinition } from "$src/settings/content-options";
import type { Immutable } from "immer";
import type { z } from "zod";

type SessionCue = z.input<typeof sessionSchemas.encounterSchema>["timelineTriggers"];
type TimelineAudience = z.input<typeof sessionSchemas.encounterSchema>["timelineAudience"];
type LogAlert = NonNullable<
  NonNullable<z.input<typeof sessionSchemas.encounterSchema>["encounterLogRules"]>[number]["alert"]
>;
type CueAlert = Omit<
  NonNullable<SessionCue>[number],
  "beforeMs" | "condition" | "entryId" | "order" | "resolveParameters" | "suppression"
>;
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
  readonly alert: CueAlert;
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
type Kind = LogEvent["kind"] | "ActionEffect";
type ObservedKind<K extends Kind> = K extends "ActionEffect" ? "Ability" | "NetworkAOEAbility" : K;
type RuleContext<
  K extends Kind = Kind,
  State extends SharedState | undefined = SharedState | undefined,
> = Omit<EngineRuleContext<ObservedKind<K>>, "state"> & {
  readonly state: StateSnapshot<State>;
};
type MatchPhase = { phase?: OneOrMany<string> };
// SharedState is already recursively read-only; convert concrete content records only.
type StateSnapshot<State extends SharedState | undefined> = State extends undefined
  ? undefined
  : SharedState extends State
    ? SharedState
    : Immutable<State>;
type Context<State extends SharedState | undefined, K extends Kind> = Omit<
  RuleContext<K>,
  "state"
> & {
  readonly state: StateSnapshot<State>;
};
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
  Capture extends SharedState = SharedState,
> = Omit<ContinuationContext<ObservedKind<K>>, "state" | "capture"> & {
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
> = Omit<ContinuationContext, "event" | "state" | "capture"> & {
  readonly event: Immutable<Event>;
  readonly capture: CaptureSnapshot<Capture>;
  readonly state: StateSnapshot<State>;
};
type ResponseDefinition<
  Event = unknown,
  State extends SharedState | undefined = SharedState | undefined,
  Capture extends SharedState = SharedState,
> = {
  readonly evaluate: (context: ResponseContext<Event, State, Capture>) => Pick<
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
> = Omit<PostRunContext<ObservedKind<K>>, "state" | "capture"> & {
  readonly state: StateSnapshot<State>;
  readonly capture: CaptureSnapshot<Capture>;
};
type Hooks<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState = SharedState,
> = {
  readonly condition?: (context: Context<State, K>) => boolean;
  readonly delayMs?: number | ((context: Continuation<State, K, Capture>) => number);
  readonly request?: (context: Continuation<State, K, Capture>) => PositionRequest | undefined;
  readonly watch?: {
    readonly intervalMs: number;
    readonly timeoutMs: number;
    readonly until: (context: Continuation<State, K, Capture>) => boolean;
    readonly onExpire?: (
      context: Omit<WatchExpiryContext<ObservedKind<K>>, "state" | "capture"> & {
        readonly state: StateSnapshot<State>;
        readonly capture: CaptureSnapshot<Capture>;
      },
    ) => PostRunResult<State> | undefined;
  };
  readonly guard?: (context: Continuation<State, K, Capture>) => boolean;
  readonly instance?: (event: RuleContext<K>["event"]) => string;
  readonly task?: {
    readonly key?: (context: Continuation<State, K, Capture>) => string;
    readonly policy?: "once" | "replace";
    readonly cancelOn?:
      | { readonly triggerId: string | readonly string[] }
      | {
          readonly on: LogMatcher;
          readonly matches: (
            context: Omit<CancelContext, "capture"> & {
              readonly capture: CaptureSnapshot<Capture>;
            },
          ) => boolean;
        };
  };
  readonly initialLocalState?: () => RuleState;
  readonly preRun?: (context: Context<State, K>) => RuleState;
} & (State extends SharedState
  ? SharedState extends State
    ? { readonly updateState?: never }
    : { readonly updateState?: (context: Context<State, K>) => Immutable<State> }
  : { readonly updateState?: never }) &
  (
    | {
        readonly response: ResponseDefinition<
          Extract<LogEvent, { kind: ObservedKind<K> }>,
          State,
          Capture
        >;
        readonly alert?: never;
        readonly resolve?: never;
        readonly outputId?: never;
        readonly postRun?: (
          context: PostRunInput<State, K, Capture>,
        ) => CompletionResult<State> | undefined;
      }
    | ({
        readonly response?: never;
        readonly postRun?: (
          context: PostRunInput<State, K, Capture>,
        ) => PostRunResult<State> | undefined;
      } & (
        | {
            readonly alert: LogAlert;
            readonly resolve?: (context: Continuation<State, K, Capture>) => RuleState;
            readonly outputId?: (context: Continuation<State, K, Capture>) => string;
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
  Capture extends SharedState = SharedState,
> = Hooks<State, K, Capture> & {
  readonly suppressMs?: number | ((context: Context<State, K>) => number);
} & ([Capture] extends [never]
    ? { readonly capture?: (context: Context<State, K>) => SharedState }
    : IsSharedCapture<Capture> extends true
      ? {
          readonly capture?: (context: Context<State, K>) => CaptureSnapshot<Capture> & SharedState;
        }
      : {
          readonly capture: (context: Context<State, K>) => CaptureSnapshot<Capture> & SharedState;
        });
type TerritoryOwnership = Omit<Ownership, "scope"> & { readonly scope: "territory" };
type LogRule<
  State extends SharedState | undefined,
  Owner extends Ownership | TerritoryOwnership = Ownership,
  Capture extends SharedState = SharedState,
> = {
  [K in Kind]: Owner &
    RuleHooks<State, K, Capture> & { readonly eventGroup?: never } & Extract<
      AuthoredMatcher,
      { eventKind: K }
    > & { readonly match?: MatchPhase };
}[Kind];

type HandlerMatcher<Matcher> = Matcher extends AuthoredMatcher
  ? Omit<Matcher, "eventKind"> & { readonly match?: MatchPhase }
  : never;

type GroupHooks<State extends SharedState | undefined, Kinds extends Kind> = {
  readonly suppressMs?: number | ((context: Context<State, Kinds>) => number);
  readonly condition?: (context: Context<State, Kinds>) => boolean;
  readonly events: {
    readonly [K in Kinds]: EncounterHandler<State, K, never>;
  };
};
type GroupRule<
  State extends SharedState | undefined,
  Groups extends Record<string, Kind>,
  Owner extends Ownership | TerritoryOwnership = Ownership,
> = {
  [Name in keyof Groups]: Owner &
    GroupHooks<State, Groups[Name]> & {
      readonly eventGroup: Name;
      readonly eventKind?: never;
      readonly match?: Fields<Extract<LogEvent, { kind: ObservedKind<Groups[Name]> }>> & MatchPhase;
    };
}[keyof Groups];

export type EncounterTrigger<
  State extends SharedState = SharedState,
  Capture extends SharedState = SharedState,
> = LogRule<State, Ownership, Capture> | LogRule<undefined, TerritoryOwnership, Capture>;

export type EncounterHandler<
  State extends SharedState | undefined,
  K extends Kind,
  Capture extends SharedState = SharedState,
> = RuleHooks<State, K, Capture> & HandlerMatcher<Extract<AuthoredMatcher, { eventKind: K }>>;

const { hasJobLabel } = content;
export { hasJobLabel };
export type { ResponseDefinition, RuleContext, SharedState };

export type EncounterTriggers<
  State extends SharedState = SharedState,
  Groups extends Record<string, Kind> = never,
> = NonNullable<EncounterDefinition<State, Groups>["triggers"]>;

// Collections store independently checked captures; never prevents invoking their callbacks here.
export type EncounterDefinition<
  State extends SharedState = SharedState,
  Groups extends Record<string, Kind> = never,
> = {
  readonly id: string;
  readonly zoneId: string | readonly [string, ...string[]];
  readonly settings?: ContentSettingsDefinition;
  readonly rootActor?: (event: LogEvent) => string | undefined;
  readonly resetOn?: readonly AuthoredMatcher[];
  readonly timelineAudience?: TimelineAudience;
  readonly triggers?: readonly (
    | CueRule<State>
    | EncounterTrigger<State, never>
    | ([Groups] extends [never] ? never : GroupRule<State, Groups>)
    | ([Groups] extends [never] ? never : GroupRule<undefined, Groups, TerritoryOwnership>)
  )[];
} & (SharedState extends State
  ? { readonly initialState?: () => State }
  : { readonly initialState: () => State });
