/* oxlint-disable id-length -- Fixture coordinates intentionally test invalid bounds. */
import { describe, expect, it } from "vite-plus/test";

import scene from "../content/encounters/00-misc/synthetic-example/scene";
import instruction from "./instruction";

const makeScene = (element: unknown) => ({
  elements: [element],
  kind: "canvasScene",
  reference: { kind: "screen" },
});

describe("visual instructions", () => {
  it("validates clockwise sectors, including sweeps across zero degrees", () => {
    const sector = {
      center: { x: 0.5, y: 0.5 },
      endDegrees: 45,
      kind: "sector",
      radius: 0.4,
      role: "danger",
      startDegrees: 315,
    };
    expect(instruction.safeParse(makeScene(sector)).success).toBe(true);
    expect(instruction.safeParse(makeScene({ ...sector, startDegrees: 45 })).success).toBe(false);
    expect(instruction.safeParse(makeScene({ ...sector, endDegrees: 360 })).success).toBe(false);
  });
  it("accepts short marker symbols and rejects unreadable or arbitrary labels", () => {
    const marker = {
      kind: "marker",
      label: "A",
      position: { x: 0.5, y: 0.5 },
      radius: 0.1,
      role: "safe",
    };
    expect(instruction.safeParse(makeScene(marker)).success).toBe(true);
    expect(instruction.safeParse(makeScene({ ...marker, radius: 0.09 })).success).toBe(true);
    expect(instruction.safeParse(makeScene({ ...marker, radius: 0.01 })).success).toBe(false);
    expect(instruction.safeParse(makeScene({ ...marker, label: "long text" })).success).toBe(false);
  });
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
