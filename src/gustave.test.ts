/* oxlint-disable no-magic-numbers, one-var -- Literal cases and separate fixtures make contract failures clear. */
import { spec } from "gustave";
import { describe, expect, it } from "vite-plus/test";

describe("gustave integration", () => {
  it("checks preconditions and postconditions around a typed function", () => {
    const increment = spec<(value: number) => number>()
      .named("increment")
      .require({ positive: (value) => value > 0 })
      .ensure({ increased: ({ args, result }) => result > args[0] })
      .do((value) => value + 1);
    const brokenIncrement = spec<(value: number) => number>()
      .named("brokenIncrement")
      .ensure({ increased: ({ args, result }) => result > args[0] })
      .do((value) => value);

    expect(increment(1)).toBe(2);
    expect(() => increment(0)).toThrow(/precondition.*positive/i);
    expect(() => brokenIncrement(1)).toThrow(/postcondition.*increased/i);
  });

  it("checks the resolved value of an asynchronous function", async () => {
    const brokenIncrement = spec<(value: number) => Promise<number>>()
      .ensure({ increased: ({ args, result }) => result > args[0] })
      .do(async (value) => Promise.resolve(value));

    await expect(brokenIncrement(1)).rejects.toThrow(/postcondition.*increased/i);
  });
});
