import recorded from "$project/tests/fixtures/fflogs/r12s-p2-observations.json";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { replayTimelineRecording } from "$src/engine/timeline/timeline-recording";
import { expect, it, vi } from "vite-plus/test";

import authoredTimeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 10000 });
const document = timelineDocument.read(authoredTimeline);

it.each([0, 10949, 10951, 15941, 15942, 30000, 60000])(
  "waits for a unique anchor when joining the repeated P2 opening sequence at %i",
  (joinMs) => {
    const observations = recorded.recording.observations
      .filter((row) => row.at_ms >= joinMs)
      .map((row) => ({
        at_ms: row.at_ms - joinMs,
        type: row.type,
        fields: row.fields,
      }));
    const result = replayTimelineRecording(document, {
      version: 1,
      end_ms: recorded.recording.end_ms - joinMs,
      observations: [
        { at_ms: 0, type: "InCombat", fields: { inGameCombat: "1", isGameEntering: "0" } },
        ...observations,
      ],
    });
    expect(result.frame.awaitingSync).toBe(true);
    expect(result.frame.running).toBe(false);
    expect(result.events).toEqual([]);
  },
);
