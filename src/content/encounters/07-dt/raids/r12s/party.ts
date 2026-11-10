import type { world } from "$src/engine/world/world";
import type { CombatRole } from "$src/resources/ffxiv/jobs";

type World = ReturnType<typeof world.queries>;

export function playerRole(current: World): CombatRole | undefined {
  const job = current.player.job();
  return job.kind === "available" ? job.definition?.combatRole : undefined;
}

// The mechanic divides DPS and support; missing jobs do not establish either group.
export function roleGroup(current: World, targetId: string): boolean | undefined {
  const role = playerRole(current);
  const targetJob = current.actor(targetId).job();
  const targetRole = targetJob.kind === "available" ? targetJob.definition?.combatRole : undefined;
  if (role === undefined || targetRole === undefined) {
    return undefined;
  }
  return (role === "dps") === (targetRole === "dps");
}

export function completeParty(current: World): readonly string[] | undefined {
  const roster = current.partyRoster()?.event.party;
  const membership = current.partyMembership();
  let candidates: readonly string[] = [];
  if (roster?.length === 8) {
    candidates = roster.map((member) => member.id);
  } else if (membership?.partyCount === 8 && membership.members.length === 8) {
    candidates = membership.members;
  }
  const ids = candidates.flatMap((id) => {
    const normalized = current.actor(id).id;
    return normalized === undefined ? [] : [normalized];
  });
  return new Set(ids).size === 8 ? ids : undefined;
}
