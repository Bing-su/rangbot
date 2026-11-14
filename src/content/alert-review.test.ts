import { combatInput } from "$project/tests/helpers/combat-input";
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
import { content } from "$src/engine/content";
import { contentCatalog } from "$src/engine/content-catalog";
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
const normalRaidCases = [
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
  ...normalRaidCases.map(([name, id, zone, inputs]) => ({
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
  const catalogs = {
    en: contentCatalog.read(registration(id).catalogs.en),
    ko: contentCatalog.read(registration(id).catalogs.ko),
  };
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
