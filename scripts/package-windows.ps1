# Build an experimental, revisioned bundle; never copy ACT or a WebView2 user profile.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    $revision = (& git rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Cannot determine the source revision.' }
    $dirty = & git status --porcelain
    if ($LASTEXITCODE -ne 0 -or $dirty) { throw 'Commit source changes before packaging.' }

    # Fail each native command explicitly, including in Windows PowerShell 5.1.
    & bun install --frozen-lockfile
    if ($LASTEXITCODE -ne 0) { throw 'Dependency installation failed.' }
    foreach ($task in @('check', 'test', 'test:browser', 'build', 'check:dotnet')) {
        & bun run $task
        if ($LASTEXITCODE -ne 0) { throw "Validation failed: $task" }
    }

    $output = Join-Path $root "artifacts/windows/$revision"
    if (Test-Path -LiteralPath $output) { throw "Output already exists: $output" }
    $build = Join-Path $output 'build'
    $bundle = Join-Path $output 'rangbot-experimental'
    New-Item -ItemType Directory -Path $bundle -Force | Out-Null
    & dotnet build src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj -c Release --output $build
    if ($LASTEXITCODE -ne 0) { throw 'ACT host build failed.' }
    $actReferenceVersion = (& dotnet msbuild src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj -getProperty:ActReferenceVersion).Trim()
    if ($LASTEXITCODE -ne 0 -or !$actReferenceVersion) { throw 'Cannot determine the ACT reference version.' }

    # Leave exactly one DLL at the ZIP root for ACT's plugin picker.
    Copy-Item -LiteralPath (Join-Path $build 'Rangbot.ActPlugin.dll') -Destination $bundle
    $webView = Join-Path $bundle 'webview2'
    New-Item -ItemType Directory -Path $webView | Out-Null
    foreach ($dependency in @('Microsoft.Web.WebView2.Core.dll', 'Microsoft.Web.WebView2.WinForms.dll', 'runtimes')) {
        Copy-Item -LiteralPath (Join-Path $build $dependency) -Destination $webView -Recurse
    }
    foreach ($architecture in @('win-x64', 'win-x86', 'win-arm64')) {
        if (!(Test-Path -LiteralPath (Join-Path $webView "runtimes/$architecture/native/WebView2Loader.dll"))) {
            throw "Missing native WebView2 loader for $architecture."
        }
    }
    Copy-Item -LiteralPath (Join-Path $build 'web') -Destination $bundle -Recurse
    if (!(Test-Path -LiteralPath (Join-Path $bundle 'web/index.html'))) { throw 'Missing web application.' }
    Copy-Item LICENSE.md -Destination $bundle
    Copy-Item docs/licenses -Destination $bundle -Recurse
    Copy-Item docs/windows-validation.md -Destination (Join-Path $bundle 'WINDOWS-VALIDATION.md')
    Copy-Item docs/content-provenance.md -Destination (Join-Path $bundle 'CONTENT-PROVENANCE.md')
    Copy-Item docs/windows-act-plugin.md -Destination (Join-Path $bundle 'WINDOWS-HOST.md')

    # Hash payload bytes before archiving, e.g. to distinguish stale web assets from a new DLL.
    $files = @(Get-ChildItem $bundle -File -Recurse | Sort-Object FullName | ForEach-Object {
        @{ path = $_.FullName.Substring($bundle.Length + 1).Replace('\', '/'); sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
    })
    @{
        revision = $revision
        status = 'experimental-unverified-on-windows'
        actReferenceVersion = $actReferenceVersion
        files = $files
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $bundle 'manifest.json') -Encoding UTF8
    $archive = Join-Path $output "rangbot-experimental-$revision.zip"
    Compress-Archive -Path (Join-Path $bundle '*') -DestinationPath $archive
    Get-FileHash -LiteralPath $archive -Algorithm SHA256
    Write-Output $archive
}
finally {
    Pop-Location
}
