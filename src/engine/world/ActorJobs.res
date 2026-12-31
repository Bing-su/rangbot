open WorldLog

open ActorStore
include Actor.Job
type rosterMember = {id: string, job: int}
type roster = {party: array<rosterMember>}

@module("es-toolkit") external omit: (record, array<string>) => record = "omit"
@get external addedJob: event => string = "job"
external memory: event => MemoryFields.event = "%identity"
@val @scope("Number") external isInteger: float => bool = "isInteger"

let establishPlayer = (previous, id, sequence) =>
  switch previous.records->ActorStore.job(id) {
  | Some(record) if record.removed->Option.isNone => previous
  | _ =>
    freeze({
      ...previous,
      records: ActorStore.assign(previous.records, id, freeze({generation: sequence})),
    })
  }

let withoutJob = record => freeze(omit(record, ["observation"]))
let fromRoster = record =>
  record.observation->Option.mapOr(false, observation => observation.source == PartyRoster)

let put = (records, id, observation: observation) => {
  let generation = switch records->ActorStore.job(id) {
  | Some(record) if record.removed->Option.isNone => record.generation
  | _ => observation.sequence
  }
  records->ActorStore.assign(id, freeze({generation, observation}))
}

let withdraw = (records, keep) =>
  ActorStore.jobs(records)->Array.reduce(records, (next, (id, record)) =>
    fromRoster(record) && !keep(id) ? ActorStore.assign(next, id, withoutJob(record)) : next
  )

let withdrawRoster = (previous, issue) => {
  let records = withdraw(previous.records, _ => false)
  let issues = issue->Option.mapOr(emptyIssues, issue => freeze([freeze(issue)]))
  freeze({records, issues})
}

let observeRoster = (previous, event, receipt: receipt) => {
  let members =
    event.party->Array.filterMap(member =>
      ActorIdentity.normalizeActorId(member.id)->Option.map(id => (id, member.job))
    )
  let ids = members->Array.map(((id, _)) => id)->Set.fromArray
  // A missing roster entry only withdraws the job learned from the roster.
  let records = withdraw(previous.records, id => ids->Set.has(id))
  let records = members->Array.reduce(records, (records, (id, job)) =>
    put(
      records,
      id,
      freeze({
        elapsedMs: receipt.elapsedMs,
        sequence: receipt.sequence,
        job,
        source: PartyRoster,
      }),
    )
  )
  freeze({records, issues: emptyIssues})
}

let observePlayer = (previous, id, job, receipt: receipt, source) =>
  switch ActorIdentity.normalizeActorId(id) {
  | None => previous
  | Some(id) =>
    let records = put(
      previous.records,
      id,
      freeze({elapsedMs: receipt.elapsedMs, sequence: receipt.sequence, job, source}),
    )
    freeze({records, issues: emptyIssues})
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
    let number = Float.parseInt(value, ~radix)
    isInteger(number) && number >= 0.0 && number <= 255.0 ? Some(Float.toInt(number)) : None
  }
}

let invalidJob = (records, id, receipt: receipt) => {
  let record = records->ActorStore.job(id)->Option.getOr({generation: receipt.sequence})
  let issue = freeze({
    elapsedMs: receipt.elapsedMs,
    sequence: receipt.sequence,
    actorId: id,
    reason: "Invalid or duplicate actor Job field",
  })
  freeze({records: ActorStore.assign(records, id, withoutJob(record)), issues: freeze([issue])})
}

let observeJobField = (previous, id, event, receipt: receipt, source, newActor) => {
  let records = newActor
    ? ActorStore.assign(previous.records, id, freeze({generation: receipt.sequence}))
    : previous.records
  switch field(event, source) {
  | MemoryFields.Missing(_) => freeze({records, issues: emptyIssues})
  | MemoryFields.Duplicate(_) => invalidJob(records, id, receipt)
  | MemoryFields.Value({value}) =>
    switch decodeJob(value, source) {
    | None => invalidJob(records, id, receipt)
    | Some(job) =>
      let updated = put(
        records,
        id,
        freeze({elapsedMs: receipt.elapsedMs, sequence: receipt.sequence, job, source}),
      )
      freeze({records: updated, issues: emptyIssues})
    }
  }
}

let observeLog = (previous, event, receipt: receipt, change) =>
  switch change {
  | None => previous
  | Some(change) =>
    let id = switch change {
    | Added(id) | Removed(id) | MemoryAdded(id) | MemoryChanged(id) => id
    }
    switch ActorIdentity.normalizeActorId(id) {
    | None => previous
    | Some(id) =>
      switch change {
      | Removed(_) =>
        let record = freeze({generation: receipt.sequence, removed: true})
        freeze({records: ActorStore.assign(previous.records, id, record), issues: emptyIssues})
      | Added(_) => observeJobField(previous, id, event, receipt, AddedCombatant, true)
      | MemoryAdded(_) => observeJobField(previous, id, event, receipt, CombatantMemory, true)
      | MemoryChanged(_) => observeJobField(previous, id, event, receipt, CombatantMemory, false)
      }
    }
  }
