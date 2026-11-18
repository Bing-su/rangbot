import type { RuleContext } from "$src/content/api";

import type { PartyActor } from "./state";

export function futuresParty(world: RuleContext["world"]): readonly PartyActor[] | undefined {
  const party = world.partyRoster()?.event.party.filter(({ inParty }) => inParty);
  const ids = party?.length === 8 ? party.map(({ id }) => id) : world.partyMembership()?.members;
  if (ids?.length !== 8 || !ids.some(world.player.matches)) {
    return undefined;
  }
  const members = ids.flatMap((raw) => {
    const actor = world.actor(raw);
    return actor.id === undefined
      ? []
      : [{ id: actor.id, name: party?.find(({ id }) => actor.matches(id))?.name ?? null }];
  });
  return new Set(members.map(({ id }) => id)).size === 8 ? members : undefined;
}
