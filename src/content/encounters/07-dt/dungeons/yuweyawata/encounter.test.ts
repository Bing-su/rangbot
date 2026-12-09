import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-yuweyawata");
if (entry === undefined) {
  throw new Error("Missing Yuweyawata registration");
}
const registration = entry;

const spawn = (actor: string, npcNameId: string, npcBaseId: string) =>
  `AddCombatant 03:${actor}:번개 돌:00:64:0000:00::${npcNameId}:${npcBaseId}:1:1:0:0:0:0:0:0:0:0`;

it.each([
  [
    "en",
    "Lunipyati",
    "9E9E",
    38700,
    "leaping-earth-first",
    "leaping-earth-arcs-31015",
    1500,
    61900,
  ],
  ["ko", "루니퍄티", "9E9F", 33700, "boulder-dance-first", "boulder-dance-33060", 6000, 66900],
])(
  "starts the %s route selected by %s using %s and joins at Crater Carve",
  (language, name, skill, at, route, firstRow, remainingMs, joinAfter) => {
    const run = encounterDriver(registration, "yuweyawata", language);
    run.next(combatInput.zone(1, 0, "4DA"));
    const opening = run.log(1000, "SystemLogMessage 29:80000001:7DC:0:140A:F");
    const frame = opening.structured?.frame;
    if (frame === undefined) {
      throw new Error("Missing Lunipyati timeline");
    }
    expect(
      timelineRuntime.project(frame, { horizonMs: 50000, maxRows: 25 }).alternatives,
    ).toHaveLength(2);
    const boss = { id: "40000001", name };
    const selected = run.log(at, combatInput.cast(skill, boss));
    expect(selected.structured?.frame.phaseId).toBe("lunipyati/opening/order/" + route);
    expect(run.upcoming().find(({ id }) => id.endsWith("/" + firstRow))?.remainingMs).toBe(
      remainingMs,
    );
    const carve = combatInput.cast("9E9C", boss);
    const tooEarly = run.log(at + joinAfter - 10001, carve);
    expect(tooEarly.structured?.frame.phaseId).toBe(selected.structured?.frame.phaseId);
    expect(run.upcoming().find(({ id }) => id.endsWith("/crater-carve-35070"))?.remainingMs).toBe(
      17001,
    );
    const joined = run.log(at + joinAfter, carve);
    expect(joined.structured?.frame.phaseId).toBe("lunipyati/crater-carve");
    expect(run.upcoming().find(({ id }) => id.endsWith("/crater-carve-35070"))?.remainingMs).toBe(
      7000,
    );
  },
);

it.each([
  ["9E9E", 37700, 61900],
  ["9E9F", 32700, 66900],
])(
  "joins after %s on schedule and corrects when Crater Carve arrives late",
  (skill, at, duration) => {
    const run = encounterDriver(registration, "yuweyawata");
    run.next(combatInput.zone(1, 0, "4DA"));
    run.log(1000, "SystemLogMessage 29:80000001:7DC:0:140A:F");
    const boss = { id: "40000001", name: "Lunipyati" };
    run.log(1000 + at, combatInput.cast(skill, boss));
    const joinAt = 1000 + at + duration;
    expect(run.tick(joinAt).structured?.frame.phaseId).toBe("lunipyati/crater-carve");
    expect(run.upcoming().find(({ id }) => id.endsWith("/crater-carve-35070"))?.remainingMs).toBe(
      7000,
    );
    run.log(joinAt + 1000, combatInput.cast("9E9C", boss));
    expect(run.upcoming().find(({ id }) => id.endsWith("/crater-carve-35070"))?.remainingMs).toBe(
      7000,
    );
  },
);

it.each([false, true])(
  "recovers on Crater Carve without an observed route, seal seen %s",
  (sealed) => {
    const run = encounterDriver(registration, "yuweyawata");
    run.next(combatInput.zone(1, 0, "4DA"));
    if (sealed) {
      run.log(16000, "SystemLogMessage 29:80000001:7DD:0:140A:0");
    }
    const boss = { id: "40000001", name: "Lunipyati" };
    const joined = run.log(101000, combatInput.cast("9E9C", boss));
    expect(joined.structured?.frame.phaseId).toBe("lunipyati/crater-carve");
    run.log(124000, combatInput.action("9EA2", boss));
    expect(run.upcoming().find(({ id }) => id.endsWith("/rock-blast-35267"))?.remainingMs).toBe(
      1600,
    );
    run.log(130000, "SystemLogMessage 29:80000001:7DE:0:0:0");
    expect(run.upcoming()).toEqual([]);
  },
);

it.each([
  ["en", "Lindblum Zaghnal", "Away from falling pillar"],
  ["ko", "린드블룸 자그날", "기둥 추락지점에서 멀리 떨어지기"],
])("warns five seconds before the pillar lands with %s logs", async (language, boss, expected) => {
  const run = encounterDriver(registration, "yuweyawata", language);
  run.next(combatInput.zone(1, 0, "4DA"));
  const cast = `StartsCasting 14:40000001:${boss}:9EB0:Caber Toss:E0000000::8.00:0:0:0:0`;
  run.log(1000, cast);
  expect(run.tick(3999).alerts).toEqual([]);
  expect(run.tick(4000).alerts).toMatchObject([
    { messageKey: "awayFromPillar", dueMs: 4000, durationMs: 5000, severity: "info" },
  ]);
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(content.translate(i18n, "awayFromPillar")).toMatchObject({ text: expected });
});

it("calls for Raw Electrope from npcNameId across localized names", () => {
  const run = encounterDriver(registration, "yuweyawata", "ko");
  run.next(combatInput.zone(1, 0, "4DA"));
  expect(run.log(1000, spawn("40000001", "1", "13622")).alerts).toEqual([]);
  expect(run.log(2000, spawn("40000002", "13622", "1")).alerts).toMatchObject([
    { messageKey: "killAdds" },
  ]);
  expect(run.log(2999, spawn("40000003", "13622", "1")).alerts).toEqual([]);
});

it("shares the Lost Hope suppression window across both action effect line types", () => {
  const run = encounterDriver(registration, "yuweyawata");
  run.next(combatInput.zone(1, 0, "4DA"));
  const hit = combatInput.action("9EC5", { id: "40000001", name: "Overseer Kanilokka" });
  expect(run.log(1000, hit.replace(/^21\|/, "22|")).alerts).toMatchObject([
    { messageKey: "global.getOut", dueMs: 1000, durationMs: 17000 },
  ]);
  expect(run.log(1100, hit).alerts).toEqual([]);
});
