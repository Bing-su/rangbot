Vitest.verifyAsync("yields past microtasks so the browser can service another task", async () => {
  let completed = ref(false)
  let pending = BrowserTask.yieldToBrowser()->Promise.thenResolve(() => {
    completed := true
  })
  await Promise.resolve()
  LogTest.equal(completed.contents, false)
  await pending
  LogTest.equal(completed.contents, true)
})
