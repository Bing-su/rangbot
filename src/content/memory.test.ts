import { expect, it, vi } from "vite-plus/test";

import { memoryNpcId, memoryNumber, memoryPosition, readMemoryField } from "./memory";

vi.setConfig({ testTimeout: 5000 });

it("reads one finite memory number without inventing values from missing or duplicate fields", () => {
  expect(memoryNumber({ entries: [["PosX", "0"]] }, "PosX")).toBe(0);
  expect(memoryNumber({ entries: [["PosX", "-1.8E-09"]] }, "PosX")).toBe(-1.8e-9);
  expect(memoryNumber({ entries: [] }, "PosX")).toBeUndefined();
  expect(
    memoryNumber(
      {
        entries: [
          ["PosX", "1"],
          ["PosX", "1"],
        ],
      },
      "PosX",
    ),
  ).toBeUndefined();
  for (const value of ["", "NaN", "Infinity", "0x10", " 1", "1e999"]) {
    expect(memoryNumber({ entries: [["PosX", value]] }, "PosX")).toBeUndefined();
  }
});

it("distinguishes missing, duplicate and empty memory fields", () => {
  expect(readMemoryField({ entries: [] }, "PosX")).toEqual({ kind: "missing" });
  expect(readMemoryField({ entries: [["PosX", ""]] }, "PosX")).toEqual({
    kind: "value",
    value: "",
  });
  expect(
    readMemoryField(
      {
        entries: [
          ["PosX", ""],
          ["PosX", "1"],
        ],
      },
      "PosX",
    ),
  ).toEqual({ kind: "duplicate" });
});

it("decodes complete finite positions without inventing zero or overwriting duplicates", () => {
  expect(
    memoryPosition({
      entries: [
        ["PosX", "-1.8E-09"],
        ["PosY", "0"],
      ],
    }),
  ).toEqual({ x: -1.8e-9, y: 0 });
  for (const value of ["", "NaN", "Infinity", "0x10", " 1", "1e999"]) {
    expect(
      memoryPosition({
        entries: [
          ["PosX", value],
          ["PosY", "0"],
        ],
      }),
    ).toBeUndefined();
  }
  expect(memoryPosition({ entries: [["PosX", "1"]] })).toBeUndefined();
  expect(
    memoryPosition({
      entries: [
        ["PosX", "1"],
        ["PosX", "2"],
        ["PosY", "0"],
      ],
    }),
  ).toBeUndefined();
  expect(memoryNpcId({ entries: [["BNpcID", "43ee"]] })).toBe("43EE");
  expect(
    memoryNpcId({
      entries: [
        ["BNpcID", "43EE"],
        ["BNpcID", "43EF"],
      ],
    }),
  ).toBeUndefined();
});
