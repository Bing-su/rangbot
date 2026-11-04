import type { ChatTextMode } from "$src/engine/chat/chat-rule-schema";
import { content } from "$src/engine/content";
import type { PositionRequest } from "$src/engine/input/position-query";
import type { LogEvent } from "$src/engine/log/log-event";
import type {
  CancelContext,
  ContinuationContext,
  Fields,
  FightState,
  LogMatcher,
  OneOrMany,
  PostRunContext,
  RuleContext,
  RuleState,
} from "$src/engine/session/encounter-log-rule";
import type { sessionSchemas } from "$src/engine/session/session-schema";
import type { z } from "zod";

type SessionCue = z.input<typeof sessionSchemas.encounterSchema>["timelineTriggers"];
type CueAlert = Omit<
  NonNullable<SessionCue>[number],
  "beforeMs" | "elapsedValueKey" | "entryId" | "order" | "resolveParameters" | "waitMs"
>;
type CueRule = {
  readonly eventKind?: never;
  readonly eventGroup?: never;
  readonly id: string;
  readonly on: {
    readonly kind: "timelineCue";
    readonly eventId: OneOrMany<string>;
    readonly beforeMs?: number;
  };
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
      eventKind: "gameLog";
      match: Omit<ChatFields, "text"> &
        Required<Pick<ChatFields, "code">> & {
          text: GameLogText;
        };
    };
type Kind = LogEvent["kind"];
type MatchPhase = { phase?: OneOrMany<string> };
type Context<Fight extends FightState, K extends Kind> = Omit<RuleContext<K>, "fight"> & {
  readonly fight: Readonly<Fight>;
};
type Continuation<Fight extends FightState, K extends Kind> = Omit<
  ContinuationContext<K>,
  "fight"
> & {
  readonly fight: Readonly<Fight>;
};
type Hooks<Fight extends FightState, K extends Kind> = {
  readonly outputMessages?: readonly string[];
  readonly condition?: (context: Context<Fight, K>) => boolean;
  readonly capture?: (context: Context<Fight, K>) => RuleState;
  readonly delayMs?: number | ((context: Continuation<Fight, K>) => number);
  readonly postRun?: (
    context: Omit<PostRunContext<K>, "fight"> & { readonly fight: Readonly<Fight> },
  ) =>
    | {
        state?: RuleState;
        fight?: FightState extends Fight ? never : Fight;
        retract?: readonly string[];
        cancelTasks?: readonly string[];
        alerts?: NonNullable<z.input<typeof sessionSchemas.postRunSchema>["alerts"]>;
      }
    | undefined;
  readonly request?: (context: Continuation<Fight, K>) => PositionRequest | undefined;
  readonly guard?: (context: Continuation<Fight, K>) => boolean;
  readonly instance?: (event: RuleContext<K>["event"]) => string;
  readonly task?: {
    readonly key: (context: Continuation<Fight, K>) => string;
    readonly cancelOn?: {
      readonly on: LogMatcher;
      readonly matches: (context: CancelContext) => boolean;
    };
  };
  readonly initialState?: () => RuleState;
  readonly preRun?: (context: Context<Fight, K>) => RuleState;
} & (FightState extends Fight
  ? { readonly updateFight?: never }
  : { readonly updateFight?: (context: Context<Fight, K>) => Fight }) &
  (
    | {
        readonly alert: Pick<CueAlert, "messageKey" | "severity" | "speechKey" | "sound">;
        readonly resolve?: (context: Continuation<Fight, K>) => RuleState;
        readonly outputId?: (context: Continuation<Fight, K>) => string;
      }
    | { readonly alert?: never; readonly resolve?: never; readonly outputId?: never }
  );
type Ownership = {
  readonly id: string;
  readonly scope?: "fight" | "phase" | "territory";
  readonly suppressMs?: number;
};
type LogRule<Fight extends FightState> = {
  [K in Kind]: Ownership & { readonly eventGroup?: never } & Hooks<Fight, K> &
    Extract<AuthoredMatcher, { eventKind: K }> & { readonly match?: MatchPhase };
}[Kind];

type HandlerMatcher<Matcher> = Matcher extends AuthoredMatcher
  ? Omit<Matcher, "eventKind"> & { readonly match?: MatchPhase }
  : never;

type GroupRule<Fight extends FightState, Groups extends Record<string, Kind>> = {
  [Name in keyof Groups]: Ownership & {
    readonly eventGroup: Name;
    readonly eventKind?: never;
    readonly match?: Fields<Extract<LogEvent, { kind: Groups[Name] }>> & MatchPhase;
    readonly condition?: (context: Context<Fight, Groups[Name]>) => boolean;
    readonly events: {
      readonly [K in Groups[Name]]: Hooks<Fight, K> &
        HandlerMatcher<Extract<AuthoredMatcher, { eventKind: K }>>;
    };
  };
}[keyof Groups];

const { hasJobLabel } = content;
export { hasJobLabel };
export type { RuleContext };

export type EncounterDefinition<
  Fight extends FightState = FightState,
  Groups extends Record<string, Kind> = never,
> = {
  readonly id: string;
  readonly zoneId: string;
  readonly triggers?: readonly (
    | CueRule
    | LogRule<Fight>
    | ([Groups] extends [never] ? never : GroupRule<Fight, Groups>)
  )[];
} & (FightState extends Fight
  ? { readonly initialFight?: () => Fight }
  : { readonly initialFight: () => Fight });
