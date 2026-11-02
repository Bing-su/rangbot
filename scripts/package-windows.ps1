# Build an experimental, revisioned bundle; never copy ACT or a WebView2 user profile.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ActAssembly
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    $actPath = (Resolve-Path -LiteralPath $ActAssembly).Path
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
    $bundle = Join-Path $output 'cactbot3-experimental'
    New-Item -ItemType Directory -Path $bundle -Force | Out-Null
    & dotnet build spikes/act-host/Cactbot3.ActSpike.csproj -c Release "-p:ActAssembly=$actPath" --output $build
    if ($LASTEXITCODE -ne 0) { throw 'ACT host build failed.' }

    foreach ($file in @('Cactbot3.ActSpike.dll', 'Microsoft.Web.WebView2.Core.dll', 'Microsoft.Web.WebView2.WinForms.dll')) {
        Copy-Item -LiteralPath (Join-Path $build $file) -Destination $bundle
    }
    foreach ($directory in @('web', 'runtimes')) {
        Copy-Item -LiteralPath (Join-Path $build $directory) -Destination $bundle -Recurse
    }
    if (!(Test-Path -LiteralPath (Join-Path $bundle 'web/index.html'))) { throw 'Missing web application.' }
    if (@(Get-ChildItem (Join-Path $bundle 'runtimes') -Filter WebView2Loader.dll -Recurse).Count -eq 0) {
        throw 'Missing native WebView2 loader.'
    }
    Copy-Item LICENSE.md -Destination $bundle
    Copy-Item docs/licenses -Destination $bundle -Recurse
    Copy-Item docs/windows-validation.md -Destination (Join-Path $bundle 'WINDOWS-VALIDATION.md')
    Copy-Item docs/content-provenance.md -Destination (Join-Path $bundle 'CONTENT-PROVENANCE.md')
    Copy-Item docs/windows-host-spike.md -Destination (Join-Path $bundle 'WINDOWS-HOST.md')

    # Hash payload bytes before archiving, e.g. to distinguish stale web assets from a new DLL.
    $files = @(Get-ChildItem $bundle -File -Recurse | Sort-Object FullName | ForEach-Object {
        @{ path = $_.FullName.Substring($bundle.Length + 1).Replace('\', '/'); sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
    })
    @{
        revision = $revision
        status = 'experimental-unverified-on-windows'
        actVersion = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($actPath).FileVersion
        files = $files
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $bundle 'manifest.json') -Encoding UTF8
    $archive = Join-Path $output "cactbot3-experimental-$revision.zip"
    Compress-Archive -Path (Join-Path $bundle '*') -DestinationPath $archive
    Get-FileHash -LiteralPath $archive -Algorithm SHA256
    Write-Output $archive
}
finally {
    Pop-Location
}
