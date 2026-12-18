Vitest.verifyAsync("late audio failures cannot overwrite a newer diagnostic attempt", async () => {
  let callbacks = []
  let model = DiagnosticController.create({
    observations: () => LiveConnection.initialObservations,
    timelineSize: () => None,
    frame: () => JsError.throwWithMessage("Unexpected canvas request"),
    preview: async (_, report) => {
      callbacks->Array.push(report)->ignore
      report(Manual, "SOUND_REQUESTED")
    },
  })
  await model.executeDiagnostic(Some(Audio))
  let run = () => model.getSnapshot().runs->Array.get(0)->Option.getOrThrow
  let runId = run().runId
  let sound = () =>
    run().results->Array.find(result => result.testId == "audio.sound")->Option.getOrThrow
  await model.previewDiagnostic(runId, Sound)
  await model.previewDiagnostic(runId, Sound)
  let fail = index => {
    let callback = callbacks->Array.get(index)->Option.getOrThrow
    callback(DiagnosticController.Failed, "SOUND_ERROR")
  }
  fail(0)
  LogTest.equal(sound().code, "SOUND_REQUESTED")
  fail(1)
  LogTest.equal(sound().code, "SOUND_ERROR")
  await model.previewDiagnostic(runId, Sound)
  model.confirmDiagnosticAction(runId, sound())
  fail(2)
  LogTest.equal(sound().code, "USER_CONFIRMED")
})
