include SavageRaidFixture

let registration = registration("dt-raid-r9s")
let boss: Input.actor = {id: "40000001", name: "Vamp Fatale"}
let driver = (~job=24.0, ~logLanguage="en", ()) =>
  enter(registration, "r9s", "529", logLanguage, job, None)
let cast = (id, ~source=boss, ()) => Input.cast(id, source, None, None)
let marker = (id, ~targetId=playerId, ~target="Player", ()) => mark(id, targetId, target)
let gain = (id, ~count="00", ~targetId=playerId, ()) =>
  Input.gain(id, boss, {id: targetId, name: "Player"}, Some(count), None)
let position = (id, x, y, ~heading=0.0, ()) => positionAt(id, x, y, heading)
let move = (id, x, y, ~heading=0.0, ()) =>
  `270 10E:${id}:${Driver.text(heading)}:00:0001:${Driver.text(x)}:${Driver.text(y)}:0`
let control = id => `273 111:${id}:0197:11D1:0:0:0`
let extraCast = (id, ~x=100.0, ~y=100.0, ~heading=0.0, ()) => extra(boss, id, x, y, heading)
