/* oxlint-disable no-magic-numbers -- The synthetic sequence records one player and party. */
import { describe, expect, it } from "vite-plus/test";

import content from "../content";
import session from "../session";
import encounter from "./test";
import english from "./test.en.toml?raw";
import korean from "./test.ko.toml?raw";

describe("Summerford output strings", () => {
  it("uses known local party data and translates the job independently of log language", async () => {
    const initial = session.create(encounter, { logLanguage: "en" }),
      zone = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:86:Example",
        sequence: 1,
      }),
      player = session.step(zone, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Test Player",
        sequence: 2,
      }),
      stats = session.step(player, {
        elapsedMs: 2,
        kind: "log",
        line: "[12:00:00.000] PlayerStats 0C:23:1:1:1:1:1:1:1:1:1:1:1:1:1:1:0:1:0",
        sequence: 3,
      }),
      party = session.step(stats, {
        elapsedMs: 3,
        kind: "log",
        line: "[12:00:00.000] PartyList 0B:1:10000001",
        sequence: 4,
      }),
      output = session.step(party, {
        elapsedMs: 4,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0038::cactbot test outputStrings",
        sequence: 5,
      }),
      [alert] = output.alerts,
      i18n = await content.createI18n("en", { en: english, ko: korean });
    expect(alert?.values).toEqual({ job: 23, player: "Test" });
    expect(
      content.translate(i18n, "outputStrings", { language: "en", values: alert?.values }),
    ).toMatchObject({ text: "player = Test, player.job = BRD, player.bogus = ???" });
    expect(
      content.translate(i18n, "outputStrings", { language: "ko", values: alert?.values }),
    ).toMatchObject({ text: "player = Test, player.job = 음유, player.bogus = ???" });
    // A missing party list must not be inferred from the player record.
    // oxlint-disable-next-line one-var
    const noParty = session.step(stats, {
      elapsedMs: 4,
      kind: "log",
      line: "[12:00:00.000] ChatLog 00:0038::cactbot test outputStrings",
      sequence: 4,
    });
    expect(noParty.alerts[0]?.values).toEqual({ job: "unknown", player: "Test" });
    expect(
      content.translate(i18n, "outputStrings", {
        language: "ko",
        values: noParty.alerts[0]?.values,
      }),
    ).toMatchObject({ text: "player = Test, player.job = ???, player.bogus = ???" });
  });

  it("has translated output names for every supported job", async () => {
    const i18n = await content.createI18n("en", { en: english, ko: korean });
    for (const language of ["en", "ko"]) {
      for (let job = 0; job <= 43; job++) {
        expect(content.translate(i18n, `job_${job}`, { language })).toMatchObject({
          kind: "translated",
          language,
        });
      }
    }
  });
});
