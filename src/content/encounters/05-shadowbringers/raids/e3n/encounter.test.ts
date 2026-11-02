import { describe, expect, it } from "vite-plus/test";

import replay from "../../../../../engine/replay";
import verifyContent from "../../../../../engine/verify-content";
import english from "./en.toml?raw";
import e3n from "./encounter";
import korean from "./ko.toml?raw";

describe("historical E3N candidate", () => {
  it("replays the wave delay and suppresses casts from other sources", () => {
    const result = replay.run(e3n, [
        { elapsedMs: 0, kind: "log", line: "[12:00:00.000] Territory 01:353:Example", sequence: 1 },
        {
          elapsedMs: 1000,
          kind: "log",
          line: "[12:00:01.000] StartsCasting 14:40000001:Other:3FD2:Wave:40000001:Other:3.00:0:0:0:0",
          sequence: 2,
        },
        {
          elapsedMs: 2000,
          kind: "log",
          line: "[12:00:02.000] StartsCasting 14:40000002:리바이어선:3FD2:해일:40000002:리바이어선:3.00:0:0:0:0",
          sequence: 3,
        },
        { elapsedMs: 4999, kind: "tick", sequence: 4 },
        { elapsedMs: 5000, kind: "tick", sequence: 5 },
        {
          elapsedMs: 6000,
          kind: "log",
          line: "[12:00:06.000] StartsCasting 14:40000002:Leviathan:3FD0:Quake:40000002:Leviathan:3.00:0:0:0:0",
          sequence: 6,
        },
      ]),
      [, other, , before, wave, middle] = result.frames;
    expect(other?.alerts).toStrictEqual([]);
    expect(before?.alerts).toStrictEqual([]);
    expect(wave?.alerts).toStrictEqual([
      { dueMs: 5000, instruction: undefined, messageKey: "lookForWave", severity: "info" },
    ]);
    expect(middle?.alerts).toStrictEqual([
      { dueMs: 6000, instruction: undefined, messageKey: "getMiddle", severity: "alert" },
    ]);
  });

  it("has English fallback text for all candidate alerts", async () => {
    await expect(verifyContent.verify(e3n, { en: english, ko: korean })).resolves.toStrictEqual([]);
  });
});
