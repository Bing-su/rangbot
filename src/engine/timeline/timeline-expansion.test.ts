import joinedSource from "$project/tests/fixtures/timeline-contract/branch-join.kdl?raw";
import input from "$project/tests/fixtures/timeline-contract/flow-sequence.json";
import source from "$project/tests/fixtures/timeline-contract/flow-sequence.kdl?raw";
import sharedSource from "$project/tests/fixtures/timeline-contract/shared-body.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineExpansion } from "./timeline-expansion";
import { replayTimelineRecording } from "./timeline-recording";

vi.setConfig({ testTimeout: 5000 });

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
    observations: [input.observations[0]],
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
    observations: [input.observations[0], { at_ms: 7500, type: "Join", fields: {} }],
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
