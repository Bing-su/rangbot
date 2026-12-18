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
  actorJobs?: ActorJobs.state,
  actorPositions?: ActorPositions.t,
  combat?: combatObservation,
  gauge?: gaugeObservation,
  unboundJob?: ActorJobs.observation,
  map?: observation<map>,
  party?: observation<ActorJobs.roster>,
  partyList?: partyList,
  player?: player,
  statusEffects?: StatusEffects.t,
  statusSnapshots?: StatusSnapshots.t,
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
let jobs = (world: t) => world.actorJobs->Option.getOr(ActorJobs.empty)
let positions = (world: t) => world.actorPositions->Option.getOr(ActorPositions.empty)
let effects = (world: t) => world.statusEffects->Option.getOr(StatusEffects.empty)
let snapshots = (world: t) => world.statusSnapshots->Option.getOr(StatusSnapshots.empty)

let playerId = (world: t) => world.player->Option.map(player => player.id)
let playerJob = (world: t, elapsedMs) =>
  ActorView.observedJob(jobs(world), playerId(world), world.unboundJob, elapsedMs)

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
      let actorJobs = ActorJobs.observeRoster(jobs(previous), roster, {elapsedMs, sequence})
      let party = freeze({elapsedMs, sequence, kind, event: roster})
      freeze({...previous, actorJobs, party})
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
  let currentPositions = positions(previous)
  let currentEffects = effects(previous)
  let currentSnapshots = snapshots(previous)
  let currentJobs = jobs(previous)
  let nextPositions = ActorPositions.observe(currentPositions, event, receipt)
  let nextEffects = StatusEffects.observe(currentEffects, event, receipt)
  let nextSnapshots = StatusSnapshots.observe(currentSnapshots, event, receipt)
  let nextJobs = ActorJobs.observeLog(currentJobs, event, receipt)
  if (
    nextPositions === currentPositions &&
    nextEffects === currentEffects &&
    nextSnapshots === currentSnapshots &&
    nextJobs === currentJobs
  ) {
    previous
  } else {
    let next =
      nextPositions === currentPositions ? previous : {...previous, actorPositions: nextPositions}
    let next = nextEffects === currentEffects ? next : {...next, statusEffects: nextEffects}
    let next = nextSnapshots === currentSnapshots ? next : {...next, statusSnapshots: nextSnapshots}
    let next = nextJobs === currentJobs ? next : {...next, actorJobs: nextJobs}
    freeze(next)
  }
}

let clearPlayer = (previous: t, identity) => {
  // Evidence collected before a new player identity cannot be attributed to that identity.
  let environment = omit(
    previous,
    ["gauge", "unboundJob", "party", "partyList", "player", "actorJobs"],
  )
  switch (identity, previous.partyList) {
  | (Established, Some(partyList)) =>
    freeze({...environment, actorJobs: ActorJobs.withdrawRoster(jobs(previous), None), partyList})
  | (Established, None) =>
    freeze({...environment, actorJobs: ActorJobs.withdrawRoster(jobs(previous), None)})
  | (LostOrReplaced, _) => freeze({...environment, actorJobs: ActorJobs.empty})
  }
}

let observePlayer = (previous: t, id, receipt: playerReceipt) =>
  switch (id, receipt.sequence) {
  | (Some(id), Some(sequence)) =>
    switch ActorIdentity.normalizeActorId(id) {
    | None => previous
    | Some(id) =>
      let actorJobs = ActorJobs.establishPlayer(jobs(previous), id, sequence)
      let player = freeze({id, sequence, elapsedMs: receipt.elapsedMs})
      freeze({...previous, actorJobs, player})
    }
  | _ => previous
  }

let observeLocalJob = (previous: t, job, receipt: receipt, source) =>
  switch previous.player {
  | Some(player) =>
    let next = ActorJobs.observePlayer(jobs(previous), player.id, job, receipt, source)
    freeze({...previous, actorJobs: next})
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
  freeze({...remaining, actorJobs: ActorJobs.withdrawRoster(jobs(previous), issue)})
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
  latestStatusApplication: (string, StatusEffects.effectIds) => option<StatusEffects.observation>,
}

let queries = (current: t, elapsedMs, sequenceFloor): queries => {
  let sequenceFloor = sequenceFloor->Option.getOr(0.0)
  let jobs = jobs(current)
  freeze({
    player: ActorView.actorView(jobs, playerId(current), elapsedMs, current.unboundJob),
    actor: id =>
      ActorView.actorView(
        jobs,
        id->Option.flatMap(ActorIdentity.normalizeActorId),
        elapsedMs,
        None,
      ),
    jobDiagnostics: () => jobs.issues,
    actorPosition: (id, query) => {
      let minimumSequence = query.scope == Some(Territory) ? 0.0 : sequenceFloor
      ActorPositions.lookup(
        positions(current),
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
      StatusEffects.lookup(effects(current), identity, {applicationSequence, elapsedMs}),
    statusSnapshot: (actorId, family) =>
      StatusSnapshots.lookup(snapshots(current), actorId, family),
    latestStatusApplication: (id, ids) =>
      StatusEffects.latestApplication(effects(current), id, ids),
  })
}

type api = {
  combatTransition: (t, option<float>) => option<transition>,
  clearPlayer: (t, identity) => t,
  empty: t,
  observe: (t, source, option<message>) => t,
  observeActor: (t, event, receipt) => t,
  observeLocalJob: (t, int, receipt, ActorJobs.source) => t,
  observePartyList: (t, receipt, event) => t,
  observePlayer: (t, option<string>, playerReceipt) => t,
  queries: (t, float, option<float>) => queries,
  withdrawRoster: (t, receipt, option<string>) => t,
}
let world: api = {
  combatTransition,
  clearPlayer,
  empty,
  observe,
  observeActor,
  observeLocalJob,
  observePartyList,
  observePlayer,
  queries,
  withdrawRoster,
}
