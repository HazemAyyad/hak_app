param(
    [Parameter(Mandatory = $true)]
    [string]$ApkPath,
    [Parameter(Mandatory = $true)]
    [string]$Aapt2Path
)

$ErrorActionPreference = 'Stop'
$apk = (Resolve-Path -LiteralPath $ApkPath).Path
$aapt2 = (Resolve-Path -LiteralPath $Aapt2Path).Path
$resources = & $aapt2 dump resources $apk
if ($LASTEXITCODE -ne 0) {
    throw "aapt2 could not inspect $apk"
}

# Inspect the packaged APK, not source XML: resource shrinking only affects
# release builds and can remove an alias even when its target still exists.
$required = @(
    'ic_quran_notification',
    'ic_haq_reminder',
    'ic_haq_next_prayer',
    'audio_service_play_arrow',
    'audio_service_pause',
    'audio_service_skip_next',
    'audio_service_skip_previous'
)
foreach ($name in $required) {
    $pattern = '^\s*resource\s+0x[0-9a-f]+\s+drawable/' + [regex]::Escape($name) + '\s*$'
    if (-not ($resources -match $pattern)) {
        throw "Missing notification drawable in APK: $name"
    }
}
Write-Output "Verified all $($required.Count) notification drawables in $apk"
