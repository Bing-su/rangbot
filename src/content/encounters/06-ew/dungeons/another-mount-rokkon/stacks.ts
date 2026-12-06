import { type RuleContext, callout } from "$src/content/api";

import type { StackOrder } from "./settings";
import type { Group, Stack, Status } from "./state";

type World = RuleContext["world"];
type Assignment = { durationMs: number; stack: Stack; info: ReturnType<typeof callout> };
type Sequence = { first: Group; second: Group; info: ReturnType<typeof callout> };

export function collectStatus(effects: readonly Status[], event: Status): readonly Status[] {
  const { effectId, target, targetId, durationMs } = event;
  return [
    ...effects.filter((effect) => effect.effectId !== effectId || effect.targetId !== targetId),
    { effectId, target, targetId, durationMs },
  ];
}

export function stackType(
  world: World,
  marked: readonly { targetId: string }[],
  order: StackOrder,
): Stack {
  const members = world.partyRoster()?.event.party.filter(({ inParty }) => inParty);
  if (members?.length !== 4) {
    return "stack";
  }
  const actors = members.map(({ id }) => world.actor(id));
  const markedActors = actors.filter((actor) =>
    marked.some((effect) => actor.matches(effect.targetId)),
  );
  const unmarked = actors.filter((actor) => !markedActors.includes(actor));
  if (markedActors.length !== 2 || actors.some((actor) => actor.role() === undefined)) {
    return "stack";
  }
  const melee = (actor: (typeof actors)[number]) =>
    actor.isRole("tank") || actor.isCategory("melee");
  const support = (actor: (typeof actors)[number]) =>
    actor.isRole("tank") || actor.isRole("healer");
  if (
    order === "meleeRolesPartners" &&
    markedActors.filter(melee).length === 1 &&
    unmarked.filter(melee).length === 1
  ) {
    return "melee";
  }
  const markedSupport = markedActors.filter(support).length;
  const unmarkedSupport = unmarked.filter(support).length;
  if (markedSupport === 1 && unmarkedSupport === 1) {
    return "role";
  }
  return markedSupport + unmarkedSupport === 2 ? "partner" : "stack";
}

export function stackAssignments(
  effects: readonly Status[],
  stackId: string,
  world: World,
  order: StackOrder,
): Assignment | undefined {
  const marked = effects.filter((effect) => effect.effectId === stackId);
  const [first, second] = marked;
  if (first === undefined || second === undefined || marked.length !== 2) {
    return undefined;
  }
  const [player1, player2] =
    first.target < second.target ? [first.target, second.target] : [second.target, first.target];
  return {
    durationMs: first.durationMs,
    stack: stackType(world, marked, order),
    info: {
      messageKey: "stackPlayers",
      values: { player1: player1 || "???", player2: player2 || "???" },
      severity: "info" as const,
    },
  };
}

export function stackSequence(
  effects: readonly Status[],
  stackId: string,
  spreadId: string,
  world: World,
  order: StackOrder,
): Sequence | undefined {
  const assignment = stackAssignments(effects, stackId, world, order);
  const spread = effects.find((effect) => effect.effectId === spreadId);
  if (assignment === undefined || spread === undefined) {
    return undefined;
  }
  const stackFirst = assignment.durationMs < spread.durationMs;
  const first: Group = stackFirst ? assignment.stack : "spread";
  const second: Group = stackFirst ? "spread" : assignment.stack;
  return { first, second, info: assignment.info };
}

export function groupWarning(
  group: Group,
  severity: "alert" | "info" = "alert",
): ReturnType<typeof callout> {
  return callout(`group.${group}`, { severity });
}
