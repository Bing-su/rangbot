open WorldLog

type position = {id: string, kind: string, x: float, y: float, z: float, heading: option<float>}
type sample = {elapsedMs: float, event: position, sequence: float}
type invalidationReason =
  | @as("RemovedCombatant") RemovedActor
  | @as("CombatantMemory") ReplacedFromMemory
  | @as("AddedCombatant") ReplacedActor
  | @as("encounter") BeforeEncounter
type invalidation = {kind: string, elapsedMs: float, sequence: float, reason: invalidationReason}
type entry
type t = Map.t<string, entry>
type freshness = {elapsedMs: float, maxAgeMs: float, minimumSequence?: float}
@tag("kind")
type result =
  | @as("unobserved") Unobserved({observation?: sample})
  | @as("invalidated")
  Invalidated({
      reason: invalidationReason,
      elapsedMs?: float,
      sequence?: float,
    })
  | @as("stale") Stale({ageMs: float, observation: sample})
  | @as("available") Available({ageMs: float, observation: sample})

@unboxed type wireNumber = Number(float) | Unavailable(string)
@get external x: event => wireNumber = "x"
@get external y: event => wireNumber = "y"
@get external z: event => wireNumber = "z"
@get external heading: event => wireNumber = "heading"
@get external sequence: entry => float = "sequence"
@get external entryKind: entry => option<string> = "kind"
external sampleEntry: sample => entry = "%identity"
external invalidatedEntry: invalidation => entry = "%identity"
external sampled: entry => sample = "%identity"
external invalidationResult: entry => result = "%identity"
@val @scope("Number") external isSafeInteger: float => bool = "isSafeInteger"
@module("immer") external freezeMap: t => t = "freeze"
@val @scope("Object")
external withPosition: (dict<unit>, event, position) => position = "assign"
@val @scope("Object")
external withHeading: (dict<unit>, event, {..}) => position = "assign"
external position: event => position = "%identity"
external memory: event => MemoryFields.event = "%identity"

let empty: t = freezeMap(Map.make())
let withEntry = (positions, actorId, entry) => {
  let next = Map.fromIterator(positions->Map.entries)
  next->Map.set(actorId, entry)
  freezeMap(next)
}

let memoryPosition = event => {
  let memory = memory(event)
  // Use one complete delta, including any heading. Older deltas are separate observations.
  switch (
    MemoryFields.memoryNumber(memory, "PosX"),
    MemoryFields.memoryNumber(memory, "PosY"),
    MemoryFields.memoryNumber(memory, "PosZ"),
  ) {
  | (Some(x), Some(y), Some(z)) =>
    let fields = {
      id: actorId(event),
      kind: event.kind,
      x,
      y,
      z,
      heading: MemoryFields.memoryNumber(memory, "Heading"),
    }
    Some(freeze(withPosition(Dict.make(), event, fields)))
  | _ => None
  }
}

let positionEvent = (event: WorldLog.event) =>
  switch event.kind {
  | "ActorMove" | "ActorSetPos" => Some(position(event))
  | "CombatantMemory" if memoryChange(event) != "Remove" => memoryPosition(event)
  | "AddedCombatant" =>
    switch (x(event), y(event), z(event)) {
    | (Number(_), Number(_), Number(_)) =>
      let heading = switch heading(event) {
      | Number(number) => Some(number)
      | Unavailable(_) => None
      }
      Some(freeze(withHeading(Dict.make(), event, {"heading": heading})))
    | _ => None
    }
  | _ => None
  }

let invalidate = (positions, actorId, receipt: receipt, reason) => {
  let key = HexFields.contentHex(actorId, 8)
  switch positions->Map.get(key) {
  | Some(entry) if entryKind(entry)->Option.isNone =>
    // Preserve the first invalidation until the actor is observed again or the territory changes.
    let entry = freeze({
      kind: "invalidated",
      reason,
      elapsedMs: receipt.elapsedMs,
      sequence: receipt.sequence,
    })
    withEntry(positions, key, invalidatedEntry(entry))
  | _ => positions
  }
}

let observe = (positions, event, receipt: receipt) =>
  switch positionEvent(event) {
  | Some(event) =>
    let observation = freeze({elapsedMs: receipt.elapsedMs, event, sequence: receipt.sequence})
    withEntry(positions, HexFields.contentHex(event.id, 8), sampleEntry(observation))
  | None =>
    switch replacedActor(event) {
    | Some(id) =>
      let reason = switch event.kind {
      | "AddedCombatant" => ReplacedActor
      | "CombatantMemory" => ReplacedFromMemory
      | _ => RemovedActor
      }
      invalidate(positions, id, receipt, reason)
    | None => positions
    }
  }

let lookup = (positions, actorId, freshness: freshness) => {
  let {elapsedMs, maxAgeMs} = freshness
  let minimumSequence = freshness.minimumSequence->Option.getOr(0.0)
  if !isSafeInteger(maxAgeMs) || maxAgeMs < 0.0 {
    JsError.RangeError.throwWithMessage(
      "Position freshness must be a nonnegative integer in milliseconds",
    )
  }
  let key = HexFields.contentHex(actorId, 8)
  switch positions->Map.get(key) {
  | None => freeze(Unobserved({}))
  | Some(entry) if sequence(entry) < minimumSequence =>
    freeze(Invalidated({reason: BeforeEncounter}))
  | Some(entry) if entryKind(entry)->Option.isSome => invalidationResult(entry)
  | Some(entry) =>
    let observation = sampled(entry)
    let ageMs = elapsedMs -. observation.elapsedMs
    freeze(ageMs > maxAgeMs ? Stale({ageMs, observation}) : Available({ageMs, observation}))
  }
}

type queries = {
  empty: t,
  observe: (t, event, receipt) => t,
  lookup: (t, string, freshness) => result,
}
let actorPositions: queries = {empty, lookup, observe}
