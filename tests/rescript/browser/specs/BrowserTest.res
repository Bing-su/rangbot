type runner
type callback
type page
type locator
type node
type matcher
type valueMatcher
type pollMatcher
type response
type keyboard
type mouse
type testInfo
type rectangle = {x: float, y: float, width: float, height: float}
type viewport = {width: int, height: int}
@unboxed type name = Label(string) | Pattern(RegExp.t)
type roles = {name?: name, exact?: bool}
type texts = {exact?: bool}
type error = {message: string}
type waitUntil = | @as("domcontentloaded") DomContentLoaded
type navigation = {waitUntil: waitUntil}

@module("@playwright/test") external runner: runner = "test"
@send external configure: (runner, {"baseURL": string}) => unit = "use"
// Playwright discovers its fixtures by reading the JavaScript callback's parameter.
let withPage: (
  page => promise<unit>
) => callback = %raw(`run => async ({ page }) => { await run(page); }`)
let withPageAndInfo: (
  (page, testInfo) => promise<unit>
) => callback = %raw(`run => async ({ page }, info) => { await run(page, info); }`)
@send external outputPath: (testInfo, string) => string = "outputPath"
@module("@playwright/test") external verify: (string, callback) => unit = "test"
let base = url => configure(runner, {"baseURL": url})
@send external onBeforeEach: (runner, callback) => unit = "beforeEach"
let beforeEach = callback => onBeforeEach(runner, callback)
@send external runStep: (runner, string, unit => promise<'value>) => promise<'value> = "step"
let step = (title, run) => runStep(runner, title, run)

module Page = {
  @send external openUrl: (page, string) => promise<response> = "goto"
  @send external openWith: (page, string, navigation) => promise<response> = "goto"
  let goto = async (page, url) => {
    let _ = await openUrl(page, url)
  }
  let gotoWith = async (page, url, options) => {
    let _ = await openWith(page, url, options)
  }
  @send external locate: (page, string) => locator = "locator"
  @send external byRole: (page, string, roles) => locator = "getByRole"
  @send external byText: (page, name, texts) => locator = "getByText"
  @send external label: (page, string) => locator = "getByLabel"
  @send external resize: (page, viewport) => promise<unit> = "setViewportSize"
  @send external onError: (page, @as("pageerror") _, error => unit) => unit = "on"
  @send external evaluate: (page, unit => 'result) => promise<'result> = "evaluate"
  @send external evaluateAsync: (page, unit => promise<'result>) => promise<'result> = "evaluate"
  @send external evaluateWith: (page, 'input => 'result, 'input) => promise<'result> = "evaluate"
  @send external init: (page, unit => unit) => promise<unit> = "addInitScript"
  @send external initWith: (page, 'input => unit, 'input) => promise<unit> = "addInitScript"
  @get external keyboard: page => keyboard = "keyboard"
  @get external mouse: page => mouse = "mouse"
  @send external reload: page => promise<response> = "reload"
  let role = (page, role, label) => byRole(page, role, {name: Label(label)})
  let exactRole = (page, role, label) => byRole(page, role, {name: Label(label), exact: true})
  let text = (page, label) => byText(page, Label(label), {})
  let errorLog = page => {
    let entries = []
    onError(page, error => entries->Array.push(error.message)->ignore)
    entries
  }
}

module Locator = {
  @send external locate: (locator, string) => locator = "locator"
  @send external byRole: (locator, string, roles) => locator = "getByRole"
  @send external byText: (locator, name, texts) => locator = "getByText"
  @send external box: locator => promise<Null.t<rectangle>> = "boundingBox"
  @send external evaluate: (locator, node => 'value) => promise<'value> = "evaluate"
  @send external evaluateAsync: (page, unit => promise<'result>) => promise<'result> = "evaluate"
  @send
  external evaluateWith: (locator, (node, 'data) => 'value, 'data) => promise<'value> = "evaluate"
  @send external click: locator => promise<unit> = "click"
  @send external fill: (locator, string) => promise<unit> = "fill"
  @send external press: (locator, string) => promise<unit> = "press"
  @send external focus: locator => promise<unit> = "focus"
  @send external first: locator => locator = "first"
  @send external visible: locator => promise<bool> = "isVisible"
  @send external scroll: locator => promise<unit> = "scrollIntoViewIfNeeded"
  let role = (locator, role, label) => byRole(locator, role, {name: Label(label)})
  let exactRole = (locator, role, label) => byRole(locator, role, {name: Label(label), exact: true})
  let text = (locator, label) => byText(locator, Label(label), {})
}

module Expect = {
  @module("@playwright/test") external target: locator => matcher = "expect"
  @module("@playwright/test") external value: 'input => valueMatcher = "expect"
  @module("@playwright/test") @scope("expect")
  external poll: (unit => promise<'value>) => pollMatcher = "poll"
  @module("@playwright/test") @scope("expect")
  external containing: array<'value> => unknown = "arrayContaining"
  @get external not: matcher => matcher = "not"
  @get external valueNot: valueMatcher => valueMatcher = "not"
  @send external visible: matcher => promise<unit> = "toBeVisible"
  @send external hidden: matcher => promise<unit> = "toBeHidden"
  @send external checked: matcher => promise<unit> = "toBeChecked"
  @send external enabled: matcher => promise<unit> = "toBeEnabled"
  @send external disabled: matcher => promise<unit> = "toBeDisabled"
  @send external focused: matcher => promise<unit> = "toBeFocused"
  @send external count: (matcher, int) => promise<unit> = "toHaveCount"
  @send external css: (matcher, string, name) => promise<unit> = "toHaveCSS"
  @send external text: (matcher, string) => promise<unit> = "toHaveText"
  @send external containsText: (matcher, string) => promise<unit> = "toContainText"
  @send external attribute: (matcher, string, string) => promise<unit> = "toHaveAttribute"
  @send external hasValue: (matcher, string) => promise<unit> = "toHaveValue"
  @send external equalValue: (valueMatcher, 'value) => unit = "toEqual"
  @send external same: (valueMatcher, 'value) => unit = "toBe"
  @send external contains: (valueMatcher, 'value) => unit = "toContain"
  @send external less: (valueMatcher, float) => unit = "toBeLessThan"
  @send external greater: (valueMatcher, float) => unit = "toBeGreaterThan"
  @send external atLeast: (valueMatcher, 'number) => unit = "toBeGreaterThanOrEqual"
  @send external atMost: (valueMatcher, 'number) => unit = "toBeLessThanOrEqual"
  @get external pollNot: pollMatcher => pollMatcher = "not"
  @send external pollEqual: (pollMatcher, 'value) => promise<unit> = "toEqual"
  @send external pollSame: (pollMatcher, 'value) => promise<unit> = "toBe"
  @send external pollContains: (pollMatcher, 'value) => promise<unit> = "toContain"
  @send external pollContainsEqual: (pollMatcher, 'value) => promise<unit> = "toContainEqual"
  let equal = (actual, expected) => actual->value->equalValue(expected)
}

module Clock = {
  type clock
  type date
  @new external date: string => date = "Date"
  @get external clock: page => clock = "clock"
  @send external begin: clock => promise<unit> = "install"
  @send external beginAt: (clock, {"time": date}) => promise<unit> = "install"
  @send external pause: (clock, date) => promise<unit> = "pauseAt"
  @send external forward: (clock, int) => promise<unit> = "fastForward"
  let install = page => begin(clock(page))
  let advance = (page, duration) => forward(clock(page), duration)
  let freeze = async (page, runningAt, pausedAt) => {
    let clock = clock(page)
    await beginAt(clock, {"time": date(runningAt)})
    await pause(clock, date(pausedAt))
  }
}
