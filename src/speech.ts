const cancel = () => {
    try {
      globalThis.speechSynthesis.cancel();
    } catch {
      // The browser may expose no speech service during shutdown.
    }
  },
  speak = (text: string, language: string, onError: () => void) => {
    try {
      if (
        // TypeScript declares this API unconditionally, but hosts may omit it.
        // oxlint-disable-next-line typescript/no-unnecessary-condition
        globalThis.speechSynthesis === undefined ||
        typeof SpeechSynthesisUtterance !== "function"
      ) {
        onError();
        return;
      }
      // A newer callout replaces older queued speech so it cannot play after the mechanic.
      cancel();
      const utterance = new SpeechSynthesisUtterance(text);
      utterance.lang = language;
      utterance.addEventListener("error", (event) => {
        if (event.error !== "canceled" && event.error !== "interrupted") {
          onError();
        }
      });
      globalThis.speechSynthesis.speak(utterance);
    } catch {
      onError();
    }
  },
  speech = { cancel, speak };

export default speech;
