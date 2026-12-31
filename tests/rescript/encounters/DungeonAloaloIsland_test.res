open EndwalkerDungeonScenario
let registration = registration("ew-dungeon-aloalo-island")
let lala: Input.actor = {id: "40000001", name: "Lala"}
let self: Input.actor = {id: "10000001", name: "Player"}
let statice: Input.actor = {id: "40000002", name: "Statice"}
let createRun = () => {
  let run = createDriver(registration, "aloalo-island-test", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "498")))->ignore
  run.log(0.0, `ChangePrimaryPlayer 02:${self.id}:${self.name}`)->ignore
  run.log(0.0, "260 104:0:0:1:0")->ignore
  run
}
let marker = (target: Input.actor, id) => {
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
}
check(
  "aloalo-island",
  "keeps boss and personal turns independent for Lala's two delayed mechanics",
  () => {
    let run = createRun()
    run.log(1000.0, Input.cast("8872", lala, None, None))->ignore
    run.log(1050.0, marker(lala, "01E4"))->ignore
    run.log(1100.0, Input.cast("8873", lala, None, None))->ignore
    run.log(1150.0, marker(self, "01EE"))->ignore
    run.log(1200.0, Input.gain("E8E", lala, self, None, None))->ignore
    partial(
      run.tick(1700.0).alerts,
      [{"messageKey": "faceLala.left", "dueMs": 1700.0, "durationMs": 8000.0}],
    )
    partial(
      run.tick(2100.0).alerts,
      [{"messageKey": "blightDirection", "dueMs": 2100.0, "values": {"direction": "right"}}],
    )
    run.log(2300.0, Input.cast("8873", lala, None, None))->ignore
    partial(run.tick(3300.0).alerts, [{"messageKey": "safeZone"}])
    run.log(3400.0, Input.gain("E86", lala, self, None, None))->ignore
    partial(
      run.tick(6400.0).alerts,
      [{"messageKey": "march.right", "dueMs": 6400.0, "durationMs": 7000.0}],
    )
  },
)

check(
  "aloalo-island",
  "counts each commonly sequenced 21/22 load once and starts a fresh chamber order",
  () => {
    let run = createRun()
    run.log(1000.0, Input.cast("892A", statice, None, None))->ignore
    run.log(2000.0, Input.action("8925", statice, Some({actionSequence: "12"})))->ignore
    run.log(
      2001.0,
      Input.action(
        "8925",
        statice,
        Some({actionSequence: "0012", targetIndex: 1.0, targetCount: 2.0}),
      ),
    )->ignore
    run.log(
      2200.0,
      Input.action("8926", statice, Some({targetIndex: 1.0, targetCount: 2.0})),
    )->ignore
    ["8925", "8925", "8926", "8925"]->Array.forEachWithIndex((ability, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(2300.0 +. 100.0 *. index, Input.action(ability, statice, None))->ignore
    })
    partial(
      run.log(3000.0, Input.cast("892B", statice, None, None)).alerts,
      [{"messageKey": "safeChambers", "values": {"safe": "2, 5"}}],
    )
    run.log(5500.0, Input.cast("892A", statice, None, None))->ignore
    run.log(5510.0, Input.action("8925", statice, Some({actionSequence: "12"})))->ignore
    ["8926", "8925", "8925", "8925", "8925", "8926"]->Array.forEachWithIndex((ability, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(5600.0 +. 100.0 *. index, Input.action(ability, statice, None))->ignore
    })
    partial(
      run.log(6500.0, Input.cast("892B", statice, None, None)).alerts,
      [{"messageKey": "safeChambers", "values": {"safe": "1, 6"}}],
    )
  },
)

check(
  "aloalo-island",
  "uses a neutral reload cue when the whole first load action is missing",
  () => {
    let run = createRun()
    run.log(1000.0, Input.cast("892A", statice, None, None))->ignore
    ["8926", "8925", "8925", "8926", "8925"]->Array.forEachWithIndex((ability, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(3000.0 +. 1300.0 *. index, Input.action(ability, statice, None))->ignore
    })
    partial(
      run.log(12000.0, Input.cast("892B", statice, None, None)).alerts,
      [{"messageKey": "watchChambers"}],
    )
  },
)

let zaratan = id => {
  `AddCombatant 03:${id}:Aloalo Zaratan:00:64:0000:00::12539:16538:100:100:0:0:0:0:0:0:0:0`
}
check(
  "aloalo-island",
  "warns about a Zaratan after Tidal Roar and never schedules the earlier trash add",
  () => {
    let run = createRun()
    let ketuduke: Input.actor = {id: "40000007", name: "Ketuduke"}
    run.log(1000.0, zaratan("40000008"))->ignore
    run.log(2000.0, Input.cast("8AA5", ketuduke, None, None))->ignore
    run.log(6000.0, zaratan("40000009"))->ignore
    equal(run.tick(21999.0).alerts, [])
    partial(run.tick(22000.0).alerts, [{"messageKey": "behindNonBubbledZaratan"}])
  },
)

check(
  "aloalo-island",
  "Arcane Blight reads the last opening and turn and spends both together",
  () => {
    let run = createRun()
    let cast = (time, id) => run.log(time, Input.cast(id, lala, None, None))->ignore
    cast(100.0, "8872")
    cast(200.0, "8873")
    cast(300.0, "8873")
    cast(1100.0, "8871")
    run.log(1199.0, marker(lala, "01E5"))->ignore
    partial(
      run.tick(1200.0).alerts,
      [{"messageKey": "blightDirection", "values": {"direction": "right"}}],
    )
    cast(1250.0, "8870")
    partial(
      run.tick(1300.0).alerts,
      [{"messageKey": "blightDirection", "values": {"direction": "left"}}],
    )
  },
)
