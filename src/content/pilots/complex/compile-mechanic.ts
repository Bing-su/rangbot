import { compileEncounter } from "$src/content/compile-encounter";
import type { EncounterRegistration } from "$src/content/registration";
import type { Context, Rule } from "$src/engine/pilot/mechanic-contract";
import { isClauses, matches } from "$src/engine/pilot/mechanic-evidence";
import { pilotLogEvent } from "$src/engine/pilot/pilot-log-event";
import type {
  ContinuationContext,
  FightState,
  RuleContext,
} from "$src/engine/session/encounter-log-rule";
import { produce } from "immer";

type Binding = NonNullable<Parameters<typeof compileEncounter>[0]["triggers"]>[number];
type Module<Data extends FightState> = { initial: Data; rules: readonly Rule<Data>[] };

const eventKinds = (match: Rule<unknown>["on"]) => {
    const clauses = isClauses(match) ? match : [match];
    return [...new Set(clauses.flatMap(({ kind }) => kind ?? []))];
  },
  // These rules receive their own validated fight snapshot from the common executor.
  context = <Data extends FightState>(
    input: RuleContext,
    event: Context<Data>["event"],
    capture: Context<Data>["capture"] = {},
  ): Context<Data> => ({
    capture,
    // oxlint-disable-next-line typescript/no-unsafe-type-assertion -- Only this module initializes and updates its validated fight snapshot.
    data: input.fight as Data,
    event,
    nowMs: input.nowMs,
    world: input.world,
  }),
  requireEvent = (event: RuleContext["event"]) => {
    const projected = pilotLogEvent(event);
    if (projected === undefined) {
      throw new Error("Missing mechanic event projection.");
    }
    return projected;
  },
  // oxlint-disable-next-line typescript/no-unnecessary-type-parameters -- Restore the authored state type at the compiled boundary.
  continuation = <Data extends FightState>(input: ContinuationContext) =>
    context<Data>(input, requireEvent(input.event), input.capture),
  bind = <Data extends FightState>(rule: Rule<Data>, outputMessages: readonly string[]) => ({
    condition: (input: RuleContext) => {
      const event = pilotLogEvent(input.event);
      return (
        event !== undefined &&
        matches(event, rule.on) &&
        (rule.condition?.(context<Data>(input, event)) ?? true)
      );
    },
    collect:
      rule.preRun === undefined
        ? undefined
        : (input: RuleContext) => {
            const current = context<Data>(input, requireEvent(input.event));
            let capture: Context<Data>["capture"] | undefined;
            const data = produce(current.data, (draft) => {
              capture = rule.preRun?.(draft, current);
            });
            return { fight: data, capture };
          },
    delayMs: (input: ContinuationContext) =>
      typeof rule.delayMs === "function"
        ? rule.delayMs(continuation<Data>(input))
        : (rule.delayMs ?? 0),
    guard: (input: ContinuationContext) => rule.guard?.(continuation<Data>(input)) ?? true,
    outputMessages,
    postRun: (input: ContinuationContext) => {
      const current = continuation<Data>(input),
        result = rule.resolve?.(current),
        data = produce(current.data, (draft) => {
          rule.postRun?.(draft, current);
        });
      return {
        fight: rule.postRun === undefined ? undefined : data,
        alerts: result?.alerts?.map((alert) => ({ ...alert, speechKey: alert.messageKey })),
        retract: result?.retract,
        diagnostic: result?.diagnostic === undefined ? undefined : "insufficientEvidence",
      };
    },
    task: {
      key: (input: ContinuationContext) => rule.key?.(continuation<Data>(input)) ?? "default",
      policy: rule.policy,
    },
  }),
  compileMechanic = <Data extends FightState>(
    definition: {
      id: string;
      zoneId: string;
      cues: readonly Binding[];
      outputMessages: readonly string[];
      collectBeforeStart?: boolean;
    },
    module: Module<Data>,
    timeline: string,
    catalogs: EncounterRegistration["catalogs"],
  ): EncounterRegistration =>
    compileEncounter(
      {
        id: definition.id,
        zoneId: definition.zoneId,
        initialFight: () => module.initial,
        collectBeforeStart: definition.collectBeforeStart,
        triggers: [
          ...definition.cues,
          ...module.rules.flatMap((rule) => {
            const kinds = eventKinds(rule.on).filter((kind) => kind !== "timelineCue");
            return kinds.length === 0
              ? []
              : [
                  {
                    id: rule.id,
                    eventGroup: rule.id,
                    suppressMs: rule.suppressMs,
                    events: Object.fromEntries(
                      kinds.map((kind) => [kind, bind(rule, definition.outputMessages)]),
                    ),
                  },
                ];
          }),
        ],
      },
      timeline,
      catalogs,
    );

export { compileMechanic };
