import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDisplay } from "./timeline-display";
import { timelineDocument } from "./timeline-document";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const branch = `branch "order" open=1 close=3 {
  option "left" {
    when "Ability" id="LEFT"
    event "left-zero" 0 name="Left zero"
    event "left-hit" 1 name="Left hit" { sync 1 "Ability" id="HIT" before=1 after=1; }
    event "left-late" 5 name="Left late"
  }
  option "right" {
    when "Ability" id="RIGHT"
    event "right-hit" 1 name="Right hit"
  }
  merge {
    when "Ability" id="MERGE" at=5 before=1 after=1.1
    event "merged" 0 name="Merged"
  }
}`,
  read = (body = branch) =>
    timelineDocument.read(`timeline 2 "Branches" {
start "Ability" id="START"
wipe "Ability" id="WIPE"
boss-complete "Ability" id="DONE"
	phase one {step main {
  enter "Ability" id="START"
  event shared 6 name="Shared"
  ${body}
		}
	}
}`),
  advance = (frame: ReturnType<typeof runtime.create>, atMs: number, ...ids: string[]) =>
    runtime.step(frame, {
      atMs,
      kind: "advance",
      signals: ids.map((id) => ({ fields: { id }, kind: "Ability" })),
    }),
  started = () => advance(runtime.create(read()), 0, "START");

describe("structured timeline branch execution", () => {
  it("selects only inside the half-open window and runs zero-offset events at original precision", () => {
    const early = advance(started(), 900, "LEFT"),
      selected = advance(early, 1051, "LEFT"),
      hit = advance(selected, 2100);
    expect(early.history).toEqual([]);
    expect(selected.cues).toMatchObject([
      { eventId: "one/main/order/left/left-zero", atMs: 1051, dueMs: 1051 },
    ]);
    expect(hit.cues.map((cue) => cue.eventId)).toEqual(["one/main/order/left/left-hit"]);
    expect(hit.history[0]?.optionId).toBe("left");
    expect(advance(started(), 3000, "RIGHT").history[0]?.optionId).toBeUndefined();
  });

  it("merges unresolved choices without guessing an option", () => {
    const closed = advance(started(), 3000, "LEFT"),
      merged = advance(closed, 5000, "MERGE");
    expect(closed.diagnostics.map((item) => item.kind)).toEqual(["unresolved"]);
    expect(merged.cues.map((cue) => cue.eventId)).toEqual(["one/main/order/merge/merged"]);
    expect(merged.history[0]?.optionId).toBeUndefined();
    expect(merged.branches[0]?.status).toBe("merged");
  });

  it("cancels remaining option work at merge before equal-time delivery", () => {
    const selected = advance(started(), 1000, "LEFT"),
      merged = advance(selected, 6000, "MERGE");
    expect(merged.cues.map((cue) => cue.eventId)).toEqual([
      "one/main/order/left/left-hit",
      "one/main/shared",
      "one/main/order/merge/merged",
    ]);
    expect(merged.cancelledScopes).toHaveLength(1);
    expect(advance(merged, 8000).cues).toEqual([]);
  });

  it("keeps option sync on the shared phase clock", () => {
    const selected = advance(started(), 1000, "LEFT"),
      corrected = advance(selected, 1500, "HIT"),
      shared = advance(corrected, 5500);
    expect(corrected.cues.map((cue) => cue.eventId)).toEqual(["one/main/order/left/left-hit"]);
    expect(shared.cues.map((cue) => cue.eventId)).toEqual([
      "one/main/shared",
      "one/main/order/left/left-late",
    ]);
  });

  it("uses only the latest prerequisite and retains choices across boss completion", () => {
    const document = timelineDocument.read(`timeline 2 "History" {
start "Ability" id="START"
boss-complete "Ability" id="DONE"
	phase one {step main { enter "Ability" id="START"; ${branch} 		}
	}
	phase two {step main {
  enter "Ability" id="NEXT"
  branch follow open=0 close=2 {
    option yes { when "Ability" id="CHOOSE"; requires "one/main/order" "left"; event yes 0 name="Yes";				}
    option no { when "Ability" id="CHOOSE"; requires "one/main/order" "right"; event no 0 name="No";				}
			}
		}
	}
}`),
      selected = advance(advance(runtime.create(document), 0, "START"), 1000, "LEFT"),
      done = advance(selected, 2000, "DONE"),
      next = advance(done, 3000, "NEXT", "CHOOSE"),
      reentered = advance(next, 4000, "START"),
      reopened = advance(reentered, 5000),
      closed = advance(reopened, 7000),
      latest = advance(closed, 8000, "NEXT", "CHOOSE");
    expect(next.cues.map((cue) => cue.eventId)).toEqual(["two/main/follow/yes/yes"]);
    expect(next.history.map((item) => item.optionId)).toEqual(["left", "yes"]);
    expect({ cues: latest.cues, status: latest.branches[0]?.status }).toEqual({
      cues: [],
      status: "open",
    });
    expect(latest.diagnostics.map(({ kind }) => kind)).toEqual(["unresolved"]);
    expect(timelineDisplay(latest).filter((row) => row.kind === "choice")).toEqual([]);
    expect(
      latest.history
        .filter((item) => item.branchId === "one/main/order")
        .map((item) => item.optionId),
    ).toEqual(["left", undefined]);
  });

  it("does not reopen an unresolved branch after backward sync", () => {
    const document = read(`${branch}
event "anchor" 2 name="Anchor" { sync 2 "Ability" id="BACK" before=0 after=2; }`),
      closed = advance(advance(runtime.create(document), 0, "START"), 3000),
      backward = advance(closed, 3100, "BACK"),
      retry = advance(backward, 3200, "LEFT");
    expect(retry.branches[0]?.status).toBe("unresolved");
    expect(retry.cues).toEqual([]);
  });

  it("reports overlapping regex options and selection/merge collisions without choosing", () => {
    const document = read(`branch "collision" open=0 close=2 {
option "one" { when "Ability" { regex "id" "A.*"; }; }
option "two" { when "Ability" { regex "id" ".*B"; }; }
merge { when "Ability" id="AB"; }
}`),
      frame = advance(runtime.create(document), 0, "START", "AB");
    expect(frame.timelineError?.kind).toBe("ambiguous");
    expect(frame.branches).toEqual([]);
    expect(frame.diagnostics).toEqual([{ id: "branch", kind: "ambiguous" }]);
  });

  it("waits for every same-original-time signal before zero-offset delivery", () => {
    const frame = advance(started(), 1000, "LEFT", "WIPE");
    expect(frame.cues).toEqual([]);
    expect(frame.history).toEqual([]);
  });
});
