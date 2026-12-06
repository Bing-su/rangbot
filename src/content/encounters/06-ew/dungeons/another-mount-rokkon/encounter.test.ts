import { combatInput } from "$project/tests/helpers/combat-input";
import { type Driver, encounterDriver } from "$project/tests/helpers/encounter-driver";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { encounter as savageEncounter } from "$src/content/encounters/06-ew/dungeons/another-mount-rokkon-savage/encounter";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

import { encounter } from "./encounter";

vi.setConfig({ testTimeout: 5000 });

const root = "./encounters/06-ew/dungeons/another-mount-rokkon";
const normal = encounter(loadEncounterAssets(root));
const savage = savageEncounter(loadEncounterAssets(root + "-savage"));
const shishio = { id: "40000001", name: "Shishio" };
const gorai = { id: "40000002", name: "Gorai the Uncaged" };
const moko = { id: "40000003", name: "Moko the Restless" };
const tank = { id: "10000001", name: "Tank", job: jobIds.PLD };
const healer = { id: "10000002", name: "Healer", job: jobIds.WHM };
const melee = { id: "10000003", name: "Melee", job: jobIds.MNK };
const ranged = { id: "10000004", name: "Ranged", job: jobIds.BRD };

function createRun(hard = false, options: Record<string, string> = {}) {
  const run = encounterDriver(hard ? savage : normal, "another-rokkon-test", "en", options);
  run.next(combatInput.zone(1, 0, hard ? "484" : "483"));
  run.log(0, `ChangePrimaryPlayer 02:${tank.id}:${tank.name}`);
  run.log(1, "260 104:0:0:1:0");
  return run;
}

function roster(run: Driver) {
  run.next({
    kind: "overlayEvent",
    elapsedMs: 2,
    payload: JSON.stringify({
      type: "PartyChanged",
      party: [tank, healer, melee, ranged].map(({ id, name, job }) => ({
        id,
        name,
        job,
        worldId: 0,
        level: 90,
        flags: 1,
        inParty: true,
        contentId: 0,
        objectId: Number.parseInt(id, 16),
        territoryType: 1155,
        partyType: "Party",
      })),
      partyInfo: {
        allianceFlags: 0,
        currentPartyFlags: 0,
        memberCount: 4,
        partyId: 0,
        partyId_2: 0,
        partyLeaderIndex: 0,
      },
    }),
  });
}

function wailEffects(
  run: Driver,
  at: number,
  other: typeof healer | typeof melee,
  stackDuration: number,
) {
  run.log(at, combatInput.gain("DEC", shishio, tank, "00", stackDuration));
  run.log(at + 10, combatInput.gain("DEC", shishio, other, "00", stackDuration));
  run.log(at + 20, combatInput.gain("DEB", shishio, ranged, "00", 13));
}

it.each([
  { hard: false, wail: "8417", vortex: "8415", spread: "8418", stack: "8419" },
  { hard: true, wail: "843E", vortex: "843C", spread: "843F", stack: "8440" },
])(
  "pairs Wailing and advances Vortex from its first impact in difficulty $hard",
  ({ hard, wail, vortex, spread, stack }) => {
    function replay(omit?: "earlier wail" | "first vortex impact") {
      const run = createRun(hard);
      roster(run);
      if (omit !== "earlier wail") {
        run.log(1000, combatInput.cast(wail, shishio, undefined, { castTimeSeconds: 3 }));
      }
      run.log(4000, combatInput.action(wail, shishio));
      wailEffects(run, 4050, healer, 6);
      expect(run.tick(4549).alerts).toEqual([]);
      expect(run.tick(4550).alerts).toMatchObject([
        { messageKey: "groupSequence", values: { first: "melee", second: "spread" } },
        { messageKey: "stackPlayers", values: { player1: "Healer", player2: "Tank" } },
      ]);
      run.log(10000, combatInput.cast(wail, shishio));
      wailEffects(run, 10500, melee, 22);
      expect(run.tick(11000).alerts).toEqual([]);
      expect(run.log(12000, combatInput.cast(vortex, shishio)).alerts[0]).toMatchObject({
        messageKey: "vortexSequence",
        values: { firstRange: "in", secondRange: "out", first: "spread", second: "role" },
        durationMs: 7000,
      });
      const impact = combatInput.action(spread, shishio, {
        actionSequence: "AB",
        targetIndex: 1,
        targetCount: 2,
      });
      const sibling = combatInput.action(spread, shishio, { actionSequence: "AB" });
      const followup = omit === "first vortex impact" ? [] : run.log(13000, impact).alerts;
      const duplicate = omit === "first vortex impact" ? [] : run.log(13001, sibling).alerts;
      expect(duplicate).toEqual([]);
      expect(run.log(17000, combatInput.action(stack, shishio)).alerts).toEqual([]);
      expect(run.failures).toEqual([]);
      return followup;
    }

    const expected = [{ messageKey: "vortexFollowup", values: { range: "out", group: "role" } }];
    expect(replay()).toMatchObject(expected);
    expect(replay("earlier wail")).toMatchObject(expected);
    expect(replay("first vortex impact")).toEqual([]);
  },
);

it("uses the configured role-priority alternative for Wailing", () => {
  const run = createRun(false, { "ew-dungeon-another-mount-rokkon.stackOrder": "rolesPartners" });
  roster(run);
  run.log(1000, combatInput.cast("8417", shishio));
  wailEffects(run, 1500, healer, 6);
  expect(run.tick(2000).alerts[0]).toMatchObject({
    messageKey: "groupSequence",
    values: { first: "partner", second: "spread" },
  });
});

it.each([
  { hard: false, tower: "851B" },
  { hard: true, tower: "8546" },
])(
  "previews the next numbered tower and counts mixed 21/22 effects once in difficulty $hard",
  ({ hard, tower }) => {
    const run = createRun(hard);
    run.log(1000, combatInput.gain("E11", gorai, healer));
    run.log(1250, combatInput.gain("E0E", gorai, tank));
    run.log(1500, combatInput.gain("E13", gorai, tank));
    run.log(1750, combatInput.gain("E10", gorai, tank));
    expect(
      run.log(2000, combatInput.cast("8518", gorai, undefined, { castTimeSeconds: 5 })).alerts,
    ).toMatchObject([
      { messageKey: "tetherThenTower", values: { color: "orange", num: 1, next: 2 } },
    ]);
    expect(
      run.log(
        19100,
        combatInput.action(tower, gorai, { actionSequence: "AA", targetIndex: 1, targetCount: 3 }),
      ).alerts,
    ).toMatchObject([{ messageKey: "coloredTower", values: { color: "orange", num: 2 } }]);
    expect(
      run.log(19101, combatInput.action(tower, gorai, { actionSequence: "00AA" })).alerts,
    ).toEqual([]);
    expect(
      run.log(25100, combatInput.action(tower, gorai, { actionSequence: "AB" })).alerts,
    ).toMatchObject([{ messageKey: "coloredTower", values: { color: "blue", num: 3 } }]);
    expect(
      run.log(
        25101,
        combatInput.action(tower, gorai, { actionSequence: "AA", targetIndex: 2, targetCount: 3 }),
      ).alerts,
    ).toEqual([]);
    expect(run.log(31100, combatInput.action(tower, gorai)).alerts).toMatchObject([
      { messageKey: "coloredTower", values: { color: "orange", num: 4 } },
    ]);
  },
);

it.each([
  { hard: false, first: "85B0", second: "85C1" },
  { hard: true, first: "85E4", second: "85F5" },
])(
  "previews and consumes the Triple Kasumi sequence in difficulty $hard",
  ({ hard, first, second }) => {
    const run = createRun(hard);
    expect(run.log(1000, combatInput.gain("B9A", moko, moko, "24C")).alerts).toMatchObject([
      { messageKey: "kasumiOpening", values: { direction: "back", color: "red" } },
    ]);
    expect(run.log(1250, combatInput.gain("B9A", moko, moko, "253")).alerts).toMatchObject([
      { messageKey: "kasumiPreview", values: { direction: "right", color: "blue" } },
    ]);
    expect(run.log(1500, combatInput.gain("B9A", moko, moko, "252")).alerts).toMatchObject([
      {
        messageKey: "kasumiSequence",
        values: { direction: "back", secondDirection: "right", thirdDirection: "front" },
      },
    ]);
    expect(run.log(2500, combatInput.action(first, moko)).alerts).toMatchObject([
      { messageKey: "kasumiFollowup", values: { direction: "right", color: "blue" } },
    ]);
    expect(run.log(4000, combatInput.action(second, moko)).alerts).toMatchObject([
      { messageKey: "kasumiFollowup", values: { direction: "front", color: "blue" } },
    ]);
  },
);

it.each([
  { hard: false, tower: "851B" },
  { hard: true, tower: "8546" },
])(
  "does not shift Gorai's scheduled towers when Burst 1 is missing in difficulty $hard",
  ({ hard, tower }) => {
    const run = createRun(hard);
    run.log(1000, combatInput.gain("E11", gorai, healer));
    run.log(1250, combatInput.gain("E0E", gorai, healer));
    run.log(1500, combatInput.gain("E13", gorai, tank));
    run.log(1750, combatInput.gain("E10", gorai, healer));
    run.log(2000, combatInput.cast("8518", gorai, undefined, { castTimeSeconds: 5 }));
    expect(run.log(25100, combatInput.action(tower, gorai)).alerts).toMatchObject([
      { messageKey: "coloredTower", values: { color: "blue", num: 3 } },
    ]);
  },
);

it.each([
  { hard: false, opening: "85B0", followup: "85C1" },
  { hard: true, opening: "85E4", followup: "85F5" },
])(
  "withholds the next Kasumi direction when a later status is missing in difficulty $hard",
  ({ hard, opening, followup }) => {
    function replay(omit: "second" | "third") {
      const run = createRun(hard);
      run.log(1000, combatInput.gain("B9A", moko, moko, "24C"));
      if (omit === "third") {
        run.log(1250, combatInput.gain("B9A", moko, moko, "24D"));
      } else {
        run.log(1500, combatInput.gain("B9A", moko, moko, "253"));
      }
      expect(run.log(2500, combatInput.action(opening, moko)).alerts).toEqual([]);
      expect(run.log(8500, combatInput.action(followup, moko)).alerts).toEqual([]);
    }

    replay("second");
    replay("third");
  },
);

it("identifies both remaining Kasumi slashes when the observed opening matches neither preview", () => {
  const run = createRun();
  run.log(1250, combatInput.gain("B9A", moko, moko, "24D"));
  run.log(1500, combatInput.gain("B9A", moko, moko, "253"));
  expect(run.log(2500, combatInput.action("85B0", moko)).alerts).toMatchObject([
    { messageKey: "kasumiFollowup", values: { direction: "left", color: "red" } },
  ]);
  expect(run.log(5500, combatInput.action("85B5", moko)).alerts).toMatchObject([
    { messageKey: "kasumiFollowup", values: { direction: "right", color: "blue" } },
  ]);
  expect(run.log(8500, combatInput.action("85C1", moko)).alerts).toEqual([]);
});

it.each([
  { hard: false, opening: "85B0", second: "85B5", third: "85C1" },
  { hard: true, opening: "85E4", second: "85E9", third: "85F5" },
])(
  "recovers the next Kasumi slash from a short impact in difficulty $hard",
  ({ hard, opening, second, third }) => {
    function replay(omitOpening: boolean, omitSecond: boolean) {
      const run = createRun(hard);
      run.log(1000, "SystemLogMessage 29:00:7DC:00:10FA:00");
      run.log(30500, combatInput.gain("B9A", moko, moko, "24C"));
      run.log(30600, combatInput.gain("B9A", moko, moko, "24D"));
      run.log(30700, combatInput.gain("B9A", moko, moko, "253"));
      run.log(31600, combatInput.cast(opening, moko, undefined, { castTimeSeconds: 5 }));
      const firstImpact = omitOpening
        ? []
        : run.log(36600, combatInput.action(opening, moko)).alerts;
      const actionSequence = "90000003";
      const secondImpact = omitSecond
        ? []
        : run.log(39600, combatInput.action(second, moko, { actionSequence })).alerts;
      const duplicate = combatInput.action(second, moko, {
        actionSequence,
        targetIndex: 1,
        targetCount: 2,
      });
      const duplicateImpact = omitSecond ? [] : run.log(39601, duplicate).alerts;
      const lastImpact = run.log(42600, combatInput.action(third, moko)).alerts;
      return { firstImpact, secondImpact, duplicateImpact, lastImpact };
    }
    const nextWarning = {
      secondImpact: [
        { messageKey: "kasumiFollowup", values: { direction: "right", color: "blue" } },
      ],
      duplicateImpact: [],
      lastImpact: [],
    };
    expect(replay(false, false)).toMatchObject({
      ...nextWarning,
      firstImpact: [{ messageKey: "kasumiFollowup", values: { direction: "left", color: "red" } }],
    });
    expect(replay(true, false)).toMatchObject({ ...nextWarning, firstImpact: [] });
    expect(replay(true, true)).toMatchObject({ ...nextWarning, firstImpact: [], secondImpact: [] });
    expect(replay(false, true)).toMatchObject({
      ...nextWarning,
      firstImpact: [{ messageKey: "kasumiFollowup", values: { direction: "left", color: "red" } }],
      secondImpact: [],
    });
  },
);

function shadowTether(shadow: { id: string; name: string }, target: { id: string; name: string }) {
  return `Tether 23:${shadow.id}:${shadow.name}:${target.id}:${target.name}:0000:0000:0011:0000:0000:0000`;
}

it("does not infer a bait assignment from one other Iai-giri tether", () => {
  const run = createRun();
  const left = { id: "40000011", name: "Moko's Shadow" };
  const right = { id: "40000012", name: "Moko's Shadow" };
  run.log(1000, combatInput.cast("85C8", left));
  run.log(1500, shadowTether(left, healer));
  expect(run.log(5000, combatInput.cast("85D8", moko)).alerts).toEqual([]);
  run.log(6000, shadowTether(right, tank));
  expect(run.log(7000, combatInput.cast("85D8", moko)).alerts).toMatchObject([
    { messageKey: "tetherNear" },
  ]);
});

it.each([false, true])("keeps Fleeting and Double Iai-giri separate in difficulty %s", (hard) => {
  const run = createRun(hard);
  const shadow = { id: "40000011", name: "Moko's Shadow" };
  run.log(104100, combatInput.cast("85C2", moko, undefined, { castTimeSeconds: 4 }));
  run.log(105500, combatInput.gain("B9A", moko, moko, "249"));
  run.log(105600, shadowTether(moko, tank));
  expect(run.tick(106100).alerts).toMatchObject([
    { messageKey: "tetherOnYou", values: { direction: "left" } },
  ]);

  run.log(150200, combatInput.cast("85C8", shadow, undefined, { castTimeSeconds: 4 }));
  run.log(151600, combatInput.gain("B9A", shadow, shadow, "249"));
  run.log(151700, shadowTether(shadow, tank));
  expect(run.tick(152200).alerts).toEqual([]);

  // The second Double cast is missed. The earlier cast no longer owns new tethers.
  const otherShadow = { id: "40000012", name: "Moko's Shadow" };
  run.log(171950, combatInput.gain("B9A", otherShadow, otherShadow, "24B"));
  run.log(172000, shadowTether(otherShadow, healer));
  expect(run.tick(172500).alerts).toEqual([]);
});
