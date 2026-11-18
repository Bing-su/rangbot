import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find(({ id }) => id === "dt-eureka-occult-crescent-south-horn");
if (registration === undefined) {
  throw new Error("Missing South Horn");
}
const south = registration;
const director = (id: string) => "Director 21:80034E6C:80000014:" + id + ":00:00:00";
const boss = (name: string) => ({ id: "40000001", name });
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Other" };

function inZone(language = "en") {
  const run = encounterDriver(south, "south-horn", language);
  run.next(combatInput.zone(1, 0, "4E4"));
  return run;
}

it.each([
  ["en", "Death Claw"],
  ["ko", "죽음손아귀"],
])("waits for the %s encounter and recovers without a combat edge", (language, name) => {
  const run = inZone(language);
  run.log(100, director("0330"));
  expect(run.tick(120000).structured?.frame.phaseId).toBe("crawling-death/waiting");
  expect(run.upcoming()).toEqual([]);
  run.log(120100, combatInput.cast("A174", boss(name)));
  expect(run.session.structured?.frame.phaseId).toBe("crawling-death/opening");
  expect(run.upcoming().find(({ id }) => id.includes("/dirty-nails-"))?.remainingMs).toBe(5100);

  run.log(195800, combatInput.action("A15E", boss(name)));
  expect(run.session.structured?.frame.phaseId).toBe("crawling-death/rotation");
  run.log(362000, combatInput.action("A15E", boss(name)));
  expect(run.upcoming().find(({ id }) => id.endsWith("/lethal-nails-31883"))?.remainingMs).toBe(
    8500,
  );

  run.log(363000, director("00"));
  expect(run.session.structured?.frame.running).toBe(false);
  expect(run.upcoming()).toEqual([]);
});

it.each([
  ["A146", "aero-tutorial", "ancient-aero-iii", "ancient-stone-iii", 45900],
  ["A148", "stone-tutorial", "ancient-stone-iii", "ancient-aero-iii", 45300],
])(
  "selects Eternal Watch's %s order and converges on Holy Blaze",
  (castId, step, first, second, join) => {
    const run = inZone();
    const lion = boss("Repaired Lion");
    run.log(100, director("329"));
    run.log(150, "260 104:0:0:1:0");
    run.log(200, "260 104:0:1:0:1");
    expect(run.session.structured?.frame.phaseId).toBe("eternal-watch/opening");
    run.log(30000, combatInput.cast(castId, lion));
    expect(run.session.structured?.frame.phaseId).toBe("eternal-watch/" + step);
    expect(
      run
        .upcoming()
        .filter(({ id }) => id.startsWith("eternal-watch/" + step + "/ancient-"))
        .map(({ id }) => id.split("/").at(-1)?.replace(/-\d+$/, "")),
    ).toEqual([first, second]);
    run.log(join + 100, combatInput.cast("A151", lion));
    expect(run.session.structured?.frame.phaseId).toBe("eternal-watch/stone-aero-tutorial-end");
    expect(run.upcoming().find(({ id }) => id.endsWith("/holy-blaze-53496"))?.remainingMs).toBe(
      4000,
    );
  },
);

it("recovers Eternal Watch at Holy Blaze after a missed branch", () => {
  const run = inZone();
  const lion = boss("Repaired Lion");
  run.log(100, director("329"));
  run.log(17300, combatInput.cast("A13F", lion));
  run.log(45800, combatInput.cast("A151", lion));
  expect(run.session.structured?.frame.phaseId).toBe("eternal-watch/stone-aero-tutorial-end");
  expect(run.upcoming().find(({ id }) => id.endsWith("/holy-blaze-53496"))?.remainingMs).toBe(4000);
});

it("uses the local phantom level for each dispel and preserves it across CE changes", async () => {
  const run = inZone("ko");
  const berserker = boss("초승달 광전사");
  const garula = boss("네오 가루라");
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 24,
  });
  run.log(100, director("348"));
  run.log(200, combatInput.gain("110D", other, other, "804"));
  run.log(250, combatInput.gain("110D", player, player, "803"));
  expect(run.log(300, combatInput.gain("3D", berserker, berserker)).alerts).toEqual([]);
  run.log(400, combatInput.gain("110D", player, player, "804"));
  expect(run.log(500, combatInput.gain("3D", berserker, berserker)).alerts).toMatchObject([
    { messageKey: "dispel", dueMs: 500 },
  ]);
  run.log(550, director("0000"));
  expect(run.session.structured?.frame.running).toBe(false);
  run.log(600, director("327"));
  const [alert] = run.log(700, combatInput.gain("489", garula, garula)).alerts;
  expect(alert).toMatchObject({ messageKey: "dispel", dueMs: 700 });
  expect(
    content.translate(await content.createI18n("ko", south.catalogs), "dispel", {
      values: { name: garula.name },
    }),
  ).toMatchObject({ text: "네오 가루라 버프 해제" });
});

it("reads the last wedge through the original 300ms Sisyphus deadline and clears it on exit", () => {
  const run = inZone();
  const sisyphus = boss("Sisyphus");
  run.log(100, director("32A"));
  run.log(200, combatInput.cast("A3FC", sisyphus));
  const wedge = combatInput.cast("A3FA", sisyphus);
  expect(run.log(350, wedge).alerts).toMatchObject([{ messageKey: "memory.intercards" }]);
  expect(run.tick(499).alerts).toEqual([]);
  expect(run.tick(500).alerts).toMatchObject([
    {
      messageKey: "memoryCombined",
      dueMs: 500,
      values: { place: "out", wedge: "intercards" },
    },
  ]);

  run.log(600, combatInput.cast("A3FD", sisyphus));
  run.log(700, "SystemLogMessage 29:00:7DE:00:00:00");
  expect(run.tick(900).alerts).toEqual([]);
  expect(run.session.structured?.frame.running).toBe(false);
  run.log(1000, director("32A"));
  expect(run.session.sharedState?.sisyphusWedge).toBe("unknown");
  expect(run.failures).toEqual([]);
});

const roomSeal = (room: string) => "SystemLogMessage 29:00:7DC:00:" + room + ":00";

it("enters Demon Tablet from its seal and corrects two-second enrage repetitions", () => {
  const run = inZone();
  const tablet = boss("Demon Tablet");
  run.log(100, roomSeal("1450"));
  expect(run.session.structured?.frame.phaseId).toBe("demon-tablet/opening");
  expect(run.upcoming().find(({ id }) => id.endsWith("/demonic-dark-ii-200091"))?.remainingMs).toBe(
    9100,
  );

  run.log(397700, combatInput.action("A30C", tablet));
  expect(run.session.structured?.frame.phaseId).toBe("demon-tablet/enrage");
  run.log(400200, combatInput.action("A30C", tablet));
  expect(
    run.upcoming().find(({ id }) => id.endsWith("/end-of-history-enrage-203984"))?.remainingMs,
  ).toBe(800);
});

it.each([
  ["en", "Phobos"],
  ["ko", "포보스"],
])("recovers the %s Dead Stars opener and takes the early clear", (language, name) => {
  const run = inZone(language);
  const phobos = boss(name);
  run.log(100, combatInput.cast("A5FC", phobos));
  expect(run.session.structured?.frame.phaseId).toBe("dead-stars/opening");
  expect(run.upcoming().find(({ id }) => id.endsWith("/decisive-battle-300165"))?.remainingMs).toBe(
    6000,
  );

  run.log(350000, combatInput.cast("A5F7", phobos));
  expect(run.session.structured?.frame.phaseId).toBe("dead-stars/cleared");
  expect(run.upcoming().find(({ id }) => id.endsWith("/return-clear-306060"))?.remainingMs).toBe(
    6000,
  );
});

it("recovers Marble Dragon's add phase without inferring the missing blizzard order", () => {
  const run = inZone();
  run.log(12000, combatInput.action("76D3", boss("Marble Dragon")));
  expect(run.session.structured?.frame.phaseId).toBe("marble-dragon/adds");
  expect(run.upcoming().find(({ id }) => id.endsWith("/imitation-rain-506223"))?.remainingMs).toBe(
    2000,
  );
});

it.each([
  ["76D3", 120300, "/imitation-rain-506223", 2000],
  ["77E7", 223700, "/imitation-rain-507258", 2100],
])(
  "recovers Marble Dragon from %s with the opening timeline still active",
  (ability, at, event, lead) => {
    const run = inZone();
    run.log(100, roomSeal("1452"));
    expect(run.session.structured?.frame.phaseId).toBe("marble-dragon/opening");
    run.log(at, combatInput.action(ability, boss("Marble Dragon")));
    expect(run.session.structured?.frame.phaseId).toBe("marble-dragon/adds");
    expect(run.upcoming().find(({ id }) => id.endsWith(event))?.remainingMs).toBe(lead);
  },
);

it("preserves Magitaur's seven-second Rune Axe notice", () => {
  const run = inZone();
  const magitaur = boss("Magitaur");
  run.log(100, roomSeal("1453"));
  run.log(59200, combatInput.cast("A247", magitaur));
  run.log(85100, combatInput.action("A265", magitaur));
  run.log(139100, combatInput.cast("A24B", magitaur));
  run.log(161800, combatInput.action("A247", magitaur));
  expect(run.session.structured?.frame.phaseId).toBe("magitaur/staff-end");
  expect(run.tick(197999).alerts).toEqual([]);
  expect(run.tick(198000).alerts).toMatchObject([{ dueMs: 198000, messageKey: "runeAxeSquare" }]);
});
