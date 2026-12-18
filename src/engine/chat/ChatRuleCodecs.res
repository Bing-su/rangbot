open ZodSchema

type mode = | @as("exact") Exact | @as("prefix") Prefix | @as("suffix") Suffix
type hostMode = | ...mode | @as("regex") Regex
type rule = {code: string, mode: mode, text: string}
type hostRule = {code: string, mode: hostMode, text: string}

let modes: array<mode> = [Exact, Prefix, Suffix]
let chatTextMode = enumeration(modes)
let chatText = text()->minText(1)->limitText(256)
// The same lexical and count limits apply in the web inspector and in the C# input filter.
let chatRuleSchema: t<rule> = strict({
  "code": text()
  ->minText(1)
  ->limitText(8)
  ->matchText(HexFields.hexDigits)
  ->transform(String.toUpperCase),
  "mode": chatTextMode,
  "text": chatText,
})
external hostMode: mode => hostMode = "%identity"
let hostChatRuleSchema: t<hostRule> = chatRuleSchema->extend({
  "mode": enumeration(modes->Array.map(hostMode)->Array.concat([Regex])),
})
let chatRulesSchema = hostChatRuleSchema->array->maxItems(256)
