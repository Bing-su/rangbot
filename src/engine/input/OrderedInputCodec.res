open ZodSchema

type session = {
  kind: string,
  elapsedMs: float,
  sequence: float,
  line?: string,
  payload?: string,
  zoneId?: string,
  playerId?: string,
  playerName?: string,
  job?: int,
  requestId?: string,
  result?: PositionQuery.reply,
}
type source = {
  ...session,
  sourceId: string,
  imported?: bool,
}
type base
type discriminator = {value: string}
type discriminatedFields = {kind: discriminator}

@get external cases: t<source> => array<t<source>> = "options"
@get external fields: t<source> => discriminatedFields = "shape"
@val @scope("Object") external assign: (dict<unknown>, 'a, 'b) => 'out = "assign"

let counter = finiteNumber()->integral->nonnegativeFloat
let sourceIdentifier = text()->minText(1)
let zone = text()->matchText(/^[0-9a-f]{1,8}$/i)->refine(value => !RegExp.test(/^0+$/, value))
let playerId =
  text()->matchText(/^[0-9a-f]{8}$/i)->refine(id => !RegExp.test(/^(00000000|e0000000)$/i, id))
let snapshot = {
  "playerId": playerId,
  "playerName": text()->optional,
  "job": integer()->minInt(0)->maxInt(255),
}

let ordered = (fields, imported) => {
  let common: t<base> = strict(
    assign(Dict.make(), {"elapsedMs": counter, "sequence": counter}, fields),
  )
  let observation = (kind, fields) =>
    extend(
      common,
      assign(Dict.make(), imported, assign(Dict.make(), {"kind": literal(kind)}, fields)),
    )
  let event = (kind, fields) => extend(common, assign(Dict.make(), {"kind": literal(kind)}, fields))
  let signal = kind => extend(common, {"kind": literal(kind)})
  discriminated(
    "kind",
    [
      observation("log", {"line": text()}),
      // Preserve JSON source tokens across the IPC envelope so the overlay decoder can recover Int64 IDs.
      observation("overlayEvent", {"payload": text()}),
      signal("sourceLost"),
      signal("combatStateUnavailable"),
      signal("jobGaugeUnavailable"),
      signal("partyRosterUnavailable"),
      signal("tick"),
      event("positionQueryResult", PositionQuery.positionQuery.reply),
      signal("reset"),
      event("playerSnapshot", snapshot),
      event("zoneSnapshot", {"zoneId": zone}),
    ],
  )
}

let inputProtocol: t<source> = ordered({"sourceId": sourceIdentifier}, {"imported": boolean()})
let sessionInput: t<session> = ordered(Dict.make(), Dict.make())
let inputKinds = cases(inputProtocol)->Array.map(schema => fields(schema).kind.value)
