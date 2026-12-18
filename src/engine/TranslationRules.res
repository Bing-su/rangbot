module Catalog = ContentCatalog
type rule = {key: string, pattern: RegExp.t, alternatives: array<string>, replacement: string}
type conflict = {
  input: int,
  first: string,
  second: string,
  firstAlternative: int,
  secondAlternative: int,
}
type alternative = {firstAlternative: int, secondAlternative: int}
type result = {matched: bool, text: string}
type kind = | @as("timeline") Timeline | @as("names") Names
type regexMatch = {groups?: dict<option<string>>, length: int}
type indexedRule = {rule: rule, index: int}

@new external regex: (string, string) => RegExp.t = "RegExp"
@get external source: RegExp.t => string = "source"
@set external setIndex: (RegExp.t, int) => unit = "lastIndex"
@send external exec: (RegExp.t, string) => Null.t<regexMatch> = "exec"
@send external replaceText: (string, RegExp.t, string) => string = "replace"
@send external allMatches: (string, RegExp.t) => Iterator.t<array<string>> = "matchAll"
@val @scope("Object") external own: (dict<'value>, string) => bool = "hasOwn"

let escape = text => replaceText(text, /[.*+?^${}()|[\]\\]/g, "\\$&")
let wholePattern = authored => {
  // Validate the original source before adding wrapper brackets.
  let pattern = regex(authored, "i")
  regex("^(?:" ++ source(pattern) ++ ")(?![\\s\\S])", "i")
}

let validateReplacement = (pattern, replacement) => {
  if replacement->String.includes("$") {
    // The empty alternative exposes capture metadata independently of game input.
    let patternSource = source(pattern)
    let captures = exec(regex("(?:" ++ patternSource ++ ")|", "i"), "")->Null.toOption
    let count = captures->Option.mapOr(0, result => result.length - 1)
    let validNamed = name =>
      captures
      ->Option.flatMap(result => result.groups)
      ->Option.mapOr(false, groups => own(groups, name))
    replacement
    ->allMatches(/\$(\$|&|`|'|<[^>]*>|\d{1,2})/g)
    ->Array.fromIterator
    ->Array.forEach(token => {
      let reference = token->Array.get(1)->Option.getOr("")
      let invalid = if reference->String.startsWith("<") {
        !validNamed(reference->String.slice(~start=1, ~end=-1))
      } else {
        switch Int.fromString(reference) {
        | Some(index) =>
          // JavaScript reads $12 as capture 1 and literal 2 when capture 12 is absent.
          let shorter = index / 10
          index == 0 || (index > count && (shorter == 0 || shorter > count))
        | None => false
        }
      }
      if invalid {
        JsError.throwWithMessage(
          "Unknown replacement capture " ++
          token->Array.get(0)->Option.getOr("") ++
          " in " ++
          patternSource,
        )
      }
    })
  }
}

type prepare = (array<(string, Catalog.translation)>, kind, option<string => string>) => array<rule>
let prepare: prepare = (entries, kind, resolve) =>
  entries->Array.map(((key, value)) => {
    let pattern = regex(key, "gi")
    let alternatives = Catalog.alternatives(value)->Array.map(resolve->Option.getOr(text => text))
    alternatives->Array.forEach(validateReplacement(pattern, _))
    let replacement = if kind == Names && alternatives->Array.length > 1 {
      "(?:" ++ alternatives->Array.map(item => "(?:" ++ item ++ ")")->Array.join("|") ++ ")"
    } else {
      alternatives->Array.get(0)->Option.getOr("")
    }
    {
      alternatives: kind == Names ? [replacement] : alternatives,
      key,
      pattern,
      replacement,
    }
  })

let replace = (source, rules) => {
  let text = ref(source)
  let matched = ref(false)
  rules->Array.forEach(rule => {
    setIndex(rule.pattern, 0)
    if !matched.contents {
      matched := RegExp.test(rule.pattern, text.contents)
    }
    text := replaceText(text.contents, rule.pattern, rule.replacement)
  })
  {matched: matched.contents, text: text.contents}
}

let compareOrder = (source, first, second) => {
  let conflicts = []
  first.alternatives->Array.forEachWithIndex((firstValue, firstAlternative) => {
    second.alternatives->Array.forEachWithIndex((secondValue, secondAlternative) => {
      let forward =
        source->replaceText(first.pattern, firstValue)->replaceText(second.pattern, secondValue)
      let reverse =
        source->replaceText(second.pattern, secondValue)->replaceText(first.pattern, firstValue)
      if forward != reverse {
        conflicts->Array.push({firstAlternative, secondAlternative})->ignore
      }
    })
  })
  conflicts
}

let inspect = (inputs, rules) => {
  let conflicts = []
  let indexed: array<indexedRule> = rules->Array.mapWithIndex((rule, index) => {rule, index})
  inputs->Array.forEachWithIndex((source, input) => {
    let states = Set.fromArray([source])
    let current = ref(source)
    rules->Array.forEach(rule => {
      current := replaceText(current.contents, rule.pattern, rule.replacement)
      states->Set.add(current.contents)->ignore
    })
    states->Set.forEach(state => {
      // Patterns that both miss this state cannot interact in either order.
      let matching = indexed->Array.filter(
        ({rule}) => {
          setIndex(rule.pattern, 0)
          RegExp.test(rule.pattern, state)
        },
      )
      let matched = Set.fromArray(matching)
      indexed->Array.forEach(
        first => {
          let candidates =
            matched->Set.has(first)
              ? indexed->Array.slice(~start=first.index + 1)
              : matching->Array.filter(second => second.index > first.index)
          candidates->Array.forEach(
            second => {
              compareOrder(state, first.rule, second.rule)->Array.forEach(
                pair => {
                  conflicts
                  ->Array.push({
                    firstAlternative: pair.firstAlternative,
                    secondAlternative: pair.secondAlternative,
                    first: first.rule.key,
                    input,
                    second: second.rule.key,
                  })
                  ->ignore
                },
              )
            },
          )
        },
      )
    })
  })
  conflicts
}

type inspect = (array<string>, array<rule>) => array<conflict>
type replace = (string, array<rule>) => result
type api = {
  escape: string => string,
  inspect: inspect,
  prepare: prepare,
  replace: replace,
  wholePattern: string => RegExp.t,
}
let translationRules: api = {escape, inspect, prepare, replace, wholePattern}
