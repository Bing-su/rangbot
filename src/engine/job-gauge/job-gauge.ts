import { definitions } from "$src/resources/ffxiv/job-gauges";
import { z } from "zod";

type Field =
  | readonly ["u8" | "i8" | "u16" | "i16", number]
  | readonly ["bits" | "bits16", number, number, number]
  | readonly ["bool", number, number]
  | readonly ["bytes", number, number];
type Value = number | boolean | readonly number[];
type Capture = z.output<typeof schema>;
type Result =
  | { readonly kind: "invalid"; readonly reason: string }
  | { readonly kind: "unavailable"; readonly reason: "unidentified-layout" | "unsupported-job" }
  | { readonly kind: "unavailable"; readonly reason: "truncated"; readonly requiredBytes: number }
  | {
      readonly kind: "event";
      readonly event: Readonly<{
        GaugeLayout: string;
        Job: number;
        RawData: readonly number[];
        name: (typeof definitions)[number]["name"];
        fields: Readonly<Record<string, Value>>;
      }>;
    };

import { unsignedBits } from "$src/engine/unsigned-bits";

const layout = "FFXIVClientStructs:b69073ae2d789527fc1b9a78aa7aa590e0f299dc",
  maximumBytes = 0x48,
  schema = z.object({
    GaugeLayout: z.string().optional(),
    Job: z.number().int().min(0).max(255),
    RawData: z.array(z.number().int().min(0).max(255)).max(maximumBytes).readonly(),
  }),
  byJob = new Map<number, (typeof definitions)[number]>(
    definitions.map((entry) => [entry.Job, entry]),
  ),
  width = (field: Field) => {
    switch (field[0]) {
      case "u16":
      case "i16":
      case "bits16": {
        return 2;
      }
      case "bytes": {
        return field[2];
      }
      case "u8":
      case "i8":
      case "bits":
      case "bool": {
        return 1;
      }
      default:
        throw new Error("Unknown internal gauge field encoding");
    }
  },
  read = (view: DataView, field: Field): Value => {
    const [kind, offset] = field;
    switch (kind) {
      case "u8": {
        return view.getUint8(offset);
      }
      case "i8": {
        return view.getInt8(offset);
      }
      case "u16": {
        return view.getUint16(offset, true);
      }
      case "i16": {
        return view.getInt16(offset, true);
      }
      case "bool": {
        return unsignedBits(view.getUint8(offset), field[2], 1) === 1;
      }
      case "bits": {
        return unsignedBits(view.getUint8(offset), field[2], field[3]);
      }
      case "bits16": {
        return unsignedBits(view.getUint16(offset, true), field[2], field[3]);
      }
      case "bytes": {
        return Object.freeze(
          Array.from({ length: field[2] }, (_unused, index) => view.getUint8(offset + index)),
        );
      }
      default:
        throw new Error("Unknown internal gauge field encoding");
    }
  },
  // Match only non-obsolete upstream public properties; raw flags and reserved bytes remain available separately.
  derived = (name: (typeof definitions)[number]["name"], view: DataView): Record<string, Value> => {
    if (name === "BlackMage") {
      const stance = view.getInt8(2);
      return { AstralStacks: Math.max(stance, 0), UmbralStacks: Math.max(-stance, 0) };
    }
    if (name === "Sage") {
      return { EukrasiaActive: view.getUint8(4) > 0 };
    }
    if (name === "Dancer") {
      const index = view.getUint8(6);
      let step = 0;
      if (index < 4) {
        step = view.getUint8(2 + index);
      }
      return { CurrentStep: step };
    }
    if (name === "Pictomancer") {
      const canvas = view.getUint8(3),
        creature = view.getUint8(4);
      return {
        CreatureMotifDrawn: unsignedBits(canvas, 0, 4) !== 0,
        LandscapeMotifDrawn: unsignedBits(canvas, 5, 1) !== 0,
        MadeenPortraitReady: unsignedBits(creature, 5, 1) !== 0,
        MooglePortraitReady: unsignedBits(creature, 4, 1) !== 0,
        WeaponMotifDrawn: unsignedBits(canvas, 4, 1) !== 0,
      };
    }
    return {};
  },
  // Accept only schema output; the overlay ingress reuses this same schema before decoding.
  decode = (input: Capture): Exclude<Result, { kind: "invalid" }> => {
    if (input.GaugeLayout !== layout) {
      return { kind: "unavailable", reason: "unidentified-layout" };
    }
    const definition = byJob.get(input.Job);
    if (definition === undefined) {
      return { kind: "unavailable", reason: "unsupported-job" };
    }
    const entries = Object.entries<Field>(definition.fields),
      requiredBytes = Math.max(8, ...entries.map(([, field]) => field[1] + width(field)));
    if (input.RawData.length < requiredBytes) {
      return { kind: "unavailable", reason: "truncated", requiredBytes };
    }
    const bytes = Uint8Array.from(input.RawData),
      view = new DataView(bytes.buffer),
      fields = Object.fromEntries(entries.map(([name, field]) => [name, read(view, field)]));
    return {
      event: Object.freeze({
        GaugeLayout: layout,
        Job: definition.Job,
        RawData: input.RawData,
        fields: Object.freeze({ ...fields, ...derived(definition.name, view) }),
        name: definition.name,
      }),
      kind: "event",
    };
  },
  parse = (input: unknown): Result => {
    const result = schema.safeParse(input);
    if (!result.success) {
      return { kind: "invalid", reason: result.error.message };
    }
    return decode(result.data);
  },
  jobGauge = { decode, definitions, layout, maximumBytes, parse, schema };

export { jobGauge };
