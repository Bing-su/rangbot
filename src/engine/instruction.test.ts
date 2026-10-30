/* oxlint-disable id-length, no-magic-numbers -- Fixture coordinates intentionally test invalid bounds. */
import { describe, expect, it } from "vite-plus/test";

import scene from "./fixtures/scene";
import instruction from "./instruction";

describe("visual instructions", () => {
  it("accepts composable scenes with an explicit coordinate reference", () => {
    expect(instruction.parse(scene)).toStrictEqual(scene);
    expect(
      instruction.safeParse({ ...scene, reference: { kind: "arena", north: "right" } }).success,
    ).toBe(true);
  });

  it("rejects missing reference, out-of-bounds coordinates, and remote images", () => {
    expect(instruction.safeParse({ ...scene, reference: { kind: "arena" } }).success).toBe(false);
    expect(
      instruction.safeParse({ ...scene, elements: [{ ...scene.elements[1], x: 2 }] }).success,
    ).toBe(false);
    expect(
      instruction.safeParse({
        ...scene,
        elements: [{ ...scene.elements[4], src: "https://example.com/image.png" }],
      }).success,
    ).toBe(false);
  });

  it("rejects a path without a direction at its endpoint", () => {
    expect(
      instruction.safeParse({
        elements: [
          {
            kind: "path",
            points: [
              { x: 0.5, y: 0.5 },
              { x: 0.5, y: 0.5 },
            ],
            role: "safe",
            width: 0.03,
          },
        ],
        kind: "canvasScene",
        reference: { kind: "screen" },
      }).success,
    ).toBe(false);
  });
});
