type versions = {
  pluginVersion: Nullable.t<string>,
  actVersion: Nullable.t<string>,
  gameBuild: Nullable.t<string>,
  region: Nullable.t<string>,
}

@react.component
let make = (~versions: option<versions>, ~text: string => string, ~load: unit => unit) => {
  let missingLabel = text("diagnostics.result.unavailable")
  let version = value => React.string(value->Nullable.toOption->Option.getOr(missingLabel))
  <BaseAccordion.Root
    onValueChange={items => {
      if items->Array.includes("versions") {
        load()
      }
    }}
  >
    <BaseAccordion.Item value="versions">
      <BaseAccordion.Header render={<h3 />}>
        <BaseAccordion.Trigger
          className="group flex w-full items-center justify-between rounded-md py-4 text-left text-sm font-medium outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring"
        >
          {React.string(text("info.versions"))}
          <span
            ariaHidden=true
            className="mr-1 size-2 rotate-45 border-r border-b text-muted-foreground group-data-panel-open:rotate-[225deg]"
          />
        </BaseAccordion.Trigger>
      </BaseAccordion.Header>
      <BaseAccordion.Panel className="pb-4 text-sm">
        {switch versions {
        | None => <p role="status"> {React.string(text("diagnostics.result.pending"))} </p>
        | Some(versions) =>
          <>
            <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2">
              <dt> {React.string("Rangbot")} </dt>
              <dd> {version(versions.pluginVersion)} </dd>
              <dt> {React.string("ACT")} </dt>
              <dd> {version(versions.actVersion)} </dd>
              <dt> {React.string("FFXIV")} </dt>
              <dd>
                {version(versions.gameBuild)}
                {versions.region
                ->Nullable.toOption
                ->Option.map(region => React.string(" " ++ region))
                ->Option.getOr(React.null)}
              </dd>
            </dl>
            {if (
              [versions.pluginVersion, versions.actVersion, versions.gameBuild]->Array.some(value =>
                value->Nullable.toOption->Option.getOr("") == ""
              )
            ) {
              <p className="mt-3 text-sm text-muted-foreground">
                {React.string(text("info.versionsUnavailable"))}
              </p>
            } else {
              React.null
            }}
          </>
        }}
      </BaseAccordion.Panel>
    </BaseAccordion.Item>
  </BaseAccordion.Root>
}
