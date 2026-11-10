// Synthetic seconds and milliseconds make unit conversions explicit.
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";

vi.setConfig({ testTimeout: 5000 });

const source = `timeline 2 "Synthetic contract" {
    start "InCombat" inGameCombat="1"
    wipe "ActorControl" command="4000000F"
    boss-complete "ActorControl" command="boss"
    finish "Clear" result="win"
    zone-exit "ZoneChange" id="0"
    event "deadline" 120.0 name="Deadline" visible=#false
    phase opening {
        step main {
            enter "InCombat" inGameCombat="1"
            event hit 4.2 name="Hit" duration=1.0 {
                sync 2.0 "StartsUsing" source="Boss" before=1.0 after=2.0 {
                    field "id" "A001" "A002"
                    regex "target" "Player .*"
                }
                sync 4.2 "Ability" id="A001"
            }
            branch weapon open=5.0 close=8.0 {
                option left {
                    when "Ability" id="B001"
                    event left-hit 1.0 name="Left hit"
                }
                option right {
                    when "Ability" id="B002"
                    loop right-loop start=0.0 every=2.0 {
                        event right-pulse 0.0 name="Right pulse"
                    }
                }
                merge {
                    when "Ability" id="B003"
                    event merged 0.0 name="Merged"
                }
            }
        }
    }
    phase second {
        step main {
            enter "StartsUsing" id="C001" from="opening/main" at=20.0
            loop rotation start=1.0 every=10.0 {
                until "StartsUsing" id="C002" at=30.0 before=15.0
                event pulse 0.0 name="Pulse"
                branch direction open=0.0 close=2.0 {
                    option north {
                        when "Ability" id="D001"
                        requires "opening/main/weapon" "left"
                        event north-hit 1.0 name="North hit"
                    }
                    option south {
                        when "Ability" id="D002"
                    }
                    merge {
                        when "Ability" id="D003" at=5.0 before=1.0 after=1.0
                        event shared 1.0 name="Shared"
                    }
                }
            }
        }
    }
}
`,
  inPhase = (body: string) => `timeline 2 "Invalid case" {
	phase boss {
    step main { enter "InCombat" inGameCombat="1"; ${body}
    }
	}
}`,
  choice = (left: string, right = "") => `branch "choice" open=0.0 close=2.0 {
    option "left" { when "Ability" id="1"; ${left}
    }
    option "right" { when "Ability" id="2"; ${right}
    }
  }`;

describe("btimeline document contract", () => {
  it("retains lifecycle, phases, independent syncs, branches, dependencies and loops", () => {
    const document = timelineDocument.read(source);
    expect(document.version).toBe(2);
    expect(document.lifecycle.start).toHaveLength(1);
    expect(document.events[0]).toMatchObject({ atMs: 120_000, id: "deadline", visible: false });
    expect(document.phases[0]?.events[0]).toMatchObject({
      atMs: 4200,
      durationMs: 1000,
      id: "opening/main/hit",
      name: "Hit",
      syncs: [
        {
          afterMs: 2000,
          atMs: 2000,
          beforeMs: 1000,
          fields: {
            id: { kind: "literal", values: ["A001", "A002"] },
            source: { kind: "literal", values: ["Boss"] },
            target: { kind: "regex", values: ["Player .*"] },
          },
        },
        { afterMs: 2500, atMs: 4200, beforeMs: 2500 },
      ],
    });
    expect(document.phases[1]?.enter[0]).toMatchObject({ atMs: 20_000, from: "opening/main" });
    expect(document.phases[1]?.loops[0]?.until[0]?.afterMs).toBeUndefined();
    expect(document.phases[1]?.loops[0]?.branches[0]?.options[0]?.requires).toEqual([
      ["opening/main/weapon", "left"],
    ]);
  });

  it("preserves source order across separately stored scopes", () => {
    const document = timelineDocument.read(source),
      [rootEvent] = document.events,
      phaseEvent = document.phases[0]?.events[0],
      rotation = document.phases[1]?.loops[0];
    expect(rootEvent?.sourceOffset).toBe(source.indexOf('event "deadline"'));
    expect(phaseEvent?.sourceOffset).toBe(source.indexOf("event hit"));
    expect(rotation?.sourceOffset).toBe(source.indexOf("loop rotation"));
  });

  it("keeps distinct same-time events and treats object property names as literal log fields", () => {
    const document = timelineDocument.read(
      inPhase(
        `event "one" 0.0 name="Same"
event "two" 0.0 name="Same"
branch "properties" open=0.0 close=1.0 {
    option "one" {
        when "Ability" toString="literal" id="1"
    }
    option "two" {
        when "Ability" id="2"
    }
}
`,
      ),
    );
    expect(document.phases[0]?.events.map((item) => item.id)).toEqual([
      "boss/main/one",
      "boss/main/two",
    ]);
  });

  it("allows exact string fields including reserved names through field nodes", () => {
    const document = timelineDocument.read(
      `timeline 2 "Fields" {
    start "Any" {
        field "at" "not a time"
        field "__proto__" "literal"
    }
}
`,
    );
    expect(document.lifecycle.start?.[0]?.fields.at).toEqual({
      kind: "literal",
      values: ["not a time"],
    });
    expect(Object.hasOwn(document.lifecycle.start?.[0]?.fields ?? {}, "__proto__")).toBe(true);
    expect(Object.getPrototypeOf(document.lifecycle.start?.[0]?.fields)).toBe(Object.prototype);
  });

  it.each([
    "",
    'version 1\nentry 1000 key="old"',
    'process 1 "Wrong root" {}',
    'timeline 1 "Version" {}',
    `timeline 2 "One"
timeline 1 "Two"
`,
    'timeline 2 "Unknown" typo=#true {}',
    'timeline 2 "Unknown" { jump 1;}',
    inPhase('event "x" 0.01 name="Precision"'),
    inPhase('event "x" -1.0 name="Negative"'),
    inPhase('event "x" 10000000000.1 name="Overflow"'),
    inPhase('event "x" 1.0 name="x" name="y"'),
    inPhase('event "x" 1.0 name="x" hidden=#true'),
    inPhase('(tag)event "x" 1.0 name="x"'),
    inPhase('event "x" (tag)1.0 name="x"'),
    inPhase('event "x" 1.0 name="x"; event "x" 2.0 name="Again"'),
    inPhase(`event "x" 1.0 name="x" {
    sync 1.0 "Ability" id="1" before=1.0
}
`),
    inPhase(`event "x" 1.0 name="x" {
    sync 1.0 "Ability" id="1" {
        field "id" "2"
    }
}
`),
    inPhase(`event "x" 1.0 name="x" {
    sync 1.0 "Ability" {
        regex "source" "["
    }
}
`),
    inPhase(`event "x" 1.0 name="x" {
    roles "tank"
}
`),
    `timeline 2 "No enter" {
    phase boss {
        step main
    }
}
`,
    inPhase('enter "Ability" id="1" from="absent"'),
    inPhase('enter "Ability" id="1" at=1.0'),
    inPhase('loop "x" start=0.0 every=0.0 {}'),
    inPhase('loop "x" start=0.0 every=1.0 { until "Ability" id="1"; }'),
    inPhase('loop "x" start=0.0 every=1.0 { on-exit {}; }'),
    inPhase('loop "x" start=0.0 every=1.0 { event "x" 1.0 name="End"; }'),
    inPhase('loop "x" start=0.0 every=1.0 { event "x" 0.0 name="x" { sync 1.0 "Ability"; }; }'),
    inPhase('loop "x" start=0.0 every=1.0 { loop "y" start=0.0 every=1.0 {}; }'),
    inPhase(`loop "x" start=0.0 every=3.0 { ${choice('loop "nested" start=0.0 every=1.0 {}')}; }`),
    inPhase(`loop "x" start=0.0 every=1.0 { ${choice("")}; }`),
    inPhase(`loop "x" start=0.0 every=3.0 { ${choice('event "late" 1.1 name="Late"')}; }`),
    inPhase(`loop "x" start=0.0 every=3.0 { branch "b" open=0.0 close=1.0 {
      option "a" { when "Ability" id="1"; }
      option "b" { when "Ability" id="2"; }
      merge { when "Ability" id="3"; }
    }; }`),
    inPhase(choice('requires "missing" "left"')),
    inPhase(`loop "x" start=0.0 every=10.0 { branch "b" open=0.0 close=1.0 {
      option "a" { when "Ability" id="1"; }
      option "b" { when "Ability" id="2"; }
      merge { when "Ability" id="3" at=2.0; }
    }; }`),
    inPhase(choice('requires "choice" "right"')),
    inPhase(`branch "collision" open=0.0 close=2.0 {
      option "one" { when "Ability" id="1"; }
      option "two" { when "Ability" { field "id" "1" "2"; }; }
    }`),
    inPhase(`${choice('requires "later" "left"; requires "later" "right"')};
      branch "later" open=3.0 close=4.0 {
        option "left" { when "Ability" id="3"; }
        option "right" { when "Ability" id="4"; }
      }`),
    inPhase(`${choice('requires "later" "left"')}; branch "later" open=3.0 close=4.0 {
      option "left" { when "Ability" id="3"; requires "choice" "left"; }
      option "right" { when "Ability" id="4"; }
    }`),
  ])("rejects invalid documents without flattening or dropping conditions: %s", (invalid) => {
    expect(() => timelineDocument.read(invalid)).toThrow(
      /(timeline root|timeline version|Invalid |Unrecognized key|Too (small|big)|Duplicate |[Uu]nsupported|crosses the iteration boundary|requires|Specify both|Unknown |Conflicting |Cyclic |Time must use 0\.1-second units)/,
    );
  });

  it("accepts integer seconds, floating point tenths and zero duration", () => {
    expect(
      timelineDocument.read(
        inPhase('event "zero" 0 name="Zero" duration=0; event "fraction" 0.3 name="Fraction"'),
      ).phases[0]?.events,
    ).toMatchObject([{ atMs: 0, durationMs: 0 }, { atMs: 300 }]);
    expect(timelineDocument.unchecked).not.toHaveLength(0);
  });
});
