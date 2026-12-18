[(8000.0, 5000.0), (3000.0, 0.0), (1000.0, 0.0), (0.0, 0.0)]->Array.forEach(((
  duration,
  expected,
)) =>
  Vitest.verify(
    `warns three seconds before ${EncounterDriver.text(duration)} ms, clamped to receipt`,
    () => {
      LogTest.equal(
        ReactionTiming.beforeEffectExpires(3000.0)({event: {durationMs: duration}}),
        expected,
      )
      LogTest.equal(
        ReactionTiming.beforeCastEnds(3000.0)({event: {castTimeMs: duration}}),
        expected,
      )
    },
  )
)
