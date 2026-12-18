open EncounterTimelineScenario

module F = LightHeavyweightFixture
module R4s = WickedThunderSavageFixture
module R4n = WickedThunderNormalFixture
module R9s = VampFataleSavageFixture
module R10s = RedHotSavageFixture
module R11s = TyrantSavageFixture

type reviewCase = {name: string, id: string, run: unit => SessionFrame.t}
type batch = One(reviewCase) | Many(array<reviewCase>)
type rendered = {
  language: string,
  messageKey: string,
  speechKey: Null.t<string>,
  display: Null.t<string>,
  speech: Null.t<string>,
}

@val @scope("console") external table: array<rendered> => unit = "table"
@send external snapshot: Vitest.matcher => unit = "toMatchSnapshot"
@get external display: SessionFrame.alert => option<bool> = "display"

let announced = changes =>
  AlertPresentation.presentAlerts([], presentationChange(changes)).announce->Array.map(visibleAlert)
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let player: Input.actor = {id: "10000001", name: "Player"}

let replay = (id, inputs, context) =>
  Replay.run(EncounterCompiler.unknown(registration(id).encounter), Replay.raw(inputs), context)
let r12sEffects = effects => {
  let gains =
    effects->Array.mapWithIndex((effect, index) =>
      F.log(
        Int.toFloat(index + 3),
        Int.toFloat(index * 100 + 1),
        Input.gain(effect, boss, player, None, None),
      )
    )
  let inputs = [F.zone(1.0, "52F"), F.player(2.0, 0.0, player.id, player.name)]->Array.concat(gains)
  let inputs =
    effects->Array.length > 1
      ? inputs->Array.concat([F.tick(Int.toFloat(effects->Array.length + 3), 501.0)])
      : inputs
  replay("dt-raid-r12s", inputs, None).current
}
let r4sWitchHunt = (ability, count, strategy, atMs) => {
  let tail =
    [1200.0, 8000.0, 15000.0, 18400.0, 21800.0]
    ->Array.filter(time => time <= atMs)
    ->Array.map(F.pause)
  let events =
    [
      F.line(100.0, Input.gain("B9A", R4s.boss, R4s.boss, Some(count), None)),
      F.line(1000.0, R4s.cast(ability)),
    ]->Array.concat(tail)
  replay(
    "dt-raid-r4s",
    R4s.inputs(events),
    Some({
      logLanguage: "unknown",
      options: dict{"dt-raid-r4s.witchHunt": strategy},
    }),
  ).current
}
type sunriseOptions = {strategy: string, uptime: bool, job: int}
let sunriseOptions =
  ["none", "snakePrio"]->Array.flatMap(strategy =>
    [false, true]->Array.flatMap(uptime => [23, 24]->Array.map(job => {strategy, uptime, job}))
  )

let logCases = [
  (
    "P2S Spoken Cataract",
    "ew-raid-p2s",
    "3ED",
    [F.line(100.0, Input.cast("6817", {id: boss.id, name: "Hippokampos"}, None, None))],
  ),
  (
    "P3S Darkened Fire",
    "ew-raid-p3s",
    "3EF",
    [F.line(100.0, Input.cast("66B9", {id: boss.id, name: "Phoinix"}, None, None))],
  ),
  (
    "Zodiark EX Styx",
    "ew-trial-zodiark-ex",
    "3E1",
    [F.line(100.0, Input.cast("67F3", {id: boss.id, name: "Zodiark"}, None, None))],
  ),
  (
    "DSR Mortal Vow current holder",
    "ew-ultimate-dragonsongs-reprise",
    "3C8",
    [
      F.line(100.0, "260 104:0:0:1:1"),
      F.line(200.0, "260 104:1:1:1:1"),
      F.line(1000.0, Input.action("6667", {id: "40000001", name: "King Thordan"}, None)),
      F.line(44000.0, Input.action("6D30", {id: "40000002", name: "Nidhogg"}, None)),
      F.line(
        44100.0,
        Input.gain(
          "B50",
          {id: "40000002", name: "Nidhogg"},
          {id: "10000002", name: "Other Player"},
          None,
          None,
        ),
      ),
      F.pause(74300.0),
    ],
  ),
  (
    "Golbez EX move away from Lingering Spark",
    "ew-trial-golbez-ex",
    "475",
    [F.line(100.0, Input.cast("846A", {id: boss.id, name: "Golbez"}, None, None))],
  ),
  (
    "Zeromus EX stop all actions for Acceleration Bomb",
    "ew-trial-zeromus-ex",
    "491",
    [
      F.line(
        100.0,
        Input.gain("A61", {id: boss.id, name: "Zeromus"}, player, Some("00"), Some(12.0)),
      ),
      F.pause(9100.0),
    ],
  ),
  (
    "P7S Inviolate Bonds stack before spread",
    "ew-raid-p7s",
    "43E",
    [
      F.line(
        100.0,
        Input.gain("CEC", {id: boss.id, name: "Agdistis"}, player, Some("00"), Some(12.0)),
      ),
    ],
  ),
  (
    "P12S Superchain in and protean",
    "ew-raid-p12s",
    "482",
    [
      F.line(100.0, Input.cast("82DA", {id: boss.id, name: "Athena"}, None, None)),
      F.line(
        200.0,
        "AddCombatant 03:40000010:Orb:00:5A:0000:00::12377:16178:100:100:0:0:0:0:100:98:0:0",
      ),
      F.line(
        201.0,
        "AddCombatant 03:40000011:Orb:00:5A:0000:00::12377:16179:100:100:0:0:0:0:102:98:0:0",
      ),
      F.line(
        202.0,
        "AddCombatant 03:40000012:Orb:00:5A:0000:00::12377:16176:100:100:0:0:0:0:110:90:0:0",
      ),
    ],
  ),
  (
    "Aglaia Hand of the Destroyer during Broken World",
    "ew-alliance-aglaia",
    "41E",
    [
      F.line(700.0, Input.cast("70A6", {id: boss.id, name: "Rhalgr"}, None, None)),
      F.line(899.0, Input.cast("70A9", {id: boss.id, name: "Rhalgr"}, None, None)),
    ],
  ),
  (
    "Ultima Unreal Homing Aetheroplasm on you",
    "ew-trial-ultima-un",
    "40B",
    [
      F.line(100.0, Input.action("6F07", {id: "40000002", name: ""}, Some({target: player}))),
      F.pause(600.0),
    ],
  ),
  (
    "Sephirot Unreal Earth Shaker on you",
    "ew-trial-sephirot-un",
    "442",
    [F.line(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0028:0000:0000:0000"), F.pause(600.0)],
  ),
  (
    "Sophia Unreal Gnostic Rant",
    "ew-trial-sophia-un",
    "461",
    [F.line(100.0, Input.cast("7DB2", {id: "40000003", name: "The Third Demiurge"}, None, None))],
  ),
  (
    "Zurvan Unreal Cool Flame on you",
    "ew-trial-zurvan-un",
    "485",
    [F.line(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0017:0000:0000:0000")],
  ),
  (
    "Eureka Orthos Whei Morn on you",
    "ew-deep-dungeon-eureka-orthos-21-30",
    "44D",
    [F.line(100.0, "TargetIcon 1B:10000001:Player:0000:0000:00C5:0000:0000:0000")],
  ),
  (
    "Eureka Orthos Chimera Cold Thunder",
    "ew-deep-dungeon-eureka-orthos-41-50",
    "44F",
    [
      F.line(
        100.0,
        Input.cast("7C6F", {id: boss.id, name: "Servomechanical Chimera 14X"}, None, None),
      ),
      F.pause(2100.0),
    ],
  ),
  (
    "Eureka Orthos Zaratan Sewer Water",
    "ew-deep-dungeon-eureka-orthos-51-60",
    "450",
    [F.line(100.0, Input.cast("7EEB", {id: boss.id, name: "Orthos Zaratan"}, None, None))],
  ),
  (
    "Eureka Orthos Aeturna Ferocity",
    "ew-deep-dungeon-eureka-orthos-61-70",
    "451",
    [
      F.line(
        100.0,
        `Tether 23:${Driver.text(boss.id)}:Aeturna:${Driver.text(player.id)}:${Driver.text(
            player.name,
          )}:0000:0000:0039:0:0:0`,
      ),
    ],
  ),
  (
    "Eureka Orthos Proto-Kaliya Nerve Ring",
    "ew-deep-dungeon-eureka-orthos-71-80",
    "452",
    [
      F.line(100.0, Input.gain("D5A", {id: boss.id, name: "Proto-Kaliya"}, player, None, None)),
      F.line(
        200.0,
        Input.gain(
          "D58",
          {id: boss.id, name: "Proto-Kaliya"},
          {id: "4000000A", name: "Weapons Drone"},
          None,
          None,
        ),
      ),
      F.line(
        300.0,
        `Tether 23:4000000A:Weapons Drone:${Driver.text(player.id)}:${Driver.text(
            player.name,
          )}:0000:0000:0026:0:0:0`,
      ),
      F.line(500.0, Input.cast("7AC2", {id: boss.id, name: "Proto-Kaliya"}, None, None)),
    ],
  ),
  (
    "Eureka Orthos Administrator Interception",
    "ew-deep-dungeon-eureka-orthos-81-90",
    "453",
    [
      F.line(100.0, Input.cast("7ADA", {id: boss.id, name: "Administrator"}, None, None)),
      F.line(200.0, "TargetIcon 1B:40000011:Interceptor α:0000:0000:0188:0000:0000:0000"),
      F.line(210.0, "TargetIcon 1B:40000012:Interceptor β:0000:0000:0186:0000:0000:0000"),
      F.line(220.0, "TargetIcon 1B:40000013:Interceptor γ:0000:0000:0187:0000:0000:0000"),
      F.line(500.0, Input.cast("7ADC", {id: "40000012", name: "Interceptor β"}, None, None)),
    ],
  ),
  (
    "Eureka Orthos Excalibur Thermal Divide",
    "ew-deep-dungeon-eureka-orthos-91-100",
    "454",
    [
      F.line(100.0, Input.gain("D52", {id: boss.id, name: "Excalibur"}, player, None, None)),
      F.line(500.0, Input.cast("7A75", {id: boss.id, name: "Excalibur"}, None, None)),
    ],
  ),
  (
    "Eureka Orthos Excalibur Forge without temperature",
    "ew-deep-dungeon-eureka-orthos-91-100",
    "454",
    [F.line(100.0, Input.cast("7A61", {id: boss.id, name: "Excalibur"}, None, None))],
  ),
  (
    "Excitatron Lucky Sphinx delayed Frost",
    "ew-map-the-excitatron-6000",
    "3E8",
    [
      F.line(
        100.0,
        Input.cast("6D65", {id: boss.id, name: "Lucky Sphinx"}, None, Some({castTimeSeconds: 5.0})),
      ),
      F.pause(3100.0),
    ],
  ),
  (
    "Agonon Quadruple Hammer",
    "ew-map-the-shifting-gymnasion-agonon",
    "463",
    [F.line(100.0, Input.cast("7E18", {id: boss.id, name: "Gymnasiou Acheloios"}, None, None))],
  ),
  (
    "Daivadipa Divine Call on you",
    "ew-hunt-daivadipa",
    "3BD",
    [
      F.line(
        100.0,
        Input.gain("7A6", {id: boss.id, name: "Daivadipa"}, player, Some("00"), Some(7.0)),
      ),
    ],
  ),
  (
    "Ruminator Chitinous Reversal",
    "ew-hunt-ruminator",
    "3BF",
    [(100.0, "68FA"), (200.0, "68FC"), (300.0, "68FD"), (400.0, "68FC"), (500.0, "68FD")]
    ->Array.map(((atMs, ability)) =>
      F.line(atMs, Input.cast(ability, F.boss("Ruminator"), None, None))
    )
    ->Array.concat([
      F.line(550.0, "260 104:0:1:0:1"),
      F.line(600.0, Input.cast("6923", F.boss("Ruminator"), None, None)),
    ]),
  ),
  (
    "Eureka Orthos Twisting Dive impact",
    "ew-deep-dungeon-eureka-orthos-31-40",
    "44E",
    [
      F.line(
        100.0,
        Input.action(
          "7AEF",
          {id: boss.id, name: "Twintania's Clone"},
          Some({targetIndex: 1.0, targetCount: 2.0}),
        ),
      ),
    ],
  ),
  (
    "P9N Roundhouse behind and out",
    "ew-raid-p9n",
    "47B",
    [F.line(100.0, Input.cast("8147", {id: boss.id, name: "Kokytos"}, None, None))],
  ),
  (
    "Alzadaal Tentacle Dig safe wedge",
    "ew-dungeon-alzadaals-legacy",
    "41A",
    [
      F.line(100.0, "260 104:0:1:0:1"),
      F.line(200.0, "SystemLogMessage 29:80000001:7DC:0:103E:F"),
      F.line(47400.0, "257 101:800375A9:00800004:10:00:0000"),
      F.line(47500.0, "257 101:800375A9:02000004:11:00:0000"),
      F.line(
        47600.0,
        Input.action(
          "6F59",
          {id: boss.id, name: "Ambujam"},
          Some({targetIndex: 1.0, targetCount: 4.0}),
        ),
      ),
      F.pause(49900.0),
    ],
  ),
  (
    "Troia Vacuum Wave",
    "ew-dungeon-the-fell-court-of-troia",
    "42E",
    [F.line(100.0, Input.cast("761C", {id: boss.id, name: "Scarmiglione"}, None, None))],
  ),
  (
    "Lapis Manalis Stampede lane",
    "ew-dungeon-lapis-manalis",
    "449",
    [F.line(100.0, "257 101:800375A9:00020001:22:F3:0000")],
  ),
  (
    "Lunar Subterrane Ruinous Hex without staff evidence",
    "ew-dungeon-the-lunar-subterrane",
    "48C",
    [
      F.line(100.0, Input.cast("8985", {id: boss.id, name: "Dark Elf"}, None, None)),
      F.pause(600.0),
    ],
  ),
  (
    "Windurst Stone Crusher",
    "dt-alliance-windurst-third-walk",
    "558",
    [F.line(100.0, "257 101:800375A9:00800040:3E:F3:0000")],
  ),
  (
    "Windurst Circumscribed Fire",
    "dt-alliance-windurst-third-walk",
    "558",
    [
      F.line(100.0, Input.cast("C418", {id: boss.id, name: "Shantotto the Demon"}, None, None)),
      F.line(110.0, "271 10F:40000010:0:00:00:100:100:0"),
      F.line(120.0, "271 10F:40000011:0:00:00:90:100:0"),
      F.line(
        130.0,
        "Tether 23:40000010:Ley Line:40000011:Ley Line:0000:0000:017F:00000000:0000:0000",
      ),
      F.line(200.0, Input.cast("C419", {id: boss.id, name: "Shantotto the Demon"}, None, None)),
      F.line(300.0, Input.action("C419", {id: boss.id, name: "Shantotto the Demon"}, None)),
    ],
  ),
  (
    "Windurst Divine Spear",
    "dt-alliance-windurst-third-walk",
    "558",
    [
      F.line(90.0, "263 107:40000002:C3DF:0:360:0:0.785"),
      F.line(91.0, "263 107:40000003:C3DF:0:360:0:-0.785"),
      F.line(92.0, "263 107:40000004:C3DF:0:340:0:0"),
      F.line(93.0, "263 107:40000005:C3DF:0:380:0:0"),
      F.line(100.0, Input.cast("C3DF", {id: boss.id, name: "Alexander Resurrected"}, None, None)),
      F.pause(600.0),
    ],
  ),
  (
    "Windurst Explosion",
    "dt-alliance-windurst-third-walk",
    "558",
    [
      F.line(100.0, Input.cast("C490", {id: boss.id, name: "Promathia"}, None, None)),
      F.line(101.0, "263 107:40000002:C490:-820:-835:0:0"),
      F.line(102.0, "263 107:40000003:C490:-820:-805:0:0"),
      F.pause(600.0),
    ],
  ),
  (
    "R10N Sick Swell",
    "dt-raid-r10n",
    "52A",
    [
      F.line(100.0, "271 10F:40000010:0:00:00:120:100:0"),
      F.line(200.0, "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000"),
      F.line(400.0, "263 107:40000002:B593:100:90:0:0"),
    ],
  ),
  (
    "R10N Snaking",
    "dt-raid-r10n",
    "52A",
    [
      F.line(0.0, Input.action("B5A1", {id: boss.id, name: "Red Hot"}, None)),
      F.line(100.0, "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000"),
    ],
  ),
  (
    "R11N Smashdown",
    "dt-raid-r11n",
    "52C",
    [F.line(100.0, Input.cast("B3BE", {id: boss.id, name: "The Tyrant"}, None, None))],
  ),
  (
    "R12N Cruel Coil",
    "dt-raid-r12n",
    "52E",
    [F.line(100.0, Input.action("B11B", boss, None)), F.pause(3100.0)],
  ),
  (
    "R12N Projection",
    "dt-raid-r12n",
    "52E",
    [F.line(100.0, Input.gain("808", boss, player, Some("408"), None))],
  ),
  (
    "R12N Wyrm Heads",
    "dt-raid-r12n",
    "52E",
    [
      F.line(100.0, "271 10F:40000010:0:00:00:80:100:0"),
      F.line(110.0, "271 10F:40000011:0:00:00:105:100:0"),
      F.line(200.0, "273 111:40000010:0197:11D3:0:0:0"),
      F.line(300.0, "273 111:40000011:0197:11D3:0:0:0"),
    ],
  ),
]
let cases = [
  One(
    (
      {
        name: "Eureka Orthos Minotaur Octuple Swipe Rewind",
        id: "ew-deep-dungeon-eureka-orthos-51-60",
        run: () => {
          let result = replay(
            "ew-deep-dungeon-eureka-orthos-51-60",
            [
              F.zone(1.0, "450"),
              Driver.wire(Input.log(2.0, 1000.0, OctupleSwipeFixture.octupleCast())),
            ]->Array.concat(
              OctupleSwipeFixture.octupleRewind->Array.mapWithIndex((heading, ordinal) => {
                let index = Int.toFloat(ordinal)
                let atMs = 2000.0 +. index *. 1000.0
                Driver.wire(
                  Input.log(
                    index +. 3.0,
                    atMs,
                    OctupleSwipeFixture.octupleTelegraph(atMs, heading),
                  ),
                )
              }),
            ),
            None,
          )
          let alerts =
            result.Replay.frames->Array.flatMap(frame => announced(frame.SessionFrame.alertChanges))
          {...result.Replay.current, SessionFrame.alerts}
        },
      }: reviewCase
    ),
  ),
  Many(
    logCases->Array.map(((name, id, zone, events)) => {
      name,
      id,
      run: () =>
        replay(
          id,
          [F.zone(1.0, zone), F.player(2.0, 0.0, player.id, player.name)]->Array.concat(
            F.scheduled(3, events),
          ),
          None,
        ).current,
    }),
  ),
  Many(
    [
      ("Hustle west", Input.cast("A6C9", {id: "40000001", name: "Dancing Green"}, None, None)),
      ("Hustle east", Input.cast("A6CA", {id: "40000001", name: "Dancing Green"}, None, None)),
      ("Deep Cut on you", "TargetIcon 1B:10000001:Player:0000:0000:01D7:0000:0000:0000"),
    ]->Array.map(((name, line)): reviewCase => {
      name: `R5N ${Driver.text(name)}`,
      id: "dt-raid-r5n",
      run: () =>
        replay(
          "dt-raid-r5n",
          [
            F.zone(1.0, "4E8"),
            Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
            Driver.wire(
              Input.log(3.0, 100.0, "TargetIcon 1B:10000002:Other:0000:0000:01D7:0000:0000:0000"),
            ),
            Driver.wire(Input.log(4.0, 200.0, line)),
          ],
          None,
        ).Replay.current,
    }),
  ),
  Many(
    [("FA0", 23.0), ("FA0", 38.0), ("FA1", 23.0), ("FA1", 38.0)]->Array.flatMap(((
      effect,
      seconds,
    )) =>
      sunriseOptions->Array.map(({strategy, uptime, job}): reviewCase => {
        name: `R4S Sunrise ${Driver.text(effect)} ${Driver.text(seconds)} ${Driver.text(
            strategy,
          )} ${Driver.text(uptime)} ${Driver.text(job)}`,
        id: "dt-raid-r4s",
        run: () =>
          replay(
            "dt-raid-r4s",
            R4s.inputs(R4s.sunrise(~effect, ~seconds, ~job, ())->Array.concat(R4s.nextSunrise())),
            Some({
              logLanguage: "unknown",
              options: dict{
                "dt-raid-r4s.sunrise": strategy,
                "dt-raid-r4s.sunriseUptime": Driver.text(uptime),
              },
            }),
          ).Replay.current,
      })
    ),
  ),
  Many(
    ["FA0", "FA1"]->Array.flatMap(effect =>
      [23.0, 38.0]->Array.map((seconds): reviewCase => {
        name: `R4S Sunrise debuff ${Driver.text(effect)} ${Driver.text(seconds)}`,
        id: "dt-raid-r4s",
        run: () =>
          replay(
            "dt-raid-r4s",
            R4s.inputs(
              R4s.sunrise(~effect, ~seconds, ())->Array.filter(((atMs, _)) => atMs <= 200.0),
            ),
            None,
          ).Replay.current,
      })
    ),
  ),
  Many(
    [90.0, 110.0]->Array.flatMap(x =>
      [1.0, 3.0]->Array.map((waves): reviewCase => {
        name: `R4S swords ${Driver.text(x)} ${Driver.text(
            waves == 1.0 ? "start" : "complete route",
          )}`,
        id: "dt-raid-r4s",
        run: () => {
          let frame = R4s.startSwords()
          R4s.replySwords(frame, ())->ignore
          R4s.replaySwords(
            frame,
            Some(x),
            ~events=R4s.swordTethers(~waves=Int.fromFloat(waves), ()),
            (),
          ).WickedThunderSavageFixture.current
        },
      })
    ),
  ),
  Many(
    ["9610", "9612"]->Array.map((special): reviewCase => {
      name: `R4S Twilight special ${Driver.text(special)}`,
      id: "dt-raid-r4s",
      run: () =>
        replay(
          "dt-raid-r4s",
          R4s.inputs(
            R4s.twilight()->Array.concat([
              F.line(1000.0, Input.cast(special, R4s.boss, None, None)),
            ]),
          ),
          None,
        ).Replay.current,
    }),
  ),
  One(
    (
      {
        name: "R4S Twilight sequence",
        id: "dt-raid-r4s",
        run: () => replay("dt-raid-r4s", R4s.inputs(R4s.twilight()), None).Replay.current,
      }: reviewCase
    ),
  ),
  Many(
    ["11D1", "11D3"]->Array.flatMap(adds =>
      ["962B", "962C"]->Array.map((burst): reviewCase => {
        name: `R4S Midnight ${Driver.text(adds)} ${Driver.text(burst)}`,
        id: "dt-raid-r4s",
        run: () =>
          replay(
            "dt-raid-r4s",
            R4s.inputs([
              F.line(100.0, Input.cast("9AB9", R4s.boss, None, None)),
              F.line(200.0, R4s.position("40000010", 100.0, 145.0)),
              F.line(300.0, R4s.control("40000010", adds)),
              F.pause(800.0),
              F.line(1000.0, Input.cast(burst, R4s.boss, None, None)),
              F.pause(1200.0),
            ]),
            None,
          ).Replay.current,
      })
    ),
  ),
  Many(
    ["9602", "9603", "9604", "9605"]->Array.map((conversion): reviewCase => {
      name: `R4S tail ${Driver.text(conversion)}`,
      id: "dt-raid-r4s",
      run: () =>
        replay(
          "dt-raid-r4s",
          R4s.inputs([
            F.line(100.0, Input.cast(conversion, R4s.boss, None, None)),
            F.line(200.0, Input.cast("9606", R4s.boss, None, None)),
          ]),
          None,
        ).Replay.current,
    }),
  ),
  Many(
    ["95EC", "95ED"]->Array.flatMap(spark =>
      ["2F0", "2F1"]->Array.map((star): reviewCase => {
        name: `R4S mines ${Driver.text(spark)} ${Driver.text(star)}`,
        id: "dt-raid-r4s",
        run: () =>
          replay("dt-raid-r4s", R4s.inputs(R4s.mines(~spark, ~star, ())), None).Replay.current,
      })
    ),
  ),
  Many(
    [20.0, 40.0]->Array.flatMap(seconds =>
      [600.0, 3200.0, seconds *. 1000.0 -. 6900.0]->Array.map((time): reviewCase => {
        name: `R4S condenser ${Driver.text(seconds)} ${Driver.text(time)}`,
        id: "dt-raid-r4s",
        run: () =>
          replay(
            "dt-raid-r4s",
            R4s.inputs(
              [
                F.line(100.0, Input.gain("F9F", R4s.boss, R4s.player, Some("00"), Some(seconds))),
                F.line(
                  200.0,
                  Input.gain(
                    "F9F",
                    R4s.boss,
                    {id: "10000002", name: "Other Player"},
                    Some("00"),
                    Some(seconds),
                  ),
                ),
                F.pause(600.0),
                F.line(1000.0, R4s.hit("9786", R4s.player, ())),
                F.line(3000.0, Input.cast("95EC", R4s.boss, None, None)),
                F.line(3100.0, Input.gain("B9A", R4s.boss, R4s.boss, Some("2F1"), None)),
                F.pause(3200.0),
                F.pause(seconds *. 1000.0 -. 6900.0),
              ]->Array.filter(((at, _)) => at <= time),
            ),
            None,
          ).Replay.current,
      })
    ),
  ),
  Many(
    ["none", "DN"]->Array.flatMap(strategy =>
      ["FA2", "FA3", "FA4", "FA5", "FA6"]->Array.flatMap(effect =>
        [19.0, 23.0]->Array.map(
          (job): reviewCase => {
            name: `R4S conductor ${Driver.text(strategy)} ${Driver.text(effect)} ${Driver.text(
                job,
              )}`,
            id: "dt-raid-r4s",
            run: () =>
              replay(
                "dt-raid-r4s",
                R4s.inputs([
                  F.line(100.0, `261 105:Change:10000001:Job:${Driver.text(job)}`),
                  F.line(200.0, Input.gain(effect, R4s.boss, R4s.player, None, None)),
                ]),
                Some({logLanguage: "unknown", options: dict{"dt-raid-r4s.ionCluster": strategy}}),
              ).Replay.current,
          },
        )
      )
    ),
  ),
  Many(
    [19.0, 23.0]->Array.flatMap(job =>
      ["95D6", "95D7"]->Array.map((ability): reviewCase => {
        name: `R4S stream ${Driver.text(job)} ${Driver.text(ability)}`,
        id: "dt-raid-r4s",
        run: () =>
          replay(
            "dt-raid-r4s",
            R4s.inputs([
              F.line(100.0, `261 105:Change:10000001:Job:${Driver.text(job)}`),
              F.line(200.0, Input.gain("FA1", R4s.boss, R4s.player, None, None)),
              F.line(300.0, Input.cast(ability, R4s.boss, None, None)),
            ]),
            None,
          ).Replay.current,
      })
    ),
  ),
  Many(
    ["95E0", "95E1"]->Array.flatMap(ability =>
      ["2F6", "2F7"]->Array.flatMap(count =>
        ["none", "DN"]->Array.flatMap(
          strategy =>
            [1200.0, 8000.0, 15000.0, 18400.0, 21800.0]->Array.map(
              (atMs): reviewCase => {
                name: `R4S Witch Hunt ${Driver.text(ability)} ${Driver.text(count)} ${Driver.text(
                    strategy,
                  )} ${Driver.text(atMs)}`,
                id: "dt-raid-r4s",
                run: () => r4sWitchHunt(ability, count, strategy, atMs),
              },
            ),
        )
      )
    ),
  ),
  Many(
    [3.0, 4.0, 5.0]->Array.map((count): reviewCase => {
      name: `R4N ${Driver.text(count)} blast directions`,
      id: "dt-raid-r4n",
      run: () => {
        let ability = at(["92AD", "9B4F", "9B56"], Int.fromFloat(count) - 3)
        let events = [F.line(100.0, Input.cast(ability, R4n.boss, None, None))]
        for index in 0 to Int.fromFloat(count) - 1 {
          let side = mod(index, 2) == 0 ? "2D3" : "2D4"
          events
          ->Array.push(
            F.line(
              200.0 +. Int.toFloat(index) *. 100.0,
              Input.gain("B9A", R4n.boss, R4n.boss, Some(side), None),
            ),
          )
          ->ignore
        }
        replay("dt-raid-r4n", R4n.openingInputs(events), None).Replay.current
      },
    }),
  ),
  Many(
    [5.0, 20.0]->Array.map((distance): reviewCase => {
      name: `R4N Witch Hunt distance ${Driver.text(distance)}`,
      id: "dt-raid-r4n",
      run: () =>
        replay(
          "dt-raid-r4n",
          R4n.openingInputs([
            F.line(100.0, R4n.witch(100.0 -. distance, 100.0 -. distance)),
            F.line(200.0, R4n.witch(100.0 +. distance, 100.0 -. distance)),
          ]),
          None,
        ).Replay.current,
    }),
  ),
  One(
    (
      {
        name: "R4N clone direction",
        id: "dt-raid-r4n",
        run: () =>
          replay(
            "dt-raid-r4n",
            R4n.openingInputs([
              F.line(100.0, R4n.cleave("40000002", "left")),
              F.line(200.0, R4n.position("40000002", Math.Constants.pi)),
              F.pause(600.0),
            ]),
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  Many(
    [false, true]->Array.map((second): reviewCase => {
      name: `R3S Tag Team ${Driver.text(second ? 2.0 : 1.0)}`,
      id: "dt-raid-r3s",
      run: () => {
        let result = replay(
          "dt-raid-r3s",
          [F.zone(1.0, "4CE")]
          ->Array.concat(BruteBomberSavageFixture.tagTeam(~second, ())->Array.map(Driver.wire))
          ->Array.concat([F.tick(20.0, 300.0)]),
          None,
        )
        {
          ...result.Replay.current,
          SessionFrame.alerts: result.Replay.frames->Array.flatMap(frame =>
            frame.SessionFrame.alerts
          ),
        }
      },
    }),
  ),
  Many(
    ["9AE8", "9AE9", "9AEA", "9AEB"]->Array.map((ability): reviewCase => {
      name: `R3S tower combo ${Driver.text(ability)}`,
      id: "dt-raid-r3s",
      run: () =>
        replay(
          "dt-raid-r3s",
          [
            F.zone(1.0, "4CE"),
            Driver.wire(
              Input.log(
                2.0,
                100.0,
                `StartsCasting 14:40000001:Brute Bomber:${Driver.text(
                    ability,
                  )}:Action:E0000000::10.0:100:80:0:0`,
              ),
            ),
          ],
          None,
        ).Replay.current,
    }),
  ),
  Many(
    ["9AD4", "9AD5", "93D0", "93D1", "93B2", "93B6", "9ADC", "9ADD", "9ADE", "9ADF"]->Array.map((
      ability
    ): reviewCase => {
      name: `R3N mechanic ${Driver.text(ability)}`,
      id: "dt-raid-r3n",
      run: () =>
        replay(
          "dt-raid-r3n",
          [
            F.zone(1.0, "4CD"),
            Driver.wire(
              Input.log(
                2.0,
                100.0,
                Input.cast(ability, {id: "40000001", name: "Brute Bomber"}, None, None),
              ),
            ),
          ],
          None,
        ).Replay.current,
    }),
  ),
  Many(
    ["9186", "9187"]->Array.flatMap(ability =>
      ["9184", "9185"]->Array.map((stored): reviewCase => {
        name: `R2S stored resolution ${Driver.text(ability)} ${Driver.text(stored)}`,
        id: "dt-raid-r2s",
        run: () =>
          replay(
            "dt-raid-r2s",
            [
              F.zone(1.0, "4CC"),
              Driver.wire(
                Input.log(
                  2.0,
                  100.0,
                  Input.cast(stored, {id: "40000001", name: "Honey B. Lovely"}, None, None),
                ),
              ),
              Driver.wire(
                Input.log(
                  3.0,
                  200.0,
                  Input.action(ability, {id: "40000001", name: "Honey B. Lovely"}, None),
                ),
              ),
            ],
            None,
          ).Replay.current,
      })
    ),
  ),
  One(
    (
      {
        name: "R2S named venom partner",
        id: "dt-raid-r2s",
        run: () =>
          replay(
            "dt-raid-r2s",
            [
              F.zone(1.0, "4CC"),
              Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
              Driver.wire(
                Input.log(3.0, 100.0, Input.gain("F5C", boss, player, Some("00"), Some(12.0))),
              ),
              Driver.wire(
                Input.log(
                  4.0,
                  200.0,
                  Input.gain(
                    "F5D",
                    boss,
                    {id: "10000002", name: "Partner"},
                    Some("00"),
                    Some(12.0),
                  ),
                ),
              ),
              F.tick(5.0, 2100.0),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  Many(
    ["9B39", "9B3A", "9173", "9AC1", "9B8D"]->Array.map((ability): reviewCase => {
      name: `R2N movement ${Driver.text(ability)}`,
      id: "dt-raid-r2n",
      run: () =>
        replay(
          "dt-raid-r2n",
          [
            F.zone(1.0, "4CB"),
            Driver.wire(
              Input.log(
                2.0,
                100.0,
                Input.cast(ability, {id: "40000001", name: "Honey B. Lovely"}, None, None),
              ),
            ),
          ],
          None,
        ).Replay.current,
    }),
  ),
  One(
    (
      {
        name: "Jeuno Touchdown direction",
        id: "dt-alliance-jeuno-first-walk",
        run: () =>
          replay(
            "dt-alliance-jeuno-first-walk",
            [
              F.zone(1.0, "4E0"),
              Driver.wire(
                Input.log(
                  2.0,
                  10.0,
                  Input.action("9F6E", {id: "40000001", name: "Fafnir The Forgotten"}, None),
                ),
              ),
              Driver.wire(
                Input.log(
                  3.0,
                  20.0,
                  Input.cast("A09C", {id: "40000001", name: "Fafnir The Forgotten"}, None, None),
                ),
              ),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Jeuno burning combinations",
        id: "dt-alliance-jeuno-first-walk",
        run: () =>
          replay(
            "dt-alliance-jeuno-first-walk",
            [
              F.zone(1.0, "4E0"),
              Driver.wire(
                Input.log(
                  2.0,
                  10.0,
                  Input.cast("9F4D", {id: "40000001", name: "Shadow Lord"}, None, None),
                ),
              ),
              Driver.wire(
                Input.log(
                  3.0,
                  100.0,
                  Input.cast("9F4E", {id: "40000001", name: "Shadow Lord"}, None, None),
                ),
              ),
              F.tick(4.0, 210.0),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "R1S stored leap directions",
        id: "dt-raid-r1s",
        run: () =>
          replay(
            "dt-raid-r1s",
            [
              F.zone(1.0, "4CA"),
              Driver.wire(
                Input.log(
                  2.0,
                  100.0,
                  Input.cast("944D", {id: "40000001", name: "Black Cat"}, None, None),
                ),
              ),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  Many(
    ["dn", "em"]->Array.map((strategy): reviewCase => {
      name: `R12S short tether speech ${Driver.text(strategy)}`,
      id: "dt-raid-r12s",
      run: () => {
        let {frames, current} = replay(
          "dt-raid-r12s",
          LindwurmIdyllicFixture.inputs()->Array.concat([F.tick(99.0, 10000.0)]),
          Some({
            logLanguage: "unknown",
            options: dict{"dt-raid-r12s.replication4Strategy": strategy},
          }),
        )
        {
          ...current,
          SessionFrame.alerts: frames
          ->Array.flatMap(frame => frame.SessionFrame.alerts)
          ->Array.filter(alert => alert.SessionFrame.speechKey == Some("idyllicGetTetherSpeech")),
        }
      },
    }),
  ),
  One(
    (
      {
        name: "Summerford audio only",
        id: "summerford",
        run: () => {
          let {current} = replay(
            "summerford",
            [
              F.zone(1.0, "86"),
              Driver.wire(Input.log(2.0, 0.0, "ChatLog 00:0038::rangbot start")),
              Driver.wire(Input.log(3.0, 500.0, "ChatLog 00:0038::rangbot audio")),
            ],
            None,
          )
          partial(current.SessionFrame.alerts, [{"display": false, "speechKey": "audioReady"}])
          current
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Summerford overlay",
        id: "summerford",
        run: () =>
          replay(
            "summerford",
            [
              F.zone(1.0, "86"),
              Driver.wire(Input.log(2.0, 1.0, "ChatLog 00:0038::rangbot overlay")),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Babil barnabas polarity and Lugae pad",
        id: "ew-dungeon-the-tower-of-babil",
        run: () => {
          let barnabas: Input.actor = {id: "40000001", name: "Barnabas"}
          let lugae: Input.actor = {id: "40000002", name: "Lugae"}
          let {frames, current} = replay(
            "ew-dungeon-the-tower-of-babil",
            [
              F.zone(1.0, "3C9"),
              Driver.wire(Input.log(2.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player")),
              Driver.wire(
                Input.log(
                  3.0,
                  100.0,
                  "TargetIcon 1B:10000001:Player:0000:0000:00A2:0000:0000:0000",
                ),
              ),
              Driver.wire(
                Input.log(
                  4.0,
                  200.0,
                  "TargetIcon 1B:40000001:Barnabas:0000:0000:0123:0000:0000:0000",
                ),
              ),
              Driver.wire(Input.log(5.0, 300.0, Input.cast("6246", barnabas, None, None))),
              F.tick(6.0, 800.0),
              Driver.wire(Input.log(7.0, 50000.0, Input.action("62F5", lugae, None))),
            ],
            None,
          )
          {
            ...current,
            SessionFrame.alerts: frames->Array.flatMap(frame => frame.SessionFrame.alerts),
          }
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Vanaspati Aetherial Disruption",
        id: "ew-dungeon-vanaspati",
        run: () =>
          replay(
            "ew-dungeon-vanaspati",
            [
              F.zone(1.0, "3CA"),
              Driver.wire(
                Input.log(
                  2.0,
                  100.0,
                  Input.cast("6248", {id: "40000001", name: "Svarbhanu"}, None, None),
                ),
              ),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Ktisis Cosmic Kiss",
        id: "ew-dungeon-ktisis-hyperboreia",
        run: () =>
          replay(
            "ew-dungeon-ktisis-hyperboreia",
            [
              F.zone(1.0, "3CE"),
              Driver.wire(
                Input.log(2.0, 100.0, Input.action("6523", {id: "40000001", name: "Meteor"}, None)),
              ),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Aitiascope Aglaea Climb",
        id: "ew-dungeon-the-aitiascope",
        run: () =>
          replay(
            "ew-dungeon-the-aitiascope",
            [
              F.zone(1.0, "3D2"),
              Driver.wire(
                Input.log(
                  2.0,
                  100.0,
                  Input.cast("6442", {id: "40000001", name: "Livia the Undeterred"}, None, None),
                ),
              ),
            ],
            None,
          ).Replay.current,
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "The Dead Ends laser, Esuna, and full healing",
        id: "ew-dungeon-the-dead-ends",
        run: () => {
          let peacekeeper: Input.actor = {id: "40000002", name: "Peacekeeper"}
          let rala: Input.actor = {id: "40000003", name: "Ra-la"}
          let target: Input.actor = {id: "10000002", name: "Other Player"}
          let {current, frames} = replay(
            "ew-dungeon-the-dead-ends",
            [
              F.zone(1.0, "3CD"),
              Driver.wire({
                "kind": "playerSnapshot",
                "sequence": 2.0,
                "elapsedMs": 1.0,
                "playerId": "10000001",
                "job": 24.0,
              }),
              Driver.wire(
                Input.log(3.0, 100.0, Input.cast("654F", peacekeeper, Some(target), None)),
              ),
              Driver.wire(
                Input.log(4.0, 200.0, Input.gain("B95", peacekeeper, target, None, None)),
              ),
              Driver.wire(Input.log(5.0, 300.0, Input.gain("6E9", rala, target, None, None))),
              Driver.wire(Input.log(6.0, 400.0, Input.cast("6557", rala, None, None))),
              Driver.wire(Input.log(7.0, 500.0, Input.cast("654F", peacekeeper, None, None))),
              Driver.wire(
                Input.log(
                  8.0,
                  600.0,
                  Input.action(
                    "6EBD",
                    {id: "40000001", name: "Caustic Grebuloff"},
                    Some({target: player}),
                  ),
                ),
              ),
            ],
            None,
          )
          {
            ...current,
            SessionFrame.alerts: frames->Array.flatMap(frame => frame.SessionFrame.alerts),
          }
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Smileton Mixed Feelings color evidence",
        id: "ew-dungeon-smileton",
        run: () => {
          let face: Input.actor = {id: "40000001", name: "Face"}
          let smallFace: Input.actor = {id: "40000002", name: "Relatively Small Face"}
          let mixedFeelings = Input.cast("6738", face, None, None)
          let {current, frames} = replay(
            "ew-dungeon-smileton",
            [
              F.zone(1.0, "3D0"),
              Driver.wire(Input.log(2.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player")),
              Driver.wire(Input.log(3.0, 100.0, "SystemLogMessage 29:80000001:7DC:0:EBE:F")),
              Driver.wire(Input.log(4.0, 16700.0, mixedFeelings)),
              Driver.wire(
                Input.log(
                  5.0,
                  18200.0,
                  Input.gain("ACB", smallFace, player, Some("00"), Some(30.0)),
                ),
              ),
              Driver.wire(Input.log(6.0, 30900.0, mixedFeelings)),
              Driver.wire(
                Input.log(
                  7.0,
                  32400.0,
                  Input.gain("ACC", smallFace, player, Some("00"), Some(60.0)),
                ),
              ),
              Driver.wire(Input.log(8.0, 72100.0, Input.action("6735", face, None))),
              Driver.wire(Input.log(9.0, 79700.0, mixedFeelings)),
              Driver.wire(Input.log(10.0, 107300.0, mixedFeelings)),
            ],
            None,
          )
          {
            ...current,
            SessionFrame.alerts: frames->Array.flatMap(frame => frame.SessionFrame.alerts),
          }
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Stigma Dreamscape Electric Slide target",
        id: "ew-dungeon-the-stigma-dreamscape",
        run: () => {
          let {current, frames} = replay(
            "ew-dungeon-the-stigma-dreamscape",
            [
              F.zone(1.0, "3DA"),
              Driver.wire(Input.log(2.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player")),
              Driver.wire(
                Input.log(
                  3.0,
                  100.0,
                  "TargetIcon 1B:10000001:Player:0000:0000:0121:0000:0000:0000",
                ),
              ),
              Driver.wire(
                Input.log(
                  4.0,
                  200.0,
                  "TargetIcon 1B:10000002:Other Player:0000:0000:0121:0000:0000:0000",
                ),
              ),
            ],
            None,
          )
          {
            ...current,
            SessionFrame.alerts: frames->Array.flatMap(frame => frame.SessionFrame.alerts),
          }
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Aetherfont Arkas center and out",
        id: "ew-dungeon-the-aetherfont",
        run: () => {
          let arkas: Input.actor = {id: "40000001", name: "Arkas"}
          let {current, frames} = replay(
            "ew-dungeon-the-aetherfont",
            [
              F.zone(1.0, "466"),
              Driver.wire(Input.log(2.0, 100.0, Input.cast("8254", arkas, None, None))),
              Driver.wire(Input.log(3.0, 600.0, Input.action("8256", arkas, None))),
            ],
            None,
          )
          {
            ...current,
            SessionFrame.alerts: frames->Array.flatMap(frame => frame.SessionFrame.alerts),
          }
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Golbez Gale Sphere directions",
        id: "ew-trial-golbez",
        run: () => {
          let shadow: Input.actor = {id: "40000002", name: "Golbez's Shadow"}
          replay(
            "ew-trial-golbez",
            [
              F.zone(1.0, "474"),
              Driver.wire(
                Input.log(
                  2.0,
                  206000.0,
                  Input.action("8452", shadow, Some({actionSequence: "A1"})),
                ),
              ),
              Driver.wire(
                Input.log(
                  3.0,
                  206100.0,
                  Input.action("8451", shadow, Some({actionSequence: "A2"})),
                ),
              ),
              Driver.wire(
                Input.log(
                  4.0,
                  206200.0,
                  Input.action("8450", shadow, Some({actionSequence: "A3"})),
                ),
              ),
              Driver.wire(
                Input.log(
                  5.0,
                  206300.0,
                  Input.action("844F", shadow, Some({actionSequence: "A4"})),
                ),
              ),
            ],
            None,
          ).Replay.current
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "Asura Iconography after rotation entry",
        id: "ew-trial-asura",
        run: () => {
          let asura: Input.actor = {id: "40000001", name: "Asura"}
          let image: Input.actor = {id: "40000002", name: "Asura Image"}
          let {frames, current} = replay(
            "ew-trial-asura",
            [
              F.zone(1.0, "470"),
              Driver.wire(Input.log(2.0, 10.0, "260 104:0:0:0:0")),
              Driver.wire(Input.log(3.0, 100.0, "260 104:0:1:0:1")),
              Driver.wire(Input.log(4.0, 238500.0, Input.action("8C7F", asura, None))),
              Driver.wire(Input.log(5.0, 238600.0, Input.action("8C80", image, None))),
              Driver.wire(Input.log(6.0, 244000.0, Input.cast("8C85", asura, None, None))),
              Driver.wire(Input.log(7.0, 254400.0, "271 10F:40000002:0:00:00:120:100:0")),
            ],
            None,
          )
          let alerts = frames->Array.flatMap(frame => frame.SessionFrame.alerts)
          equal(
            alerts->Array.map(alert => alert.SessionFrame.messageKey),
            ["jump.sides", "iconSides"],
          )
          {...current, SessionFrame.alerts}
        },
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "R9S shared raidwide",
        id: "dt-raid-r9s",
        run: () => R9s.driver().log(100.0, R9s.cast("B384", ())),
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "R9S named stack target",
        id: "dt-raid-r9s",
        run: () =>
          R9s.driver().log(
            100.0,
            R9s.marker("0131", ~targetId="10FF0002", ~target="Other Player", ()),
          ),
      }: reviewCase
    ),
  ),
  Many(
    ["10FF0001", "10FF0002", "E0000000"]->Array.map((target): reviewCase => {
      name: `R10S Pyrotation ${Driver.text(target)}`,
      id: "dt-raid-r10s",
      run: () =>
        R10s.driver().log(
          100.0,
          R10s.marker(
            "029A",
            ~targetId=target,
            ~target=target == "E0000000" ? "" : "Other Player",
            (),
          ),
        ),
    }),
  ),
  One(
    (
      {
        name: "R11S axe",
        id: "dt-raid-r11s",
        run: () => R11s.driver().log(100.0, R11s.cast("B422", ())),
      }: reviewCase
    ),
  ),
  One(
    (
      {
        name: "R11S scythe",
        id: "dt-raid-r11s",
        run: () => R11s.driver().log(100.0, R11s.cast("B423", ())),
      }: reviewCase
    ),
  ),
  Many(
    ["12A1", "12A3"]->Array.map((effect): reviewCase => {
      name: `R12S mutation ${Driver.text(effect)}`,
      id: "dt-raid-r12s",
      run: () => r12sEffects([effect]),
    }),
  ),
  Many(
    ["1290", "1292"]->Array.map((effect): reviewCase => {
      name: `R12S first flesh order ${Driver.text(effect)}`,
      id: "dt-raid-r12s",
      run: () => r12sEffects(["BBC", effect]),
    }),
  ),
]->Array.flatMap(entry =>
  switch entry {
  | One(item) => [item]
  | Many(items) => items
  }
)

cases->Array.forEach(({name, id, run}) =>
  Vitest.verifyAsync("reviews rendered alert and speech: " ++ name, async () => {
    let current = run()
    equal(current.contentFailures, [])
    equal(current.alerts->Array.length > 0, true)
    let {catalogs} = registration(id)
    let i18n = await ContentRuntime.createI18n("en", catalogs)
    let rows = current.alerts->Array.flatMap(
      alert =>
        [("en", catalogs.en), ("ko", catalogs.ko)]->Array.map(
          ((language, catalog)) => {
            let render = key => {
              // Require a local key so English fallback cannot hide a missing translation.
              equal(ContentCatalog.own(catalog.ContentCatalogSchema.messages, key), true)
              switch ContentRuntime.translate(
                i18n,
                key,
                Some({language, values: ?renderValues(alert)}),
              ) {
              | Translated({text}) =>
                equal(/\$t\(|\{\{/->RegExp.test(text), false)
                text
              | Missing(_) =>
                JsError.throwWithMessage(`Missing ${language} translation: ${id}/${key}`)
              }
            }
            {
              language,
              messageKey: alert.messageKey,
              speechKey: alert.speechKey->Null.fromOption,
              display: display(alert) == Some(false)
                ? Null.null
                : Null.make(render(alert.messageKey)),
              speech: alert.speechKey->Option.map(render)->Null.fromOption,
            }
          },
        ),
    )
    table(rows)
    rows->Array.map(Driver.json)->Array.join("\n")->Vitest.expect->snapshot
  })
)
