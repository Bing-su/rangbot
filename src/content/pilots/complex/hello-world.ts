import type { EncounterDefinition } from "$src/content/authoring";
import { normalizeActorId, sameActor } from "$src/engine/actor-id";
import type {
  ContinuationContext,
  RuleContext,
  RuleState,
} from "$src/engine/session/encounter-log-rule";
import { produce } from "immer";
import { z } from "zod";

import { messages } from "./messages";

type Color = "red" | "blue";
// Actor-keyed state uses one spelling, e.g. AB and 000000ab share the key 000000AB.
type State = {
  color?: Color;
  count: number;
  defamation: string[];
  patchCount: number;
  regression: Record<string, "local" | "remote">;
  rot: Record<string, Color>;
  smell: Record<string, Color | "conflict">;
};

const optionsSchema = z.strictObject({
    language: z.enum(["en", "ko"]),
    playerId: z
      .string()
      .regex(/^[0-9a-f]{1,8}$/i)
      .transform(normalizeActorId)
      .optional(),
  }),
  initial = (): State => ({
    count: 0,
    defamation: [],
    patchCount: 0,
    regression: {},
    rot: {},
    smell: {},
  }),
  outputMessages = [
    "unknown",
    "defamation",
    "tower",
    "getRotUnknown",
    "passRot",
    "stackByTower",
    "betweenTowers",
    "outsideTowers",
    "breakTether",
    "spread",
  ],
  observedStatus = ({ event, world }: RuleContext<"GainsEffect">, sequence?: number) =>
    world.statusEffect(
      { effectId: event.effectId, sourceId: event.sourceId, targetId: event.targetId },
      sequence,
    ),
  captureApplication = (context: RuleContext<"GainsEffect">): RuleState => {
    const status = observedStatus(context);
    return status.kind === "active" ? { sequence: status.observation.applicationSequence } : {};
  },
  define = (raw: unknown, zoneId: string) => {
    const { language, playerId } = optionsSchema.parse(raw),
      localPlayer = (world: RuleContext["world"]) => world.primaryPlayer()?.id ?? playerId,
      isLocalTarget = ({ event, world }: RuleContext<"GainsEffect" | "LosesEffect">) =>
        sameActor(event.targetId, localPlayer(world)),
      sameApplication = (context: ContinuationContext<"GainsEffect">) => {
        const { sequence } = context.capture;
        if (typeof sequence === "number") {
          return observedStatus(context, sequence).kind === "active";
        }
        // Standalone fixtures can supply identity without ordered status evidence.
        return playerId !== undefined && context.world.primaryPlayer() === undefined;
      };
    return {
      id: "hello-world",
      zoneId: zoneId,

      initialState: initial,
      triggers: [
        {
          id: "hw-timeline-label",
          on: messages.cue("helloWorld"),
          alert: {
            messageKey: "helloWorld",
            speechKey: "helloWorld",
            severity: "info",
            outputId: "hello-world/timeline",
          },
        },
        {
          id: "hw-smell",
          eventKind: "GainsEffect",
          match: { effectId: ["D6D", "D6E", "D6F"] },
          updateState: ({ state, event }) => {
            const target = normalizeActorId(event.targetId);
            if (target === undefined) {
              return state;
            }
            return produce(state, (data) => {
              if (event.effectId === "D6D") {
                if (!data.defamation.includes(target)) {
                  data.defamation.push(target);
                }
              } else {
                const color = event.effectId === "D6E" ? "red" : "blue",
                  previous = data.smell[target];
                // Contradictions must survive duplicate packets; last-write-wins can manufacture agreement.
                data.smell[target] =
                  previous === undefined || previous === color ? color : "conflict";
                if (data.smell[target] === "conflict" && data.defamation.includes(target)) {
                  delete data.color;
                }
              }
            });
          },
          outputMessages,
          postRun: ({ state: data, event }) => {
            const target = normalizeActorId(event.targetId);
            if (
              target !== undefined &&
              data.defamation.includes(target) &&
              data.smell[target] === "conflict"
            ) {
              return messages.unavailable(
                "hello-world/color",
                "contradictory defamation smell history",
              );
            }
            return {};
          },
        },
        {
          id: "hw-color",
          eventKind: "GainsEffect",
          match: { effectId: "D6D" },
          delayMs: 500,
          task: { key: () => "default", policy: "once" },
          postRun: ({ state }) => ({
            state: produce(state, (data) => {
              const colors = data.defamation.map((target) => data.smell[target]),
                [first] = colors;
              if (
                colors.length === 2 &&
                first !== undefined &&
                first !== "conflict" &&
                colors.every((color) => color === first)
              ) {
                data.color = first;
              } else {
                delete data.color;
              }
            }),
          }),
        },
        {
          id: "hw-color-output",
          eventKind: "GainsEffect",
          match: { effectId: "D6D" },
          delayMs: 500,
          task: { key: () => "default", policy: "once" },
          outputMessages,
          postRun: ({ state: data }) =>
            data.color === undefined
              ? messages.unavailable(
                  "hello-world/color",
                  "two consistent defamation colors required",
                )
              : {
                  alerts: [
                    messages.spokenAlert(
                      "hello-world/color",
                      "defamation",
                      { color: messages.word(language, data.color) },
                      "info",
                    ),
                  ],
                },
        },
        {
          id: "hw-rot",
          eventKind: "GainsEffect",
          match: { effectId: ["D65", "DC6"] },
          updateState: ({ state, event }) => {
            const target = normalizeActorId(event.targetId);
            if (target === undefined) {
              return state;
            }
            return produce(state, (data) => {
              data.rot[target] = event.effectId === "D65" ? "blue" : "red";
            });
          },
        },
        {
          id: "hw-rot-loss",
          eventKind: "LosesEffect",
          match: { effectId: ["D65", "DC6"] },
          postRun: ({ state, event }) => {
            const target = normalizeActorId(event.targetId);
            if (target === undefined) {
              return {};
            }
            return {
              state: produce(state, (data) => {
                Reflect.deleteProperty(data.rot, target);
              }),
            };
          },
        },
        {
          id: "hw-tower",
          eventKind: "StartsUsing",
          match: { abilityId: "7B6F" },
          outputMessages,
          postRun: ({ state: data, world }) => {
            const local = localPlayer(world),
              color = local === undefined ? undefined : data.rot[local];
            if (color === undefined || data.color === undefined) {
              return messages.unavailable(
                `hello-world/tower/${data.count}`,
                "rot or defamation color unavailable",
              );
            }
            return {
              alerts: [
                messages.spokenAlert(`hello-world/tower/${data.count}`, "tower", {
                  action: messages.word(
                    language,
                    color === data.color ? "defamationAction" : "stack",
                  ),
                  color: messages.word(language, color),
                }),
              ],
            };
          },
        },
        {
          id: "hw-pass",
          eventKind: "Ability",
          match: { abilityId: ["7B5F", "7B60"] },
          condition: ({ state: data }) => data.count < 3,
          suppressMs: 1000,
          outputMessages,
          postRun: ({ state: data, world }) => ({
            alerts: [
              messages.spokenAlert(
                `hello-world/pass/${data.count}`,
                data.rot[localPlayer(world) ?? ""] === undefined ? "getRotUnknown" : "passRot",
                {},
                "info",
              ),
            ],
            retract: [`hello-world/tower/${data.count}`, "hello-world/spread"],
            state: produce(data, (draft) => {
              draft.rot = {};
              draft.count += 1;
            }),
          }),
        },
        {
          id: "hw-tether-tower",
          eventKind: "GainsEffect",
          match: { effectId: ["D71", "DAF"] },
          condition: isLocalTarget,
          delayMs: ({ event }) => event.durationMs - 8750,
          guard: sameApplication,
          task: { key: ({ event }) => event.effectId },
          capture: captureApplication,
          outputMessages,
          postRun: ({ state: data, event }) => {
            if (data.color === undefined) {
              return messages.unavailable(
                "hello-world/tether-tower",
                "defamation color unavailable",
              );
            }
            const stackColor = data.color === "red" ? "blue" : "red",
              remote = event.effectId === "D71",
              final = event.durationMs >= 80_000,
              color = remote || final ? stackColor : data.color;
            let key: "stackByTower" | "betweenTowers" | "outsideTowers" = "outsideTowers";
            if (final) {
              key = "betweenTowers";
            }
            if (remote) {
              key = "stackByTower";
            }
            return {
              alerts: [
                messages.spokenAlert("hello-world/tether-tower", key, {
                  color: messages.word(language, color),
                }),
              ],
            };
          },
        },
        {
          id: "hw-regression",
          eventKind: "GainsEffect",
          match: { effectId: ["DC9", "DCA"] },
          updateState: ({ state, event }) => {
            const target = normalizeActorId(event.targetId);
            if (target === undefined) {
              return state;
            }
            return produce(state, (data) => {
              data.regression[target] = event.effectId === "DC9" ? "local" : "remote";
            });
          },
        },
        {
          id: "hw-break",
          eventKind: "GainsEffect",
          match: { effectId: ["DC9", "DCA"] },
          condition: isLocalTarget,
          delayMs: ({ event }) => event.durationMs - 6000,
          guard: (context) => {
            const target = normalizeActorId(context.event.targetId);
            return (
              target !== undefined &&
              sameApplication(context) &&
              context.state.regression[target] !== undefined
            );
          },
          task: { key: () => "default" },
          capture: captureApplication,
          outputMessages,
          postRun: ({ state: data, event }) => {
            const target = normalizeActorId(event.targetId),
              regression = target === undefined ? undefined : data.regression[target];
            if (
              (data.patchCount % 2 === 1 && regression === "local") ||
              (data.patchCount === 7 && regression === "remote")
            ) {
              return { alerts: [messages.spokenAlert("hello-world/break", "breakTether", {})] };
            }
            return undefined;
          },
        },
        {
          id: "hw-regression-loss",
          eventKind: "LosesEffect",
          match: { effectId: ["DC9", "DCA"] },
          postRun: (context) => {
            const { state: data, event } = context,
              target = normalizeActorId(event.targetId);
            if (target === undefined) {
              return {};
            }
            return {
              retract: isLocalTarget(context) ? ["hello-world/break"] : [],
              state: produce(data, (draft) => {
                Reflect.deleteProperty(draft.regression, target);
              }),
            };
          },
        },
        {
          id: "hw-patch",
          eventKind: "GainsEffect",
          match: { effectId: "DBC" },
          delayMs: ({ event }) => event.durationMs,
          suppressMs: 1000,
          task: { key: () => "default" },
          updateState: ({ state }) =>
            produce(state, (data) => {
              data.patchCount += 1;
            }),
          postRun: ({ state }) => ({
            state: produce(state, (data) => {
              if (data.patchCount === 8) {
                data.patchCount = 0;
              }
            }),
          }),
        },
        {
          id: "hw-spread",
          eventKind: "GainsEffect",
          match: { effectId: ["D65", "DC6"] },
          condition: isLocalTarget,
          delayMs: ({ event }) => event.durationMs - 3000,
          guard: (context) => {
            const target = normalizeActorId(context.event.targetId);
            return (
              target !== undefined &&
              sameApplication(context) &&
              context.state.rot[target] === (context.event.effectId === "D65" ? "blue" : "red")
            );
          },
          task: { key: () => "default" },
          capture: captureApplication,
          outputMessages,
          postRun: ({ state: data, event }) => {
            const target = normalizeActorId(event.targetId);
            if (target === undefined) {
              return {};
            }
            return {
              alerts: [messages.spokenAlert("hello-world/spread", "spread", {}, "info")],
              state: produce(data, (draft) => {
                Reflect.deleteProperty(draft.rot, target);
              }),
            };
          },
        },
      ],
    } satisfies EncounterDefinition<State>;
  },
  helloWorld = { define };
export { helloWorld };
