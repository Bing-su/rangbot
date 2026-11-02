/* oxlint-disable id-length -- The fixture uses normalized x/y coordinates. */
import { mount } from "svelte";

import dynamic from "../../src/content/encounters/00-misc/dynamic-instructions/encounter";
import scene from "../../src/content/encounters/00-misc/synthetic-example/scene";
import instructionSchema from "../../src/engine/instruction";
import VisualInstruction from "../../src/lib/visual-instruction.svelte";

// Match the styles used by the application when inspecting the component.
// oxlint-disable-next-line import/no-unassigned-import
import "../../src/lib/shadcn/styles.css";

const target = document.getElementById("app"),
  query = new URLSearchParams(globalThis.location.search),
  sceneMode = query.has("scene");
let row = 0,
  north: "right" | "top" = "top";
if (new URLSearchParams(globalThis.location.search).get("orientation") === "right") {
  row = 2;
  north = "right";
}
if (target === null) {
  throw new Error("Test root not found");
}
// The orientation must be selected before validating the fixture.
// oxlint-disable-next-line one-var
let instruction = instructionSchema.parse({ column: 2, kind: "arenaGrid3x3", north, row }),
  text = "Move to the northeast cell";
if (sceneMode) {
  instruction = instructionSchema.parse(scene);
  text = "Center circle; triangle left, image right";
}
if (query.has("broken")) {
  instruction = instructionSchema.parse({
    ...scene,
    elements: [
      ...scene.elements.slice(0, 4),
      { ...scene.elements[4], src: "data:image/png;base64,AA==" },
    ],
  });
  text = "Center circle; triangle left, image right";
}
if (query.has("semantic")) {
  const resolved = dynamic.triggers[0].resolve({ castSeconds: 3 });
  instruction = instructionSchema.parse(resolved?.instruction);
  text = "Move left; avoid the center";
}
if (query.has("labels")) {
  instruction = instructionSchema.parse({
    elements: [
      { kind: "marker", label: "A", position: { x: 0.25, y: 0.5 }, radius: 0.12, role: "safe" },
      { kind: "marker", label: "12", position: { x: 0.75, y: 0.5 }, radius: 0.12, role: "danger" },
    ],
    kind: "canvasScene",
    reference: { kind: "screen" },
  });
  text = "Go to A; avoid 12";
}
if (query.has("sector")) {
  instruction = instructionSchema.parse({
    elements: [
      {
        center: { x: 0.5, y: 0.5 },
        endDegrees: 45,
        kind: "sector",
        radius: 0.4,
        role: "danger",
        startDegrees: 315,
      },
      { kind: "marker", position: { x: 0.5, y: 0.8 }, radius: 0.1, role: "safe" },
    ],
    kind: "canvasScene",
    reference: { kind: "screen" },
  });
  text = "Avoid the upper sector; move down";
}

mount(VisualInstruction, {
  props: {
    errorText: "Instruction image failed",
    instruction,
    northLabel: "N",
    text,
  },
  target,
});
