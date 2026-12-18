include EncounterScenario

let runHunt = (id, inputs) => HuntFixture.run(id, inputs->Array.map(Replay.raw))
let runRouted = (routes, source, inputs) => Replay.runRouted(routes, source, inputs, None)

@send external hex: (float, @as(16) _) => string = "toString"
