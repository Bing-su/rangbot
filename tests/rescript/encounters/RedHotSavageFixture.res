include SavageRaidFixture

let registration = registration("dt-raid-r10s")
let red: Input.actor = {id: "40000001", name: "Red Hot"}
let blue: Input.actor = {id: "40000002", name: "Deep Blue"}
let driver = (~job=24.0, ~logLanguage="en", ()) =>
  enter(registration, "r10s", "52B", logLanguage, job, None)
let cast = (id, ~source=red, ~seconds=1.5, ()) =>
  `StartsCasting 14:${source.id}:${source.name}:${id}:Action:E0000000::${Driver.text(
      seconds,
    )}:100:100:0:0`
let marker = (id, ~targetId=playerId, ~target="Player", ()) => mark(id, targetId, target)
let gain = (id, ~count="00", ~targetId=playerId, ()) =>
  Input.gain(id, red, {id: targetId, name: "Player"}, Some(count), None)
let lose = (id, ~targetId=playerId, ()) =>
  `StatusRemove 1E:${id}:Effect:0.00:${red.id}:${red.name}:${targetId}:Player:00:50000:50000`
let position = (id, x, y) => positionAt(id, x, y, 0.0)
let combatant = (kind, id, x, y) => {
  let code = kind == "Add" ? "03" : "04"
  `${kind}Combatant ${code}:${id}:Wave:00:64:0000:00::1:1:1:1:0:0:0:0:${Driver.text(
      x,
    )}:${Driver.text(y)}:0:0`
}
let tether = (~targetId="40000010", ~source=blue, ()) =>
  `Tether 23:${source.id}:${source.name}:${targetId}:Wave:0000:0000:0174:00000000:0000:0000`
let extraCast = (x, y) => extra(blue, "B5CE", x, y, 0.0)
let mapEffect = (flags, ~location="0E", ()) => `257 101:80000000:${flags}:${location}:00:0000`
let action = (id, ~source=blue, ()) => Input.action(id, source, None)
