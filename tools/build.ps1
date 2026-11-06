param(
  [ValidateSet('assembleHap', 'assembleApp')][string]$Task = 'assembleHap',
  [ValidateSet('debug', 'release')][string]$BuildMode = 'debug'
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $env:DEVECO_STUDIO_HOME) { throw 'Set DEVECO_STUDIO_HOME to your DevEco Studio installation.' }
$wrapper = Join-Path $env:DEVECO_STUDIO_HOME 'tools/hvigor/bin/hvigorw.bat'
if (-not (Test-Path -LiteralPath $wrapper)) { throw 'DevEco Studio Hvigor wrapper was not found.' }
$env:JAVA_HOME = Join-Path $env:DEVECO_STUDIO_HOME 'jbr'
$env:Path = (Join-Path $env:JAVA_HOME 'bin') + ';' + $env:Path
if (-not $env:DEVECO_SDK_HOME) { $env:DEVECO_SDK_HOME = Join-Path $env:DEVECO_STUDIO_HOME 'sdk' }
Push-Location $projectRoot
try {
  $ErrorActionPreference = 'Continue'
  if ($Task -eq 'assembleApp') {
    & $wrapper $Task --mode project -p product=default -p "buildMode=$BuildMode" --no-daemon
  } else {
    & $wrapper $Task --mode module -p module=entry@default -p product=default -p "buildMode=$BuildMode" --no-daemon
  }
  if ($LASTEXITCODE -ne 0) { throw 'HarmonyOS build failed.' }
} finally {
  Pop-Location
}
