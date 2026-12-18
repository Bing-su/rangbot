type schema<'value>
type parsed<'value> = {success: bool, data: 'value}

@send external parse: (schema<'value>, 'value) => parsed<'value> = "safeParse"
@get external choices: schema<string> => array<string> = "options"

let change = (schema, apply) =>
  value => {
    let parsed = parse(schema, value)
    if parsed.success {
      apply(parsed.data)
    }
  }
