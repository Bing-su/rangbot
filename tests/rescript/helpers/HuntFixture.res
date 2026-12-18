module Input = CombatInputFixture
external raw: 'value => unknown = "%identity"

type result = {
  current: SessionFrame.t,
  frames: array<SessionFrame.t>,
  registration: EncounterRegistry.registration,
}

let log = Input.log

let gain = (sequence, elapsedMs, effect, target, seconds) => {
  let boss: Input.actor = {id: "40000001", name: "Boss"}
  let target: Input.actor = {id: target, name: "Target"}
  log(sequence, elapsedMs, Input.gain(effect, boss, target, Some("00"), Some(seconds)))
}

let run = (id, inputs): result => {
  let registration = switch EncounterRegistry.registry->Array.find(entry => entry.id == id) {
  | Some(entry) => entry
  | None => JsError.throwWithMessage("Missing hunt " ++ id)
  }
  let zone = registration.zoneIds[0]->Option.getOrThrow
  let replay = Replay.run(
    raw(registration.encounter),
    raw([raw(Input.zone(1.0, 0.0, zone))]->Array.concat(inputs)),
    None,
  )
  {current: replay.current, frames: replay.frames, registration}
}
