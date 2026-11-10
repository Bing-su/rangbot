import { expect, it, vi } from "vite-plus/test";

import { timelineDocument as document } from "./timeline-document";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const boundedBranchSource = (offset: number) => `timeline 2 "Bounds" {
    start "Ability" id="START"
	phase fight {    step main { enter "Ability" id="START"
      loop cycle start=0 every=5 {
        branch choice open=0 close=2 {
          option left { when "Ability" id="LEFT"; event hit ${offset} name="Hit";					}
          option right { when "Ability" id="RIGHT";					}
				}
			}
		}
	}
}`;
it("validates continuous exclusive selection bounds rather than rounding to the previous tenth", () => {
  expect(() => document.read(boundedBranchSource(3))).not.toThrow();
  expect(() => document.read(boundedBranchSource(3.1))).toThrow("iteration boundary");
  const checked = document.read(boundedBranchSource(3)),
    initial = runtime.step(runtime.create(checked), {
      kind: "advance",
      atMs: 0,
      signals: [{ kind: "Ability", fields: { id: "START" } }],
    }),
    selected = runtime.step(initial, {
      kind: "advance",
      atMs: 1999.75,
      signals: [{ kind: "Ability", fields: { id: "LEFT" } }],
    }),
    due = runtime.step(selected, { kind: "advance", atMs: 4999.75, signals: [] });
  expect(
    due.cues.find(({ eventId }) => eventId === "fight/main/loop/cycle/choice/left/hit")?.dueMs,
  ).toBe(4999.75);
  expect(() =>
    document.read(
      'timeline 2 "Empty" { event "hit" 1 name="Hit" { sync 1 "Ability" before=0 after=0;\t} }',
    ),
  ).toThrow("Window must have positive width");
});

const read = (body: string) =>
    document.read(`timeline 2 "Updated schema" {
start "Ability" id="START"
${body}
}`),
  step = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      atMs,
      kind: "advance",
      signals: ids.map((id) => ({ fields: { id }, kind: "Ability" })),
    });

it("closes a counted loop after its last corrected iteration", () => {
  const source = read(
      `phase first {
    step main {
        enter "Ability" id="START"
        loop rotation start=0 every=3 count=2 {
            until "Ability" id="EXIT" at=0
            event hit 1 name="Hit" {
                sync 1 "Ability" id="HIT"
            }
        }
    }
}
`,
    ),
    started = step(runtime.create(source), 0, "START"),
    corrected = step(started, 1100, "HIT"),
    completed = step(corrected, 6100, "EXIT");
  expect(corrected.cues.map(({ dueMs }) => dueMs)).toEqual([1000]);
  expect(completed.cues.map(({ dueMs }) => dueMs)).toEqual([4100]);
  expect(completed.loops[0]?.status).toBe("exited");
  expect(step(completed, 9000).cues).toEqual([]);
});

it("scopes boss completion and resumes a waiting phase at the observed checkpoint", () => {
  const source = read(
      '\nboss-complete "Ability" id="DONE" from="second/main" {\t}\n\tphase first {  step main { enter "Ability" id="START";\t\t}\n\t}\n\tphase second {  step main { enter "Ability" id="NEXT" from="first/main" {\t\t\t};\t\t}\n\t}\n\tphase third {  step main {\n    enter "Ability" id="RESUME" resume-at=1.3\n    event past 1 name="Past"\n    event checkpoint 1.3 name="Checkpoint"\n    event future 2 name="Future"\n\t\t}\n\t}\n',
    ),
    first = step(runtime.create(source), 0, "START"),
    unmatched = step(first, 100, "DONE", "RESUME"),
    second = step(unmatched, 200, "NEXT"),
    waiting = step(second, 300, "DONE"),
    resumed = step(waiting, 405, "RESUME");
  expect(unmatched.phaseId).toBe("first/main");
  expect(waiting.phaseId).toBeUndefined();
  expect(resumed.cues.map(({ eventId }) => eventId)).toEqual(["third/main/checkpoint"]);
  expect(resumed.diagnostics.map(({ kind }) => kind)).toEqual(["skipped"]);
  expect(step(resumed, 1105).cues.map(({ eventId }) => eventId)).toEqual(["third/main/future"]);
});

it("uses windowed fallback and resumes after the option checkpoint without moving the phase", () => {
  const source = read(
      `phase first {
    step main {
        enter "Ability" id="START"
        event phase-event 2 name="Phase"
        branch choice open=0 close=3 {
            option normal {
                when "Ability" id="NORMAL"
            }
            option recovery fallback=#true {
                when "Ability" id="RECOVER" at=1.1 before=0.1 after=0.1 resume-at=0.8
                event omitted 0.8 name="Omitted"
                event recovered 2 name="Recovered"
            }
        }
    }
}
`,
    ),
    initial = step(runtime.create(source), 0, "START"),
    recovered = step(initial, 1051, "RECOVER"),
    normal = step(step(initial, 500, "NORMAL"), 1051, "RECOVER");
  expect(recovered.cues).toEqual([]);
  expect(recovered.history[0]?.optionId).toBe("recovery");
  expect(step(recovered, 2300).cues.map(({ eventId, dueMs }) => [eventId, dueMs])).toEqual([
    ["first/main/phase-event", 2000],
    ["first/main/choice/recovery/recovered", 2251],
  ]);
  expect(normal.history[0]?.optionId).toBe("normal");
  expect(normal.diagnostics).toEqual([]);
});

it("rejects the same literal discriminator across equally gated options", () => {
  expect(() =>
    read(
      `phase first {
    step main {
        enter "Ability" id="START"
        branch choice open=0 close=3 {
            option normal {
                when "Ability" id="SAME"
            }
            option late {
                when "Ability" id="SAME" at=4 before=0 after=0.1
            }
        }
    }
}
`,
    ),
  ).toThrow("Conflicting options in first/main/choice: normal/late");
});
