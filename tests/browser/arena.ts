/* oxlint-disable no-magic-numbers -- The rotated fixture selects the bottom-right cell. */
import { mount } from "svelte";

import dynamic from "../../src/engine/fixtures/dynamic";
import scene from "../../src/engine/fixtures/scene";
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

mount(VisualInstruction, {
  props: {
    errorText: "Instruction image failed",
    instruction,
    northLabel: "N",
    text,
  },
  target,
});
