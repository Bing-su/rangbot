module Input = CombatInputFixture
module Driver = EncounterDriver
type scenario = {id: string, name: string, inputs: array<Driver.fixture>}

let thunder: Input.actor = {id: "40000001", name: "Wicked Thunder"}
let blast = (sequence, count) =>
  Driver.wire(
    Input.log(sequence, sequence *. 1000.0, Input.gain("B9A", thunder, thunder, Some(count), None)),
  )
let cast = (sequence, ms, id, name) =>
  Driver.wire(Input.log(sequence, ms, Input.cast(id, {id: "40000001", name}, None, None)))
let zone = id => Driver.wire(Input.zone(1.0, 0.0, id))
let pilots = () => {
  let idyllic = LindwurmIdyllicFixture.inputs()
  [
    {
      id: "dt-raid-r4n",
      name: "triple",
      inputs: [
        zone("4CF"),
        cast(2., 1000., "92AD", "Wicked Thunder"),
        blast(3., "2D3"),
        blast(4., "2D4"),
        blast(5., "2D3"),
      ],
    },
    {
      id: "dt-trial-byakko-un",
      name: "stakes",
      inputs: [
        zone("4D7"),
        cast(2., 1000., "9C03", "Byakko"),
        cast(3., 11000., "9C03", "Byakko"),
        Driver.wire(Input.tick(4., 32000.)),
      ],
    },
    {
      id: "dt-trial-byakko-un",
      name: "leave-and-return",
      inputs: [
        zone("4D7"),
        cast(2., 1000., "9C03", "Byakko"),
        Driver.wire(Input.log(3., 2000., "Territory 01:4CF:Other")),
        Driver.wire(Input.log(4., 3000., "Territory 01:4D7:Return")),
        cast(5., 4000., "9C03", "Byakko"),
        Driver.wire(Input.tick(6., 21000.)),
        cast(7., 22000., "9C03", "Byakko"),
      ],
    },
    {
      id: "dt-raid-r12s",
      name: "idyllic",
      inputs: idyllic->Array.concat([
        Driver.wire(Input.tick(Int.toFloat(idyllic->Array.length + 1), 10000.)),
      ]),
    },
  ]
}

let snapshot = EngineComparison.snapshot

let replay = scenario => {
  let entry = EncounterScenario.registration(scenario.id)
  let result = Replay.run(Replay.raw(entry.encounter), Replay.raw(scenario.inputs), None)
  result.frames
}

let ordered = scenario => {
  let entry = EncounterScenario.registration(scenario.id)
  Driver.runEncounter(Replay.raw(entry.encounter), scenario.inputs, None, None).frames
}
