import { z } from "zod";

import { chatRuleSchema } from "./chat-rule-schema";

const hostChatRuleSchema = chatRuleSchema.extend({
    mode: z.enum([...chatRuleSchema.shape.mode.options, "regex"]),
  }),
  // Share the host's list bound with inspectors, e.g. 257 exact echoes cannot be subscribed.
  chatRulesSchema = z.array(hostChatRuleSchema).max(256);

export { chatRulesSchema, hostChatRuleSchema };
