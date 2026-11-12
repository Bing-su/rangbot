import { content } from "$src/engine/content";
import { session } from "$src/engine/session/session";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect, it, vi } from "vite-plus/test";

import { registry } from "./registry";

vi.setConfig({ testTimeout: 5000 });

function reviewLabel(source: string, translated: string, allowedWords: readonly string[] = []) {
  const words = translated.match(/[A-Za-z]{2,}/g) ?? [];
  const remainingWords = [...new Set(words.filter((word) => !allowedWords.includes(word)))];
  const unchanged = source === translated;
  return {
    source,
    translated,
    unchanged,
    remainingWords,
    needsReview: remainingWords.length > 0 || (unchanged && !allowedWords.includes(translated)),
  };
}

it("flags identity and partial translations without rejecting approved abbreviations", () => {
  expect(reviewLabel("--middle--", "--middle--")).toMatchObject({ unchanged: true });
  expect(reviewLabel("The Fixer (Enrage)?", "아르카디아의 배후자 (Enrage)?")).toMatchObject({
    unchanged: false,
    remainingWords: ["Enrage"],
  });
  expect(reviewLabel("Spread (DPS)", "산개 (DPS)", ["DPS"]).remainingWords).toEqual([]);
  expect(reviewLabel("DPS", "DPS", ["DPS"])).toMatchObject({ unchanged: true, needsReview: false });
  expect(reviewLabel("Enrage", "Enrage", ["DPS"]).needsReview).toBe(true);
});

const reviewedIds = [
  "summerford",
  "dt-alliance-jeuno-first-walk",
  "dt-raid-r1s",
  "dt-raid-r2n",
  "dt-raid-r2s",
  "dt-raid-r3n",
  "dt-raid-r3s",
  "dt-raid-r4n",
  "dt-raid-r4s",
  "dt-raid-r5n",
  "dt-raid-r5s",
  "dt-raid-r6n",
  "dt-raid-r6s",
  "dt-raid-r7s",
  "dt-raid-r8n",
  "dt-raid-r8s",
  "dt-raid-r9n",
  "dt-raid-r9s",
  "dt-raid-r10s",
  "dt-raid-r11s",
  "dt-raid-r12s",
];

it.each(reviewedIds)("reviews final Korean timeline labels for %s", async (id) => {
  const entry = registry.find((registration) => registration.id === id);
  if (entry === undefined) {
    throw new Error(`Missing registration: ${id}`);
  }
  const current = session.create(entry.encounter);
  if (current.structured === undefined) {
    throw new Error(`Missing timeline: ${id}`);
  }
  const i18n = await content.createI18n("ko", entry.catalogs);
  const labels = new Set(
    timelinePlan
      .definitions(current.structured.frame.document)
      .filter((event) => event.visible)
      .map((event) => event.name),
  );
  const rows = [...labels].map((source) => {
    const result = content.translateTimeline(i18n, source);
    if (result.kind !== "translated") {
      throw new Error(`Missing timeline translation: ${id}/${source}`);
    }
    return reviewLabel(
      source,
      result.text,
      id === "dt-alliance-jeuno-first-walk" ? ["TT", "HM", "MR", "EV", "GK", "IV"] : ["DPS"],
    );
  });
  // oxlint-disable-next-line no-console -- The review command intentionally prints original and final labels.
  console.table(rows);
  expect(rows.filter((row) => row.needsReview)).toEqual([]);
});

it.each([
  ["dt-raid-r5n", "Stone", ""],
  ["dt-raid-r11s", "--middle--", "--중앙--"],
  ["dt-raid-r11s", "--untargetable--", "--타겟 불가--"],
  ["dt-raid-r12s", "The Fixer (Enrage)?", "아르카디아의 배후자 (전멸기)?"],
  ["dt-raid-r12s", "Arcadian Hell (Boss Enrage)", "아르카디아의 지옥 (보스 전멸기)"],
  ["dt-raid-r12s", "Arcadian Hell x16 (Clones Enrage)", "아르카디아의 지옥 x16 (분신 전멸기)"],
])("preserves reviewed text for %s: %s", async (id, source, expected) => {
  const entry = registry.find((registration) => registration.id === id);
  if (entry === undefined) {
    throw new Error(`Missing registration: ${id}`);
  }
  const i18n = await content.createI18n("ko", entry.catalogs);
  expect(content.translateTimeline(i18n, source)).toMatchObject({
    kind: "translated",
    text: expected,
  });
});
