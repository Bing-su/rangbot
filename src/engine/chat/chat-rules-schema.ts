import { z } from "zod";

import { chatRuleSchema, chatTextMode } from "./chat-rule-schema";

const hostChatRuleSchema = chatRuleSchema.extend({
    mode: z.enum([...chatTextMode.options, "regex"]),
  }),
  // Share the host's list bound with inspectors, e.g. 257 exact echoes cannot be subscribed.
  chatRulesSchema = z.array(hostChatRuleSchema).max(256);

export { chatRulesSchema, hostChatRuleSchema };
