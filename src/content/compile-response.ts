import type { PostRunContext } from "$src/engine/session/encounter-log-rule";
import { sessionSchemas } from "$src/engine/session/session-schema";
import { z } from "zod";

type ResponseDecision = z.input<typeof sessionSchemas.postRunSchema>;

interface CompiledResponse {
  postRun: (context: PostRunContext) => ResponseDecision | null;
}

const callable = z.function(),
  callback = z.custom<(context: PostRunContext) => ResponseDecision | null | undefined>(
    (value) => callable.safeParse(value).success,
  ),
  responseSchema = z.strictObject({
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
}): CompiledResponse => {
  const response = responseSchema.parse(binding.response);
  if (
    binding.alert !== undefined ||
    binding.resolve !== undefined ||
    binding.outputId !== undefined
  ) {
    throw new Error("A response cannot be combined with alert, resolve or outputId");
  }
  const complete = binding.postRun === undefined ? undefined : callback.parse(binding.postRun);
  return {
    postRun: (context) => {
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
