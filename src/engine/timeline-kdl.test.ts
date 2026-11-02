import { describe, expect, it } from "vite-plus/test";

import summerford from "../content/encounters/00-misc/summerford-test/encounter";
import timelineKdl from "./timeline-kdl";

describe("KDL timeline", () => {
  it("reads entries, role filters, durations, and hidden or player-specific rows", () => {
    expect(
      timelineKdl.read(`version 1
entry 1000 key="one" durationMs=2000 { roles "tank" "healer"; }
entry 2000 key="hidden" hidden=#true
entry 2000 key="player" requiresPlayer=#true`),
    ).toEqual([
      { durationMs: 2000, id: "one", offsetMs: 1000, roles: ["tank", "healer"] },
      { hidden: true, id: "hidden", offsetMs: 2000 },
      { id: "player", offsetMs: 2000, requiresPlayer: true },
    ]);
  });

  it("preserves the Summerford timeline when loaded from KDL", () => {
    expect(summerford.entries).toEqual([
      { id: "almagest", offsetMs: 3000, roles: ["healer"] },
      { id: "angryDummy", offsetMs: 6000 },
      { durationMs: 10_000, id: "longCastbar", offsetMs: 10_000 },
      { id: "finalSting", offsetMs: 15_000 },
      { id: "pentacleSac", offsetMs: 18_000, roles: ["dps"] },
      { id: "superTankbuster", offsetMs: 25_000, roles: ["tank", "healer"] },
      { id: "dummyStandsStill", offsetMs: 30_000 },
      { hidden: true, id: "death", offsetMs: 40_000 },
      { id: "deathToPlayer", offsetMs: 40_000, requiresPlayer: true },
      { id: "two", offsetMs: 102_000 },
      { id: "three", offsetMs: 103_000 },
      { id: "four", offsetMs: 104_000 },
      { id: "six", offsetMs: 106_000 },
      { id: "ten", offsetMs: 110_000 },
      { id: "fifteen", offsetMs: 115_000 },
      { id: "forceJumpThree", offsetMs: 118_000 },
      { id: "invisible", offsetMs: 120_000 },
    ]);
  });

  it.each([
    "",
    'version 2\nentry 1 key="x"',
    'version 1\nentry -1 key="x"',
    'version 1\nentry 1 key="x" key="y"',
    'version 1\nentry 1 key="x" typo=#true',
    'version 1\nentry 1 key="x" { role "tank"; }',
    'version 1\nentry 1 key="x" { roles "mage"; }',
    'version 1\nentry 1 key="x" { roles "tank"; roles "healer"; }',
    'version 1\n(entry)entry 1 key="x"',
    'version 1\nentry 1 key=(label)"x"',
    'version 1\nbranch "unsupported"',
  ])("rejects invalid or unsupported content: %s", (source) => {
    expect(() => timelineKdl.read(source)).toThrow();
  });
});
