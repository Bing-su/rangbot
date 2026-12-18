let change = (schema, apply) =>
  value => ZodSchema.safeParse(schema, value).data->Option.forEach(apply)
