open EncounterTimelineScenario

type review = {
  source: string,
  translated: string,
  unchanged: bool,
  remainingWords: array<string>,
  needsReview: bool,
}

@send
external replaceRanks: (string, RegExp.t, (string, string, string) => string) => string = "replace"
@send external words: (string, RegExp.t) => Nullable.t<array<string>> = "match"
@val @scope("console") external table: array<review> => unit = "table"

let reviewLabel = (source, translated, ~allowedWords=[], ()): review => {
  let roman = /^(?=.)M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$/
  let withoutRanks = replaceRanks(translated, /(\p{Script=Hangul})\s+([IVXLCDM]+)\b/gu, (
    matched,
    nameEnd,
    rank,
  ) => roman->RegExp.test(rank) ? nameEnd : matched)
  let english = words(withoutRanks, /[A-Za-z]{2,}/g)->Nullable.toOption->Option.getOr([])
  let remainingWords =
    english->Array.filter(word => !(allowedWords->Array.includes(word)))->Set.fromArray->Set.toArray
  let unchanged = source == translated
  {
    source,
    translated,
    unchanged,
    remainingWords,
    needsReview: remainingWords->Array.length > 0 ||
      (unchanged && !(allowedWords->Array.includes(translated))),
  }
}

check(
  "timeline review",
  "flags identity and partial translations without rejecting approved abbreviations",
  () => {
    partial(reviewLabel("--middle--", "--middle--", ()), {"unchanged": true})
    partial(
      reviewLabel("The Fixer (Enrage)?", "아르카디아의 배후자 (Enrage)?", ()),
      {"unchanged": false, "remainingWords": ["Enrage"]},
    )
    equal(reviewLabel("Spread (DPS)", "산개 (DPS)", ~allowedWords=["DPS"], ()).remainingWords, [])
    partial(
      reviewLabel("DPS", "DPS", ~allowedWords=["DPS"], ()),
      {"unchanged": true, "needsReview": false},
    )
    equal(reviewLabel("Enrage", "Enrage", ~allowedWords=["DPS"], ()).needsReview, true)
  },
)
check(
  "timeline review",
  "allows Roman ranks after a translated name and still flags English text",
  () => {
    equal(reviewLabel("Banishga IV (spread)", "배니시 IV (산개)", ()).needsReview, false)
    equal(
      reviewLabel("Banishga IV", "Banishga IV", ()).remainingWords->Array.includes("Banishga"),
      true,
    )
    equal(
      reviewLabel("Banishga IV (spread)", "배니시 IV (spread)", ()).remainingWords,
      ["spread"],
    )
    equal(reviewLabel("IV", "IV", ()).needsReview, true)
    equal(reviewLabel("Banishga IV", "배니시 IVXL", ()).remainingWords, ["IVXL"])
  },
)

let reviewedIds = [
  "summerford",
  "ew-raid-p1n",
  "ew-raid-p2n",
  "ew-raid-p3n",
  "ew-raid-p4n",
  "ew-raid-p5n",
  "ew-raid-p6n",
  "ew-raid-p7n",
  "ew-raid-p8n",
  "ew-raid-p9n",
  "ew-raid-p10n",
  "ew-raid-p11n",
  "ew-raid-p12n",
  "ew-raid-p1s",
  "ew-raid-p2s",
  "ew-raid-p3s",
  "ew-raid-p4s",
  "ew-raid-p5s",
  "ew-raid-p6s",
  "ew-raid-p7s",
  "ew-raid-p8s",
  "ew-raid-p9s",
  "ew-raid-p10s",
  "ew-raid-p11s",
  "ew-raid-p12s",
  "ew-dungeon-the-tower-of-zot",
  "ew-dungeon-the-tower-of-babil",
  "ew-dungeon-vanaspati",
  "ew-dungeon-ktisis-hyperboreia",
  "ew-dungeon-the-aitiascope",
  "ew-dungeon-the-dead-ends",
  "ew-dungeon-smileton",
  "ew-dungeon-the-stigma-dreamscape",
  "ew-dungeon-alzadaals-legacy",
  "ew-dungeon-the-fell-court-of-troia",
  "ew-dungeon-lapis-manalis",
  "ew-dungeon-the-aetherfont",
  "ew-dungeon-the-lunar-subterrane",
  "ew-dungeon-the-sildihn-subterrane",
  "ew-dungeon-another-sildihn-subterrane",
  "ew-dungeon-another-sildihn-subterrane-savage",
  "ew-dungeon-mount-rokkon",
  "ew-dungeon-another-mount-rokkon",
  "ew-dungeon-another-mount-rokkon-savage",
  "ew-dungeon-aloalo-island",
  "ew-dungeon-another-aloalo-island",
  "ew-dungeon-another-aloalo-island-savage",
  "ew-alliance-aglaia",
  "ew-alliance-euphrosyne",
  "ew-alliance-thaleia",
  "ew-ultimate-dragonsongs-reprise",
  "ew-ultimate-the-omega-protocol",
  "ew-trial-zodiark",
  "ew-trial-zodiark-ex",
  "ew-trial-hydaelyn",
  "ew-trial-hydaelyn-ex",
  "ew-trial-endsinger",
  "ew-trial-endsinger-ex",
  "ew-trial-barbariccia",
  "ew-trial-barbariccia-ex",
  "ew-trial-rubicante",
  "ew-trial-rubicante-ex",
  "ew-trial-golbez",
  "ew-trial-golbez-ex",
  "ew-trial-zeromus",
  "ew-trial-zeromus-ex",
  "ew-trial-asura",
  "ew-trial-ultima-un",
  "ew-trial-sephirot-un",
  "ew-trial-sophia-un",
  "ew-trial-thordan-un",
  "ew-trial-zurvan-un",
  "dt-alliance-cloud-of-darkness-chaotic",
  "dt-eureka-occult-crescent-south-horn",
  "dt-alliance-jeuno-first-walk",
  "dt-alliance-windurst-third-walk",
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
  "dt-raid-r10n",
  "dt-raid-r10s",
  "dt-raid-r11n",
  "dt-raid-r11s",
  "dt-raid-r12n",
  "dt-raid-r12s",
  "dt-dungeon-alexandria",
  "dt-dungeon-ihuykatumu",
  "dt-dungeon-meso-terminal",
  "dt-dungeon-mistwake",
  "dt-dungeon-origenics",
  "dt-dungeon-skydeep-cenote",
  "dt-dungeon-strayborough-deadwalk",
  "dt-dungeon-the-underkeep",
  "dt-dungeon-vanguard",
  "dt-dungeon-worqor-zormor",
  "dt-dungeon-yuweyawata",
  "dt-deep-dungeon-the-final-verse-quantum",
  "dt-ultimate-futures-rewritten",
  "dt-ultimate-dancing-mad",
  "dt-trial-arkveld",
  "dt-trial-arkveld-ex",
  "dt-trial-byakko-un",
  "dt-trial-queen-eternal",
  "dt-trial-queen-eternal-ex",
  "dt-trial-seiryu-un",
  "dt-trial-shinryu-un",
  "dt-trial-suzaku-un",
  "dt-trial-tsukuyomi-un",
  "dt-trial-valigarmanda",
  "dt-trial-valigarmanda-ex",
  "dt-trial-zelenia-ex",
  "dt-trial-necron-ex",
  "dt-trial-doomtrain",
  "dt-trial-doomtrain-ex",
  "dt-trial-enuo",
  "dt-trial-enuo-ex",
  "dt-trial-zoraal-ja",
  "dt-trial-zoraal-ja-ex",
]
reviewedIds->Array.forEach(id =>
  checkAsync("timeline review", `reviews final Korean timeline labels for ${id}`, async () => {
    let entry = registration(id)
    let frame =
      CombatSession.create(entry.encounter, None)
      ->timelineFrame
      ->Option.getOrThrow(~message="Missing timeline: " ++ id)
    let i18n = await ContentRuntime.createI18n("ko", entry.catalogs)
    let allowedWords =
      id == "dt-alliance-jeuno-first-walk" ? ["TT", "HM", "MR", "EV", "GK"] : ["DPS"]
    let rows =
      TimelinePlan.displayLabels(frame.document)
      ->Array.map(event => event.TimelinePlan.name)
      ->Set.fromArray
      ->Set.toArray
      ->Array.map(
        source => {
          let result =
            translatedTimeline(i18n, source, None)->Option.getOrThrow(
              ~message=`Missing timeline translation: ${id}/${source}`,
            )
          reviewLabel(source, result, ~allowedWords, ())
        },
      )
    table(rows)
    equal(rows->Array.filter(row => row.needsReview), [])
  })
)

[
  ("dt-raid-r5n", "Stone", ""),
  ("dt-raid-r11s", "--middle--", "--중앙--"),
  ("dt-raid-r11s", "--untargetable--", "--타겟 불가--"),
  ("dt-raid-r12s", "The Fixer (Enrage)?", "아르카디아의 배후자 (전멸기)?"),
  ("dt-raid-r12s", "Arcadian Hell (Boss Enrage)", "아르카디아의 지옥 (보스 전멸기)"),
  (
    "dt-raid-r12s",
    "Arcadian Hell x16 (Clones Enrage)",
    "아르카디아의 지옥 x16 (분신 전멸기)",
  ),
  (
    "dt-trial-valigarmanda",
    "Skyruin (storm/ice phase?)",
    "살아있는 재앙 (번개/얼음 페이즈?)",
  ),
]->Array.forEach(((id, source, expected)) =>
  checkAsync("timeline review", `preserves reviewed text for ${id}: ${source}`, async () => {
    let i18n = await ContentRuntime.createI18n("ko", registration(id).catalogs)
    equal(translatedTimeline(i18n, source, None), Some(expected))
  })
)
