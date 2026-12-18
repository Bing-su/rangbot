include SavageRaidFixture

let registration = registration("dt-raid-r11s")
let boss: Input.actor = {id: "40000001", name: "The Tyrant"}
let cast = (id, ~seconds=1.5, ~source="The Tyrant", ()) =>
  `StartsCasting 14:40000001:${source}:${id}:Action:E0000000::${Driver.text(seconds)}:100:100:0:0`
let marker = (id, ~target=playerId, ()) => mark(id, target, "Player")
let position = (id, x, y, ~heading=0.0, ()) => positionAt(id, x, y, heading)
let control = (id, param) => `273 111:${id}:0197:${param}:0:0:0`
let tether = (~source="40000010", ~target=playerId, ~id="0039", ()) =>
  `Tether 23:${source}:Portal:${target}:Player:0000:0000:${id}:00000000:0000:0000`
let mapEffect = location => `257 101:80000000:00200010:${location}:00:0000`
let extraCast = (id, x, y, ~heading=0.0, ()) => extra(boss, id, x, y, heading)
let action = id => Input.action(id, boss, None)
let driver = (~options=dict{}, ~job=24.0, ()) =>
  enter(registration, "r11s", "52D", "en", job, Some(options))
let reply = (run: Driver.driver, elapsedMs, ~x=?, ~y=100.0, ()) => {
  let request = run.request(None)
  let result = switch x {
  | Some(x) =>
    PositionQuery.Positions({positions: [{actorId: playerId, sampledAtMs: elapsedMs, x, y}]})
  | None => PositionQuery.UnavailableReply({})
  }
  run.reply(elapsedMs, request, result)
}
