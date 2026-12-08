$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$node = 'D:\CodexWork\flutter-rk3562\tools\node-v18.20.8-win-x64\node.exe'
$cli = Join-Path $env:APPDATA 'npm\node_modules\aiot-vue-cli\src\cli.js'
python (Join-Path $PSScriptRoot 'prepare-falcon-pilot.py')
if ($LASTEXITCODE -ne 0) { throw 'Failed to stage the pilot' }
Push-Location (Join-Path $root 'build/falcon-pilot')
try {
  & $node $cli -c -q -p
  if ($LASTEXITCODE -ne 0) { throw 'AMR build failed' }
  $file = Get-Item '8001779591038451.0_1_0.amr'
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $zip = [IO.Compression.ZipFile]::OpenRead($file.FullName)
  try {
    foreach ($entry in @('manifest.json','index.js.bin','frame.js.bin','libs/libjsapi_browser.so',
      'assets/wpe-runtime/flutter/lib/libapp.so','assets/wpe-runtime/flutter/data/flutter_assets/assets/pinyin.tsv')) {
      if (-not $zip.GetEntry($entry)) { throw "Missing $entry" }
    }
    $reader = [IO.StreamReader]::new($zip.GetEntry('manifest.json').Open())
    try { $manifest = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    if ($manifest.appid -ne '8001779591038451' -or $manifest.version -ne '0.1.0') { throw 'Unexpected AMR identity' }
  } finally {
    $zip.Dispose()
  }
  $artifact = Join-Path $root ('dist/' + $file.Name)
  Copy-Item -LiteralPath $file.FullName -Destination $artifact -Force
  Get-FileHash -LiteralPath $artifact -Algorithm SHA256
} finally { Pop-Location }

