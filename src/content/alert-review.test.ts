import { combatInput } from "$project/tests/helpers/combat-input";
import { octupleCast, octupleRewind, octupleTelegraph } from "$project/tests/helpers/octuple-swipe";
import { tagTeamInputs } from "$project/tests/helpers/r3s";
import {
  r4nBoss,
  r4nCleave,
  r4nOpeningInputs,
  r4nPosition,
  r4nWitch,
} from "$project/tests/helpers/r4n";
import {
  r4sBoss,
  r4sControl,
  r4sHit,
  r4sInputs,
  r4sMineEvents,
  r4sPlayer,
  r4sPosition,
  r4sSunriseEvents,
  r4sSunriseSecond,
  r4sSwordTethers,
  r4sTwilightEvents,
} from "$project/tests/helpers/r4s";
import { swordScenario } from "$project/tests/helpers/r4s-swords";
import * as r9s from "$project/tests/helpers/r9s";
import * as r10s from "$project/tests/helpers/r10s";
import * as r11s from "$project/tests/helpers/r11s";
import { idyllicInputs } from "$project/tests/helpers/r12s-idyllic";
import { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import { registry } from "./registry";

vi.setConfig({ testTimeout: 5000 });

function registration(id: string) {
  const entry = registry.find((candidate) => candidate.id === id);
  if (entry === undefined) {
    throw new Error(`Missing registration: ${id}`);
  }
  return entry;
}

const boss = { id: "40000001", name: "Lindwurm" };
const player = { id: "10000001", name: "Player" };
function r12sEffects(effects: readonly string[]) {
  return replay.run(registration("dt-raid-r12s").encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    ...effects.map((effect, index) =>
      combatInput.log(index + 3, index * 100 + 1, combatInput.gain(effect, boss, player)),
    ),
    ...(effects.length > 1 ? [combatInput.tick(effects.length + 3, 501)] : []),
  ]).current;
}

function r4sWitchHunt(ability: string, count: string, strategy: string, atMs: number) {
  const ticks = [1200, 8000, 15000, 18400, 21800]
    .filter((time) => time <= atMs)
    .map((time): [number, null] => [time, null]);
  return replay.run(
    registration("dt-raid-r4s").encounter,
    r4sInputs([
      [100, combatInput.gain("B9A", r4sBoss, r4sBoss, count)],
      [1000, combatInput.cast(ability, r4sBoss)],
      ...ticks,
    ]),
    { logLanguage: "unknown", options: { "dt-raid-r4s.witchHunt": strategy } },
  ).current;
}

const sunriseOptions = ["none", "snakePrio"].flatMap((strategy) =>
  [false, true].flatMap((uptime) => [23, 24].map((job) => ({ strategy, uptime, job }))),
);
const logCases = [
  [
    "P2S Spoken Cataract",
    "ew-raid-p2s",
    "3ED",
    [[100, combatInput.cast("6817", { id: boss.id, name: "Hippokampos" })]],
  ],
  [
    "P3S Darkened Fire",
    "ew-raid-p3s",
    "3EF",
    [[100, combatInput.cast("66B9", { id: boss.id, name: "Phoinix" })]],
  ],
  [
    "Zodiark EX Styx",
    "ew-trial-zodiark-ex",
    "3E1",
    [[100, combatInput.cast("67F3", { id: boss.id, name: "Zodiark" })]],
  ],
  [
    "DSR Mortal Vow current holder",
    "ew-ultimate-dragonsongs-reprise",
    "3C8",
    [
      [100, "260 104:0:0:1:1"],
      [200, "260 104:1:1:1:1"],
      [1000, combatInput.action("6667", { id: "40000001", name: "King Thordan" })],
      [44000, combatInput.action("6D30", { id: "40000002", name: "Nidhogg" })],
      [
        44100,
        combatInput.gain(
          "B50",
          { id: "40000002", name: "Nidhogg" },
          { id: "10000002", name: "Other Player" },
        ),
      ],
      [74300, null],
    ],
  ],
  [
    "Golbez EX move away from Lingering Spark",
    "ew-trial-golbez-ex",
    "475",
    [[100, combatInput.cast("846A", { id: boss.id, name: "Golbez" })]],
  ],
  [
    "Zeromus EX stop all actions for Acceleration Bomb",
    "ew-trial-zeromus-ex",
    "491",
    [
      [100, combatInput.gain("A61", { id: boss.id, name: "Zeromus" }, player, "00", 12)],
      [9100, null],
    ],
  ],
  [
    "P7S Inviolate Bonds stack before spread",
    "ew-raid-p7s",
    "43E",
    [[100, combatInput.gain("CEC", { id: boss.id, name: "Agdistis" }, player, "00", 12)]],
  ],
  [
    "P12S Superchain in and protean",
    "ew-raid-p12s",
    "482",
    [
      [100, combatInput.cast("82DA", { id: boss.id, name: "Athena" })],
      [200, "AddCombatant 03:40000010:Orb:00:5A:0000:00::12377:16178:100:100:0:0:0:0:100:98:0:0"],
      [201, "AddCombatant 03:40000011:Orb:00:5A:0000:00::12377:16179:100:100:0:0:0:0:102:98:0:0"],
      [202, "AddCombatant 03:40000012:Orb:00:5A:0000:00::12377:16176:100:100:0:0:0:0:110:90:0:0"],
    ],
  ],
  [
    "Aglaia Hand of the Destroyer during Broken World",
    "ew-alliance-aglaia",
    "41E",
    [
      [700, combatInput.cast("70A6", { id: boss.id, name: "Rhalgr" })],
      [899, combatInput.cast("70A9", { id: boss.id, name: "Rhalgr" })],
    ],
  ],
  [
    "Ultima Unreal Homing Aetheroplasm on you",
    "ew-trial-ultima-un",
    "40B",
    [
      [100, combatInput.action("6F07", { id: "40000002", name: "" }, { target: player })],
      [600, null],
    ],
  ],
  [
    "Sephirot Unreal Earth Shaker on you",
    "ew-trial-sephirot-un",
    "442",
    [
      [100, "TargetIcon 1B:10000001:Player:0000:0000:0028:0000:0000:0000"],
      [600, null],
    ],
  ],
  [
    "Sophia Unreal Gnostic Rant",
    "ew-trial-sophia-un",
    "461",
    [[100, combatInput.cast("7DB2", { id: "40000003", name: "The Third Demiurge" })]],
  ],
  [
    "Zurvan Unreal Cool Flame on you",
    "ew-trial-zurvan-un",
    "485",
    [[100, "TargetIcon 1B:10000001:Player:0000:0000:0017:0000:0000:0000"]],
  ],
  [
    "Eureka Orthos Whei Morn on you",
    "ew-deep-dungeon-eureka-orthos-21-30",
    "44D",
    [[100, "TargetIcon 1B:10000001:Player:0000:0000:00C5:0000:0000:0000"]],
  ],
  [
    "Eureka Orthos Chimera Cold Thunder",
    "ew-deep-dungeon-eureka-orthos-41-50",
    "44F",
    [
      [100, combatInput.cast("7C6F", { id: boss.id, name: "Servomechanical Chimera 14X" })],
      [2100, null],
    ],
  ],
  [
    "Eureka Orthos Zaratan Sewer Water",
    "ew-deep-dungeon-eureka-orthos-51-60",
    "450",
    [[100, combatInput.cast("7EEB", { id: boss.id, name: "Orthos Zaratan" })]],
  ],
  [
    "Eureka Orthos Aeturna Ferocity",
    "ew-deep-dungeon-eureka-orthos-61-70",
    "451",
    [[100, `Tether 23:${boss.id}:Aeturna:${player.id}:${player.name}:0000:0000:0039:0:0:0`]],
  ],
  [
    "Eureka Orthos Proto-Kaliya Nerve Ring",
    "ew-deep-dungeon-eureka-orthos-71-80",
    "452",
    [
      [100, combatInput.gain("D5A", { id: boss.id, name: "Proto-Kaliya" }, player)],
      [
        200,
        combatInput.gain(
          "D58",
          { id: boss.id, name: "Proto-Kaliya" },
          { id: "4000000A", name: "Weapons Drone" },
        ),
      ],
      [300, `Tether 23:4000000A:Weapons Drone:${player.id}:${player.name}:0000:0000:0026:0:0:0`],
      [500, combatInput.cast("7AC2", { id: boss.id, name: "Proto-Kaliya" })],
    ],
  ],
  [
    "Eureka Orthos Administrator Interception",
    "ew-deep-dungeon-eureka-orthos-81-90",
    "453",
    [
      [100, combatInput.cast("7ADA", { id: boss.id, name: "Administrator" })],
      [200, "TargetIcon 1B:40000011:Interceptor α:0000:0000:0188:0000:0000:0000"],
      [210, "TargetIcon 1B:40000012:Interceptor β:0000:0000:0186:0000:0000:0000"],
      [220, "TargetIcon 1B:40000013:Interceptor γ:0000:0000:0187:0000:0000:0000"],
      [500, combatInput.cast("7ADC", { id: "40000012", name: "Interceptor β" })],
    ],
  ],
  [
    "Eureka Orthos Excalibur Thermal Divide",
    "ew-deep-dungeon-eureka-orthos-91-100",
    "454",
    [
      [100, combatInput.gain("D52", { id: boss.id, name: "Excalibur" }, player)],
      [500, combatInput.cast("7A75", { id: boss.id, name: "Excalibur" })],
    ],
  ],
  [
    "Eureka Orthos Excalibur Forge without temperature",
    "ew-deep-dungeon-eureka-orthos-91-100",
    "454",
    [[100, combatInput.cast("7A61", { id: boss.id, name: "Excalibur" })]],
  ],
  [
    "Excitatron Lucky Sphinx delayed Frost",
    "ew-map-the-excitatron-6000",
    "3E8",
    [
      [
        100,
        combatInput.cast("6D65", { id: boss.id, name: "Lucky Sphinx" }, undefined, {
          castTimeSeconds: 5,
        }),
      ],
      [3100, null],
    ],
  ],
  [
    "Agonon Quadruple Hammer",
    "ew-map-the-shifting-gymnasion-agonon",
    "463",
    [[100, combatInput.cast("7E18", { id: boss.id, name: "Gymnasiou Acheloios" })]],
  ],
  [
    "Daivadipa Divine Call on you",
    "ew-hunt-daivadipa",
    "3BD",
    [[100, combatInput.gain("7A6", { id: boss.id, name: "Daivadipa" }, player, "00", 7)]],
  ],
  [
    "Ruminator Chitinous Reversal",
    "ew-hunt-ruminator",
    "3BF",
    [
      ...(
        [
          [100, "68FA"],
          [200, "68FC"],
          [300, "68FD"],
          [400, "68FC"],
          [500, "68FD"],
        ] as const
      ).map(
        ([at, abilityId]) =>
          [at, combatInput.cast(abilityId, { id: boss.id, name: "Ruminator" })] as const,
      ),
      [550, "260 104:0:1:0:1"],
      [600, combatInput.cast("6923", { id: boss.id, name: "Ruminator" })],
    ],
  ],
  [
    "Eureka Orthos Twisting Dive impact",
    "ew-deep-dungeon-eureka-orthos-31-40",
    "44E",
    [
      [
        100,
        combatInput.action(
          "7AEF",
          { id: boss.id, name: "Twintania's Clone" },
          { targetIndex: 1, targetCount: 2 },
        ),
      ],
    ],
  ],
  [
    "P9N Roundhouse behind and out",
    "ew-raid-p9n",
    "47B",
    [[100, combatInput.cast("8147", { id: boss.id, name: "Kokytos" })]],
  ],
  [
    "Alzadaal Tentacle Dig safe wedge",
    "ew-dungeon-alzadaals-legacy",
    "41A",
    [
      [100, "260 104:0:1:0:1"],
      [200, "SystemLogMessage 29:80000001:7DC:0:103E:F"],
      [47400, "257 101:800375A9:00800004:10:00:0000"],
      [47500, "257 101:800375A9:02000004:11:00:0000"],
      [
        47600,
        combatInput.action(
          "6F59",
          { id: boss.id, name: "Ambujam" },
          { targetIndex: 1, targetCount: 4 },
        ),
      ],
      [49900, null],
    ],
  ],
  [
    "Troia Vacuum Wave",
    "ew-dungeon-the-fell-court-of-troia",
    "42E",
    [[100, combatInput.cast("761C", { id: boss.id, name: "Scarmiglione" })]],
  ],
  [
    "Lapis Manalis Stampede lane",
    "ew-dungeon-lapis-manalis",
    "449",
    [[100, "257 101:800375A9:00020001:22:F3:0000"]],
  ],
  [
    "Lunar Subterrane Ruinous Hex without staff evidence",
    "ew-dungeon-the-lunar-subterrane",
    "48C",
    [
      [100, combatInput.cast("8985", { id: boss.id, name: "Dark Elf" })],
      [600, null],
    ],
  ],
  [
    "Windurst Stone Crusher",
    "dt-alliance-windurst-third-walk",
    "558",
    [[100, "257 101:800375A9:00800040:3E:F3:0000"]],
  ],
  [
    "Windurst Circumscribed Fire",
    "dt-alliance-windurst-third-walk",
    "558",
    [
      [100, combatInput.cast("C418", { id: boss.id, name: "Shantotto the Demon" })],
      [110, "271 10F:40000010:0:00:00:100:100:0"],
      [120, "271 10F:40000011:0:00:00:90:100:0"],
      [130, "Tether 23:40000010:Ley Line:40000011:Ley Line:0000:0000:017F:00000000:0000:0000"],
      [200, combatInput.cast("C419", { id: boss.id, name: "Shantotto the Demon" })],
      [300, combatInput.action("C419", { id: boss.id, name: "Shantotto the Demon" })],
    ],
  ],
  [
    "Windurst Divine Spear",
    "dt-alliance-windurst-third-walk",
    "558",
    [
      [90, "263 107:40000002:C3DF:0:360:0:0.785"],
      [91, "263 107:40000003:C3DF:0:360:0:-0.785"],
      [92, "263 107:40000004:C3DF:0:340:0:0"],
      [93, "263 107:40000005:C3DF:0:380:0:0"],
      [100, combatInput.cast("C3DF", { id: boss.id, name: "Alexander Resurrected" })],
      [600, null],
    ],
  ],
  [
    "Windurst Explosion",
    "dt-alliance-windurst-third-walk",
    "558",
    [
      [100, combatInput.cast("C490", { id: boss.id, name: "Promathia" })],
      [101, "263 107:40000002:C490:-820:-835:0:0"],
      [102, "263 107:40000003:C490:-820:-805:0:0"],
      [600, null],
    ],
  ],
  [
    "R10N Sick Swell",
    "dt-raid-r10n",
    "52A",
    [
      [100, "271 10F:40000010:0:00:00:120:100:0"],
      [200, "Tether 23:40000002:Deep Blue:40000010:Wave:0000:0000:0174:00000000:0000:0000"],
      [400, "263 107:40000002:B593:100:90:0:0"],
    ],
  ],
  [
    "R10N Snaking",
    "dt-raid-r10n",
    "52A",
    [
      [0, combatInput.action("B5A1", { id: boss.id, name: "Red Hot" })],
      [100, "TargetIcon 1B:10000001:Player:0000:0000:0296:0000:0000:0000"],
    ],
  ],
  [
    "R11N Smashdown",
    "dt-raid-r11n",
    "52C",
    [[100, combatInput.cast("B3BE", { id: boss.id, name: "The Tyrant" })]],
  ],
  [
    "R12N Cruel Coil",
    "dt-raid-r12n",
    "52E",
    [
      [100, combatInput.action("B11B", boss)],
      [3100, null],
    ],
  ],
  ["R12N Projection", "dt-raid-r12n", "52E", [[100, combatInput.gain("808", boss, player, "408")]]],
  [
    "R12N Wyrm Heads",
    "dt-raid-r12n",
    "52E",
    [
      [100, "271 10F:40000010:0:00:00:80:100:0"],
      [110, "271 10F:40000011:0:00:00:105:100:0"],
      [200, "273 111:40000010:0197:11D3:0:0:0"],
      [300, "273 111:40000011:0197:11D3:0:0:0"],
    ],
  ],
] as const;

const cases = [
  {
    name: "Eureka Orthos Minotaur Octuple Swipe Rewind",
    id: "ew-deep-dungeon-eureka-orthos-51-60",
    run: () => {
      const result = replay.run(registration("ew-deep-dungeon-eureka-orthos-51-60").encounter, [
        combatInput.zone(1, 0, "450"),
        combatInput.log(2, 1000, octupleCast()),
        ...octupleRewind.map((heading, index) => {
          const atMs = 2000 + index * 1000;
          return combatInput.log(index + 3, atMs, octupleTelegraph(atMs, heading));
        }),
      ]);
      const alerts = result.frames.flatMap(
        ({ alertChanges }) => alertPresentation.apply([], alertChanges).announce,
      );
      return { ...result.current, alerts };
    },
  },
  ...logCases.map(([name, id, zone, inputs]) => ({
    name,
    id,
    run: () =>
      replay.run(registration(id).encounter, [
        combatInput.zone(1, 0, zone),
        combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
        ...inputs.map(([at, line], index) =>
          line === null ? combatInput.tick(index + 3, at) : combatInput.log(index + 3, at, line),
        ),
      ]).current,
  })),
  ...(
    [
      ["Hustle west", combatInput.cast("A6C9", { id: "40000001", name: "Dancing Green" })],
      ["Hustle east", combatInput.cast("A6CA", { id: "40000001", name: "Dancing Green" })],
      ["Deep Cut on you", "TargetIcon 1B:10000001:Player:0000:0000:01D7:0000:0000:0000"],
    ] as const
  ).map(([name, line]) => ({
    name: `R5N ${name}`,
    id: "dt-raid-r5n",
    run: () =>
      replay.run(registration("dt-raid-r5n").encounter, [
        combatInput.zone(1, 0, "4E8"),
        combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
        combatInput.log(3, 100, "TargetIcon 1B:10000002:Other:0000:0000:01D7:0000:0000:0000"),
        combatInput.log(4, 200, line),
      ]).current,
  })),
  ...(
    [
      ["FA0", 23],
      ["FA0", 38],
      ["FA1", 23],
      ["FA1", 38],
    ] as const
  ).flatMap(([effect, seconds]) =>
    sunriseOptions.map(({ strategy, uptime, job }) => ({
      name: `R4S Sunrise ${effect} ${seconds} ${strategy} ${uptime} ${job}`,
      id: "dt-raid-r4s",
      run: () =>
        replay.run(
          registration("dt-raid-r4s").encounter,
          r4sInputs([...r4sSunriseEvents(effect, seconds, job), ...r4sSunriseSecond()]),
          {
            logLanguage: "unknown",
            options: {
              "dt-raid-r4s.sunrise": strategy,
              "dt-raid-r4s.sunriseUptime": String(uptime),
            },
          },
        ).current,
    })),
  ),
  ...["FA0", "FA1"].flatMap((effect) =>
    [23, 38].map((seconds) => ({
      name: `R4S Sunrise debuff ${effect} ${seconds}`,
      id: "dt-raid-r4s",
      run: () =>
        replay.run(
          registration("dt-raid-r4s").encounter,
          r4sInputs(r4sSunriseEvents(effect, seconds).filter(([atMs]) => atMs <= 200)),
        ).current,
    })),
  ),
  ...[90, 110].flatMap((x) =>
    [1, 3].map((waves) => ({
      name: `R4S swords ${x} ${waves === 1 ? "start" : "complete route"}`,
      id: "dt-raid-r4s",
      run: () => {
        const frame = swordScenario.start();
        swordScenario.reply(frame);
        return swordScenario.advance(frame, x, r4sSwordTethers(waves)).current;
      },
    })),
  ),
  ...["9610", "9612"].map((special) => ({
    name: `R4S Twilight special ${special}`,
    id: "dt-raid-r4s",
    run: () =>
      replay.run(
        registration("dt-raid-r4s").encounter,
        r4sInputs([...r4sTwilightEvents(), [1000, combatInput.cast(special, r4sBoss)]]),
      ).current,
  })),
  {
    name: "R4S Twilight sequence",
    id: "dt-raid-r4s",
    run: () =>
      replay.run(registration("dt-raid-r4s").encounter, r4sInputs(r4sTwilightEvents())).current,
  },
  ...["11D1", "11D3"].flatMap((adds) =>
    ["962B", "962C"].map((burst) => ({
      name: `R4S Midnight ${adds} ${burst}`,
      id: "dt-raid-r4s",
      run: () =>
        replay.run(
          registration("dt-raid-r4s").encounter,
          r4sInputs([
            [100, combatInput.cast("9AB9", r4sBoss)],
            [200, r4sPosition("40000010", 100, 145)],
            [300, r4sControl("40000010", adds)],
            [800, null],
            [1000, combatInput.cast(burst, r4sBoss)],
            [1200, null],
          ]),
        ).current,
    })),
  ),
  ...["9602", "9603", "9604", "9605"].map((conversion) => ({
    name: `R4S tail ${conversion}`,
    id: "dt-raid-r4s",
    run: () =>
      replay.run(
        registration("dt-raid-r4s").encounter,
        r4sInputs([
          [100, combatInput.cast(conversion, r4sBoss)],
          [200, combatInput.cast("9606", r4sBoss)],
        ]),
      ).current,
  })),
  ...["95EC", "95ED"].flatMap((spark) =>
    ["2F0", "2F1"].map((star) => ({
      name: `R4S mines ${spark} ${star}`,
      id: "dt-raid-r4s",
      run: () =>
        replay.run(registration("dt-raid-r4s").encounter, r4sInputs(r4sMineEvents(spark, star)))
          .current,
    })),
  ),
  ...[20, 40].flatMap((seconds) =>
    [600, 3200, seconds * 1000 - 6900].map((time) => ({
      name: `R4S condenser ${seconds} ${time}`,
      id: "dt-raid-r4s",
      run: () =>
        replay.run(
          registration("dt-raid-r4s").encounter,
          r4sInputs(
            (
              [
                [100, combatInput.gain("F9F", r4sBoss, r4sPlayer, "00", seconds)],
                [
                  200,
                  combatInput.gain(
                    "F9F",
                    r4sBoss,
                    { id: "10000002", name: "Other Player" },
                    "00",
                    seconds,
                  ),
                ],
                [600, null],
                [1000, r4sHit("9786", r4sPlayer)],
                [3000, combatInput.cast("95EC", r4sBoss)],
                [3100, combatInput.gain("B9A", r4sBoss, r4sBoss, "2F1")],
                [3200, null],
                [seconds * 1000 - 6900, null],
              ] satisfies [number, string | null][]
            ).filter(([at]) => at <= time),
          ),
        ).current,
    })),
  ),
  ...["none", "DN"].flatMap((strategy) =>
    ["FA2", "FA3", "FA4", "FA5", "FA6"].flatMap((effect) =>
      [19, 23].map((job) => ({
        name: `R4S conductor ${strategy} ${effect} ${job}`,
        id: "dt-raid-r4s",
        run: () =>
          replay.run(
            registration("dt-raid-r4s").encounter,
            r4sInputs([
              [100, `261 105:Change:10000001:Job:${job}`],
              [200, combatInput.gain(effect, r4sBoss, r4sPlayer)],
            ]),
            { logLanguage: "unknown", options: { "dt-raid-r4s.ionCluster": strategy } },
          ).current,
      })),
    ),
  ),
  ...[19, 23].flatMap((job) =>
    ["95D6", "95D7"].map((ability) => ({
      name: `R4S stream ${job} ${ability}`,
      id: "dt-raid-r4s",
      run: () =>
        replay.run(
          registration("dt-raid-r4s").encounter,
          r4sInputs([
            [100, `261 105:Change:10000001:Job:${job}`],
            [200, combatInput.gain("FA1", r4sBoss, r4sPlayer)],
            [300, combatInput.cast(ability, r4sBoss)],
          ]),
        ).current,
    })),
  ),
  ...["95E0", "95E1"].flatMap((ability) =>
    ["2F6", "2F7"].flatMap((count) =>
      ["none", "DN"].flatMap((strategy) =>
        [1200, 8000, 15000, 18400, 21800].map((atMs) => ({
          name: `R4S Witch Hunt ${ability} ${count} ${strategy} ${atMs}`,
          id: "dt-raid-r4s",
          run: () => r4sWitchHunt(ability, count, strategy, atMs),
        })),
      ),
    ),
  ),
  ...[3, 4, 5].map((count) => ({
    name: `R4N ${count} blast directions`,
    id: "dt-raid-r4n",
    run: () => {
      const castIds = ["92AD", "9B4F", "9B56"];
      const ability = castIds[count - 3];
      if (ability === undefined) {
        throw new Error("Missing blast cast");
      }
      const events: [number, string][] = [[100, combatInput.cast(ability, r4nBoss)]];
      for (let index = 0; index < count; index += 1) {
        events.push([
          200 + index * 100,
          combatInput.gain("B9A", r4nBoss, r4nBoss, index % 2 === 0 ? "2D3" : "2D4"),
        ]);
      }
      return replay.run(registration("dt-raid-r4n").encounter, r4nOpeningInputs(events)).current;
    },
  })),
  ...[5, 20].map((distance) => ({
    name: `R4N Witch Hunt distance ${distance}`,
    id: "dt-raid-r4n",
    run: () =>
      replay.run(
        registration("dt-raid-r4n").encounter,
        r4nOpeningInputs([
          [100, r4nWitch(100 - distance, 100 - distance)],
          [200, r4nWitch(100 + distance, 100 - distance)],
        ]),
      ).current,
  })),
  {
    name: "R4N clone direction",
    id: "dt-raid-r4n",
    run: () =>
      replay.run(
        registration("dt-raid-r4n").encounter,
        r4nOpeningInputs([
          [100, r4nCleave("40000002", "left")],
          [200, r4nPosition("40000002", Math.PI)],
          [600, null],
        ]),
      ).current,
  },
  ...[false, true].map((second) => ({
    name: `R3S Tag Team ${second ? 2 : 1}`,
    id: "dt-raid-r3s",
    run: () => {
      const result = replay.run(registration("dt-raid-r3s").encounter, [
        combatInput.zone(1, 0, "4CE"),
        ...tagTeamInputs(second),
        combatInput.tick(20, 300),
      ]);
      return { ...result.current, alerts: result.frames.flatMap((frame) => frame.alerts) };
    },
  })),
  ...["9AE8", "9AE9", "9AEA", "9AEB"].map((ability) => ({
    name: `R3S tower combo ${ability}`,
    id: "dt-raid-r3s",
    run: () =>
      replay.run(registration("dt-raid-r3s").encounter, [
        combatInput.zone(1, 0, "4CE"),
        combatInput.log(
          2,
          100,
          `StartsCasting 14:40000001:Brute Bomber:${ability}:Action:E0000000::10.0:100:80:0:0`,
        ),
      ]).current,
  })),
  ...["9AD4", "9AD5", "93D0", "93D1", "93B2", "93B6", "9ADC", "9ADD", "9ADE", "9ADF"].map(
    (ability) => ({
      name: `R3N mechanic ${ability}`,
      id: "dt-raid-r3n",
      run: () =>
        replay.run(registration("dt-raid-r3n").encounter, [
          combatInput.zone(1, 0, "4CD"),
          combatInput.log(
            2,
            100,
            combatInput.cast(ability, { id: "40000001", name: "Brute Bomber" }),
          ),
        ]).current,
    }),
  ),
  ...["9186", "9187"].flatMap((ability) =>
    ["9184", "9185"].map((stored) => ({
      name: `R2S stored resolution ${ability} ${stored}`,
      id: "dt-raid-r2s",
      run: () =>
        replay.run(registration("dt-raid-r2s").encounter, [
          combatInput.zone(1, 0, "4CC"),
          combatInput.log(
            2,
            100,
            combatInput.cast(stored, { id: "40000001", name: "Honey B. Lovely" }),
          ),
          combatInput.log(
            3,
            200,
            combatInput.action(ability, { id: "40000001", name: "Honey B. Lovely" }),
          ),
        ]).current,
    })),
  ),
  {
    name: "R2S named venom partner",
    id: "dt-raid-r2s",
    run: () =>
      replay.run(registration("dt-raid-r2s").encounter, [
        combatInput.zone(1, 0, "4CC"),
        combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
        combatInput.log(3, 100, combatInput.gain("F5C", boss, player, "00", 12)),
        combatInput.log(
          4,
          200,
          combatInput.gain("F5D", boss, { id: "10000002", name: "Partner" }, "00", 12),
        ),
        combatInput.tick(5, 2100),
      ]).current,
  },
  ...["9B39", "9B3A", "9173", "9AC1", "9B8D"].map((ability) => ({
    name: `R2N movement ${ability}`,
    id: "dt-raid-r2n",
    run: () =>
      replay.run(registration("dt-raid-r2n").encounter, [
        combatInput.zone(1, 0, "4CB"),
        combatInput.log(
          2,
          100,
          combatInput.cast(ability, { id: "40000001", name: "Honey B. Lovely" }),
        ),
      ]).current,
  })),
  {
    name: "Jeuno Touchdown direction",
    id: "dt-alliance-jeuno-first-walk",
    run: () =>
      replay.run(registration("dt-alliance-jeuno-first-walk").encounter, [
        combatInput.zone(1, 0, "4E0"),
        combatInput.log(
          2,
          10,
          combatInput.action("9F6E", { id: "40000001", name: "Fafnir The Forgotten" }),
        ),
        combatInput.log(
          3,
          20,
          combatInput.cast("A09C", { id: "40000001", name: "Fafnir The Forgotten" }),
        ),
      ]).current,
  },
  {
    name: "Jeuno burning combinations",
    id: "dt-alliance-jeuno-first-walk",
    run: () =>
      replay.run(registration("dt-alliance-jeuno-first-walk").encounter, [
        combatInput.zone(1, 0, "4E0"),
        combatInput.log(2, 10, combatInput.cast("9F4D", { id: "40000001", name: "Shadow Lord" })),
        combatInput.log(3, 100, combatInput.cast("9F4E", { id: "40000001", name: "Shadow Lord" })),
        combatInput.tick(4, 210),
      ]).current,
  },
  {
    name: "R1S stored leap directions",
    id: "dt-raid-r1s",
    run: () =>
      replay.run(registration("dt-raid-r1s").encounter, [
        combatInput.zone(1, 0, "4CA"),
        combatInput.log(2, 100, combatInput.cast("944D", { id: "40000001", name: "Black Cat" })),
      ]).current,
  },
  ...["dn", "em"].map((strategy) => ({
    name: `R12S short tether speech ${strategy}`,
    id: "dt-raid-r12s",
    run: () => {
      const { frames, current } = replay.run(
        registration("dt-raid-r12s").encounter,
        [...idyllicInputs(), combatInput.tick(99, 10000)],
        { logLanguage: "unknown", options: { "dt-raid-r12s.replication4Strategy": strategy } },
      );
      return {
        ...current,
        alerts: frames
          .flatMap((frame) => frame.alerts)
          .filter((alert) => alert.speechKey === "idyllicGetTetherSpeech"),
      };
    },
  })),
  {
    name: "Summerford audio only",
    id: "summerford",
    run: () => {
      const { current } = replay.run(registration("summerford").encounter, [
        combatInput.zone(1, 0, "86"),
        combatInput.log(2, 0, "ChatLog 00:0038::rangbot start"),
        combatInput.log(3, 500, "ChatLog 00:0038::rangbot audio"),
      ]);
      expect(current.alerts).toMatchObject([{ display: false, speechKey: "audioReady" }]);
      return current;
    },
  },
  {
    name: "Summerford overlay",
    id: "summerford",
    run: () =>
      replay.run(registration("summerford").encounter, [
        combatInput.zone(1, 0, "86"),
        combatInput.log(2, 1, "ChatLog 00:0038::rangbot overlay"),
      ]).current,
  },
  {
    name: "Babil barnabas polarity and Lugae pad",
    id: "ew-dungeon-the-tower-of-babil",
    run: () => {
      const barnabas = { id: "40000001", name: "Barnabas" };
      const lugae = { id: "40000002", name: "Lugae" };
      const { frames, current } = replay.run(
        registration("ew-dungeon-the-tower-of-babil").encounter,
        [
          combatInput.zone(1, 0, "3C9"),
          combatInput.log(2, 1, "ChangePrimaryPlayer 02:10000001:Player"),
          combatInput.log(3, 100, "TargetIcon 1B:10000001:Player:0000:0000:00A2:0000:0000:0000"),
          combatInput.log(4, 200, "TargetIcon 1B:40000001:Barnabas:0000:0000:0123:0000:0000:0000"),
          combatInput.log(5, 300, combatInput.cast("6246", barnabas)),
          combatInput.tick(6, 800),
          combatInput.log(7, 50000, combatInput.action("62F5", lugae)),
        ],
      );
      return { ...current, alerts: frames.flatMap((frame) => frame.alerts) };
    },
  },
  {
    name: "Vanaspati Aetherial Disruption",
    id: "ew-dungeon-vanaspati",
    run: () =>
      replay.run(registration("ew-dungeon-vanaspati").encounter, [
        combatInput.zone(1, 0, "3CA"),
        combatInput.log(2, 100, combatInput.cast("6248", { id: "40000001", name: "Svarbhanu" })),
      ]).current,
  },
  {
    name: "Ktisis Cosmic Kiss",
    id: "ew-dungeon-ktisis-hyperboreia",
    run: () =>
      replay.run(registration("ew-dungeon-ktisis-hyperboreia").encounter, [
        combatInput.zone(1, 0, "3CE"),
        combatInput.log(2, 100, combatInput.action("6523", { id: "40000001", name: "Meteor" })),
      ]).current,
  },
  {
    name: "Aitiascope Aglaea Climb",
    id: "ew-dungeon-the-aitiascope",
    run: () =>
      replay.run(registration("ew-dungeon-the-aitiascope").encounter, [
        combatInput.zone(1, 0, "3D2"),
        combatInput.log(
          2,
          100,
          combatInput.cast("6442", { id: "40000001", name: "Livia the Undeterred" }),
        ),
      ]).current,
  },
  {
    name: "The Dead Ends laser, Esuna, and full healing",
    id: "ew-dungeon-the-dead-ends",
    run: () => {
      const entry = registration("ew-dungeon-the-dead-ends");
      const peacekeeper = { id: "40000002", name: "Peacekeeper" };
      const rala = { id: "40000003", name: "Ra-la" };
      const target = { id: "10000002", name: "Other Player" };
      const { current, frames } = replay.run(entry.encounter, [
        combatInput.zone(1, 0, "3CD"),
        { kind: "playerSnapshot", sequence: 2, elapsedMs: 1, playerId: "10000001", job: 24 },
        combatInput.log(3, 100, combatInput.cast("654F", peacekeeper, target)),
        combatInput.log(4, 200, combatInput.gain("B95", peacekeeper, target)),
        combatInput.log(5, 300, combatInput.gain("6E9", rala, target)),
        combatInput.log(6, 400, combatInput.cast("6557", rala)),
        combatInput.log(7, 500, combatInput.cast("654F", peacekeeper)),
        combatInput.log(
          8,
          600,
          combatInput.action(
            "6EBD",
            { id: "40000001", name: "Caustic Grebuloff" },
            {
              target: { id: "10000001", name: "Player" },
            },
          ),
        ),
      ]);
      return { ...current, alerts: frames.flatMap((frame) => frame.alerts) };
    },
  },
  {
    name: "Smileton Mixed Feelings color evidence",
    id: "ew-dungeon-smileton",
    run: () => {
      const face = { id: "40000001", name: "Face" };
      const smallFace = { id: "40000002", name: "Relatively Small Face" };
      const mixedFeelings = combatInput.cast("6738", face);
      const { current, frames } = replay.run(registration("ew-dungeon-smileton").encounter, [
        combatInput.zone(1, 0, "3D0"),
        combatInput.log(2, 1, "ChangePrimaryPlayer 02:10000001:Player"),
        combatInput.log(3, 100, "SystemLogMessage 29:80000001:7DC:0:EBE:F"),
        combatInput.log(4, 16700, mixedFeelings),
        combatInput.log(5, 18200, combatInput.gain("ACB", smallFace, player, "00", 30)),
        combatInput.log(6, 30900, mixedFeelings),
        combatInput.log(7, 32400, combatInput.gain("ACC", smallFace, player, "00", 60)),
        combatInput.log(8, 72100, combatInput.action("6735", face)),
        combatInput.log(9, 79700, mixedFeelings),
        combatInput.log(10, 107300, mixedFeelings),
      ]);
      return { ...current, alerts: frames.flatMap((frame) => frame.alerts) };
    },
  },
  {
    name: "Stigma Dreamscape Electric Slide target",
    id: "ew-dungeon-the-stigma-dreamscape",
    run: () => {
      const { current, frames } = replay.run(
        registration("ew-dungeon-the-stigma-dreamscape").encounter,
        [
          combatInput.zone(1, 0, "3DA"),
          combatInput.log(2, 1, "ChangePrimaryPlayer 02:10000001:Player"),
          combatInput.log(3, 100, "TargetIcon 1B:10000001:Player:0000:0000:0121:0000:0000:0000"),
          combatInput.log(
            4,
            200,
            "TargetIcon 1B:10000002:Other Player:0000:0000:0121:0000:0000:0000",
          ),
        ],
      );
      return { ...current, alerts: frames.flatMap((frame) => frame.alerts) };
    },
  },
  {
    name: "Aetherfont Arkas center and out",
    id: "ew-dungeon-the-aetherfont",
    run: () => {
      const arkas = { id: "40000001", name: "Arkas" };
      const { current, frames } = replay.run(registration("ew-dungeon-the-aetherfont").encounter, [
        combatInput.zone(1, 0, "466"),
        combatInput.log(2, 100, combatInput.cast("8254", arkas)),
        combatInput.log(3, 600, combatInput.action("8256", arkas)),
      ]);
      return { ...current, alerts: frames.flatMap((frame) => frame.alerts) };
    },
  },
  {
    name: "Golbez Gale Sphere directions",
    id: "ew-trial-golbez",
    run: () => {
      const shadow = { id: "40000002", name: "Golbez's Shadow" };
      return replay.run(registration("ew-trial-golbez").encounter, [
        combatInput.zone(1, 0, "474"),
        combatInput.log(2, 206000, combatInput.action("8452", shadow, { actionSequence: "A1" })),
        combatInput.log(3, 206100, combatInput.action("8451", shadow, { actionSequence: "A2" })),
        combatInput.log(4, 206200, combatInput.action("8450", shadow, { actionSequence: "A3" })),
        combatInput.log(5, 206300, combatInput.action("844F", shadow, { actionSequence: "A4" })),
      ]).current;
    },
  },
  {
    name: "Asura Iconography after rotation entry",
    id: "ew-trial-asura",
    run: () => {
      const asura = { id: "40000001", name: "Asura" };
      const image = { id: "40000002", name: "Asura Image" };
      const { frames, current } = replay.run(registration("ew-trial-asura").encounter, [
        combatInput.zone(1, 0, "470"),
        combatInput.log(2, 10, "260 104:0:0:0:0"),
        combatInput.log(3, 100, "260 104:0:1:0:1"),
        combatInput.log(4, 238500, combatInput.action("8C7F", asura)),
        combatInput.log(5, 238600, combatInput.action("8C80", image)),
        combatInput.log(6, 244000, combatInput.cast("8C85", asura)),
        combatInput.log(7, 254400, "271 10F:40000002:0:00:00:120:100:0"),
      ]);
      const alerts = frames.flatMap((frame) => frame.alerts);
      expect(alerts.map(({ messageKey }) => messageKey)).toEqual(["jump.sides", "iconSides"]);
      return { ...current, alerts };
    },
  },
  {
    name: "R9S shared raidwide",
    id: "dt-raid-r9s",
    run: () => r9s.driver().log(100, r9s.cast("B384")),
  },
  {
    name: "R9S named stack target",
    id: "dt-raid-r9s",
    run: () => r9s.driver().log(100, r9s.marker("0131", "10FF0002", "Other Player")),
  },
  ...["10FF0001", "10FF0002", "E0000000"].map((target) => ({
    name: `R10S Pyrotation ${target}`,
    id: "dt-raid-r10s",
    run: () =>
      r10s
        .driver()
        .log(100, r10s.marker("029A", target, target === "E0000000" ? "" : "Other Player")),
  })),
  {
    name: "R11S axe",
    id: "dt-raid-r11s",
    run: () => r11s.driver().log(100, r11s.cast("B422")),
  },
  {
    name: "R11S scythe",
    id: "dt-raid-r11s",
    run: () => r11s.driver().log(100, r11s.cast("B423")),
  },
  ...["12A1", "12A3"].map((effect) => ({
    name: `R12S mutation ${effect}`,
    id: "dt-raid-r12s",
    run: () => r12sEffects([effect]),
  })),
  ...["1290", "1292"].map((effect) => ({
    name: `R12S first flesh order ${effect}`,
    id: "dt-raid-r12s",
    run: () => r12sEffects(["BBC", effect]),
  })),
];

it.each(cases)("reviews rendered alert and speech: $name", async ({ id, run }) => {
  const current = run();
  expect(current.contentFailures).toEqual([]);
  expect(current.alerts.length).toBeGreaterThan(0);
  const i18n = await content.createI18n("en", registration(id).catalogs);
  const { catalogs } = registration(id);
  const rows = current.alerts.flatMap((alert) =>
    (["en", "ko"] as const).map((language) => {
      function render(key: string) {
        // Require the reviewed language itself; English fallback must not hide a missing entry.
        expect(Object.hasOwn(catalogs[language].messages, key)).toBe(true);
        const result = content.translate(i18n, key, { language, values: alert.values });
        if (result.kind !== "translated") {
          throw new Error(`Missing ${language} translation: ${id}/${key}`);
        }
        expect(result.text).not.toMatch(/\$t\(|\{\{/);
        return result.text;
      }
      return {
        language,
        messageKey: alert.messageKey,
        speechKey: alert.speechKey ?? null,
        display: alert.display === false ? null : render(alert.messageKey),
        speech: alert.speechKey === undefined ? null : render(alert.speechKey),
      };
    }),
  );
  // oxlint-disable-next-line no-console -- The review command shows actual rendered display and speech together.
  console.table(rows);
  expect(rows.map((row) => JSON.stringify(row)).join("\n")).toMatchSnapshot();
});
