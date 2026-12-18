open BrowserTest
base(BrowserServers.sourceUrl)

verify(
  "reopening a panel retries a failed load",
  withPage(async page => {
    await Page.goto(page, "/tests/browser/deferred-panel.html")
    let toggle = Page.role(page, "button", "Toggle")
    await Page.locate(page, "[role=alert]")->Expect.target->Expect.visible
    await toggle->Locator.click
    await toggle->Locator.click
    await Page.text(page, "Loaded")->Expect.target->Expect.visible
  }),
)
