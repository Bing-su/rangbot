open EncounterDefinition
module Fight = RokkonState
module Input = CombatContext
type group = Fight.group

let status = (event: Input.event): Fight.status => {
  target: event.target,
  targetId: event.targetId,
  effectId: event.effectId,
  durationMs: event.durationMs,
}
let collectStatus = (effects: array<Fight.status>, event) => {
  let current = status(event)
  effects
  ->Array.filter(effect =>
    effect.targetId != current.targetId || effect.effectId != current.effectId
  )
  ->Array.concat([current])
}

type roleActor = {...Input.actor, isRole: string => bool, isCategory: string => bool}
external roleActor: Input.actor => roleActor = "%identity"
let stackType = (world: Input.world, marked: array<string>, order: Fight.stackOrder): group => {
  let roster =
    world.partyRoster()->Option.mapOr([], roster =>
      roster.event.party->Array.filter(member => member.inParty)
    )
  if roster->Array.length != 4 {
    Stack
  } else {
    let actors = roster->Array.map(member => world.actor(Some(member.id))->roleActor)
    let (marked, unmarked) = actors->Array.partition(actor => marked->Array.some(actor.matches))
    if marked->Array.length != 2 || actors->Array.some(actor => Option.isNone(actor.role())) {
      Stack
    } else {
      let melee = (actor: roleActor) => actor.isRole("tank") || actor.isCategory("melee")
      let support = (actor: roleActor) => actor.isRole("tank") || actor.isRole("healer")
      let count = (group, predicate) => group->Array.filter(predicate)->Array.length
      let markedSupport = count(marked, support)
      let unmarkedSupport = count(unmarked, support)
      if order == MeleeRolesPartners && count(marked, melee) == 1 && count(unmarked, melee) == 1 {
        Melee
      } else if markedSupport == 1 && unmarkedSupport == 1 {
        Role
      } else if markedSupport + unmarkedSupport == 2 {
        Partner
      } else {
        Stack
      }
    }
  }
}

type raw<'value> = {messageKey: string, severity: severity, values: dict<'value>}
type timedRaw<'value> = {...raw<'value>, durationMs: float}
external rawAlert: raw<'value> => authoredAlert = "%identity"
external timedRawAlert: timedRaw<'value> => authoredAlert = "%identity"

type assignment = {durationMs: float, stack: group, info: authoredAlert}
let stackAssignments = (effects: array<Fight.status>, stackId, world, order): option<assignment> =>
  switch effects->Array.filter(effect => effect.effectId == stackId) {
  | [first, second] =>
    let names =
      first.target < second.target ? (first.target, second.target) : (second.target, first.target)
    let name = name => name == "" ? "???" : name
    let (one, two) = names
    Some({
      durationMs: first.durationMs,
      stack: stackType(world, [first.targetId, second.targetId], order),
      info: rawAlert({
        messageKey: "stackPlayers",
        severity: Info,
        values: dict{"player1": name(one), "player2": name(two)},
      }),
    })
  | _ => None
  }

type sequence = {first: group, second: group, info: authoredAlert}
let stackSequence = (effects: array<Fight.status>, stackId, spreadId, world, order): option<
  sequence,
> =>
  switch (
    stackAssignments(effects, stackId, world, order),
    effects->Array.find(effect => effect.effectId == spreadId),
  ) {
  | (Some(assignment), Some(spread)) =>
    let early = assignment.durationMs < spread.durationMs
    Some({
      first: early ? assignment.stack : Spread,
      second: early ? Spread : assignment.stack,
      info: assignment.info,
    })
  | _ => None
  }
let groupWarning = (group, ~severity=Alert, ()) =>
  authoredAlert("group." ++ Fight.groupKey(group), ~options={severity: severity})

let groupSequence = (groups: sequence, ~durationMs=?) => {
  let values = dict{"first": Fight.groupKey(groups.first), "second": Fight.groupKey(groups.second)}
  let options: calloutOptions = switch durationMs {
  | Some(durationMs) => {values, durationMs}
  | None => {values: values}
  }
  authoredAlert("groupSequence", ~options)
}
