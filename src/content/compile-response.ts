import type { PostRunContext } from "$src/engine/session/encounter-log-rule";
import { sessionSchemas } from "$src/engine/session/session-schema";
import { z } from "zod";

const callback = z.custom<(context: PostRunContext) => unknown>(
    (value) => typeof value === "function",
  ),
  responseSchema = z.strictObject({
    outputMessages: z.array(sessionSchemas.valuesSchema.keyType).readonly(),
    evaluate: callback,
  }),
  selectionSchema = sessionSchemas.postRunSchema.pick({ alerts: true, diagnostic: true }),
  completionSchema = sessionSchemas.postRunSchema.omit({ alerts: true });

// Lower into the existing decision boundary so a failed completion cannot leak response output.
const compileResponse = (binding: {
  response?: unknown;
  alert?: unknown;
  resolve?: unknown;
  outputId?: unknown;
  postRun?: unknown;
  outputMessages?: readonly string[] | undefined;
}): {
  outputMessages: string[];
  postRun: (context: PostRunContext) => z.input<typeof sessionSchemas.postRunSchema> | null;
} => {
  const response = responseSchema.parse(binding.response);
  if (
    binding.alert !== undefined ||
    binding.resolve !== undefined ||
    binding.outputId !== undefined
  ) {
    throw new Error("A response cannot be combined with alert, resolve or outputId");
  }
  const complete = binding.postRun === undefined ? undefined : callback.parse(binding.postRun),
    explicitMessages = responseSchema.shape.outputMessages.parse(binding.outputMessages ?? []);
  return {
    outputMessages: [...new Set([...response.outputMessages, ...explicitMessages])],
    postRun: (context: PostRunContext) => {
      const selection = selectionSchema.safeParse(response.evaluate(context));
      if (!selection.success) {
        return null;
      }
      const result = complete?.(context),
        completion = completionSchema.safeParse(result === undefined ? {} : result);
      if (!completion.success) {
        return null;
      }
      return {
        ...completion.data,
        ...selection.data,
        diagnostic: selection.data.diagnostic ?? completion.data.diagnostic,
      };
    },
  };
};

export { compileResponse };
