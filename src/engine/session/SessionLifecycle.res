type sourceChange =
  | @as("territory-notice") TerritoryNotice
  | @as("territory-changed") TerritoryChanged
  | @as("player-invalidated") PlayerInvalidated
  | @as("reset") Reset
  | @as("source-lost") SourceLost

// A repeated notice invalidates actor evidence but leaves progression to KDL.
let resetsEncounter = change =>
  switch change {
  | None | Some(TerritoryNotice) => false
  | Some(TerritoryChanged | PlayerInvalidated | Reset | SourceLost) => true
  }

type reset = | @as("ended") Ended | @as("replaced") Replaced | @as("combat-entered") CombatEntered

type state = {
  rootActorId: option<string>,
  defeatedActorIds: array<string>,
  encounterReset: option<reset>,
}

type actorChange = Unchanged | Respawned(string) | Defeated(string) | Removed

type combat = WorldState.transition

type evidence = {
  actor: actorChange,
  logReset: bool,
  combatReset: option<combat>,
}

// Explicit log endings take precedence over a combat transition on the same input.
let advance = (current: state, evidence) => {
  let defeatedActorIds = switch evidence.actor {
  | Defeated(id) => current.defeatedActorIds->Array.concat([id])
  | Respawned(id) => current.defeatedActorIds->Array.filter(other => other != id)
  | Removed | Unchanged => current.defeatedActorIds
  }
  let encounterReset = switch (evidence.actor, evidence.logReset, evidence.combatReset) {
  | (Defeated(_) | Removed, _, _) | (_, true, _) | (_, _, Some(WorldState.Left)) => Some(Ended)
  | (_, _, Some(WorldState.Entered)) => Some(CombatEntered)
  | (_, _, None) => None
  }
  switch (encounterReset, evidence.actor) {
  | (None, Unchanged) => None
  | (None, _) => Some({...current, defeatedActorIds, encounterReset})
  | (Some(_), _) => Some({rootActorId: None, defeatedActorIds, encounterReset})
  }
}

// Late casts cannot restart a defeated actor until an add confirms its return.
let bindRoot = (current: state, actorId) => {
  let root = Some(actorId)
  if current.defeatedActorIds->Array.includes(actorId) {
    None
  } else {
    let replaced = current.rootActorId != None && current.rootActorId != root
    Some({...current, rootActorId: root, encounterReset: replaced ? Some(Replaced) : None})
  }
}

type timelineAction = ResetOnly | ResetBeforeSignals | Advance

let timelineAction = (current: state, source, zoneChanged) =>
  if zoneChanged || resetsEncounter(source) {
    ResetOnly
  } else {
    switch current.encounterReset {
    | Some(Ended | Replaced) => ResetOnly
    | Some(CombatEntered) => ResetBeforeSignals
    | None => Advance
    }
  }

type ownership = {
  inZone: bool,
  sourceChange: option<sourceChange>,
  encounterReset: option<reset>,
  hasRootScope: bool,
  timelineCleared: option<bool>,
  previousOwner: option<string>,
}

type ownerAction = Release | Keep | Start | CheckLog

// Log mechanics may precede a KDL clock. A replacement actor can start a new
// mechanic on the very input that clears the old clock.
let ownerAction = (input: ownership) =>
  switch input {
  | {inZone: false}
  | {sourceChange: Some(PlayerInvalidated | Reset | SourceLost)}
  | {encounterReset: Some(Ended)}
  | {hasRootScope: false, timelineCleared: Some(_), encounterReset: Some(CombatEntered)}
  | {hasRootScope: false, timelineCleared: Some(true), encounterReset: None} =>
    Release
  | {encounterReset: None, previousOwner: Some(_)} => Keep
  | {hasRootScope: true} => Start
  | {hasRootScope: false} => CheckLog
  }
