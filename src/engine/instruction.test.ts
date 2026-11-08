import { scene } from "$project/tests/fixtures/synthetic-example/scene";
import { array, assert, constantFrom, integer, property, record } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

import { instructionSchema as instruction } from "./instruction";

vi.setConfig({ testTimeout: 5000 });

const makeScene = (element: unknown) => ({
  elements: [element],
  kind: "canvasScene",
  reference: { kind: "screen" },
});

const pathFromGrid = (points: readonly { x: number; y: number }[]) =>
  makeScene({
    kind: "path",
    points: points.map(({ x, y }) => ({ x: x / 100, y: y / 100 })),
    role: "safe",
    width: 0.03,
  });

describe("visual instructions", () => {
  it("validates clockwise sectors, including sweeps across zero degrees", () => {
    assert(
      property(
        integer({ min: 0, max: 35_999 }),
        integer({ min: 1, max: 35_999 }),
        (start, sweep) => {
          // Integer hundredths generate exact source bounds and a nonzero sweep across either side of north.
          const sector = {
            center: { x: 0.5, y: 0.5 },
            endDegrees: ((start + sweep) % 36_000) / 100,
            kind: "sector",
            radius: 0.4,
            role: "danger",
            startDegrees: start / 100,
          };
          expect(instruction.safeParse(makeScene(sector)).success).toBe(true);
          expect(
            instruction.safeParse(makeScene({ ...sector, startDegrees: sector.endDegrees }))
              .success,
          ).toBe(false);
          expect(instruction.safeParse(makeScene({ ...sector, endDegrees: 360 })).success).toBe(
            false,
          );
          expect(instruction.safeParse(makeScene({ ...sector, startDegrees: -0.01 })).success).toBe(
            false,
          );
        },
      ),
      {
        numRuns: 100,
        examples: [
          [31_500, 9000],
          [0, 1],
          [35_999, 1],
        ],
      },
    );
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

  it("requires a distinct final path segment even when earlier points repeat", () => {
    const point = record({ x: integer({ min: 0, max: 100 }), y: integer({ min: 0, max: 100 }) });
    assert(
      property(
        array(point, { maxLength: 30 }),
        point,
        integer({ min: 1, max: 100 }),
        constantFrom("x", "y"),
        (prefix, anchor, step, axis) => {
          const endpoint = { ...anchor, [axis]: (anchor[axis] + step) % 101 };
          expect(instruction.safeParse(pathFromGrid(prefix.concat(anchor, endpoint))).success).toBe(
            true,
          );
          expect(instruction.safeParse(pathFromGrid(prefix.concat(anchor, anchor))).success).toBe(
            false,
          );
        },
      ),
      {
        numRuns: 100,
        examples: [
          [[], { x: 50, y: 50 }, 1, "x"],
          [
            [
              { x: 50, y: 50 },
              { x: 50, y: 50 },
            ],
            { x: 50, y: 50 },
            1,
            "y",
          ],
        ],
      },
    );
  });
});
