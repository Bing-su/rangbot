let phantomJobEffects = [
  "1092",
  "1106",
  "1107",
  "1108",
  "1109",
  "1110",
  "1111",
  "110A",
  "110B",
  "110C",
  "110D",
  "110E",
  "110F",
  "12C3",
  "12C4",
  "12C5",
  "14D0",
  "14D1",
  "14D2",
  "14D3",
  "14D4",
  "14D5",
  "14D6",
  "14D7",
]

type job = {effectId: string, level: float}
@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let read = (effectId, count) => {
  // The upper byte identifies the job and may lose its leading zero in the log.
  {effectId, level: parseInt(count->String.slice(~start=-2), 16)}
}

let currentPhantomJob = (world: CombatContext.world) => {
  let application =
    world.player.id->Option.flatMap(id => world.latestStatusApplication(id, phantomJobEffects))
  switch application {
  | Some({event}) if event.kind == "GainsEffect" => Null.make(read(event.effectId, event.count))
  | _ => Null.null
  }
}
