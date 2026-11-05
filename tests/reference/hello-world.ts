import type { Context, Rule } from "$project/tests/reference/mechanic-contract";
import * as evidence from "$project/tests/reference/mechanic-evidence";
import { z } from "zod";

import { messages } from "./messages";

type Color = "red" | "blue";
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
    playerId: evidence.actorIdSchema.optional(),
  }),
  initial = (): State => ({
    count: 0,
    defamation: [],
    patchCount: 0,
    regression: {},
    rot: {},
    smell: {},
  }),
  create = (raw: unknown) => {
    const { language, playerId } = optionsSchema.parse(raw),
      // Standalone mechanic replays can supply an identity. Ordered host input observes it.
      localPlayer = (world: Context<State>["world"]) => world.primaryPlayer()?.id ?? playerId,
      isLocalTarget = ({ event, world }: Context<State>) =>
        event.targetId !== undefined && event.targetId === localPlayer(world),
      observedStatus = ({ event, world }: Context<State>, sequence?: number) => {
        const { id, sourceId, targetId } = event;
        if (id === undefined || sourceId === undefined || targetId === undefined) {
          return undefined;
        }
        return world.statusEffect({ effectId: id, sourceId, targetId }, sequence);
      },
      captureApplication: NonNullable<Rule<State>["preRun"]> = (_data, context) => {
        const status = observedStatus(context);
        if (status?.kind === "active") {
          return { sequence: status.observation.applicationSequence };
        }
        return undefined;
      },
      sameApplication = (context: Context<State>) => {
        const { sequence } = context.capture;
        if (typeof sequence === "number") {
          return observedStatus(context, sequence)?.kind === "active";
        }
        // Standalone fixtures can specify a player without carrying ordered status evidence.
        return playerId !== undefined && context.world.primaryPlayer() === undefined;
      },
      rules: readonly Rule<State>[] = [
        {
          id: "hw-timeline-label",
          on: messages.cue("helloWorld"),
          resolve: () => ({
            alerts: [messages.alert("hello-world/timeline", "helloWorld", {}, "info")],
          }),
        },
        {
          id: "hw-smell",
          on: { id: ["D6D", "D6E", "D6F"], kind: "GainsEffect" },
          preRun: (data, { event }) => {
            if (event.targetId === undefined) {
              return;
            }
            if (event.id === "D6D") {
              if (!data.defamation.includes(event.targetId)) {
                data.defamation.push(event.targetId);
              }
            } else {
              const color = event.id === "D6E" ? "red" : "blue",
                previous = data.smell[event.targetId];
              // Contradictions must survive duplicate packets; last-write-wins can manufacture agreement.
              data.smell[event.targetId] =
                previous === undefined || previous === color ? color : "conflict";
              if (
                data.smell[event.targetId] === "conflict" &&
                data.defamation.includes(event.targetId)
              ) {
                delete data.color;
              }
            }
          },
          resolve: ({ data, event }) => {
            if (
              event.targetId !== undefined &&
              data.defamation.includes(event.targetId) &&
              data.smell[event.targetId] === "conflict"
            ) {
              return messages.unknown(
                "hello-world/color",
                "contradictory defamation smell history",
              );
            }
            return {};
          },
        },
        {
          delayMs: 500,
          id: "hw-color",
          on: { id: "D6D", kind: "GainsEffect" },
          policy: "once",
          postRun: (data) => {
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
          },
        },
        {
          delayMs: 500,
          id: "hw-color-output",
          on: { id: "D6D", kind: "GainsEffect" },
          policy: "once",
          resolve: ({ data }) =>
            data.color === undefined
              ? messages.unknown("hello-world/color", "two consistent defamation colors required")
              : {
                  alerts: [
                    messages.alert(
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
          on: { id: ["D65", "DC6"], kind: "GainsEffect" },
          preRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              data.rot[event.targetId] = event.id === "D65" ? "blue" : "red";
            }
          },
        },
        {
          id: "hw-rot-loss",
          on: { id: ["D65", "DC6"], kind: "LosesEffect" },
          postRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              Reflect.deleteProperty(data.rot, event.targetId);
            }
          },
        },
        {
          id: "hw-tower",
          on: { id: "7B6F", kind: "StartsUsing" },
          resolve: ({ data, world }) => {
            const local = localPlayer(world),
              color = local === undefined ? undefined : data.rot[local];
            if (color === undefined || data.color === undefined) {
              return messages.unknown(
                `hello-world/tower/${data.count}`,
                "rot or defamation color unavailable",
              );
            }
            return {
              alerts: [
                messages.alert(`hello-world/tower/${data.count}`, "tower", {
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
          condition: ({ data }) => data.count < 3,
          id: "hw-pass",
          on: { id: ["7B5F", "7B60"], kind: "Ability" },
          postRun: (data) => {
            data.rot = {};
            data.count += 1;
          },
          resolve: ({ data, world }) => ({
            alerts: [
              messages.alert(
                `hello-world/pass/${data.count}`,
                data.rot[localPlayer(world) ?? ""] === undefined ? "getRotUnknown" : "passRot",
                {},
                "info",
              ),
            ],
            retract: [`hello-world/tower/${data.count}`, "hello-world/spread"],
          }),
          suppressMs: 1000,
        },
        {
          condition: isLocalTarget,
          delayMs: ({ event }) => (event.durationMs ?? 0) - 8750,
          guard: sameApplication,
          id: "hw-tether-tower",
          key: ({ event }) => event.id ?? "",
          on: { id: ["D71", "DAF"], kind: "GainsEffect" },
          preRun: captureApplication,
          resolve: ({ data, event }) => {
            if (data.color === undefined) {
              return messages.unknown("hello-world/tether-tower", "defamation color unavailable");
            }
            const stackColor = data.color === "red" ? "blue" : "red",
              remote = event.id === "D71",
              final = (event.durationMs ?? 0) >= 80_000,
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
                messages.alert("hello-world/tether-tower", key, {
                  color: messages.word(language, color),
                }),
              ],
            };
          },
        },
        {
          id: "hw-regression",
          on: { id: ["DC9", "DCA"], kind: "GainsEffect" },
          preRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              data.regression[event.targetId] = event.id === "DC9" ? "local" : "remote";
            }
          },
        },
        {
          condition: isLocalTarget,
          delayMs: ({ event }) => (event.durationMs ?? 0) - 6000,
          guard: (context) =>
            sameApplication(context) &&
            context.data.regression[context.event.targetId ?? ""] !== undefined,
          id: "hw-break",
          on: { id: ["DC9", "DCA"], kind: "GainsEffect" },
          preRun: captureApplication,
          resolve: ({ data, event }) => {
            const regression = data.regression[event.targetId ?? ""];
            if (
              (data.patchCount % 2 === 1 && regression === "local") ||
              (data.patchCount === 7 && regression === "remote")
            ) {
              return { alerts: [messages.alert("hello-world/break", "breakTether", {})] };
            }
            return { diagnostic: "no observed break requiring this regression" };
          },
        },
        {
          id: "hw-regression-loss",
          on: { id: ["DC9", "DCA"], kind: "LosesEffect" },
          postRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              Reflect.deleteProperty(data.regression, event.targetId);
            }
          },
          resolve: (context) => ({
            retract: isLocalTarget(context) ? ["hello-world/break"] : [],
          }),
        },
        {
          delayMs: ({ event }) => event.durationMs ?? 0,
          id: "hw-patch",
          on: { id: "DBC", kind: "GainsEffect" },
          postRun: (data) => {
            if (data.patchCount === 8) {
              data.patchCount = 0;
            }
          },
          preRun: (data) => {
            data.patchCount += 1;
          },
          suppressMs: 1000,
        },
        {
          condition: isLocalTarget,
          delayMs: ({ event }) => (event.durationMs ?? 0) - 3000,
          guard: (context) =>
            sameApplication(context) &&
            context.data.rot[context.event.targetId ?? ""] ===
              (context.event.id === "D65" ? "blue" : "red"),
          id: "hw-spread",
          on: { id: ["D65", "DC6"], kind: "GainsEffect" },
          postRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              Reflect.deleteProperty(data.rot, event.targetId);
            }
          },
          preRun: captureApplication,
          resolve: () => ({ alerts: [messages.alert("hello-world/spread", "spread", {}, "info")] }),
        },
      ];
    return { initial: initial(), resetOnPullEnd: true, rules };
  },
  helloWorld = { create, initial };
export { helloWorld };
