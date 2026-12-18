type example = {name: string, line: string}
type actor = {id: string, name: string}
type aim = {targetIndex?: float, targetCount?: float, target?: actor, actionSequence?: string}
type clock = {sequence: float, elapsedMs: float}
type logKind = | @as("log") Log
type log = {...clock, kind: logKind, line: string}
type tick = {...clock, kind: string}
type zone = {...clock, kind: string, zoneId: string}
type castOptions = {castTimeSeconds?: float}

@module("$project/tests/fixtures/protocol-log-examples.json")
external numbered: array<example> = "default"
@send external decimal: (float, @as(2) _) => string = "toFixed"
@send external hex: (float, @as(16) _) => string = "toString"
@val external numberText: option<float> => string = "String"

let areaEffect = "22"
let actionSequence = ref(2147483648.0)
let noTarget = {id: "E0000000", name: ""}
let network = /^\d+\|/

let log = (sequence, elapsedMs, body): log => {
  kind: Log,
  sequence,
  elapsedMs,
  line: network->RegExp.test(body) ? body : "[12:00:00.000] " ++ body,
}
let cast = (abilityId, source, target, options) => {
  let target = target->Option.getOr(noTarget)
  let seconds = options->Option.flatMap(options => options.castTimeSeconds)->Option.getOr(1.5)
  [
    "StartsCasting 14",
    source.id,
    source.name,
    abilityId,
    "Action",
    target.id,
    target.name,
    decimal(seconds),
    "0",
    "0",
    "0",
    "0",
  ]->Array.join(":")
}
let gain = (effectId, source, target, count, seconds) =>
  [
    "StatusAdd 1A",
    effectId,
    "Effect",
    seconds->Option.getOr(10.0)->decimal,
    source.id,
    source.name,
    target.id,
    target.name,
    count->Option.getOr("00"),
    "50000",
    "50000",
  ]->Array.join(":")

let example = () =>
  switch numbered->Array.find(entry =>
    entry.name == "Ability" && entry.line->String.startsWith("21|")
  ) {
  | Some(entry) => entry.line
  | None => JsError.throwWithMessage("Missing Ability protocol fixture")
  }

let writeField = (name, fields, value) =>
  fields->Array.setUnsafe(LogLineDefinitions.fieldIndex(areaEffect, name), value)

let action = (ability, source, options) => {
  // Both action-effect messages use the same wire layout.
  let fields = example()->String.split("|")
  fields->Array.setUnsafe(2, source.id)
  fields->Array.setUnsafe(3, source.name)
  fields->Array.setUnsafe(4, ability)
  // A shared sequence is opt-in so ordinary calls model distinct actions.
  actionSequence := actionSequence.contents +. 1.0
  let sequence =
    options
    ->Option.flatMap(options => options.actionSequence)
    ->Option.getOr(hex(actionSequence.contents))
  writeField("sequence", fields, sequence)
  options->Option.forEach(options => {
    options.target->Option.forEach(target => {
      writeField("targetId", fields, target.id)
      writeField("target", fields, target.name)
    })
    options.targetIndex->Option.forEach(index => {
      fields->Array.setUnsafe(0, areaEffect)
      writeField("targetIndex", fields, numberText(Some(index)))
      writeField("targetCount", fields, numberText(options.targetCount))
    })
  })
  fields->Array.join("|")
}

let nameToggle = (actor, toggle) =>
  [
    "34",
    "2021-04-26T14:19:48.0400000-04:00",
    actor.id,
    actor.name,
    actor.id,
    actor.name,
    toggle,
    "00000000000000000000000000000000",
  ]->Array.join("|")
let tick = (sequence, elapsedMs): tick => {kind: "tick", sequence, elapsedMs}
let zone = (sequence, elapsedMs, zoneId): zone => {
  kind: "zoneSnapshot",
  sequence,
  elapsedMs,
  zoneId,
}

type api = {
  action: (string, actor, option<aim>) => string,
  cast: (string, actor, option<actor>, option<castOptions>) => string,
  gain: (string, actor, actor, option<string>, option<float>) => string,
  log: (float, float, string) => log,
  nameToggle: (actor, string) => string,
  tick: (float, float) => tick,
  zone: (float, float, string) => zone,
}
let combatInput: api = {action, cast, gain, log, nameToggle, tick, zone}
