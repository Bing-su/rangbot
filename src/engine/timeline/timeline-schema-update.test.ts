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
      '\nboss-complete "Ability" id="DONE" from="second/main" {\t}\n\tphase first {  step main { enter "Ability" id="START"; event pending 10 name="Pending";\t\t}\n\t}\n\tphase second {  step main { enter "Ability" id="NEXT" from="first/main" {\t\t\t};\t\t}\n\t}\n\tphase third {  step main {\n    enter "Ability" id="RESUME" resume-at=1.3\n    event past 1 name="Past"\n    event checkpoint 1.3 name="Checkpoint"\n    event future 2 name="Future"\n\t\t}\n\t}\n',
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

it.each([
  { body: "", successor: "", resumable: true },
  { body: 'event past 0 name="Past"', successor: "", resumable: false },
  { body: "sync 5 Sync", successor: "", resumable: false },
  { body: 'reaction echo { on Echo; event hit 1 name="Hit"; }', successor: "", resumable: false },
  {
    body: 'loop repeat start=0 every=5 { event hit 1 name="Hit"; }',
    successor: "",
    resumable: false,
  },
  {
    body: "branch pick open=0 close=5 { option a { when A; }; option b { when B; }; }",
    successor: "",
    resumable: false,
  },
  {
    body: "choice pick at=5 { option a { when A; }; option b { when B; }; }",
    successor: "",
    resumable: false,
  },
  {
    body: "",
    successor: 'phase later { step main { after 5 from="first/main"; } }',
    resumable: false,
  },
])(
  "resumes only control-only waiting steps: $body $successor",
  ({ body, successor, resumable }) => {
    const source = read(`phase first { step main {
      enter Ability id=START
      ${body}
    } }
    phase recovered { step main { enter Ability id=RESUME resume-at=2; event hit 3 name="Hit"; } }
    ${successor}`);
    const first = step(runtime.create(source), 0, "START");
    const result = step(first, 1000, "RESUME");
    expect(result.phaseId).toBe(resumable ? "recovered/main" : "first/main");
  },
);

it("preserves normal cues and uses the fallback checkpoint when the choice log is absent", () => {
  const source = read(
      `phase first {
    step main {
        enter "Ability" id="START"
        event phase-event 2 name="Phase"
        branch choice open=0 close=3 {
            option normal {
                when "Ability" id="NORMAL"
                event ordinary 1.7 name="Ordinary"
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
    selected = step(initial, 500, "NORMAL"),
    normal = step(selected, 1051, "RECOVER");
  expect(recovered.cues).toEqual([]);
  expect(recovered.history[0]?.optionId).toBe("recovery");
  expect(step(recovered, 2300).cues.map(({ eventId, dueMs }) => [eventId, dueMs])).toEqual([
    ["first/main/phase-event", 2000],
    ["first/main/choice/recovery/recovered", 2251],
  ]);
  expect(normal.history[0]?.optionId).toBe("normal");
  expect(normal.clocks).toEqual(step(selected, 1051).clocks);
  expect(step(normal, 2300).cues.map(({ eventId, dueMs }) => [eventId, dueMs])).toEqual([
    ["first/main/phase-event", 2000],
    ["first/main/choice/normal/ordinary", 2200],
  ]);
  expect(normal.diagnostics).toEqual([]);
  expect(step(runtime.create(source), 1051, "RECOVER").running).toBe(false);
});

it.each(["zone-exit", "wipe", "finish", "boss-complete"])(
  "gives %s precedence over a cold recovery entry",
  (lifecycle) => {
    const source = read(`${lifecycle} Ability id=RESUME
      phase fight {
        step main {
          enter Ability id=RESUME resume-at=1
          event hit 1 name="Hit"
        }
      }`);
    const result = step(runtime.create(source), 1000, "RESUME");
    expect(result.running).toBe(false);
    expect(result.cues).toEqual([]);
  },
);

it("suspends ambiguous cold recovery until reset", () => {
  const source = read(`wipe Ability id=WIPE
    phase fight {
      step first {
        enter Ability id=RESUME resume-at=1
        event hit 1 name="First"
      }
      step second {
        enter Ability id=RESUME resume-at=2
        enter Ability id=UNIQUE resume-at=2
        event hit 2 name="Second"
      }
    }`);
  const ambiguous = step(runtime.create(source), 1000, "RESUME");
  expect(ambiguous.timelineError).toBeDefined();
  expect(ambiguous.cues).toEqual([]);
  const blocked = step(ambiguous, 2000, "UNIQUE");
  expect(blocked.timelineError).toBeDefined();
  expect(blocked.cues).toEqual([]);
  const reset = step(blocked, 3000, "WIPE");
  const recovered = step(reset, 4000, "UNIQUE");
  expect(recovered.timelineError).toBeUndefined();
  expect(recovered.phaseId).toBe("fight/second");
  expect(recovered.cues.map(({ eventId }) => eventId)).toEqual(["fight/second/hit"]);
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
