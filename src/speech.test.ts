import { afterEach, expect, it, vi } from "vite-plus/test";

import { speech } from "./speech";

vi.setConfig({ testTimeout: 5000 });

afterEach(() => {
  speech.cancel();
  vi.restoreAllMocks();
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

it("does not start an announcement after its validity expires during voice startup", () => {
  vi.useFakeTimers();
  const now = vi.spyOn(performance, "now").mockReturnValue(0),
    speak = vi.fn<(utterance: SpeechSynthesisUtterance) => void>(),
    cancel = vi.fn<() => void>(),
    onError = vi.fn<() => void>(),
    onStatus = vi.fn<(status: string) => void>();
  vi.stubGlobal("SpeechSynthesisUtterance", EventTarget);
  vi.stubGlobal("speechSynthesis", { speak, cancel });
  speech.speak("Outdated callout", "en", { onError, onStatus, owner: "old", expiresAt: 1000 });
  now.mockReturnValue(1500);
  speak.mock.calls[0]?.[0].dispatchEvent(new Event("start"));
  expect(cancel).toHaveBeenCalledOnce();
  expect(onStatus).toHaveBeenLastCalledWith("expired");
  expect(onError).not.toHaveBeenCalled();
});

it("expires a pending voice startup at its deadline and continues the next valid callout", () => {
  vi.useFakeTimers();
  const now = vi.spyOn(performance, "now").mockReturnValue(0),
    speak = vi.fn<(utterance: SpeechSynthesisUtterance) => void>(),
    onError = vi.fn<() => void>(),
    onStatus = vi.fn<(status: string) => void>();
  vi.stubGlobal("SpeechSynthesisUtterance", EventTarget);
  vi.stubGlobal("speechSynthesis", { speak, cancel: vi.fn<() => void>() });
  speech.speak("Old", "en", { onError, onStatus, owner: "old", expiresAt: 1000 });
  speech.speak("Next", "en", { onError, owner: "next", expiresAt: 5000 });
  now.mockReturnValue(1000);
  vi.advanceTimersByTime(1000);
  expect(onStatus).toHaveBeenLastCalledWith("expired");
  expect(speak).toHaveBeenCalledTimes(2);
  expect(onError).not.toHaveBeenCalled();
});

it("drops expired queued speech and removes only a retracted owner's pending callout", () => {
  const speak = vi.fn<(utterance: SpeechSynthesisUtterance) => void>(),
    onError = vi.fn<() => void>(),
    onStatus = vi.fn<(status: string) => void>();
  vi.stubGlobal("SpeechSynthesisUtterance", EventTarget);
  vi.stubGlobal("speechSynthesis", { cancel: vi.fn<() => void>(), speak });
  speech.speak("First", "en", { onError, owner: "first" });
  speech.speak("Expired", "en", { onError, onStatus, owner: "expired", expiresAt: 0 });
  speech.speak("Retracted", "en", { onError, owner: "retracted" });
  speech.speak("Last", "en", { onError, owner: "last" });
  speech.cancelOwner("retracted");
  speak.mock.calls[0]?.[0].dispatchEvent(new Event("end"));
  expect(speak).toHaveBeenCalledTimes(2);
  expect(onStatus).toHaveBeenLastCalledWith("expired");
  expect(onError).not.toHaveBeenCalled();
});

it("reports a speech service that never starts instead of silently losing the request", () => {
  vi.useFakeTimers();
  const onError = vi.fn<() => void>(),
    onStatus = vi.fn<(status: string) => void>();
  vi.stubGlobal("SpeechSynthesisUtterance", EventTarget);
  vi.stubGlobal("speechSynthesis", {
    cancel: vi.fn<() => void>(),
    speak: vi.fn<(utterance: SpeechSynthesisUtterance) => void>(),
  });
  speech.speak("Callout", "en", { onError, onStatus, owner: "callout" });
  vi.advanceTimersByTime(3000);
  expect(onError).toHaveBeenCalledOnce();
  expect(onStatus).toHaveBeenLastCalledWith("failed");
});

it("plays consecutive callouts in order without cancelling the earlier one", () => {
  const cancel = vi.fn<() => void>(),
    speak = vi.fn<(utterance: SpeechSynthesisUtterance) => void>();
  vi.stubGlobal("SpeechSynthesisUtterance", EventTarget);
  vi.stubGlobal("speechSynthesis", { cancel, speak });
  speech.speak("First", "en", { onError: vi.fn<() => void>(), owner: "first" });
  speech.speak("Second", "en", { onError: vi.fn<() => void>(), owner: "second" });
  expect(cancel).not.toHaveBeenCalled();
  expect(speak).toHaveBeenCalledTimes(1);
  speak.mock.calls[0]?.[0].dispatchEvent(new Event("end"));
  expect(speak).toHaveBeenCalledTimes(2);
});

it("cancels the requested owner and continues other queued alerts", () => {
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
  expect(cancel).toHaveBeenCalledTimes(1);
  speech.cancelOwner("right");
  speech.cancelOwner("right");
  expect(cancel).toHaveBeenCalledTimes(2);
});
