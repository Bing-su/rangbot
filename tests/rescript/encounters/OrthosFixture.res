module Input = CombatInputFixture
module Driver = EncounterDriver
module Jobs = JobIds

let prefix = "ew-deep-dungeon-eureka-orthos"
let zones = Map.fromArray([
  ("01-10", "44B"),
  ("11-20", "44C"),
  ("21-30", "44D"),
  ("31-40", "44E"),
  ("41-50", "44F"),
  ("51-60", "450"),
  ("61-70", "451"),
  ("71-80", "452"),
  ("81-90", "453"),
  ("91-100", "454"),
])

let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let actor = (id, name): Input.actor => {id, name}
let boss = actor("40000001", _)
let cast = (id, actor) => Input.cast(id, actor, None, None)
let castOn = (id, actor, target) => Input.cast(id, actor, Some(target), None)
let duration = (id, actor, target, seconds) =>
  Input.cast(id, actor, target, Some({castTimeSeconds: seconds}))
let action = (id, actor) => Input.action(id, actor, None)
let effect = (id, source, target, seconds) => Input.gain(id, source, target, None, Some(seconds))

let equal = (actual, expected) => actual->Vitest.expect->Vitest.equal(expected)
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
let keys = (frame: SessionFrame.t) => frame.alerts->Array.map(alert => alert.messageKey)
let empty = frame => equal(frame.SessionFrame.alerts, [])
let cue = (key, time) => {"messageKey": key, "dueMs": time}
let alarm = (key, time) => {"messageKey": key, "severity": "alert", "dueMs": time}

external wire: 'value => Driver.fixture = "%identity"
external raw: 'value => unknown = "%identity"
@val @scope("Object") external merge: ('input, 'envelope) => unknown = "assign"
@module("vite-plus/test")
external asyncTest: (string, Vitest.options, unit => promise<unit>) => unit = "it"

let entries = EncounterRegistry.registry->Array.filter(entry => entry.id->String.startsWith(prefix))
let registration = id =>
  switch entries->Array.find(candidate => candidate.id == id) {
  | Some(entry) => entry
  | None => JsError.throwWithMessage("Missing Eureka Orthos registration " ++ id)
  }

let enterFloor = (floor, language, ~job=?, ~playerName=?, ()) => {
  let id = prefix ++ "-" ++ floor
  let entry = registration(id)
  let zone = zones->Map.get(floor)->Option.getOrThrow
  let run = Driver.create({encounter: raw(entry.encounter)}, id, Some(language), None)
  run.next(wire(Input.zone(1.0, 0.0, zone)))->ignore
  job->Option.forEach(job => {
    let input = {"kind": "playerSnapshot", "elapsedMs": 1, "playerId": player.id, "job": job}
    let input = switch playerName {
    | Some(name) => wire(merge(input, {"playerName": name}))
    | None => wire(input)
    }
    run.next(input)->ignore
  })
  run
}
let enter = (floor, ~job=Jobs.jobIds.war, ~language="en", ()) =>
  enterFloor(floor, language, ~job, ~playerName=player.name, ())
