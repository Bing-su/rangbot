import input from "$project/tests/fixtures/timeline-contract/scheduled-sequence.json";
import source from "$project/tests/fixtures/timeline-contract/scheduled-sequence.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { replayTimelineRecording } from "./timeline-recording";

vi.setConfig({ testTimeout: 5000 });

it("expands scheduled sequences without an observation-dependent clock", () => {
  const document = timelineDocument.read(source);
  expect(document.phases[0]?.sequences).toEqual([]);
  expect(document.phases[0]?.syncs[0]?.signal.atMs).toBe(5000);
  const result = replayTimelineRecording(document, input);
  expect(result.events).toEqual([
    { eventId: "main/main/scheduled-hit", atMs: 7500 },
    { eventId: "main/main/choice/left/left-hit", atMs: 9000 },
    { eventId: "main/main/loop/pulses/pulse", atMs: 10500 },
    { eventId: "main/main/loop/pulses/pulse", atMs: 12500 },
    { eventId: "main/main/parent-hit", atMs: 14500 },
  ]);
});

it.each([
  'section "x" at=1 { on "Pull"; event "hit" 0 name="Hit"; }',
  'section "x" at=1 {}',
  'section "x" at=1 { event "hit" 0 name="Hit"; }; section "x" at=2 { event "hit" 1 name="Other"; }',
])("rejects conflicting scheduled declarations: %s", (body) => {
  expect(() =>
    timelineDocument.read(`timeline 2 "Invalid" {
	phase main { step main { enter "Pull"; ${body};		};	}
}`),
  ).toThrow(/Unsupported section|requires a body|Duplicate event/);
});

it("defaults only event-owned syncs and keeps explicit overrides", () => {
  const document = timelineDocument.read(
    `timeline 2 "Defaults" {
    phase main {
        step main {
            enter "Pull"
            section "group" at=5 {
                event hit 2 name="Hit" {
                    sync "Ability" id="A"
                    sync 3 "Other"
                }
            }
        }
    }
}
`,
  );
  expect(document.phases[0]?.events[0]?.syncs.map((sync) => sync.atMs)).toEqual([7000, 8000]);
  expect(() =>
    timelineDocument.read(
      `timeline 2 "Invalid" {
    phase main {
        step main {
            enter "Pull"
            sync "Ability"
        }
    }
}
`,
    ),
  ).toThrow(/Too small/);
});
