type result = {status: Null.t<int>, stderr: string}
type options = {cwd: string, encoding: string}
@module("node:child_process")
external spawn: (string, array<string>, options) => result = "spawnSync"
@module("node:process") external node: string = "execPath"
@module("node:path") external resolve: string => string = "resolve"

// Compile against the project's built interfaces without adding invalid modules to the build.
let compile = (directory, expression) =>
  spawn(
    node,
    [
      resolve("node_modules/rescript/cli/bsc.js"),
      "-bs-package-name",
      "rangbot",
      "-bs-package-output",
      "esmodule:.",
      "-I",
      resolve("node_modules/@rescript/runtime/lib/ocaml"),
      "-I",
      resolve("lib/ocaml"),
      "-e",
      "open EncounterDefinition\nlet rule = " ++ expression,
    ],
    {cwd: directory, encoding: "utf8"},
  )

Vitest.verifyAsync(
  "warning inputs follow the binding even for nested choices",
  ImporterTestIo.inTemporaryDirectory(async directory => {
    await ImporterTestIo.write(ImporterTestIo.join(directory, "rescript.json"), "{}")
    let valid = compile(
      directory,
      `[
      enemy("X").cast("cast", ["1234"], Choose(({event}) => callout(event.source))),
      onHeadMarker("mark", One("013E"), Choose(({world, event}) =>
        world.player.matches(event.targetId) ? stack() : Silent)),
      enemy("X").execute("hit", ["1234"], Choose(({world}) => world.player.isTank ? aoe() : Silent)),
      enemy("X").hit("row", ["1234"], Choose(({event}) => callout(event.targetId)), ~condition=isTarget),
      onCast("late", {abilityId: One("1234")}, Choose(({event}) =>
        event.castTimeMs > 0.0 ? callout(event.abilityId) : Silent),
        ~condition=isTarget, ~delayMs=beforeCastEnds(500.0)),
      onGainsEffect("gain", {effectId: One("123")}, Choose(({event}) =>
        event.durationMs > 0.0 ? stack() : Silent), ~condition=isTarget, ~delayMs=beforeExpiry(500.0)),
      onLosesEffect("loss", {effectId: One("123")}, Choose(({event}) => callout(event.effectId))),
      onTether("link", One("0123"), Choose(({event}) => callout(event.source))),
      bindMarker({id:"mark",eventKind:HeadMarker,match:{markerId:One("0123")},
        response:Choose(({event}) => callout(event.markerId))}),
      bindExecution({id:"exec",eventKind:ActionExecution,match:{abilityId:One("1234")},
        response:Choose(({event}) => callout(event.abilityId))}),
    ]`,
    )
    if valid.status->Null.toOption != Some(0) {
      JsError.throwWithMessage(valid.stderr)
    }
    let reject = (expression, expected) => {
      let result = compile(directory, expression)
      LogTest.equal(result.status->Null.toOption, Some(2))
      ImporterTestIo.contains(result.stderr, expected)
    }
    reject(
      `onHeadMarker("mark", One("013E"), Choose(({event}) => callout(event.source)))`,
      "markerInput",
    )
    reject(
      `onHeadMarker("mark", One("013E"), Choose(_ => Choose(_ => interrupt())))`,
      "withoutSource",
    )
    reject(`enemy("X").execute("hit", ["1234"], stack())`, "withoutTarget")
    reject(
      `bindExecution({id:"bad",eventKind:ActionExecution,match:{abilityId:One("1234")},response:stack()})`,
      "withoutTarget",
    )
    reject(
      `bindYell({id:"bad",eventKind:NpcYell,match:{npcNameId:"1234"},response:tankBuster()})`,
      "withoutTarget",
    )
    reject(
      `onCast("bad",{abilityId:One("1234")},aoe(),~delayMs=beforeExpiry(500.0))`,
      "effectEvent",
    )
    reject(
      `onGainsEffect("bad",{effectId:One("123")},aoe(),~delayMs=beforeCastEnds(500.0))`,
      "abilityEvent",
    )
    reject(
      `onLosesEffect("bad",{effectId:One("123")},Choose(({event}) => event.durationMs > 0.0 ? aoe() : Silent))`,
      "effectInput",
    )
  }),
)
