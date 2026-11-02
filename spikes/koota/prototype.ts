/* oxlint-disable one-var, no-ternary, no-nested-ternary, new-cap, init-declarations, max-statements, id-length, prefer-destructuring, no-named-export, no-array-sort -- Keep this isolated experiment compatible with ES2022 and the Koota API. */
import { createWorld, relation, trait } from "koota";
import type { Entity } from "koota";

type Input =
  | { at: number; kind: "party"; members: string[]; self: string }
  | { at: number; kind: "topEffect"; target: string; effect: "spread" | "stack" }
  | { at: number; kind: "topComplete" }
  | { at: number; kind: "p10Tether" | "p10Stack" | "p10Entangle"; target: string }
  | { at: number; kind: "tick" | "p10Cleanup" | "wipe" | "sourceLost" };

type Alert =
  | { kind: "top"; result: "spread" | "unknown" }
  | { kind: "top"; result: "stack" | "unmarked"; partner: string; opposites: string[] }
  | { kind: "p10"; result: "stack" | "none" | "unknown" };

const Actor = trait({ id: "" }),
  PartyMember = relation(),
  Effect = trait({ kind: "" }),
  Tether = trait(),
  Stack = trait(),
  Entangle = trait(),
  // This trusted-input experiment isolates mutable world ownership from returned frames.
  create = () => {
    const world = createWorld(),
      party = world.spawn(),
      actors = new Map<string, Entity>();
    let self: string | undefined,
      elapsed = -1,
      topComplete = false,
      topDue: number | undefined,
      lastTop: number | undefined,
      p10Due: number | undefined,
      lastP10: number | undefined;

    const actor = (id: string) => {
        const existing = actors.get(id);
        if (existing !== undefined) {
          return existing;
        }
        const created = world.spawn(Actor({ id }));
        actors.set(id, created);
        return created;
      },
      clearMechanics = () => {
        for (const entity of actors.values()) {
          entity.remove(Effect, Tether, Stack, Entangle);
        }
        topComplete = false;
        topDue = undefined;
        lastTop = undefined;
        p10Due = undefined;
        lastP10 = undefined;
      },
      topResult = (): Alert => {
        const me = self === undefined ? undefined : actors.get(self);
        if (me === undefined || !me.has(PartyMember(party)) || !topComplete) {
          return { kind: "top", result: "unknown" };
        }
        const mine = me.get(Effect)?.kind;
        if (mine === "spread") {
          return { kind: "top", result: "spread" };
        }
        const members = world.query(Actor, PartyMember(party)),
          same = members.filter((entity) => entity !== me && entity.get(Effect)?.kind === mine),
          opposite = members.filter((entity) =>
            mine === "stack"
              ? entity.get(Effect) === undefined
              : entity.get(Effect)?.kind === "stack",
          ),
          partner = same[0]?.get(Actor)?.id,
          opposites = opposite
            .map((entity) => entity.get(Actor)?.id)
            .filter((id): id is string => id !== undefined)
            .sort();
        if (
          members.length !== 8 ||
          same.length !== 1 ||
          partner === undefined ||
          opposites.length !== 2
        ) {
          return { kind: "top", result: "unknown" };
        }
        return { kind: "top", opposites, partner, result: mine === "stack" ? "stack" : "unmarked" };
      },
      p10Result = (): Alert => {
        const me = self === undefined ? undefined : actors.get(self);
        if (me === undefined || !me.has(PartyMember(party))) {
          return { kind: "p10", result: "unknown" };
        }
        return {
          kind: "p10",
          result: !me.has(Tether) && !me.has(Stack) && !me.has(Entangle) ? "stack" : "none",
        };
      },
      drain = (at: number, inclusive: boolean) => {
        const due: { at: number; kind: "top" | "p10" }[] = [];
        if (topDue !== undefined && (topDue < at || (inclusive && topDue === at))) {
          due.push({ at: topDue, kind: "top" });
          topDue = undefined;
        }
        if (p10Due !== undefined && (p10Due < at || (inclusive && p10Due === at))) {
          due.push({ at: p10Due, kind: "p10" });
          p10Due = undefined;
        }
        return due
          .sort((a, b) => a.at - b.at)
          .map((item) => (item.kind === "top" ? topResult() : p10Result()));
      },
      step = (input: Input) => {
        if (!Number.isSafeInteger(input.at) || input.at < 0 || input.at < elapsed) {
          throw new Error("Inputs must use nonnegative monotonic integer milliseconds");
        }
        elapsed = input.at;
        // Reset takes precedence over pending deliveries, including at the same timestamp.
        const reset = input.kind === "wipe" || input.kind === "sourceLost",
          alerts = reset ? [] : drain(input.at, false);
        if (input.kind === "party") {
          for (const entity of actors.values()) {
            entity.remove(PartyMember(party));
          }
          for (const id of input.members) {
            actor(id).add(PartyMember(party));
          }
          self = input.self;
        } else if (input.kind === "topEffect") {
          const entity = actor(input.target);
          if (entity.has(Effect)) {
            entity.set(Effect, { kind: input.effect });
          } else {
            entity.add(Effect({ kind: input.effect }));
          }
          if (input.effect === "stack" && (lastTop === undefined || input.at >= lastTop + 1000)) {
            topDue = input.at + 500;
            lastTop = input.at;
          }
        } else if (input.kind === "topComplete") {
          topComplete = true;
        } else if (input.kind === "p10Tether") {
          actor(input.target).add(Tether);
        } else if (input.kind === "p10Stack") {
          actor(input.target).add(Stack);
          if (lastP10 === undefined || input.at >= lastP10 + 5000) {
            p10Due = input.at + 500;
            lastP10 = input.at;
          }
        } else if (input.kind === "p10Entangle") {
          if (input.target === self) {
            actor(input.target).add(Entangle);
          }
        } else if (input.kind === "p10Cleanup") {
          for (const entity of actors.values()) {
            entity.remove(Tether, Stack, Entangle);
          }
        } else if (reset) {
          clearMechanics();
          if (input.kind === "sourceLost") {
            for (const entity of actors.values()) {
              entity.destroy();
            }
            actors.clear();
            self = undefined;
          }
        }
        if (!reset) {
          alerts.push(...drain(input.at, true));
        }
        const members = world
            .query(Actor, PartyMember(party))
            .map((entity) => entity.get(Actor)?.id)
            .filter((id): id is string => id !== undefined)
            .sort(),
          observed = [...actors.entries()]
            .map(([id, entity]) => ({
              effect: entity.get(Effect)?.kind,
              entangle: entity.has(Entangle),
              id,
              stack: entity.has(Stack),
              tether: entity.has(Tether),
            }))
            .sort((a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
        return { alerts, at: input.at, members, observed, p10Due, self, topComplete, topDue };
      };

    return { destroy: () => world.destroy(), step };
  };

export { create };
export type { Input };
