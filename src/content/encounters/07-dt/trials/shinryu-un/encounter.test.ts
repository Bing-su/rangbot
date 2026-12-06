import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-trial-shinryu-un");
if (registration === undefined) {
  throw new Error("Missing Shinryu Unreal");
}
const entry = registration;
const boss = { id: "40000001", name: "Shinryu" };
const right = { id: "40000002", name: "Right Wing" };
const left = { id: "40000003", name: "Left Wing" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };
const wipe = "Director 21:80000000:4000000F:00:00:00:00";

function driver(job: number = jobIds.PLD, language = "en") {
  const run = encounterDriver(entry, "shinryu", language);
  run.next(combatInput.zone(1, 0, "55C"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function marker(id: string, target: typeof player) {
  return `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
}

it("starts on combat entry and transfers each clock on the observed cast", () => {
  const run = driver(jobIds.WHM, "ko");
  const shinryu = { ...boss, name: "신룡" };
  expect(run.log(10, "260 104:0:1:0:1").structured?.frame.running).toBe(false);
  run.log(50, "260 104:0:0:1:0");
  expect(run.log(100, "260 104:0:1:0:1").structured?.frame.phaseId).toBe("fight/elements");
  expect(run.log(120000, combatInput.cast("C443", shinryu)).structured?.frame.phaseId).toBe(
    "fight/adds",
  );
  expect(run.upcoming().find(({ id }) => id.endsWith("/dark-matter-5030"))?.remainingMs).toBe(3000);
  expect(run.log(190000, combatInput.cast("C440", shinryu)).structured?.frame.phaseId).toBe(
    "fight/tail",
  );
  const last = run.log(390000, combatInput.cast("C47B", shinryu));
  expect(last.alerts).toMatchObject([{ messageKey: "noMoreHeals", dueMs: 390000 }]);
  expect(last.structured?.frame.phaseId).toBe("fight/wings");
});

it("forecasts generic wing impacts from a late entry and keeps the observed order separate", () => {
  const run = driver();
  const frame = run.log(1000, combatInput.cast("C47B", boss)).structured?.frame;
  if (frame === undefined) {
    throw new Error("Missing wings timeline");
  }
  const forecast = timelineRuntime.project(frame, { horizonMs: 70000, maxRows: 10 });
  expect(frame.phaseId).toBe("fight/wings");
  expect(forecast.rows.map(({ eventId, remainingMs }) => [eventId, remainingMs])).toEqual([
    ["fight/wings/first-wing-10850", 39000],
    ["fight/wings/second-wing-10900", 44000],
    ["fight/wings/tidal-wave-11160", 70000],
  ]);
});

it.each([
  ["en", "Akh Morn on Other"],
  ["ko", '"Other" 아크몬'],
])("renders the Akh Morn target in %s", async (language, text) => {
  const alert = driver(jobIds.PLD, language).log(100, combatInput.cast("C44F", boss, other));
  expect(alert.alerts).toMatchObject([
    { messageKey: "akhMornOn", values: { player: "Other" }, severity: "alert", dueMs: 100 },
  ]);
  const i18n = await content.createI18n(language, entry.catalogs);
  expect(content.translate(i18n, "akhMornOn", { values: alert.alerts[0]?.values })).toMatchObject({
    text,
  });
});

it.each([
  ["C43A", "fight/elements", "tethers-364", 15100],
  ["C443", "fight/adds", "tap-button-or-else-5130", 10000],
  ["C440", "fight/tail", "tail-spit-8131", 7100],
])("recovers from the %s action when the cast was missed", (id, phase, next, delay) => {
  const run = driver();
  expect(run.log(1000, combatInput.action(id, boss)).structured?.frame.phaseId).toBe(phase);
  expect(run.upcoming().find((row) => row.id.endsWith("/" + next))?.remainingMs).toBe(delay);
});

it("keeps phase-specific wing advice and the exact Levinbolt follow-up delay", async () => {
  const run = driver(jobIds.PLD, "ko");
  expect(run.log(100, combatInput.cast("C444", right)).alerts).toMatchObject([
    { messageKey: "stackInWater", dueMs: 100, durationMs: 7000 },
  ]);
  run.log(1000, combatInput.action("C440", boss));
  run.log(1100, combatInput.action("C43A", boss));
  expect(run.log(1150, combatInput.cast("C481", right)).alerts).toMatchObject([
    { messageKey: "stopToGetFrozen", dueMs: 1150, durationMs: 7000 },
  ]);
  expect(run.log(1200, combatInput.cast("C482", right, right)).alerts).toMatchObject([
    { messageKey: "baitBoltKeepMoving", dueMs: 1200, durationMs: 7000 },
  ]);
  expect(run.tick(10699).alerts).toEqual([]);
  expect(run.tick(10700).alerts).toMatchObject([
    { messageKey: "moveAway", severity: "alarm", dueMs: 10700 },
  ]);
  const i18n = await content.createI18n("ko", entry.catalogs);
  expect(content.translate(i18n, "stopToGetFrozen")).toMatchObject({ text: "멈춰서 얼기" });
});

it("uses a tail-only wing ability when joining without phase observations", () => {
  const run = driver();
  expect(run.log(100, combatInput.cast("C481", right)).alerts).toMatchObject([
    { messageKey: "stopToGetFrozen", dueMs: 100 },
  ]);
  expect(run.log(200, combatInput.cast("C482", right, right)).alerts).toMatchObject([
    { messageKey: "baitBoltKeepMoving", dueMs: 200 },
  ]);
  expect(run.tick(9700).alerts).toMatchObject([{ messageKey: "moveAway", dueMs: 9700 }]);
});

it.each([
  { job: jobIds.PLD, target: player, key: "global.tankBusterOnYou", severity: "alert" },
  { job: jobIds.PLD, target: other, key: "global.tankSwap", severity: "alarm" },
  { job: jobIds.WHM, target: other, key: "global.tankBusterOnPlayer", severity: "alert" },
  { job: jobIds.DRG, target: boss, key: "global.tankBuster", severity: "alert" },
])(
  "keeps the Tera Slash response for $job targeting $target.name",
  ({ job, target, key, severity }) => {
    expect(driver(job).log(100, combatInput.cast("C478", boss, target)).alerts).toMatchObject([
      { messageKey: key, severity, dueMs: 100 },
    ]);
  },
);

it.each([
  {
    first: combatInput.cast("C47D", left),
    second: combatInput.cast("C47E", right),
    key: "killLeftFirst",
  },
  {
    first: combatInput.cast("C47E", right),
    second: combatInput.cast("C47D", left),
    key: "killRightFirst",
  },
])("announces $key only for the first wing after each wipe", ({ first, second, key }) => {
  const run = driver();
  run.log(1000, combatInput.cast("C47B", boss));
  expect(run.log(5000, first).alerts).toMatchObject([{ messageKey: key, dueMs: 5000 }]);
  expect(run.log(5100, first).alerts).toEqual([]);
  expect(run.log(10000, second).alerts).toEqual([]);
  run.log(11000, wipe);
  expect(run.upcoming()).toEqual([]);
  expect(run.log(13000, second).alerts).toHaveLength(1);
});

it("resolves delayed chains against the phase at delivery", () => {
  const run = driver();
  run.log(100, marker("0061", player));
  run.log(300, combatInput.cast("C440", boss));
  expect(run.tick(3899).alerts).toEqual([]);
  expect(run.tick(3900).alerts).toMatchObject([
    { messageKey: "breakTethersThenStack", dueMs: 3900, severity: "info" },
  ]);
});

it("waits for distinct Earthshaker targets and resets the pair after a wipe", () => {
  const run = driver();
  expect(run.log(100, marker("0028", player)).alerts).toEqual([]);
  expect(run.log(150, marker("0028", player)).alerts).toEqual([]);
  expect(run.log(200, marker("0028", other)).alerts).toMatchObject([
    { messageKey: "earthshakerOnYou", severity: "alarm", dueMs: 200 },
  ]);
  run.log(300, marker("0028", other));
  run.log(400, wipe);
  expect(run.log(500, marker("0028", player)).alerts).toEqual([]);
});

it.each([
  ["-29.98", "-15.05", "leanWest"],
  ["-30.01", "-24.98", "leanEast"],
  ["", "-15", undefined],
  ["-28", "-15", undefined],
])("uses the icicle's action position %s/%s", (x, y, key) => {
  const run = driver();
  const fields = combatInput.action("C44B", { id: "40000004", name: "Icicle" }).split("|");
  fields[40] = x;
  fields[41] = y;
  expect(run.log(100, fields.join("|")).alerts.map(({ messageKey }) => messageKey)).toEqual(
    key === undefined ? [] : [key],
  );
});
