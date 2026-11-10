import { combatInput } from "$project/tests/helpers/combat-input";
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

const cases = [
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
  expect(rows).toMatchSnapshot();
});
