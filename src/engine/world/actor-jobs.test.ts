import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { describe, expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

type Action =
  | { kind: "log"; imported: boolean; line: string }
  | { kind: "overlayEvent"; imported: boolean; payload: string }
  | { kind: "reset" | "tick" | "sourceLost" | "partyRosterUnavailable" };

const id = "10000001",
  otherId = "10000002",
  sourceId = "actor-jobs",
  log = (line: string): Action => ({
    kind: "log",
    imported: false,
    line: `[12:00:00.000] ${line}`,
  }),
  message = (payload: InputFixture): Action => ({
    kind: "overlayEvent",
    imported: false,
    payload: JSON.stringify(payload),
  }),
  stats = (job: number) =>
    log(
      `PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF`,
    ),
  memory = (change: string, fields = "", actorId = id) =>
    log(`261 105:${change}:${actorId}${fields}`),
  roster = (members: readonly { id: string; job: number }[]) =>
    message({
      type: "PartyChanged",
      partyInfo: {
        allianceFlags: 0,
        currentPartyFlags: 0,
        memberCount: members.length,
        partyId: 0,
        partyId_2: 0,
        partyLeaderIndex: 0,
      },
      party: members.map((member) => ({
        ...member,
        objectId: Number.parseInt(member.id, 16),
        name: "Player",
        worldId: 1,
        level: 100,
        inParty: false,
        contentId: 0,
        flags: 1,
        territoryType: 134,
        partyType: "AllianceB",
      })),
    }),
  run = (...actions: readonly Action[]) => {
    const result = replay.runOrdered({ zoneId: "86" }, sourceId, [
      { kind: "zoneSnapshot", zoneId: "86", sourceId, elapsedMs: 0, sequence: 1 },
      ...actions.map((action, index) =>
        Object.assign({}, action, {
          sourceId,
          sequence: index + 2,
          elapsedMs: index + 1,
        }),
      ),
    ]);
    return {
      ...result,
      views: result.frames
        .slice(1)
        .map(({ state }) => world.queries(state.session.world, state.session.elapsedMs)),
    };
  };

describe("actor job observations", () => {
  it("reads roles without inventing missing, expired or unknown job evidence", () => {
    const { views } = run(
      roster([{ id, job: 19 }]),
      { kind: "tick" },
      memory("Change", ":Job:255"),
      memory("Remove"),
    );
    expect(views[0]?.actor(id).role()).toBe("tank");
    expect(views[1]?.actor(id).role(0)).toBeUndefined();
    expect(views[1]?.actor(id).role()).toBe("tank");
    expect(views[2]?.actor(id).role()).toBeUndefined();
    expect(views[3]?.actor(id).role()).toBeUndefined();
    expect(views[0]?.actor(otherId).role()).toBeUndefined();
    expect(views[0]?.actor(id).role()).toBe("tank");
  });
  it.each(["0", "E0000000"])(
    "retains known jobs when several roster members share sentinel %s",
    (sentinel) => {
      const { views } = run(
        roster([
          { id, job: 19 },
          { id: sentinel, job: 24 },
          { id: sentinel, job: 23 },
        ]),
      );
      expect(views[0]?.actor(id).isRole("tank")).toBe(true);
      expect(views[0]?.actor(sentinel).job()).toEqual({ kind: "unobserved" });
      expect(views[0]?.partyRoster()?.event.party).toHaveLength(3);
      expect(views[0]?.jobDiagnostics()).toEqual([]);
    },
  );

  it("updates a roster batch without mutating older views or independent observations", () => {
    const { views } = run(
      roster([
        { id, job: 19 },
        { id: otherId, job: 24 },
      ]),
      memory("Change", ":Job:23", otherId),
      roster([
        { id, job: 40 },
        { id: "10000003", job: 43 },
      ]),
    );
    expect(views[0]?.actor(id).isRole("tank")).toBe(true);
    expect(views[2]?.actor(id).isRole("healer")).toBe(true);
    expect(views[2]?.actor(id).generation).toBe(views[0]?.actor(id).generation);
    expect(views[2]?.actor(otherId).hasCapability("cleanse")).toBe(true);
    expect(views[2]?.actor("10000003").isCategory("melee")).toBe(true);
  });
  it("decodes 03 hex and 261 decimal without changing raw observations", () => {
    const added = log(`AddCombatant 03:${id}:Actor:24::::::::::0::::::0`),
      { views, frames } = run(added, memory("Change", ":Job:24"));
    expect(views.map((view) => view.actor(id).job())).toMatchObject([
      {
        kind: "available",
        observation: { job: 36, source: "addedCombatant" },
        definition: { abbreviation: "BLU" },
      },
      {
        kind: "available",
        observation: { job: 24, source: "combatantMemory" },
        definition: { abbreviation: "WHM" },
      },
    ]);
    expect(frames[1]?.state.session.logEvent).toMatchObject({ job: "24" });
  });

  it("does not refresh job evidence for an unrelated delta or tick", () => {
    const { views } = run(memory("Add", ":Job:23"), memory("Change", ":PosX:5"), { kind: "tick" });
    expect(views.map((view) => view.actor(id).job(0).kind)).toEqual([
      "available",
      "stale",
      "stale",
    ]);
    expect(views[2]?.actor(id).job()).toMatchObject({ ageMs: 2, observation: { sequence: 2 } });
    expect(views[2]?.actor(id).hasCapability("cleanse", 0)).toBe(false);
    expect(views[2]?.actor(id).hasCapability("cleanse")).toBe(true);
  });

  it("keeps generation through a job change, but replaces it on every Add", () => {
    const { views } = run(
      memory("Add", ":Job:19"),
      memory("Change", ":Job:24"),
      memory("Add"),
      memory("Change", ":Job:23"),
      memory("Add", ":Job:23"),
    );
    expect(views.map((view) => view.actor(id).generation)).toEqual([2, 2, 4, 4, 6]);
    expect(views[2]?.actor(id).job()).toEqual({ kind: "unobserved" });
    expect(views[0]?.actor(id).isRole("tank")).toBe(true);
  });

  it("ignores Job on Remove and starts a new generation on reobservation", () => {
    const { views, current } = run(
      memory("Add", ":Job:19"),
      memory("Remove", ":Job:24"),
      memory("Change", ":Job:23"),
    );
    expect(views.map((view) => view.actor(id).generation)).toEqual([2, undefined, 4]);
    expect(views[1]?.actor(id).job()).toEqual({ kind: "unobserved" });
    expect(Object.keys(current.session.world.actorJobs?.records ?? {})).toEqual([id]);
  });

  it.each([roster([]), { kind: "partyRosterUnavailable" } as const])(
    "retains lifecycle identity after roster job withdrawal %#",
    (withdrawal) => {
      const { views } = run(memory("Remove"), roster([{ id, job: 19 }]), withdrawal);
      expect(views.map((view) => view.actor(id).generation)).toEqual([undefined, 3, 3]);
      expect(views[2]?.actor(id).job()).toEqual({ kind: "unobserved" });
      expect(views[2]?.actor(id).matchesReference({ id, generation: null })).toBe(false);
    },
  );

  it.each([":Job:", ":Job:256", ":Job:-1", ":Job:1A", ":Job:19:Job:24"])(
    "withdraws ambiguous Job fields %s and reports the receipt",
    (fields) => {
      const { views } = run(memory("Add", ":Job:19"), memory("Change", fields));
      expect(views[1]?.actor(id).job()).toEqual({ kind: "unobserved" });
      expect(views[1]?.jobDiagnostics()).toMatchObject([
        { actorId: id, sequence: 3, reason: "Invalid or duplicate actor Job field" },
      ]);
    },
  );

  it("does not resurrect an older job after the latest roster source disappears", () => {
    const { views } = run(memory("Add", ":Job:19"), roster([{ id, job: 24 }]), {
      kind: "partyRosterUnavailable",
    });
    expect(views.map((view) => view.actor(id).isRole("tank"))).toEqual([true, false, false]);
    expect(views[2]?.actor(id).job()).toEqual({ kind: "unobserved" });
  });

  it("withdraws omitted roster members while retaining a newer independent observation", () => {
    const { views } = run(
      roster([
        { id, job: 24 },
        { id: otherId, job: 19 },
      ]),
      memory("Change", ":Job:23", otherId),
      roster([]),
      { kind: "partyRosterUnavailable" },
    );
    expect(views[2]?.actor(id).job()).toEqual({ kind: "unobserved" });
    expect(views[3]?.actor(otherId).job()).toMatchObject({
      observation: { job: 23, source: "combatantMemory" },
    });
  });

  it.each([
    {
      members: [
        { id, job: 19 },
        { id, job: 24 },
      ],
    },
    { members: [{ id: "100000001", job: 19 }] },
    { members: [{ id, job: 256 }] },
  ])("withdraws invalid rosters without erasing independent actor jobs %#", ({ members }) => {
    const { views } = run(
      roster([{ id, job: 19 }]),
      memory("Add", ":Job:23", otherId),
      roster(members),
    );
    expect(views[2]?.actor(id).job()).toEqual({ kind: "unobserved" });
    expect(views[2]?.actor(otherId).hasCapability("cleanse")).toBe(true);
    expect(views[2]?.jobDiagnostics()).toHaveLength(1);
    expect(views[2]?.partyRoster()).toBeUndefined();
  });

  it("retains observed zero and unknown IDs without inventing known definitions", () => {
    const { views } = run(memory("Add", ":Job:0"), memory("Change", ":Job:255"));
    expect(views.map((view) => view.actor(id).job())).toMatchObject([
      { kind: "available", observation: { job: 0 }, definition: undefined },
      { kind: "available", observation: { job: 255 }, definition: undefined },
    ]);
    expect(views.map((view) => view.actor(id).hasCapability("stun"))).toEqual([false, false]);
  });

  it("normalizes actor identity, keeps queries pure, and rejects authored names", () => {
    const { views, current } = run(memory("Add", ":Job:43", "000000AB")),
      view = views[0];
    expect(view?.actor("ab").isCategory("melee")).toBe(true);
    expect(view?.actor("000000ab").hasCapability("feint")).toBe(false);
    expect(view?.actor("10000099").job()).toEqual({ kind: "unobserved" });
    expect(view?.actor("E0000000").id).toBeUndefined();
    expect(() => view?.actor("Player Name")).toThrow(Error);
    expect(Object.keys(current.session.world.actorJobs?.records ?? {})).toEqual(["000000AB"]);
  });

  it("keeps unbound PlayerStats local and clears them on identity establishment", () => {
    const { views } = run(stats(23), log(`ChangePrimaryPlayer 02:${id}:Player`), stats(24));
    expect(views[0]?.player.hasCapability("cleanse")).toBe(true);
    expect(views[0]?.player.id).toBeUndefined();
    expect(views[0]?.actor(id).job()).toEqual({ kind: "unobserved" });
    expect(views[1]?.player.job()).toEqual({ kind: "unobserved" });
    expect(views[2]?.player.job()).toEqual(views[2]?.actor(id).job());
  });

  it("retains scene observations on first identity but clears jobs on replacement or loss", () => {
    const { views } = run(
      memory("Add", ":Job:19"),
      log(`ChangePrimaryPlayer 02:${id}:Player`),
      log(`ChangePrimaryPlayer 02:${id}:Renamed`),
      log(`ChangePrimaryPlayer 02:${otherId}:Other`),
      memory("Add", ":Job:23"),
      log("ChangePrimaryPlayer 02:E0000000:"),
    );
    expect(views[1]?.player.isRole("tank")).toBe(true);
    expect(views[2]?.player.isRole("tank")).toBe(true);
    expect(views[3]?.actor(id).job()).toEqual({ kind: "unobserved" });
    expect(views[5]?.actor(id).job()).toEqual({ kind: "unobserved" });
  });

  it("projects roster and memory job changes into the same session role used by responses", () => {
    const { frames } = run(
      log(`ChangePrimaryPlayer 02:${id}:Player`),
      stats(19),
      roster([{ id, job: 24 }]),
      memory("Change", ":Job:8"),
      memory("Remove"),
    );
    expect(frames.slice(2).map(({ state }) => [state.session.job, state.session.role])).toEqual([
      [19, "tank"],
      [24, "healer"],
      [8, undefined],
      [undefined, undefined],
    ]);
  });

  it("preserves fight-reset evidence but clears it on explicit reentry and source loss", () => {
    const { views } = run(
      memory("Add", ":Job:23"),
      { kind: "reset" },
      log("Territory 01:86:Summerford"),
      memory("Add", ":Job:24"),
      { kind: "sourceLost" },
    );
    expect(views.map((view) => view.actor(id).job().kind)).toEqual([
      "available",
      "available",
      "unobserved",
      "available",
      "unobserved",
    ]);
  });

  it("clears actor evidence on a live input sequence gap", () => {
    const result = run(memory("Add", ":Job:23")),
      lost = inputAdapter.step(result.current, {
        sourceId,
        kind: "tick",
        elapsedMs: 10,
        sequence: 4,
      });
    expect(lost.outcome).toBe("discontinuity");
    expect(world.queries(lost.state.session.world, 10).actor(id).job()).toEqual({
      kind: "unobserved",
    });
  });
});
