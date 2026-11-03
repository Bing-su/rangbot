import { describe, expect, it, vi } from "vite-plus/test";

import { timelineKdl } from "./timeline-kdl";

vi.setConfig({ testTimeout: 5000 });

describe("KDL timeline", () => {
  it("rejects clock controls when loading a schedule for the existing session", () => {
    const source = `timeline 1 "Example" {
      event "hit" 4.2 name="Hit" {
        sync 4.2 "Ability" id="A001"
      }
    }`;
    expect(() => timelineKdl.readSchedule(source)).toThrow("cannot declare clock controls");
  });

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

  it("loads repeated schedule rows under the same catalog key", () => {
    expect(
      timelineKdl.readSchedule(`timeline 1 "Example" {
      event "hit@1000" 1 name="Hit" duration=2
      event "hit@2000" 2 name="Hit" visible=#false
    }`),
    ).toEqual([
      { durationMs: 2000, id: "hit", offsetMs: 1000 },
      { hidden: true, id: "hit", offsetMs: 2000 },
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
    expect(() => timelineKdl.read(source)).toThrow(
      /(timeline entry|timeline must start|Annotations are not supported|Duplicate property|Invalid |Too small|Unknown timeline node|Unrecognized key)/,
    );
  });
});
