open RegistryProbe
let probes = Array.concatMany(
  [],
  [
    EndwalkerProbes.cases,
    DawntrailProbes.cases,
    RaidProbes.cases,
    TrialProbes.cases,
    [
      timeline("dt-raid-r7n"),
      custom(
        "summerford",
        [(100., "ChatLog 00:001D::You poke the striking dummy.")],
        100.,
        "pokeDummy",
      ),
    ],
  ],
)

@module("node:fs") external files: string => array<string> = "readdirSync"

// Assign each encounter to its last applicable batch. This describes the
// definition, not how much of it one synthetic input can exercise.
let batch = (route: RoutedSession.preparedRoute) => {
  let encounter = route.encounter
  let rules = encounter.encounterLogRules
  let path = EncounterScenario.registration(route.id).navigationPath->Array.join("/")
  let sources =
    files("src/content/encounters/" ++ path)->Array.filter(name => name->String.endsWith(".res"))
  if rules->Array.length == 0 {
    "timeline"
  } else if sources->Array.length > 1 {
    "multi-file"
  } else if (
    rules->Array.some(rule =>
      rule.delayMs->Option.isSome ||
      rule.request->Option.isSome ||
      rule.watch->Option.isSome ||
      rule.task->Option.isSome
    )
  ) {
    "scheduled"
  } else if (
    encounter.initialState->Option.isSome ||
      rules->Array.some(rule =>
        rule.initialLocalState->Option.isSome ||
        rule.collect->Option.isSome ||
        rule.instance->Option.isSome
      )
  ) {
    "stateful"
  } else if (
    rules->Array.some(rule =>
      rule.groupId->Option.isSome ||
        rule.on.match
        ->Dict.toArray
        ->Array.some(((_, value)) => RuleMatcher.alternatives(value)->Array.length > 1)
    )
  ) {
    "grouped"
  } else {
    "simple"
  }
}

let lookup = id =>
  probes
  ->Array.find(p => p.id == id)
  ->Option.getOrThrow(~message="Missing registry probe for " ++ id)
let describe = probe =>
  switch probe.expected {
  | Messages(expected) =>
    expected
    ->Array.map(((key, ms)) => key ++ "@" ++ Int.toString(Int.fromFloat(ms)))
    ->Array.join(",")
  | Timeline => "fight/main then wipe"
  | Field(field, value) => field ++ "=" ++ value
  }
