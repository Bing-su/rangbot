import { registry } from "$src/content/registry";
import { verifyContent } from "$src/engine/authoring/verify-content";
import { session } from "$src/engine/session/session";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const registration = registry.find((entry) => entry.id === "dt-raid-r11s");
if (registration === undefined) {
  throw new Error("Missing R11S");
}
const timeline = session.create(registration.encounter).encounter.timeline;
if (timeline === undefined) {
  throw new Error("Missing R11S timeline");
}
const document = timelineDocument.read(timeline);
const definitions = new Map(timelinePlan.definitions(document).map((event) => [event.id, event]));
type Frame = ReturnType<typeof timelineRuntime.create>;
const advance = (frame: Frame, atMs: number, kind?: string, fields: Record<string, string> = {}) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields }],
  });
const started = () =>
  advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
const danceStarted = (weaponId: string) => {
  const weapon = advance(started(), 15700, "StartsUsing", { id: weaponId, source: "The Tyrant" });
  const comets = advance(weapon, 83900);
  const selected = advance(comets, 84900, "StartsUsing", { id: "B415", source: "The Tyrant" });
  return advance(selected, 117200, "StartsUsing", { id: "B406", source: "The Tyrant" });
};

it.each(["B422", "B423"])(
  "preserves the post-comet Crown prediction and sync after %s",
  (weaponId) => {
    const frame = danceStarted(weaponId);
    const projected = timelineRuntime.project(frame, { horizonMs: 10000, maxRows: 100 });
    const crown = projected.rows.find(
      (row) => definitions.get(row.eventId)?.name === "Crown of Arcadia",
    );
    expect(crown?.remainingMs).toBe(5000);
    const corrected = advance(frame, 123200, "Ability", { id: "B406", source: "The Tyrant" });
    expect(
      corrected.cues.filter((cue) => definitions.get(cue.eventId)?.name === "Crown of Arcadia"),
    ).toHaveLength(1);
    expect(
      timelineRuntime
        .project(corrected, { horizonMs: 10000, maxRows: 100 })
        .rows.find((row) => definitions.get(row.eventId)?.name === "--middle--")?.remainingMs,
    ).toBe(8200);
  },
);

const cometRoutes = [
  { weapon: "axe", weaponId: "B422", comet: "comet", cometId: "B414" },
  { weapon: "axe", weaponId: "B422", comet: "crushing", cometId: "B415" },
  { weapon: "scythe", weaponId: "B423", comet: "comet", cometId: "B414" },
  { weapon: "scythe", weaponId: "B423", comet: "crushing", cometId: "B415" },
] as const;

it.each(cometRoutes)(
  "previews and schedules puddles in time order for $weapon / $comet",
  ({ weaponId, comet, cometId }) => {
    const weapon = advance(started(), 15700, "StartsUsing", {
      id: weaponId,
      source: "The Tyrant",
    });
    const comets = advance(weapon, 82300);
    const preview = timelineRuntime.project(comets, { horizonMs: 10000, maxRows: 100 });
    expect(
      preview.rows.find((row) => definitions.get(row.eventId)?.name === "Cometite 1")?.remainingMs,
    ).toBe(1600);
    const option = preview.alternatives.find((entry) => entry.optionId.endsWith(`/${comet}`));
    expect(
      option?.rows.slice(0, 2).map((row) => ({
        name: definitions.get(row.eventId)?.name,
        remainingMs: row.remainingMs,
      })),
    ).toEqual([
      { name: "Cometite 2", remainingMs: 3600 },
      { name: "Cometite 3", remainingMs: 5600 },
    ]);
    const selected = advance(comets, 84900, "StartsUsing", {
      id: cometId,
      source: "The Tyrant",
    });
    expect(
      timelineRuntime.project(selected, { horizonMs: 4000, maxRows: 100 }).rows.map((row) => ({
        name: definitions.get(row.eventId)?.name,
        remainingMs: row.remainingMs,
      })),
    ).toEqual([
      { name: "Cometite 2", remainingMs: 1000 },
      { name: "Cometite 3", remainingMs: 3000 },
    ]);
  },
);

it.each(cometRoutes)(
  "accepts the full source selector window for $weapon / $comet",
  ({ weapon, weaponId, comet, cometId }) => {
    const selected = advance(started(), 15700, "StartsUsing", {
      id: weaponId,
      source: "The Tyrant",
    });
    for (const atMs of [82400, 82500, 83900, 84900, 87399]) {
      const frame = advance(selected, atMs, "StartsUsing", { id: cometId, source: "The Tyrant" });
      expect(frame.phaseId).toBe(`fight/comets-after-${weapon}/comet-order/${comet}`);
      expect(frame.diagnostics).toEqual([]);
    }
    for (const atMs of [82399, 87400]) {
      const frame = advance(selected, atMs, "StartsUsing", { id: cometId, source: "The Tyrant" });
      expect(frame.phaseId).not.toContain("/comet-order/");
    }
  },
);

it.each(["B422", "B423"])(
  "corrects early and late Charybdistopia casts once after %s",
  (weaponId) => {
    const dance = danceStarted(weaponId);
    for (const atMs of [172900, 173900, 174900]) {
      const before = atMs > 173900 ? advance(dance, 173900) : dance;
      const entered = advance(before, atMs, "StartsUsing", { id: "B425", source: "The Tyrant" });
      expect(entered.phaseId).toBe("fight/charybdistopia-onward");
      expect(
        timelineRuntime
          .project(entered, { horizonMs: 10000, maxRows: 100 })
          .rows.find((row) => definitions.get(row.eventId)?.name === "Charybdistopia")?.remainingMs,
      ).toBe(5000);
      const duplicate = advance(entered, atMs + 400, "StartsUsing", {
        id: "B425",
        source: "The Tyrant",
      });
      expect(duplicate.clocks).toEqual(entered.clocks);
      expect(duplicate.diagnostics).toEqual([]);
    }
  },
);

it("validates both catalogs and all timeline alternatives", async () => {
  expect(verifyContent.inspectTimeline(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
  expect(await verifyContent.inspect(registration.encounter, registration.catalogs)).toEqual({
    en: [],
    ko: [],
  });
});

it.each([
  ["axe", "B422", "comet", "B414", "scythe", "B423"],
  ["axe", "B422", "crushing", "B415", "scythe", "B423"],
  ["scythe", "B423", "comet", "B414", "axe", "B422"],
  ["scythe", "B423", "crushing", "B415", "axe", "B422"],
])(
  "replays %s / %s / %s / %s / %s / %s to enrage without virtual time",
  (weapon, weaponId, comet, cometId, followup, followupId) => {
    let frame = advance(started(), 15700, "StartsUsing", { id: weaponId, source: "The Tyrant" });
    expect(frame.phaseId).toBe(`fight/opening/raw-steel/${weapon}`);
    frame = advance(frame, 83900);
    expect(frame.phaseId).toBe(`fight/comets-after-${weapon}`);
    frame = advance(frame, 84900, "StartsUsing", { id: cometId, source: "The Tyrant" });
    expect(frame.phaseId).toBe(`fight/comets-after-${weapon}/comet-order/${comet}`);
    frame = advance(frame, 117200, "StartsUsing", { id: "B406", source: "The Tyrant" });
    expect(frame.phaseId).toBe(`fight/dance-after-${weapon}`);
    frame = advance(frame, 154400, "StartsUsing", { id: followupId, source: "The Tyrant" });
    expect(
      timelineRuntime
        .project(frame, { horizonMs: 10000, maxRows: 100 })
        .rows.some(
          (row) =>
            definitions.get(row.eventId)?.name ===
            `Raw Steel Trophy ${followup === "axe" ? "Axe" : "Scythe"}`,
        ),
    ).toBe(true);
    frame = advance(frame, 173900);
    expect(frame.phaseId).toBe("fight/charybdistopia-onward");
    frame = advance(frame, 659800);
    expect(
      frame.cues.filter((cue) => definitions.get(cue.eventId)?.name === "Heartbreaker (Enrage)"),
    ).toHaveLength(2);
    expect(frame.diagnostics).toEqual([]);
  },
);

it("shows actual choices as alternatives without committing preview rows", () => {
  const frame = started();
  const projection = timelineRuntime.project(frame, { horizonMs: 90000, maxRows: 200 });
  expect(projection.alternatives.map((option) => option.optionId)).toEqual(
    expect.arrayContaining(["fight/opening/raw-steel/axe", "fight/opening/raw-steel/scythe"]),
  );
  expect(projection.rows.some((row) => row.eventId.includes("/raw-steel/axe/"))).toBe(false);
  const unresolved = advance(frame, 100000);
  expect(unresolved.cues.some((cue) => cue.eventId.includes("/raw-steel/"))).toBe(false);
  expect(unresolved.diagnostics).toEqual([]);
});

it("clears predictions on wipe and starts a fresh pull", () => {
  const selected = advance(started(), 15700, "StartsUsing", { id: "B422", source: "The Tyrant" });
  const wiped = advance(selected, 20000, "ActorControl", { command: "4000000F" });
  expect(timelineRuntime.project(wiped, { horizonMs: 100000, maxRows: 100 }).rows).toEqual([]);
  const next = advance(wiped, 21000, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  expect(next.phaseId).toBe("fight/opening");
});
