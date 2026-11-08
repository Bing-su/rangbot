import { expect, it } from "vite-plus/test";

import { yieldToBrowser } from "./yield-to-browser";

it("yields past microtasks so the browser can service another task", async () => {
  let completed = false;
  const pending = yieldToBrowser().then(() => {
    completed = true;
    return completed;
  });
  await Promise.resolve();
  expect(completed).toBe(false);
  await pending;
  expect(completed).toBe(true);
}, 5000);
