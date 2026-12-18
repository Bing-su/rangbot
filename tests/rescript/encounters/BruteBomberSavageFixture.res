module F = LightHeavyweightFixture
module Input = CombatInputFixture

let boss = F.boss("Brute Bomber")
let player = F.actor("10000001", "Player")
let tether = "Tether 23:40000002:Brute Distortion:10000001:Player:0000:0000:0112:0000:0000:0000"
let mist = "263 107:40000001:9BD7:100:100:0:0"
let startCast = Input.cast("93E7", boss, None, None)
let tagTeam = (~second=false, ~mistFirst=false, ()) => {
  let first = second ? "9BD8" : "9B2C"
  let next = second ? "9BDA" : "9B2E"
  let casts = [
    `StartsCasting 14:40000002:Brute Distortion:${first}:Action:E0000000::10.0:100:80:0:0`,
    `StartsCasting 14:40000003:Brute Distortion:${next}:Action:E0000000::10.0:120:100:0:0`,
  ]
  let casts = if !second {
    casts
  } else if mistFirst {
    [mist]->Array.concat(casts)
  } else {
    casts->Array.concat([mist])
  }
  ["ChangePrimaryPlayer 02:10000001:Player", startCast, "271 10F:40000002:0:00:00:100:80:0", tether]
  ->Array.concat(casts)
  ->Array.mapWithIndex((line, index) =>
    Input.log(Int.toFloat(index + 2), Int.toFloat(100 + index * 10), line)
  )
}
