import source from "$src/content/encounters/07-dt/raids/r12s/timeline.kdl?raw";
import { timelineDisplay } from "$src/engine/timeline/timeline-display";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { drawTimeline } from "$src/lib/overlay/draw-timeline";
import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";

const parameters = new URLSearchParams(location.search);
const width = Number(parameters.get("width") ?? 320);
let frame = timelineRuntime.step(timelineRuntime.create(timelineDocument.read(source)), {
  kind: "advance",
  atMs: 0,
  signals: [{ kind: "InCombat", fields: { inGameCombat: "1" } }],
});
frame = timelineRuntime.step(frame, { kind: "advance", atMs: 340000, signals: [] });
if (parameters.has("selected")) {
  frame = timelineRuntime.step(frame, {
    kind: "advance",
    atMs: 342600,
    signals: [{ kind: "Ability", fields: { id: "B4CB", source: "Lindwurm" } }],
  });
}
const timeline: OverlayFrame["timeline"] = timelineDisplay(frame).map((row) => {
  if (row.kind === "event") {
    return Object.assign({}, row, { label: row.name, remaining: "" });
  }
  return Object.assign({}, row, {
    label: row.optionIndex === undefined ? row.kind : `Possibility ${row.optionIndex} · scheduled`,
    remaining: "",
  });
});
const canvas = document.querySelector("canvas");
if (canvas === null) {
  throw new Error("Missing canvas");
}
await drawTimeline(canvas, {
  timeline,
  alerts: [],
  scale: 100,
  style: "dark",
  timelineDensity: "comfortable",
  northLabel: "North",
  overflowLabel: String,
  language: "en",
  surfaceSizes: { timeline: { width, height: 440 }, alerts: { width: 320, height: 440 } },
  surfaceOpacity: {
    timeline: { background: 100, content: 100 },
    alerts: { background: 100, content: 100 },
  },
});
canvas.dataset.ready = "true";
