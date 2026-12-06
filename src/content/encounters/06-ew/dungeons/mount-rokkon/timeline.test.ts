import { advance } from "$project/tests/helpers/timeline-replay";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const doc = timelineDocument.read(authored);

function seal(param1: string) {
  return advance(timelineRuntime.create(doc), 0, "SystemLogMessage", { id: "7DC", param1 });
}

function nextRows(frame: ReturnType<typeof seal>) {
  return timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 20 }).rows;
}

it("selects Gorai's oni branch and enters the shared rotation with or without its effect", () => {
  const source = "Gorai the Uncaged";
  const oni = advance(seal("10E0"), 114300, "StartsUsing", { id: "84ED", source });
  expect(oni.phaseId).toBe("gorai/opening/route/oni");
  expect(nextRows(oni)[0]).toMatchObject({
    eventId: "gorai/opening/route/oni/pure-shock-52168",
    remainingMs: 2500,
  });
  expect(advance(oni, 167699).phaseId).toBe("gorai/opening/route/oni");
  const forecast = advance(oni, 167700);
  const observed = advance(oni, 165000, "Ability", { id: "84DF", source });
  for (const frame of [forecast, observed]) {
    expect(frame.phaseId).toBe("gorai/reincarnation");
    expect(nextRows(frame)[1]).toMatchObject({
      eventId: "gorai/reincarnation/malformed-prayer-55740",
      remainingMs: 6300,
    });
  }
});

it("waits for Silent Whistle to repeat the middle-shaft route", () => {
  const source = "Yozakura the Fleeting";
  const shafts = advance(seal("10DD"), 15700, "StartsUsing", { id: "8369", source });
  expect(shafts.phaseId).toBe("yozakura-middle/opening/route/shafts");
  expect(nextRows(shafts)[0]).toMatchObject({ remainingMs: 5000 });
  expect(nextRows(advance(shafts, 190901))).toEqual([]);
  const repeat = advance(shafts, 190900, "Ability", { id: "839B", source });
  expect(repeat.phaseId).toBe("yozakura-middle/repeat-shafts");
  expect(nextRows(repeat)[1]).toMatchObject({
    eventId: "yozakura-middle/repeat-shafts/donden-gaeshi-43732",
    remainingMs: 10100,
  });
  expect(nextRows(advance(repeat, 191000, "SystemLogMessage", { id: "7DE" }))).toEqual([]);
});

it("corrects the Feral Thrall forecast from the cast before choosing from the effect", () => {
  const source = "Feral Thrall";
  const tell = advance(seal("10E1"), 106000, "StartsUsing", { id: "83EE", source });
  expect(tell.phaseId).toBe("shishio/opening");
  const chosen = advance(tell, 112000, "Ability", { id: "83EE", source });
  expect(chosen.phaseId).toBe("shishio/opening/route/feral");
  expect(nextRows(chosen)[1]).toMatchObject({
    eventId: "shishio/opening/route/feral/vasoconstrictor-1-72120",
    remainingMs: 2000,
  });
});
