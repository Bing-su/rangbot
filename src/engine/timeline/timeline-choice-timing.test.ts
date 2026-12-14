import { expect, it, vi } from "vite-plus/test";

import { timelineDisplay } from "./timeline-display";
import { timelineDocument } from "./timeline-document";
import { timelineRuntime } from "./timeline-runtime";
import { projectStatus } from "./timeline-status";

vi.setConfig({ testTimeout: 5000 });

function source(extra = "", late = "when Late at=20;", body = "", end = "event tail 1 name=End;") {
  return `timeline 2 "Choice timing" {
    start Pull
    wipe Wipe
    phase fight {
      step select {
        enter Pull
        enter Recover resume-at=5
        sync 8 Anchor
        ${body}
        choice next at=10 {
          option early { when Early at=6; event hit 4 name=Early; }
          option late { ${late} section tail at=2 { event hit 3 name=Late; }; }
          ${extra}
        }
      }
      step end { enter End; ${end} }
    }
  }`;
}
const advance = (frame: ReturnType<typeof timelineRuntime.create>, atMs: number, kind?: string) =>
  timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields: {} }],
  });
const start = (text = source()) =>
  advance(timelineRuntime.create(timelineDocument.read(text)), 0, "Pull");
const project = (frame: ReturnType<typeof start>, horizonMs = 30000) =>
  timelineRuntime.project(frame, { horizonMs, maxRows: 100 });

it("groups different nominal times in one display choice and uses observed time after selection", () => {
  const frame = start();
  const before = JSON.stringify(frame);
  expect(project(frame).alternatives.map(({ atMs, rows }) => [atMs, rows[0]?.remainingMs])).toEqual(
    [
      [6000, 10000],
      [20000, 25000],
    ],
  );
  expect(timelineDisplay(frame).filter((row) => row.kind === "choice")).toMatchObject([
    {
      options: [
        { id: "fight/select/next/early", actions: [{ name: "Early", remainingMs: 10000 }] },
        { id: "fight/select/next/late", actions: [{ name: "Late", remainingMs: 25000 }] },
      ],
    },
  ]);
  expect(project(frame, 12000).alternatives).toHaveLength(1);
  expect(JSON.stringify(frame)).toBe(before);
  const chosen = advance(frame, 21000, "Late");
  expect(project(chosen).alternatives).toEqual([]);
  expect(project(chosen).rows[0]?.remainingMs).toBe(5000);
});

it("keeps the surviving late option before the nominal join after the early action expires", () => {
  const frame = advance(start(source('join "fight/end" after=13')), 11000);
  expect(timelineDisplay(frame)).toMatchObject([
    { kind: "choice", options: [{ actions: [{ name: "Late", remainingMs: 14000 }] }] },
    { kind: "merge" },
    { kind: "event", name: "End", remainingMs: 13000 },
  ]);
});

it.each(["", "event tail 4 name=End;"])(
  "keeps consecutive choices in execution order across a join with %s",
  (tail) => {
    const text = source(
      'join "fight/end" after=13',
      undefined,
      "",
      `
    ${tail}
    choice again at=0.5 {
      option a { when A; event aa 0 name=NextA; }
      option b { when B; event bb 0 name=NextB; }
    }
  `,
    );
    const rows = timelineDisplay(advance(start(text), 11000));
    expect(rows.slice(0, 3)).toMatchObject([
      { kind: "choice", options: [{ actions: [{ name: "Late", remainingMs: 14000 }] }] },
      { kind: "merge" },
      {
        kind: "choice",
        options: [
          { actions: [{ name: "NextA", remainingMs: 12500 }] },
          { actions: [{ name: "NextB", remainingMs: 12500 }] },
        ],
      },
    ]);
    expect(rows.filter((row) => row.kind === "merge")).toHaveLength(1);
  },
);

it("anchors the merge to the first loop event of a scheduled successor", () => {
  const text = source(
    'join "fight/end" after=13',
    undefined,
    "",
    "loop hits start=0 every=2 count=3 { event hit 0.5 name=Hit; }",
  );
  const rows = timelineDisplay(advance(start(text), 11000));
  expect(rows.map((row) => row.kind)).toEqual([
    "choice",
    "merge",
    "loop",
    "event",
    "event",
    "event",
  ]);
  expect(rows[2]).toMatchObject({ iteration: 1, totalIterations: 3, loopPreview: true });
  const selected = advance(start(text), 6000, "Early");
  expect(projectStatus(advance(selected, 19000))?.signals).toMatchObject([
    { kind: "merged" },
    { kind: "running", count: 1 },
  ]);
});

it("uses half-open option windows and moves predictions with parent sync and recovery", () => {
  const frame = start();
  expect(advance(frame, 17499, "Late").phaseId).toBe("fight/select");
  expect(advance(frame, 17500, "Late").phaseId).toBe("fight/select/next/late");
  expect(advance(frame, 22500, "Late").phaseId).toBe("fight/select");
  expect(project(advance(frame, 10000, "Anchor")).alternatives[1]?.atMs).toBe(22000);
  const recovered = advance(
    timelineRuntime.create(timelineDocument.read(source())),
    100000,
    "Recover",
  );
  expect(project(recovered).alternatives[1]?.atMs).toBe(115000);
  const missing = advance(frame, 23000);
  expect(project(missing).alternatives.every(({ state }) => state === "unresolved")).toBe(true);
  expect(missing.cues).toEqual([]);
  expect(project(advance(missing, 24000, "Wipe")).alternatives).toEqual([]);
});

it.each([
  ["shared { event common 4 name=Common; }", "Shared event precedes"],
  ['join "fight/end" after=6', "Nominal join precedes"],
])("rejects nominal work that precedes the late selection window: %s", (extra, error) => {
  expect(() => timelineDocument.read(source(extra))).toThrow(error);
});

it("accepts shared work and the nominal join at the rounded selection close", () => {
  const boundary = "0.099999999999";
  const document = timelineDocument.read(
    source(
      `shared { event common ${boundary} name=Common; }
       join "fight/end" after=${boundary}`,
      `when Late at=10 before=0.1 after=${boundary};`,
    ),
  );
  const select = document.phases.find(({ id }) => id === "fight/select");
  const end = document.phases.find(({ id }) => id === "fight/end");
  expect(select?.events).toEqual(
    expect.arrayContaining([expect.objectContaining({ atMs: 10100, selectionEndMs: 100 })]),
  );
  expect(end?.after).toContainEqual({
    atMs: 10100,
    from: "fight/select",
    joinedChoiceId: "fight/select/next",
  });
});

it.each([
  ["100000000.1", "0.1", 100_000_000_200],
  ["10.000000006", "0.100000006", 10100],
])("adds normalized choice time %s and shared/join offset %s", (nominal, offset, atMs) => {
  const text = source(
    `shared { event common ${offset} name=Common; }
     join "fight/end" after=${offset} recover-nominal=#true { when Join; }`,
    `when Late before=0.1 after=${offset};`,
  ).replace("choice next at=10", `choice next at=${nominal}`);
  const document = timelineDocument.read(text);
  const select = document.phases.find(({ id }) => id === "fight/select");
  const end = document.phases.find(({ id }) => id === "fight/end");
  expect(select?.events).toEqual(expect.arrayContaining([expect.objectContaining({ atMs })]));
  expect(end?.after).toContainEqual({
    atMs,
    from: "fight/select",
    joinedChoiceId: "fight/select/next",
  });
  expect(end?.enter).toEqual(
    expect.arrayContaining([expect.objectContaining({ atMs, from: "fight/select", kind: "Join" })]),
  );
});

it("rejects conflicting nominal times within one option and early shared lead cues", () => {
  expect(() => timelineDocument.read(source("", "when Late at=20; when Later at=30;"))).toThrow(
    "times must agree",
  );
  const document = timelineDocument.read(source("shared { event common 14 name=Common; }"));
  expect(() =>
    timelineRuntime.create(document, [
      {
        id: "lead",
        on: { kind: "timelineCue", eventId: ["fight/select/next/shared/common"] },
        beforeMs: 10000,
      },
    ]),
  ).toThrow("Shared cue precedes");
});

it("corrects the selected schedule with its own sync and supports explicit nominal join recovery", () => {
  const text = source("", "when Late at=20; sync 2 Correct;");
  const selected = advance(start(text), 21000, "Late");
  const corrected = advance(selected, 24000, "Correct");
  expect(project(corrected).rows[0]?.remainingMs).toBe(3000);
  const recovery = source('join "fight/end" after=15 recover-nominal=#true { when Join; }');
  expect(advance(start(recovery), 24000, "Join").phaseId).toBe("fight/end");
});

it.each(["Late", "Later"])(
  "delivers shared work once and joins from observed %s time",
  (signal) => {
    const text = source(
      'shared { event common 14 name=Common; }\njoin "fight/end" after=25 { when Join; }',
      "when Late at=20; when Later at=20;",
    );
    let frame = start(text);
    const shared = [];
    for (const [at, kind] of [
      [14000, undefined],
      [20000, signal],
      [24000, undefined],
      [34000, undefined],
      [45000, undefined],
    ] as const) {
      frame = advance(frame, at, kind);
      shared.push(...frame.cues.filter(({ eventId }) => eventId.endsWith("/shared/common")));
    }
    expect(shared).toHaveLength(1);
    expect(frame.phaseId).toBe("fight/end");
    expect(advance(start(text), 35000).phaseId).toBe("fight/end");
  },
);

it("repeats a selected option with fresh occurrences and cancels parent loop and reaction work", () => {
  const text = source(
    "",
    undefined,
    `after 30 from="fight/select/next/early"
    after 30 from="fight/select/next/late"
    reaction pending { on Arm; event delayed 30 name=Delayed; }
    loop pulse start=0 every=5 count=20 { event beat 1 name=Beat; }`,
  );
  let frame = advance(start(text), 1000, "Arm");
  const occurrences = [];
  for (const at of [20000, 70000, 120000]) {
    frame = advance(frame, at, "Late");
    expect(frame.phaseId).toBe("fight/select/next/late");
    occurrences.push(project(frame).rows[0]?.occurrenceId);
    expect(frame.loops).toEqual([]);
    expect(frame.scopes.some(({ sequenceId }) => sequenceId !== undefined)).toBe(false);
    const serial = frame.serial;
    frame = advance(frame, at + 100, "Late");
    expect(frame.serial).toBe(serial);
    frame = advance(frame, at + 10000);
    expect(
      frame.cues.some(({ eventId }) => eventId.endsWith("/delayed") || eventId.endsWith("/beat")),
    ).toBe(false);
    frame = advance(frame, at + 30000);
    expect(project(frame).alternatives).toHaveLength(2);
  }
  expect(new Set(occurrences).size).toBe(3);
});
