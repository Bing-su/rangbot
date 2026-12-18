type constructor
@module("vite-plus/test") @scope("vi") external stub: (string, constructor) => unit = "stubGlobal"
@module("vite-plus/test") @scope("vi") external restore: unit => unit = "unstubAllGlobals"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"
let failingAudio: constructor = %raw(`(class extends EventTarget {
  paused = false;
  pause() { this.paused = true; }
  async play() {
    this.dispatchEvent(new Event("error"));
    throw new Error("Playback failed");
  }
})`)

afterEach(() => {
  Sound.cancel()
  restore()
})

Vitest.verifyAsync(
  "one failed playback releases the preview and reports both error paths once",
  async () => {
    stub("Audio", failingAudio)
    let errors = ref(0)
    await Sound.play(Info, () => errors := errors.contents + 1, Some("alert"))
    LogTest.equal(errors.contents, 1)
    LogTest.equal(Sound.canPreview(), true)
  },
)
