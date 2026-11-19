import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-alliance-cloud-of-darkness-chaotic");
if (entry === undefined) {
  throw new Error("Missing Cloud of Darkness (Chaotic) registration");
}
const registration = entry;
const boss = { id: "40000001", name: "Cloud of Darkness" };
const player = { id: "10000001", name: "Player" };
const wipe = "Director 21:80034E6C:4000000F:B5D:00:00:00";

function driver(logLanguage = "en", job = 24) {
  const run = encounterDriver(registration, "cloud-of-darkness-chaotic", logLanguage);
  run.next(combatInput.zone(1, 0, "4D9"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

function startFight(run: ReturnType<typeof driver>) {
  run.log(100, "260 104:0:0:1:0");
  return run.log(200, "260 104:0:1:0:1").structured?.frame;
}

it("projects all three paths while the first diamond is unresolved", () => {
  const frame = startFight(driver());
  if (frame === undefined) {
    throw new Error("Missing first diamond");
  }
  expect(frame.phaseId).toBe("diamond-one/opening");
  const { alternatives } = timelineRuntime.project(frame, { horizonMs: 90000, maxRows: 30 });
  expect(alternatives).toHaveLength(3);
  const impacts = alternatives.flatMap(({ rows }) => rows.map(({ eventId }) => eventId));
  expect(impacts).toContain("diamond-one/opening/pattern/death/vortex-3060");
  expect(impacts).toContain("diamond-one/opening/pattern/aero/aero-iv-4060");
});

it.each(["diamond-one", "diamond-two"])(
  "forecasts four common beams before the %s selector",
  (diamond) => {
    const run = driver();
    const first = diamond === "diamond-one";
    if (first) {
      startFight(run);
    } else {
      run.log(200, combatInput.action("9E07", boss));
    }
    const castAt = first ? 71400 : 48600;
    const beams = () => run.upcoming().filter(({ id }) => id.includes("razing-volley"));
    run.tick(castAt - 1000);
    expect(beams().map(({ remainingMs }) => remainingMs)).toEqual([2800, 4800, 6800, 8800]);
    run.log(castAt, combatInput.cast("9E58", boss));
    expect(
      beams()
        .slice(0, 4)
        .map(({ id }) => id.split("/").at(-2)),
    ).toEqual(["flare", "flare", "flare", "flare"]);
  },
);

it.each([
  [
    "en",
    "Cloud of Darkness",
    "9E58",
    "flare",
    71200,
    105500,
    "diamond-one/opening/pattern/flare",
    [],
  ],
  ["ko", "어둠의 구름", "9E43", "death", 76200, 100700, "diamond-one/death-aero", [6000]],
  ["en", "Cloud of Darkness", "9E4C", "aero", 76200, 100700, "diamond-one/death-aero", [6000]],
])(
  "selects the first diamond from %s logs for %s %s",
  (language, name, ability, branch, at, untilTiles, afterSixSeconds, impactTimes) => {
    const run = driver(language);
    const actor = { ...boss, name };
    startFight(run);
    const firstCast = at + 200;
    const selected = run.log(firstCast, combatInput.cast(ability, actor));
    const impacts = run
      .upcoming()
      .filter(({ id }) => id.endsWith("vortex-3060") || id.endsWith("aero-iv-4060"));
    expect(impacts.map(({ remainingMs }) => remainingMs)).toEqual(impactTimes);
    const beforeJump = run.tick(firstCast + 5999).structured?.frame.phaseId;
    const afterJump = run.tick(firstCast + 6000).structured?.frame.phaseId;
    expect([selected.structured?.frame.phaseId, beforeJump, afterJump]).toEqual([
      "diamond-one/opening/pattern/" + branch,
      "diamond-one/opening/pattern/" + branch,
      afterSixSeconds,
    ]);
    const tiles = run.tick(firstCast + untilTiles);
    expect(tiles.structured?.frame.phaseId).toBe("tiles/arena");
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/flood-of-darkness-6069"))?.remainingMs,
    ).toBe(6900);
  },
);

it.each([
  ["9E58", "flare", 48400, 104000, null, "diamond-two/opening/pattern/flare"],
  ["9E43", "death", 53400, 99000, "9E44", "diamond-two/death-aero"],
  ["9E4C", "aero", 53400, 99000, "9E4A", "diamond-two/death-aero"],
])(
  "recovers at the second diamond and exits the %s %s route",
  (ability, branch, offset, enrageOffset, hit, afterHit) => {
    const run = driver();
    const secondOpening = 100000;
    const flood = run.log(secondOpening, combatInput.action("9E07", boss));
    expect(flood.structured?.frame.phaseId).toBe("diamond-two/opening");
    const secondCast = secondOpening + offset;
    const selected = run.log(secondCast, combatInput.cast(ability, boss));
    expect(selected.structured?.frame.phaseId).toBe("diamond-two/opening/pattern/" + branch);
    const followup =
      hit === null
        ? run.tick(secondCast + 5500)
        : run.log(secondCast + 5500, combatInput.action(hit, boss));
    expect(followup.structured?.frame.phaseId).toBe(afterHit);
    const enrage = run.log(secondCast + enrageOffset, combatInput.cast("9E55", boss));
    expect(enrage.structured?.frame.phaseId).toBe("enrage/finish");
    expect(
      run.upcoming().find(({ id }) => id.endsWith("/deluge-of-darkness-enrage-16120"))?.remainingMs,
    ).toBe(12000);
  },
);

it("continues into the second diamond at the source time when the Flood hit is missed", () => {
  const run = driver();
  run.log(1000, combatInput.cast("9E3E", boss));
  expect(run.tick(336199).structured?.frame.phaseId).toBe("tiles/arena");
  expect(run.tick(336200).structured?.frame.phaseId).toBe("diamond-two/opening");
});

it.each([false, true])("recovers on Looming Chaos when the pull was observed %s", (started) => {
  const run = driver();
  if (started) {
    startFight(run);
  }
  const recovered = run.log(501000, combatInput.action("A2CB", boss));
  expect(recovered.structured?.frame.phaseId).toBe("tiles/arena");
  expect(
    run.upcoming().find(({ id }) => id.endsWith("/the-third-art-of-darkness-8644"))?.remainingMs,
  ).toBe(56200);
  run.log(504000, combatInput.action("A2CB", boss));
  expect(
    run.upcoming().find(({ id }) => id.endsWith("/the-third-art-of-darkness-8644"))?.remainingMs,
  ).toBe(53200);
  run.log(505000, wipe);
  expect(run.upcoming()).toEqual([]);
});

it("uses the direction stored for each hand effect at its original expiry lead", () => {
  const run = driver();
  run.log(100, combatInput.cast("9E39", boss));
  run.log(200, combatInput.gain("1055", boss, player, "00", 12));
  run.log(300, combatInput.cast("9E3A", boss));
  run.log(400, combatInput.gain("1055", boss, player, "00", 12));
  expect(run.tick(5199).alerts).toEqual([]);
  expect(run.tick(5200).alerts).toMatchObject([
    { messageKey: "embrace.back", durationMs: 7000, severity: "info", dueMs: 5200 },
  ]);
  expect(run.tick(5400).alerts).toMatchObject([
    { messageKey: "embrace.front", durationMs: 7000, severity: "info", dueMs: 5400 },
  ]);
});

it("uses local party membership for Doom and does not conflate alliance IDs", () => {
  const run = driver();
  const member = { id: "10000002", name: "Member" };
  const alliance = { id: "10000003", name: "Alliance" };
  run.next({
    kind: "overlayEvent",
    elapsedMs: 1,
    payload: JSON.stringify({
      type: "PartyChanged",
      party: [
        { actor: member, inParty: true, partyType: "Party" },
        { actor: alliance, inParty: false, partyType: "AllianceA" },
      ].map(({ actor, inParty, partyType }) => ({
        id: actor.id,
        name: actor.name,
        worldId: 0,
        job: 24,
        level: 100,
        flags: 1,
        inParty,
        contentId: 0,
        objectId: Number.parseInt(actor.id, 16),
        territoryType: 1241,
        partyType,
      })),
      partyInfo: {
        allianceFlags: 1,
        currentPartyFlags: 0,
        memberCount: 1,
        partyId: 0,
        partyId_2: 0,
        partyLeaderIndex: 0,
      },
    }),
  });
  expect(run.log(100, combatInput.gain("D24", boss, alliance)).alerts).toEqual([]);
  expect(run.log(200, combatInput.gain("D24", boss, member)).alerts).toMatchObject([
    { messageKey: "cleanseDoom", dueMs: 200 },
  ]);
  expect(run.log(300, combatInput.gain("D24", boss, player)).alerts).toEqual([]);
});

function tileDriver(run = driver("ko")) {
  const cloud = { ...boss, name: "어둠의 구름" };
  const west = { id: "40000002", name: "어둠에서 나타난 자" };
  const east = { id: "40000003", name: west.name };
  const cast = (actor: typeof west, x: number) =>
    combatInput.cast("9E20", actor).replace(":1.50:0:0:0:0", ":8.00:" + x + ":100:0:0");
  const mark = (actor: typeof west, id: string) =>
    "TargetIcon 1B:" + actor.id + ":" + actor.name + ":0000:A9B9:" + id + ":0000:0000:0000";

  run.log(100, combatInput.gain("1052", cloud, player));
  const request = run.request(run.log(200, combatInput.action("9E08", cloud)));
  expect(request).toMatchObject({ actorIds: [player.id] });
  const replyWest = () =>
    run.reply(220, request, {
      kind: "positions",
      positions: [{ actorId: player.id, sampledAtMs: 210, x: 90, y: 100 }],
    });
  return { run, cloud, west, east, cast, mark, replyWest };
}

it("reads ordered marks for the casting Shadow and retains both warning times", () => {
  const { run, west, east, cast, mark, replyWest } = tileDriver();
  replyWest();
  run.log(300, cast(west, 90));
  run.log(350, cast(east, 110));
  run.log(400, mark(east, "00F0"));
  run.log(500, mark(west, "00EF"));
  expect([run.tick(2299).alerts, run.tick(2300).alerts, run.tick(2350).alerts]).toMatchObject([
    [],
    [{ messageKey: "thirdArtStart", dueMs: 2300, values: { first: "right" } }],
    [],
  ]);
  run.log(3000, mark(west, "00F1"));
  run.log(5000, mark(west, "00F2"));
  expect(run.tick(7799).alerts).toEqual([]);
  const [order] = run.tick(7800).alerts;
  expect(order).toMatchObject({
    messageKey: "thirdArtOrder",
    dueMs: 7800,
    values: { first: "right", second: "stacks", third: "protean" },
  });
});

it("requires explicit party membership for a non-self Doom target", () => {
  const run = driver();
  const other = { id: "10000002", name: "Alliance" };
  run.log(10, "PartyList 0B:2:10000001:10000002");
  expect(run.log(100, combatInput.gain("D24", boss, other)).alerts).toEqual([]);
  expect(run.log(200, combatInput.gain("D24", boss, player)).alerts).toMatchObject([
    { messageKey: "cleanseDoom", dueMs: 200 },
  ]);
});

it.each([
  ["en", "Right => Stacks => Protean"],
  ["ko", "오른쪽 => 쉐어 => 8방향 산개"],
])("translates the sequence into %s", async (language, expected) => {
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(
    content.translate(i18n, "thirdArtOrder", {
      values: { first: "right", second: "stacks", third: "protean" },
    }).text,
  ).toBe(expected);
});

it("invalidates the old side when Looming Chaos moves players", () => {
  const { run, cloud, west, cast, replyWest } = tileDriver();
  replyWest();
  run.log(8100, combatInput.cast("A2CB", cloud));
  expect(run.log(8200, cast(west, 90)).positionRequests).toEqual([]);
  expect(run.tick(10200).alerts).toEqual([]);
});

it("waits for a new side observation when the player actor ID is reused", () => {
  const { run, cloud, west, cast, mark, replyWest } = tileDriver();
  replyWest();
  const addPlayer = `261 105:Add:${player.id}`;
  run.log(1250, addPlayer);
  const oldRequest = run.request(run.log(1300, combatInput.action("9E08", cloud)));
  run.log(1315, `261 105:Remove:${player.id}`);
  run.log(1317, addPlayer);
  run.reply(1320, oldRequest, {
    kind: "positions",
    positions: [{ actorId: player.id, sampledAtMs: 1310, x: 90, y: 100 }],
  });
  run.log(1400, cast(west, 90));
  run.log(1500, mark(west, "00EF"));
  expect(run.tick(3400).alerts).toEqual([]);

  const newRequest = run.request(run.log(3500, combatInput.action("9E08", cloud)));
  run.reply(3520, newRequest, {
    kind: "positions",
    positions: [{ actorId: player.id, sampledAtMs: 3510, x: 90, y: 100 }],
  });
  run.log(3600, cast(west, 90));
  expect(run.tick(5600).alerts).toMatchObject([
    { messageKey: "thirdArtStart", dueMs: 5600, values: { first: "right" } },
  ]);
  expect(run.failures).toEqual([]);
});

it("accepts a position reply when the same player gains their first job observation", () => {
  const run = encounterDriver(registration, "cloud-without-initial-job", "ko");
  run.next(combatInput.zone(1, 0, "4D9"));
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  const { west, cast, mark, replyWest } = tileDriver(run);
  run.next({ kind: "playerSnapshot", elapsedMs: 205, playerId: player.id, job: 24 });
  replyWest();
  run.log(300, cast(west, 90));
  run.log(400, mark(west, "00EF"));
  expect(run.tick(2299).alerts).toEqual([]);
  expect(run.tick(2300).alerts).toMatchObject([
    { messageKey: "thirdArtStart", dueMs: 2300, values: { first: "right" } },
  ]);
});

it.each(["before", "after"])(
  "drops old side guidance when the player is replaced %s the cast",
  (replacement) => {
    const { run, west, cast, mark, replyWest } = tileDriver();
    const replacePlayer = (atMs: number) => {
      run.log(atMs, `261 105:Remove:${player.id}`);
      run.log(atMs + 1, `261 105:Add:${player.id}`);
    };
    replyWest();
    if (replacement === "before") {
      replacePlayer(250);
    }
    run.log(300, cast(west, 90));
    run.log(400, mark(west, "00EF"));
    if (replacement === "after") {
      replacePlayer(450);
    }
    expect([run.tick(2300).alerts, run.tick(7800).alerts]).toEqual([[], []]);
  },
);

it.each([
  ["9E13", "rotateClockwise"],
  ["9E15", "rotateCounterclockwise"],
])("warns immediately for Active-pivot Particle Beam %s", (ability, messageKey) => {
  const run = driver();
  expect(run.log(100, combatInput.cast(ability, boss)).alerts).toMatchObject([
    { messageKey, dueMs: 100, severity: "info" },
  ]);
});
