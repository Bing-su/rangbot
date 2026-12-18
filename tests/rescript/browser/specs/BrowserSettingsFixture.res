open BrowserTest

let chooseSetting = async (page, label, option) => {
  await Page.exactRole(page, "combobox", label)->Locator.click
  await Page.exactRole(page, "option", option)->Locator.click
}
