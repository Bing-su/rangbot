/* oxlint-disable no-magic-numbers, id-length -- Normalized coordinates use conventional x/y and bounded sizes. */
import { z } from "zod";

const coordinate = z.number().min(0).max(1),
  positive = z.number().positive().max(1),
  color = z.string().regex(/^#[\da-f]{6}(?:[\da-f]{2})?$/i),
  point = z.strictObject({ x: coordinate, y: coordinate }),
  north = z.enum(["top", "right", "bottom", "left"]),
  reference = z.discriminatedUnion("kind", [
    z.strictObject({ kind: z.literal("screen") }),
    z.strictObject({ kind: z.literal("arena"), north }),
  ]),
  role = z.enum(["safe", "danger", "neutral"]),
  angle = z.number().min(0).lt(360),
  element = z.discriminatedUnion("kind", [
    z.strictObject({
      color,
      height: positive,
      kind: z.literal("rect"),
      width: positive,
      x: coordinate,
      y: coordinate,
    }),
    z.strictObject({
      color,
      kind: z.literal("circle"),
      radius: positive,
      x: coordinate,
      y: coordinate,
    }),
    z.strictObject({ color, from: point, kind: z.literal("line"), to: point, width: positive }),
    z.strictObject({ color, kind: z.literal("polygon"), points: z.array(point).min(3).max(32) }),
    z
      .strictObject({
        center: point,
        endDegrees: angle,
        kind: z.literal("sector"),
        radius: positive,
        role,
        startDegrees: angle,
      })
      .refine(
        (sector) => sector.startDegrees !== sector.endDegrees,
        "A sector needs a nonzero sweep",
      ),
    z
      .strictObject({
        kind: z.literal("marker"),
        label: z
          .string()
          .regex(/^[A-Za-z0-9]{1,3}$/)
          .optional(),
        position: point,
        radius: positive,
        role,
      })
      .refine(
        (marker) => marker.label === undefined || marker.radius >= 0.09,
        "A labeled marker needs enough space for its label",
      ),
    z
      .strictObject({
        kind: z.literal("path"),
        points: z.array(point).min(2).max(32),
        role,
        width: positive,
      })
      .refine((path) => {
        const last = path.points.at(-1),
          previous = path.points.at(-2);
        return (
          last !== undefined &&
          previous !== undefined &&
          (last.x !== previous.x || last.y !== previous.y)
        );
      }, "A path needs a direction at its endpoint"),
    z.strictObject({
      height: positive,
      kind: z.literal("image"),
      src: z
        .string()
        .max(100_000)
        .regex(/^data:image\/(?:png|jpeg|webp);base64,[a-z\d+/]+={0,2}$/i),
      width: positive,
      x: coordinate,
      y: coordinate,
    }),
  ]),
  instructionSchema = z.discriminatedUnion("kind", [
    z.strictObject({
      column: z.number().int().min(0).max(2),
      kind: z.literal("arenaGrid3x3"),
      north,
      row: z.number().int().min(0).max(2),
    }),
    z.strictObject({
      elements: z.array(element).min(1).max(32),
      kind: z.literal("canvasScene"),
      reference,
    }),
  ]);

export default instructionSchema;
