type matcher
type options = {timeout: int}

@module("vite-plus/test")
external test: (string, options, unit => unit) => unit = "it"
@module("vite-plus/test")
external testAsync: (string, options, unit => promise<unit>) => unit = "it"
@module("vite-plus/test")
external expect: 'actual => matcher = "expect"
@send external equal: (matcher, 'expected) => unit = "toEqual"
@send external matches: (matcher, 'expected) => unit = "toMatchObject"

let verify = (name, check) => test(name, {timeout: 5000}, check)
let verifyAsync = (name, check) => testAsync(name, {timeout: 5000}, check)
