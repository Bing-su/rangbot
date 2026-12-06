import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const source = `timeline 2 "Repeated mechanic" {
    start Ability id=START
    phase fight {
        step cycle {
            enter Ability id=START
            enter Ability id=NEXT from="fight/cycle" at=10 before=3 after=3
            after 10 from="fight/cycle"
            event opening 0 name=Opening
            event ending 9 name=Ending
        }
    }
}`;
const document = timelineDocument.read(source);
function advance(frame: ReturnType<typeof runtime.create>, atMs: number, id?: string) {
  return runtime.step(frame, {
    kind: "advance",
    atMs,
    signals: id === undefined ? [] : [{ kind: "Ability", fields: { id } }],
  });
}
function start() {
  return advance(runtime.create(document), 0, "START");
}
function origin(frame: ReturnType<typeof runtime.create>) {
  const owner = frame.scopes.find((scope) => scope.parentId !== undefined);
  return frame.clocks.find((clock) => clock.id === owner?.clockId)?.originMs;
}

it("closes the old execution on an early entry and ignores duplicate observations", () => {
  const early = advance(start(), 8000, "NEXT");
  expect(origin(early)).toBe(8000);
  expect(early.cues.map(({ eventId }) => eventId)).toEqual(["fight/cycle/opening"]);
  const duplicate = advance(early, 8100, "NEXT");
  expect(duplicate.serial).toBe(early.serial);
  expect(duplicate.cues).toEqual([]);
  const repeatedStart = advance(duplicate, 8200, "START");
  expect(repeatedStart.serial).toBe(early.serial);
  const beforeOldEnding = advance(repeatedStart, 9000);
  expect(beforeOldEnding.cues).toEqual([]);
});

it("corrects the scheduled execution once without repeating its opening cue", () => {
  const timed = advance(start(), 10000);
  const delayed = advance(timed, 11000, "NEXT");
  expect(origin(delayed)).toBe(11000);
  expect(delayed.serial).toBe(timed.serial);
  expect(delayed.cues).toEqual([]);
  const duplicate = advance(delayed, 11100, "NEXT");
  expect(origin(duplicate)).toBe(11000);
  expect(duplicate.serial).toBe(timed.serial);
});

it("projects and executes positive-time repeats with distinct occurrences", () => {
  const opening = start();
  const projection = runtime.project(opening, { horizonMs: 35000, maxRows: 100 });
  expect(projection.truncated).toBe(false);
  expect(
    projection.rows
      .filter(({ eventId }) => eventId.endsWith("/opening"))
      .map(({ remainingMs }) => remainingMs),
  ).toEqual([0, 10000, 20000, 30000]);
  expect(new Set(projection.rows.map(({ occurrenceId }) => occurrenceId)).size).toBe(
    projection.rows.length,
  );
  expect(opening.serial).toBe(1);
  expect(advance(opening, 35000).serial).toBe(4);
  const reset = runtime.step(opening, { kind: "reset", atMs: 1000 });
  expect(runtime.project(reset, { horizonMs: 35000, maxRows: 100 }).rows).toEqual([]);
});

it("rejects self entry windows that include the new origin or overlap late correction", () => {
  expect(() => timelineDocument.read(source.replace("before=3", "before=10"))).toThrow(
    "strictly after",
  );
  expect(() => timelineDocument.read(source.replace("after=3", "after=8"))).toThrow("overlaps");
  expect(() => timelineDocument.read(source.replace(" at=10 before=3 after=3", ""))).toThrow(
    "strictly after",
  );
});

function readWithCheckpoint(offset: number, entry: string) {
  return timelineDocument.read(
    source
      .replace("at=10 before=3 after=3", `at=10 before=1 after=1 resume-at=${offset}`)
      .replace("after 10 from=", `${entry}\n            after 10 from=`),
  );
}

function paddedReentry(selector: string, checkpointId = "A123") {
  return `timeline 2 "Recovery" {
      phase fight {
        step cycle {
          enter Ability id="${checkpointId}" resume-at=10
          enter Ability from="fight/cycle" at=10 before=1 after=1 ${selector}
          event checkpoint 10 name=Checkpoint
        }
      }
    }`;
}

it.each([
  'id="0000A123"',
  '{ regex id "0000A123"; }',
  '{ regex id "B123|0000A123"; }',
  '{ regex id "(?:B123|0000A12[3-5])"; }',
  '{ regex id "0{4}A[0-9]{3}"; }',
])("rejects a checkpoint overlapping a padded ability reentry %s", (selector) => {
  expect(() => timelineDocument.read(paddedReentry(selector))).toThrow(
    "checkpoint overlaps a matching reentry window",
  );
});

it.each([
  ["a123", "a123"],
  ["ABCD", "0000aBcD"],
])("rejects a reentry regex that overlaps a portable spelling of %s", (checkpointId, pattern) => {
  expect(() =>
    timelineDocument.read(paddedReentry(`{ regex id "${pattern}"; }`, checkpointId)),
  ).toThrow("checkpoint overlaps a matching reentry window");
});

it.each(["(?:B123|0000C123)", "B123|0000C123", "B[0-9]{3}", "^(?:B[0-9]{3}|C123)$"])(
  "accepts a checkpoint when the reentry pattern %s cannot match its padded ID",
  (pattern) => {
    expect(() => timelineDocument.read(paddedReentry(`{ regex id "${pattern}"; }`))).not.toThrow();
  },
);

it.each(['from="fight/opening"', ""])(
  "rejects a checkpoint reached with %s when it arms a matching self entry",
  (guard) => {
    const recovery = `timeline 2 "Recovery" {
      start Ability id=START
      phase fight {
        step opening { enter Ability id=START; }
        step cycle {
          enter Ability id=NEXT ${guard} resume-at=10
          enter Ability id=NEXT from="fight/cycle" at=10 before=1 after=1
          event checkpoint 10 name=Checkpoint
        }
      }
    }`;
    expect(() => timelineDocument.read(recovery)).toThrow(
      "checkpoint overlaps a matching reentry window",
    );
  },
);

it.each([
  [10, ""],
  [5, 'enter Ability id=NEXT from="fight/cycle" at=5 before=0 after=1'],
])("rejects a self entry at checkpoint %i inside a matching window (%s)", (offset, entry) => {
  expect(() => readWithCheckpoint(offset, entry)).toThrow(
    "checkpoint overlaps a matching reentry window",
  );
});

it.each(["", 'enter Ability id=OTHER from="fight/cycle" at=5 before=0 after=1'])(
  "accepts a self entry checkpoint outside matching windows (%s)",
  (entry) => {
    expect(() => readWithCheckpoint(5, entry)).not.toThrow();
  },
);

function readWithEarlyEntry(signal: string) {
  const split = signal.indexOf(" {");
  const head = split === -1 ? signal : signal.slice(0, split);
  const body = split === -1 ? "" : signal.slice(split);
  const entry = `enter ${head} from="fight/cycle" at=1 before=0.5 after=0.5${body}`;
  return timelineDocument.read(
    source.replace("after 10 from=", `${entry}\n            after 10 from=`),
  );
}

it.each([
  'Ability id="OTHER"',
  'StartsUsing id="NEXT"',
  'Ability { field id "OTHER" "ELSE"; }',
  'Ability { regex id "OTHER.*"; }',
])("allows overlapping repeat windows for disjoint signals: %s", (signal) => {
  expect(() => readWithEarlyEntry(signal)).not.toThrow();
});

it.each([
  'Ability id="NEXT"',
  'Ability { field id "OTHER" "NEXT"; }',
  'Ability { regex id "next" ignore-case=#true; }',
  "Ability",
])("rejects overlapping repeat windows for compatible signals: %s", (signal) => {
  expect(() => readWithEarlyEntry(signal)).toThrow("overlaps");
});

it("separates an early repeat from a different signal's late correction", () => {
  const distinctSignals = timelineDocument.read(
    source.replace(
      "after 10 from=",
      'enter Ability id=OTHER from="fight/cycle" at=1 before=0.5 after=0.5\n            after 10 from=',
    ),
  );
  const initial = advance(runtime.create(distinctSignals), 0, "START");
  const early = advance(initial, 1000, "OTHER");
  expect(origin(early)).toBe(1000);
  expect(early.serial).toBe(initial.serial + 1);
  expect(advance(early, 1100, "OTHER").serial).toBe(early.serial);
  const timed = advance(initial, 10000);
  const late = advance(timed, 11000, "NEXT");
  expect(origin(late)).toBe(11000);
  expect(late.serial).toBe(timed.serial);
  expect(late.cues).toEqual([]);
});

it("keeps regex intersections conservative while using disjoint literal fields", () => {
  const regexSource = source
    .replace("id=NEXT from=", "from=")
    .replace("at=10 before=3 after=3", 'at=10 before=3 after=3 { regex id "NEXT.*"; }');
  expect(() =>
    timelineDocument.read(
      regexSource.replace(
        "after 10 from=",
        'enter Ability from="fight/cycle" at=1 before=0.5 after=0.5 { regex id "NEXT[0-9]"; }\n            after 10 from=',
      ),
    ),
  ).toThrow("overlaps");
  const distinctSources = regexSource
    .replace('regex id "NEXT.*";', 'regex id "NEXT.*"; field source "Boss";')
    .replace(
      "after 10 from=",
      'enter Ability source="Clone" from="fight/cycle" at=1 before=0.5 after=0.5 { regex id "NEXT[0-9]"; }\n            after 10 from=',
    );
  expect(() => timelineDocument.read(distinctSources)).not.toThrow();
});
