open WorldLog

type transition =
  | @as("entered") Entered
  | @as("left") Left
type sourceKind =
  | @as("log") Log
  | @as("overlayEvent") OverlayEvent

type source = {
  elapsedMs: float,
  sequence: float,
  kind: sourceKind,
}

type observation<'event> = {
  elapsedMs: float,
  sequence: float,
  kind: sourceKind,
  event: 'event,
}
type combat = {inGameCombat: bool}
type map = {mapID: float}
type gauge
type gaugeReading

type combatObservation = {
  elapsedMs: float,
  sequence: float,
  kind: sourceKind,
  event: combat,
  transition: option<transition>,
  start?: receipt,
}
type gaugeObservation = {
  elapsedMs: float,
  sequence: float,
  kind: sourceKind,
  event: gauge,
  decoded: option<gaugeReading>,
}
type partyList = {
  elapsedMs: float,
  sequence: float,
  members: array<string>,
  partyCount: float,
}
type player = {
  elapsedMs: float,
  sequence: float,
  id: string,
}
type actor = ActorView.t
type overlay = OverlayDecoder.event
type message = OverlayInput.message

type t = {
  actors?: ActorStore.state,
  combat?: combatObservation,
  gauge?: gaugeObservation,
  unboundJob?: ActorJobs.observation,
  map?: observation<map>,
  party?: observation<ActorJobs.roster>,
  partyList?: partyList,
  player?: player,
}

type identity =
  | @as("established") Established
  | @as("lostOrReplaced") LostOrReplaced
type playerReceipt = {elapsedMs: float, sequence: option<float>}

type memberDraft = {mutable id: string}
type rosterDraft = {party: array<memberDraft>}
@module("immer")
external reviseRoster: (ActorJobs.roster, rosterDraft => unit) => ActorJobs.roster = "produce"
@module("es-toolkit") external omit: (t, array<string>) => t = "omit"
external combat: overlay => combat = "%identity"
external map: overlay => map = "%identity"
external gauge: overlay => gauge = "%identity"
external decodedGauge: option<OverlayInput.gauge> => option<gaugeReading> = "%identity"
external roster: overlay => ActorJobs.roster = "%identity"
@get external numberedParty: event => array<string> = "members"
@get external partyCount: event => float = "partyCount"

let empty = freeze(({}: t))
let actors = (world: t) => world.actors->Option.getOr(ActorStore.initial)

let playerId = (world: t) => world.player->Option.map(player => player.id)
let playerJob = (world: t, elapsedMs) =>
  ActorView.observedJob(actors(world), playerId(world), world.unboundJob, elapsedMs)

let withdrawCombat = world => freeze(omit(world, ["combat"]))
let withdrawGauge = world => freeze(omit(world, ["gauge"]))

let combatTransition = (world: t, sequence) =>
  world.combat->Option.flatMap(combat =>
    Some(combat.sequence) == sequence ? combat.transition : None
  )

let observeCombat = (previous: t, source: source, event: combat) => {
  let prior = previous.combat->Option.map(combat => combat.event.inGameCombat)
  let transition = switch (prior, event.inGameCombat) {
  | (Some(false), true) => Some(Entered)
  | (Some(true), false) => Some(Left)
  | _ => None
  }
  let start = switch transition {
  | Some(Entered) =>
    Some(freeze(({elapsedMs: source.elapsedMs, sequence: source.sequence}: receipt)))
  | _ => previous.combat->Option.flatMap(combat => combat.start)
  }
  let observation: combatObservation = {
    elapsedMs: source.elapsedMs,
    sequence: source.sequence,
    kind: source.kind,
    event,
    transition,
  }
  // The original receipt time allows encounter code to check the age of combat evidence.
  let observation = switch (event.inGameCombat, start) {
  | (true, Some(start)) => {...observation, start}
  | _ => observation
  }
  freeze({...previous, combat: freeze(observation)})
}

let observe = (previous: t, source: source, message: option<message>) =>
  switch message {
  | None => previous
  | Some(message) =>
    let {elapsedMs, sequence, kind} = source
    let event = message.event
    switch event.eventType {
    | "InCombat" => observeCombat(previous, source, combat(event))
    | "ChangeMap" =>
      freeze({...previous, map: freeze({elapsedMs, sequence, kind, event: map(event)})})
    | "PartyChanged" =>
      let roster = reviseRoster(roster(event), draft =>
        draft.party->Array.forEach(member => member.id = HexFields.contentHex(member.id, 8))
      )
      let actors = ActorJobs.observeRoster(actors(previous), roster, {elapsedMs, sequence})
      let party = freeze({elapsedMs, sequence, kind, event: roster})
      freeze({...previous, actors, party})
    | "JobGaugeChanged" =>
      // Keep the decoder's layout choice together with its raw event.
      let observed = freeze({
        elapsedMs,
        sequence,
        kind,
        event: gauge(event),
        decoded: decodedGauge(message.gauge),
      })
      freeze({...previous, gauge: observed})
    | _ => previous
    }
  }

let observePartyList = (previous: t, source: receipt, event) => {
  // The numbered list can include alliance members. Its count does not identify the local party.
  let members = numberedParty(event)->Array.map(id => HexFields.contentHex(id, 8))->freeze
  let partyList = freeze({
    elapsedMs: source.elapsedMs,
    sequence: source.sequence,
    members,
    partyCount: partyCount(event),
  })
  freeze({...previous, partyList})
}

let observeActor = (previous: t, event, receipt: receipt) => {
  let current = actors(previous)
  let change = actorChange(event)
  let replacement = replacedActor(change)
  let moved = ActorPositions.observe(current.records, event, receipt, ~replacement)
  let records = switch event.kind {
  | "GainsEffect" | "LosesEffect" => StatusEffects.apply(moved, event, receipt)
  | "StatusEffect" =>
    StatusSnapshots.record(moved, event, StatusSnapshots.statusTarget(event), receipt)
  | "StatusList3" | "StatusEffectListForay3" =>
    StatusSnapshots.record(moved, event, actorId(event), receipt)
  | _ =>
    switch replacement {
    | Some(id) => ActorStore.clearStatus(moved, HexFields.contentHex(id, 8))
    | None => moved
    }
  }
  let updated = records === current.records ? current : freeze({...current, records})
  let actors = ActorJobs.observeLog(updated, event, receipt, change)
  actors === current ? previous : freeze({...previous, actors})
}

let clearPlayer = (previous: t, identity) => {
  // Evidence collected before a new player identity cannot be attributed to that identity.
  let environment = omit(
    previous,
    ["gauge", "unboundJob", "party", "partyList", "player", "actors"],
  )
  switch (identity, previous.partyList) {
  | (Established, Some(partyList)) =>
    freeze({...environment, actors: ActorJobs.withdrawRoster(actors(previous), None), partyList})
  | (Established, None) =>
    freeze({...environment, actors: ActorJobs.withdrawRoster(actors(previous), None)})
  | (LostOrReplaced, _) =>
    freeze({
      ...environment,
      actors: freeze({
        ...ActorStore.initial,
        records: ActorStore.clearJobs(actors(previous).records),
      }),
    })
  }
}

let observePlayer = (previous: t, id, receipt: playerReceipt) =>
  switch (id, receipt.sequence) {
  | (Some(id), Some(sequence)) =>
    switch ActorIdentity.normalizeActorId(id) {
    | None => previous
    | Some(id) =>
      let actors = ActorJobs.establishPlayer(actors(previous), id, sequence)
      let player = freeze({id, sequence, elapsedMs: receipt.elapsedMs})
      freeze({...previous, actors, player})
    }
  | _ => previous
  }

let observeLocalJob = (previous: t, job, receipt: receipt, source) =>
  switch previous.player {
  | Some(player) =>
    let next = ActorJobs.observePlayer(actors(previous), player.id, job, receipt, source)
    freeze({...previous, actors: next})
  | None =>
    let observation: ActorJobs.observation = {
      elapsedMs: receipt.elapsedMs,
      sequence: receipt.sequence,
      job,
      source,
    }
    freeze({...previous, unboundJob: freeze(observation)})
  }

let withdrawRoster = (previous: t, receipt: receipt, reason) => {
  let remaining = omit(previous, ["party"])
  let issue: option<ActorJobs.issue> = reason->Option.map((reason): ActorJobs.issue => {
    {elapsedMs: receipt.elapsedMs, sequence: receipt.sequence, reason}
  })
  freeze({...remaining, actors: ActorJobs.withdrawRoster(actors(previous), issue)})
}

type positionScope =
  | @as("encounter") Encounter
  | @as("territory") Territory
type positionQuery = {maxAgeMs: float, scope?: positionScope}

type queries = {
  player: actor,
  actor: option<string> => actor,
  jobDiagnostics: unit => array<ActorJobs.issue>,
  actorPosition: (string, positionQuery) => ActorPositions.result,
  combatState: option<float> => ObservationFreshness.result<combatObservation>,
  combatStart: unit => option<receipt>,
  jobGauge: unit => option<gaugeObservation>,
  partyMembership: unit => option<partyList>,
  partyRoster: unit => option<observation<ActorJobs.roster>>,
  primaryPlayer: unit => option<player>,
  statusEffect: (StatusEffects.identity, option<float>) => StatusEffects.result,
  statusSnapshot: (string, StatusSnapshots.family) => option<StatusSnapshots.observation>,
  currentPlayerEffect: StatusEffects.effectIds => option<StatusEffects.identity>,
  latestStatusApplication: (string, StatusEffects.effectIds) => option<StatusEffects.observation>,
}

let queries = (current: t, elapsedMs, sequenceFloor): queries => {
  let sequenceFloor = sequenceFloor->Option.getOr(0.0)
  let actors = actors(current)
  freeze({
    player: ActorView.actorView(actors, playerId(current), elapsedMs, current.unboundJob),
    actor: id =>
      ActorView.actorView(
        actors,
        id->Option.flatMap(ActorIdentity.normalizeActorId),
        elapsedMs,
        None,
      ),
    jobDiagnostics: () => actors.issues,
    actorPosition: (id, query) => {
      let minimumSequence = query.scope == Some(Territory) ? 0.0 : sequenceFloor
      ActorPositions.lookup(
        actors.records,
        id,
        {elapsedMs, maxAgeMs: query.maxAgeMs, minimumSequence},
      )
    },
    combatState: maxAgeMs =>
      ObservationFreshness.observationFreshness(current.combat, elapsedMs, maxAgeMs, sample =>
        sample.elapsedMs
      ),
    combatStart: () =>
      current.combat
      ->Option.flatMap(combat => combat.start)
      ->Option.filter(start => start.sequence >= sequenceFloor),
    jobGauge: () => current.gauge,
    partyMembership: () => current.partyList,
    partyRoster: () => current.party,
    primaryPlayer: () => current.player,
    statusEffect: (identity, applicationSequence) =>
      StatusEffects.lookup(
        StatusEffects.forActor(actors.records, identity.targetId),
        identity,
        {applicationSequence, elapsedMs},
      ),
    statusSnapshot: (actorId, family) => StatusSnapshots.lookup(actors.records, actorId, family),
    currentPlayerEffect: ids =>
      current.player->Option.flatMap(player =>
        StatusEffects.currentEffect(
          StatusEffects.forActor(actors.records, player.id),
          player.id,
          ids,
          ~elapsedMs,
          ~minimumSequence=max(sequenceFloor, player.sequence),
        )
      ),
    latestStatusApplication: (id, ids) =>
      StatusEffects.latestApplication(StatusEffects.forActor(actors.records, id), id, ids),
  })
}
