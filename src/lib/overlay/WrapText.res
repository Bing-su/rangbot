type context

type metrics = {width: float}
@send external measure: (context, string) => metrics = "measureText"
@val @scope("Array") external characters: string => array<string> = "from"

let wrapText = (context, text, availableWidth, firstLineInset) => {
  let lines = []
  let current = ref("")
  text
  ->characters
  ->Array.forEach(character => {
    if character == "\n" {
      lines->Array.push(current.contents->String.trimEnd)
      current := ""
    } else {
      let width = availableWidth -. (lines->Array.length == 0 ? firstLineInset : 0.0)
      if current.contents != "" && measure(context, current.contents ++ character).width > width {
        let space = current.contents->String.lastIndexOf(" ")
        if space > 0 && character != " " {
          lines->Array.push(current.contents->String.slice(~start=0, ~end=space))
          current := current.contents->String.slice(~start=space + 1)
        } else {
          lines->Array.push(current.contents->String.trimEnd)
          current := ""
        }
      }
      if current.contents != "" || character != " " {
        current := current.contents ++ character
      }
    }
  })
  if current.contents != "" {
    lines->Array.push(current.contents)
  }
  lines
}
