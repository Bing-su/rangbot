include EncounterTimelineScenario

let playerId = "10FF0001"
let wipe = "Director 21:80000000:4000000F:00:00:00:00"

let enter = (registration, encounter, zoneId, language, job, options) => {
  let run = createDriver(registration, encounter, Some(language), options)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": zoneId}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": playerId,
      "playerName": "Player",
      "job": job,
    }),
  )->ignore
  run
}

let mark = (id, targetId, target) =>
  `TargetIcon 1B:${targetId}:${target}:0000:0000:${id}:0000:0000:0000`
let positionAt = (id, x, y, heading) =>
  `271 10F:${id}:${Driver.text(heading)}:00:00:${Driver.text(x)}:${Driver.text(y)}:0`
let extra = (source: Input.actor, id, x, y, heading) =>
  `263 107:${source.id}:${id}:${Driver.text(x)}:${Driver.text(y)}:0:${Driver.text(heading)}`
