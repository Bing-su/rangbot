import type { RuleContext } from "$src/content/api";

import type { Member, Status } from "./state";

export function addMember(members: readonly Member[], id: string, name: string): readonly Member[] {
  return members.some((member) => member.id === id) ? members : [...members, { id, name }];
}

export function addStatus(
  statuses: readonly Status[],
  {
    targetId: id,
    target: name,
    effectId,
    count,
  }: { targetId: string; target: string; effectId: string; count: string },
): readonly Status[] {
  return statuses.some((status) => status.id === id && status.effectId === effectId)
    ? statuses
    : [...statuses, { id, name, effectId, count }];
}

export function unmarkedParty(
  world: RuleContext["world"],
  marked: readonly Member[],
): readonly Member[] {
  const party = world.partyRoster()?.event.party.filter(({ inParty }) => inParty) ?? [];
  return party
    .filter(({ id }) => !marked.some((member) => world.actor(id).matches(member.id)))
    .map(({ id, name }) => ({ id, name: name ?? "???" }));
}

export function standardParty(world: RuleContext["world"]): boolean {
  const party = world.partyRoster()?.event.party.filter(({ inParty }) => inParty) ?? [];
  const roles = party.map(({ id }) => world.actor(id).role());
  return (
    roles.length === 4 &&
    roles.every((role) => role !== undefined) &&
    roles.filter((role) => role === "dps").length === 2
  );
}
