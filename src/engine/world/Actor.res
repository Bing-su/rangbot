open WorldLog
module Job = {
  type issue = {elapsedMs: float, sequence: float, reason: string, actorId?: string}
  type source =
    | @as("playerStats") PlayerStats
    | @as("repository") Repository
    | @as("addedCombatant") AddedCombatant
    | @as("combatantMemory") CombatantMemory
    | @as("partyRoster") PartyRoster

  type observation = {
    elapsedMs: float,
    sequence: float,
    job: int,
    source: source,
  }
  type record = {generation: float, observation?: observation, removed?: bool}
}
module Position = {
  type position = {id: string, kind: string, x: float, y: float, z: float, heading: option<float>}
  type sample = {elapsedMs: float, event: position, sequence: float}
  type invalidationReason =
    | @as("RemovedCombatant") RemovedActor
    | @as("CombatantMemory") ReplacedFromMemory
    | @as("AddedCombatant") ReplacedActor
    | @as("encounter") BeforeEncounter
  type entry =
    | Observed(sample)
    | Withdrawn({elapsedMs: float, sequence: float, reason: invalidationReason})
}
module Effect = {
  type status = event
  type observation = {
    applicationSequence: option<float>,
    elapsedMs: float,
    event: status,
    sequence: float,
  }
  type t = dict<observation>
}
module Snapshot = {
  type snapshot = event
  type observation = {
    coverage: string,
    elapsedMs: float,
    event: snapshot,
    sequence: float,
  }
  type t = dict<observation>
}

type t = {
  job?: Job.record,
  position?: Position.entry,
  effects?: Effect.t,
  snapshots?: Snapshot.t,
}
let empty: t = freeze(({}: t))
