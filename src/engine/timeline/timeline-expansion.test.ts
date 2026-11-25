import joinedSource from "$project/tests/fixtures/timeline-contract/branch-join.kdl?raw";
import input from "$project/tests/fixtures/timeline-contract/flow-sequence.json";
import source from "$project/tests/fixtures/timeline-contract/flow-sequence.kdl?raw";
import sharedSource from "$project/tests/fixtures/timeline-contract/shared-body.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineExpansion } from "./timeline-expansion";
import { replayTimelineRecording } from "./timeline-recording";

vi.setConfig({ testTimeout: 5000 });

it("rejects duplicate from-phase properties before expanding the guard", () => {
  expect(() =>
    timelineDocument.read(`timeline 2 "Duplicate group guard" {
      start Start
      phase first { step main { enter Start; } }
      phase second { step main { enter Move from="first/main"; } }
      phase target { step main {
        enter Recover from-phase=first from-phase=second resume-at=1
        event checkpoint 1 name=Checkpoint
      } }
    }`),
  ).toThrow("Duplicate property");
});

it("scopes shared events to the selected option while preserving literal external IDs", () => {
  const document = timelineDocument.read(sharedSource);
  expect(replayTimelineRecording(document, input).events).toEqual([
    { eventId: "fight/opening/choice/shared/common", atMs: 5700 },
    { eventId: "fight/opening/choice/left/left-hit", atMs: 6200 },
    { eventId: "fight/continuation/joined", atMs: 9500 },
    { eventId: "recovery/main/recovered", atMs: 11000 },
  ]);
  expect(
    document.phases.find((phase) => phase.id === "fight/opening/choice/right")?.events[0]?.id,
  ).toBe("fight/opening/choice/shared/common");
  expect(() =>
    timelineDocument.read(sharedSource.replace("shared {", "shared unexpected=1 {")),
  ).toThrow(/Unrecognized/);
  expect(() => timelineDocument.read(sharedSource.replace("event common", "on common"))).toThrow(
    "Unsupported shared child",
  );
});

it("keeps event identity and sync windows independent of section names and location", () => {
  const first = timelineDocument.read(
    `timeline 2 "Stable" {
    phase main {
        step main {
            enter "Pull"
            section "old" at=5 {
                event stable 2 name="Stable" {
                    sync "Anchor"
                }
            }
        }
    }
}
`,
  );
  const moved = timelineDocument.read(
    `timeline 2 "Stable" {
    phase main {
        step main {
            enter "Pull"
            section "new" at=0 {
                event stable 7 name="Stable" {
                    sync "Anchor"
                }
            }
        }
    }
}
`,
  );
  const select = (document: typeof first) =>
    document.phases.flatMap((phase) =>
      phase.events.map((event) => ({
        id: event.id,
        atMs: event.atMs,
        name: event.name,
        syncs: event.syncs,
      })),
    );
  expect(select(moved)).toEqual(select(first));
});

it.each([
  `phase main {
    step main {
        enter "Pull"
        loop hits clock="phase" start=1 every=2 count=3 {
            event hit 0 name="Hit"
        }
    }
}
`,
  `phase main {
    step main {
        enter "Pull"
        section "scheduled" at=2 {
            loop hits clock="phase" start=1 every=2 count=3 {
                event hit 0 name="Hit"
            }
        }
    }
}
`,
  `phase "fight" {
    step main {
        enter "Pull"
        loop hits clock="phase" start=1 every=2 count=3 {
            event hit 0 name="Hit"
        }
    }
}
`,
])("rejects the removed clock property throughout authoring expansion", (phase) => {
  expect(() => timelineDocument.read(`timeline 2 "Invalid" { ${phase}}`)).toThrow(/Unrecognized/);
});

it("compiles observed choices, timed joins, late correction and recovery without generic duplicates", () => {
  const document = timelineDocument.read(source);
  expect(document.phases).toHaveLength(5);
  expect(replayTimelineRecording(document, input).events).toEqual([
    { eventId: "fight/opening/choice/left/left-hit", atMs: 6200 },
    { eventId: "fight/continuation/joined", atMs: 9500 },
    { eventId: "recovery/main/recovered", atMs: 11000 },
  ]);
  const expanded = timelineDocument.read(timelineExpansion.expand(source));
  expect(replayTimelineRecording(expanded, input).events).toEqual(
    replayTimelineRecording(document, input).events,
  );
  const originalEvent = document.phases
    .flatMap((phase) => phase.events)
    .find((event) => event.id === "fight/opening/choice/left/left-hit");
  expect(originalEvent?.sourceOffset).toBe(source.indexOf("event left-hit"));
});

it("keeps a nominal schedule and timed join when the choice is missing", () => {
  const result = replayTimelineRecording(timelineDocument.read(source), {
    ...input,
    observations: input.observations.slice(0, 1),
  });
  expect(result.events).toEqual([{ eventId: "fight/continuation/joined", atMs: 9000 }]);
});

it("declares a branch join without broadening observed entry to the nominal path", () => {
  const joined = joinedSource;
  expect(replayTimelineRecording(timelineDocument.read(joined), input).events).toEqual([
    { eventId: "fight/opening/choice/left/left-hit", atMs: 6200 },
    { eventId: "fight/continuation/joined", atMs: 9500 },
    { eventId: "recovery/main/recovered", atMs: 11000 },
  ]);
  const nominal = replayTimelineRecording(timelineDocument.read(joined), {
    ...input,
    observations: [...input.observations.slice(0, 1), { at_ms: 7500, type: "Join", fields: {} }],
  });
  expect(nominal.events).toEqual([{ eventId: "fight/continuation/joined", atMs: 9000 }]);
});

it.each([
  source.replace("choice choice at=5", "choice choice at=5 ignored=1"),
  source.replace("when Left", 'when Left from="fight/opening"'),
  source.replace("choice choice at=5 {", "choice choice at=5 { preview {};"),
])("rejects invalid flow declarations", (invalid) => {
  expect(() => timelineDocument.read(invalid)).toThrow(/Unrecognized|cannot specify|Unsupported/);
});

it("starts from a resume entry without a duplicate root start declaration", () => {
  const recoverySource = `timeline 2 "Recovery" {
    phase fight {
      step main {
        enter Ability resume-at=10 source=Boss {
          field id A001 A002
        }
        event past 5 name="Past"
        event checkpoint 10 name="Checkpoint"
        event future 12 name="Future"
      }
    }
  }`;
  const explicit = `timeline 2 "Recovery" {
    start Ability source=Boss { field id A001 A002; }
    phase fight {
      step main {
        enter Ability resume-at=10 source=Boss { field id A001 A002; }
        event past 5 name="Past"
        event checkpoint 10 name="Checkpoint"
        event future 12 name="Future"
      }
    }
  }`;
  const recording = {
    version: 1,
    end_ms: 4000,
    observations: [
      { at_ms: 1000, type: "Ability", fields: { id: "A002", source: "Boss" } },
      { at_ms: 1001, type: "Ability", fields: { id: "A002", source: "Boss" } },
    ],
  };
  const compiled = timelineDocument.read(recoverySource);
  const result = replayTimelineRecording(compiled, recording);
  expect(compiled.lifecycle.start ?? []).toEqual([]);
  expect(compiled.phases[0]?.enter).toEqual(timelineDocument.read(explicit).phases[0]?.enter);
  expect(result.events).toEqual([
    { eventId: "fight/main/checkpoint", atMs: 1000 },
    { eventId: "fight/main/future", atMs: 3000 },
  ]);
  expect(result.events).toEqual(
    replayTimelineRecording(timelineDocument.read(explicit), recording).events,
  );
  expect(result.frame.generation).toBe(1);
  expect(result.events).toEqual(
    replayTimelineRecording(
      timelineDocument.read(timelineExpansion.expand(recoverySource)),
      recording,
    ).events,
  );
  expect(compiled.phases[0]?.events[0]?.sourceOffset).toBe(recoverySource.indexOf("event past"));
});

it("rejects the removed recover declaration", () => {
  expect(() =>
    timelineDocument.read(`timeline 2 "Invalid" {
    phase fight {
      step main {
        recover Ability at=1 id=A001
      }
    }
  }`),
  ).toThrow("Unsupported step child: recover");
});

it.each([undefined, 0])("starts only explicitly resumable entries: %s", (resumeAt) => {
  const document = timelineDocument.read(`timeline 2 "Entry" {
    phase fight {
      step main {
        enter Ability id=A001 ${resumeAt === undefined ? "" : `resume-at=${resumeAt}`}
        event hit 0 name="Hit"
      }
    }
  }`);
  const result = replayTimelineRecording(document, {
    version: 1,
    end_ms: 1000,
    observations: [{ at_ms: 1000, type: "Ability", fields: { id: "A001" } }],
  });
  expect(result.frame.running).toBe(resumeAt !== undefined);
  expect(result.events).toEqual(
    resumeAt === undefined ? [] : [{ eventId: "fight/main/hit", atMs: 1000 }],
  );
});
