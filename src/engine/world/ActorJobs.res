open WorldLog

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
type issue = {elapsedMs: float, sequence: float, reason: string, actorId?: string}
type state = {records: dict<record>, issues: array<issue>}
type rosterMember = {id: string, job: int}
type roster = {party: array<rosterMember>}

@module("../ActorIdentity.res.js")
external normalizeId: string => option<string> = "normalizeActorId"
@module("es-toolkit") external omit: (record, array<string>) => record = "omit"
@get external addedJob: event => string = "job"
external memory: event => MemoryFields.event = "%identity"
@val external parseInteger: (string, int) => float = "parseInt"
@val @scope("Number") external isInteger: float => bool = "isInteger"

let emptyIssues: array<issue> = freeze([])
let empty: state = freeze({records: freeze(Dict.make()), issues: emptyIssues})
let update = (records, id, value) => {
  let next = copy(Dict.make(), records)
  next->Dict.set(id, value)
  freeze(next)
}

let establishPlayer = (previous, id, sequence) =>
  switch previous.records->Dict.get(id) {
  | Some(record) if record.removed->Option.isNone => previous
  | _ =>
    freeze({...previous, records: update(previous.records, id, freeze({generation: sequence}))})
  }

let withoutJob = record => freeze(omit(record, ["observation"]))
let fromRoster = record =>
  record.observation->Option.mapOr(false, observation => observation.source == PartyRoster)

let put = (records, id, observation: observation) => {
  let generation = switch records->Dict.get(id) {
  | Some(record) if record.removed->Option.isNone => record.generation
  | _ => observation.sequence
  }
  records->Dict.set(id, freeze({generation, observation}))
}

let withdrawRoster = (previous, issue) => {
  let records =
    entries(previous.records)
    ->Array.map(((id, record)) => (id, fromRoster(record) ? withoutJob(record) : record))
    ->fromEntries
    ->freeze
  let issues = issue->Option.mapOr(emptyIssues, issue => freeze([freeze(issue)]))
  freeze({records, issues})
}

let observeRoster = (previous, event, receipt: receipt) => {
  let members =
    event.party->Array.filterMap(member =>
      normalizeId(member.id)->Option.map(id => (id, member.job))
    )
  let ids = members->Array.map(((id, _)) => id)->Set.fromArray
  // A missing roster entry only withdraws the job learned from the roster.
  let records =
    entries(previous.records)
    ->Array.map(((id, record)) => (
      id,
      fromRoster(record) && !(ids->Set.has(id)) ? withoutJob(record) : record,
    ))
    ->fromEntries
  members->Array.forEach(((id, job)) =>
    put(
      records,
      id,
      freeze({elapsedMs: receipt.elapsedMs, sequence: receipt.sequence, job, source: PartyRoster}),
    )
  )
  freeze({records: freeze(records), issues: emptyIssues})
}

let observePlayer = (previous, id, job, receipt: receipt, source) =>
  switch normalizeId(id) {
  | None => previous
  | Some(id) =>
    let records = copy(Dict.make(), previous.records)
    put(
      records,
      id,
      freeze({elapsedMs: receipt.elapsedMs, sequence: receipt.sequence, job, source}),
    )
    freeze({records: freeze(records), issues: emptyIssues})
  }

let field = (event, source) =>
  switch source {
  | AddedCombatant =>
    let value = event->addedJob
    value == "" ? MemoryFields.Missing({}) : MemoryFields.Value({value: value})
  | _ => MemoryFields.readMemoryField(memory(event), "Job")
  }

let decodeJob = (value, source) => {
  let (pattern, radix) = source == AddedCombatant ? (HexFields.hexDigits, 16) : (/^\d+$/, 10)
  if !(pattern->RegExp.test(value)) {
    None
  } else {
    let number = parseInteger(value, radix)
    isInteger(number) && number >= 0.0 && number <= 255.0 ? Some(Float.toInt(number)) : None
  }
}

let invalidJob = (records, id, receipt: receipt) => {
  let record = records->Dict.get(id)->Option.getOr({generation: receipt.sequence})
  let issue = freeze({
    elapsedMs: receipt.elapsedMs,
    sequence: receipt.sequence,
    actorId: id,
    reason: "Invalid or duplicate actor Job field",
  })
  freeze({records: update(records, id, withoutJob(record)), issues: freeze([issue])})
}

let observeJobField = (previous, id, event, receipt: receipt, source, newActor) => {
  let records = newActor
    ? update(previous.records, id, freeze({generation: receipt.sequence}))
    : previous.records
  switch field(event, source) {
  | MemoryFields.Missing(_) => freeze({records, issues: emptyIssues})
  | MemoryFields.Duplicate(_) => invalidJob(records, id, receipt)
  | MemoryFields.Value({value}) =>
    switch decodeJob(value, source) {
    | None => invalidJob(records, id, receipt)
    | Some(job) =>
      let updated = copy(Dict.make(), records)
      put(
        updated,
        id,
        freeze({elapsedMs: receipt.elapsedMs, sequence: receipt.sequence, job, source}),
      )
      freeze({records: freeze(updated), issues: emptyIssues})
    }
  }
}

let observeLog = (previous, event, receipt: receipt) =>
  switch actorChange(event) {
  | None => previous
  | Some(change) =>
    let id = switch change {
    | Added(id) | Removed(id) | MemoryAdded(id) | MemoryChanged(id) => id
    }
    switch normalizeId(id) {
    | None => previous
    | Some(id) =>
      switch change {
      | Removed(_) =>
        let record = freeze({generation: receipt.sequence, removed: true})
        freeze({records: update(previous.records, id, record), issues: emptyIssues})
      | Added(_) => observeJobField(previous, id, event, receipt, AddedCombatant, true)
      | MemoryAdded(_) => observeJobField(previous, id, event, receipt, CombatantMemory, true)
      | MemoryChanged(_) => observeJobField(previous, id, event, receipt, CombatantMemory, false)
      }
    }
  }

type queries = {
  empty: state,
  establishPlayer: (state, string, float) => state,
  observeLog: (state, event, receipt) => state,
  observePlayer: (state, string, int, receipt, source) => state,
  observeRoster: (state, roster, receipt) => state,
  withdrawRoster: (state, option<issue>) => state,
}
let actorJobs: queries = {
  empty,
  establishPlayer,
  observeLog,
  observePlayer,
  observeRoster,
  withdrawRoster,
}
