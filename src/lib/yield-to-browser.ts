// A browser task boundary allows pending layout/input to run; a resolved promise only yields a microtask.
const yieldToBrowser = async (): Promise<void> =>
  new Promise((resolve) => {
    const channel = new MessageChannel();
    channel.port1.addEventListener(
      "message",
      () => {
        channel.port1.close();
        channel.port2.close();
        resolve();
      },
      { once: true },
    );
    channel.port1.start();
    channel.port2.postMessage(null);
  });

export { yieldToBrowser };
