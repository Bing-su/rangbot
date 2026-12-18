include EncounterTimelineScenario

let scheduleMatches = (rows, phase, atMs) =>
  TimelineSourceParity.scheduleMatches(
    rows,
    phase->Option.getOrThrow->TimelineSourceParity.phaseBody,
    atMs,
  )

let withSource = (fields, source) => {
  let revised = fields->Dict.toArray->Dict.fromArray
  revised->Dict.set("source", source)
  revised
}
