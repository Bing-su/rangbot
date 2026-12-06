import { advance } from "$project/tests/helpers/timeline-replay";
import savage from "$src/content/encounters/06-ew/dungeons/another-mount-rokkon-savage/timeline.kdl?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import normal from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

it.each([
  { name: "normal", source: normal, opener: "841A" },
  { name: "savage", source: savage, opener: "8441" },
])("anchors each $name boss at its own seal, then resets on 7DE", ({ source, opener }) => {
  const document = timelineDocument.read(source);
  const live = timelineRuntime.create(document);
  const seal = (frame: typeof live, at: number, param1: string) =>
    advance(frame, at, "SystemLogMessage", { id: "7DC", param1 });
  let frame = seal(live, 1000, "10F8");
  const next = () => timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 10 }).rows[0];
  expect(next()).toMatchObject({ eventId: "shishio/opening/enkyo-10120", remainingMs: 12000 });
  frame = advance(frame, 7000, "StartsUsing", { id: opener, source: "Shishio" });
  expect(next()).toMatchObject({ eventId: "shishio/opening/enkyo-10120", remainingMs: 5000 });
  frame = seal(frame, 50000, "10F9");
  expect(next()).toMatchObject({
    eventId: "gorai/opening/unenlightenment-20143",
    remainingMs: 14300,
  });
  frame = seal(frame, 100000, "10FA");
  expect(next()).toMatchObject({ eventId: "moko/opening/kenki-release-30164", remainingMs: 16400 });
  frame = advance(frame, 110000, "SystemLogMessage", { id: "7DE" });
  expect(next()).toBeUndefined();
});

it.each([
  { name: "normal", source: normal, enkyo: "841A", kenki: "85E0" },
  { name: "savage", source: savage, enkyo: "8441", kenki: "860C" },
])("recovers each $name opening cast without its seal", ({ source, enkyo, kenki }) => {
  const stopped = timelineRuntime.create(timelineDocument.read(source));
  const shishio = advance(stopped, 8000, "StartsUsing", { id: enkyo, source: "Shishio" });
  const gorai = advance(shishio, 409300, "StartsUsing", {
    id: "8534",
    source: "Gorai the Uncaged",
  });
  const moko = advance(gorai, 811400, "StartsUsing", { id: kenki, source: "Moko the Restless" });
  const next = (frame: typeof stopped) =>
    timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 10 }).rows[0];
  expect(next(shishio)).toMatchObject({
    eventId: "shishio/opening/enkyo-10120",
    remainingMs: 5000,
  });
  expect(next(gorai)).toMatchObject({
    eventId: "gorai/opening/unenlightenment-20143",
    remainingMs: 5000,
  });
  expect(next(moko)).toMatchObject({
    eventId: "moko/opening/kenki-release-30164",
    remainingMs: 5000,
  });
});
