@module("#src/locales/en.toml?raw") external englishCatalog: string = "default"
@send external text: (I18nextRuntime.instance, string) => string = "t"
@send external change: (I18nextRuntime.instance, string) => promise<unit> = "changeLanguage"
@get external rejected: Vitest.matcher => Vitest.matcher = "rejects"
@send external fails: (Vitest.matcher, string) => promise<unit> = "toThrow"
@send external rejectsWith: (Vitest.matcher, 'error) => promise<unit> = "toMatchObject"
let failsWith = (promise, message) => promise->Vitest.expect->rejected->fails(message)

let create = AppI18n.createI18n
let equal = LogTest.equal
let check = (title, run) => Vitest.verifyAsync("TOML translations " ++ title, run)

check("uses the selected language and falls back to English", async () => {
  let locale = await create("ko", None)
  equal(locale->text("training.title"), "훈련 재생")
  await locale->change("fr")
  equal(locale->text("training.title"), "Training replay")
})

check("keeps language choices independent across instances", async () => {
  let english = await create("en", None)
  let korean = await create("ko", None)
  await english->change("ko")
  equal(korean->text("training.title"), "훈련 재생")
  await korean->change("en")
  equal(english->text("training.title"), "훈련 재생")
})

check("falls back for a missing translation and rejects an invalid fallback catalog", async () => {
  let catalogs: ContentCatalog.sources = {
    en: englishCatalog,
    ko: "[training.state]\nplaying = \"재생 중\"",
  }
  let locale = await create("ko", Some(catalogs))
  equal(locale->text("training.state.playing"), "재생 중")
  await failsWith(
    create("ko", Some({...catalogs, en: "[overlay.position]\nwidth = 123"})),
    "Invalid input: expected string, received number",
  )
  await failsWith(
    create("ko", Some({...catalogs, ko: "[training]\ntitle = \"\""})),
    "Too small: expected string to have >=1 characters",
  )
})

check(
  "accepts a new nested UI message from the catalogs and checks its key and placeholders",
  async () => {
    let en =
      englishCatalog->String.replace(
        "[replay.inspection.change]\n",
        "[replay.inspection.change]\nscore = \"Round {{round}} · {{score}}\"\n",
      )
    let ko = "[replay.inspection.change]\nscore = \"{{score}}점 · {{round}}회차\""
    let locale = await create("ko", Some({en, ko}))
    let score: string = I18nextRuntime.translate(
      locale,
      "replay.inspection.change.score",
      {"round": 2, "score": 5},
    )
    equal(score, "5점 · 2회차")
    equal(locale->text("replay.inspection.change.emitted"), "Issued")
    let invalid = ko => create("ko", Some({en, ko}))->Vitest.expect->rejected
    await invalid(ko->String.replace("score =", "scroe ="))->rejectsWith({
      "issues": [
        {
          "code": "unrecognized_keys",
          "path": ["replay", "inspection", "change"],
          "keys": ["scroe"],
        },
      ],
    })
    await invalid(ko->String.replace(" · {{round}}회차", ""))->rejectsWith({
      "issues": [
        {
          "path": ["replay", "inspection", "change", "score"],
          "message": "Expected the English placeholders: round, score",
        },
      ],
    })
    await invalid("[replay.inspection]\nchange = \"변경\"")->rejectsWith({
      "issues": [{"path": ["replay", "inspection", "change"], "message": "Expected a table"}],
    })
  },
)
