import { afterEach, expect, it, vi } from "vite-plus/test";

import { speech } from "./speech";

vi.setConfig({ testTimeout: 5000 });

afterEach(() => {
  vi.unstubAllGlobals();
});

it("cancels only the active utterance owned by the retracted alert", () => {
  const cancel = vi.fn<() => void>(),
    onError = vi.fn<() => void>();
  vi.stubGlobal("SpeechSynthesisUtterance", EventTarget);
  vi.stubGlobal("speechSynthesis", {
    cancel,
    speak: vi.fn<(utterance: SpeechSynthesisUtterance) => void>(),
  });
  speech.speak("Left", "en", { onError, owner: "left" });
  speech.speak("Right", "en", { onError, owner: "right" });
  speech.cancelOwner("left");
  expect(cancel).toHaveBeenCalledTimes(2);
  speech.cancelOwner("right");
  speech.cancelOwner("right");
  expect(cancel).toHaveBeenCalledTimes(3);
});
