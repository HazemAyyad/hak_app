param(
    [string]$Java = 'C:/Program Files/Android/Android Studio/jbr/bin/java.exe',
    [string]$AndroidJar = 'C:/Users/Hazem/AppData/Local/Android/Sdk/platforms/android-36/android.jar',
    [string]$FlutterJar = 'C:/src/flutter/bin/cache/artifacts/engine/android-x64/flutter.jar',
    [string]$GradleCache = 'C:/Users/Hazem/.gradle/caches/modules-2/files-2.1'
)
$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path $PSScriptRoot -Parent
Push-Location $taskRoot
try {
    function Find-TaskJar([string]$relative) {
        $taskJar = rg --files (Join-Path $GradleCache $relative) -g '*.jar' | Select-Object -First 1
        if (!$taskJar) { throw "Required cached jar missing: $relative. This check does not install dependencies." }
        return $taskJar
    }
    $taskCompiler = @(
        Find-TaskJar 'org.jetbrains.kotlin/kotlin-compiler-embeddable/2.2.20'
        Find-TaskJar 'org.jetbrains.kotlin/kotlin-stdlib/2.2.20'
        Find-TaskJar 'org.jetbrains.kotlin/kotlin-script-runtime/2.2.20'
        Find-TaskJar 'org.jetbrains.kotlin/kotlin-reflect/1.6.10'
        Find-TaskJar 'org.jetbrains.kotlinx/kotlinx-coroutines-core-jvm/1.8.0'
        Find-TaskJar 'org.jetbrains/annotations/13.0'
    ) -join ';'
    New-Item -ItemType Directory -Force -Path build/p08-native-check | Out-Null
    $taskCoreAar = rg --files (Join-Path $GradleCache 'androidx.core/core/1.16.0') -g '*.aar' | Select-Object -First 1
    if (!$taskCoreAar) { throw 'Required cached AndroidX Core dependency is missing.' }
    $taskCoreJar = Join-Path $taskRoot 'build/p08-native-check/androidx-core.jar'
    $taskCoreArchive = [IO.Compression.ZipFile]::OpenRead($taskCoreAar)
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($taskCoreArchive.GetEntry('classes.jar'), $taskCoreJar, $true)
    } finally { $taskCoreArchive.Dispose() }
    $taskAltitudeAar = Get-ChildItem -Path (Join-Path $GradleCache 'androidx.core/core-location-altitude/1.0.1') -Recurse -Filter '*.aar' |
        Select-Object -First 1 -ExpandProperty FullName
    if (!$taskAltitudeAar) { throw 'Build Android once to restore the sea-level altitude dependency.' }
    $taskAltitudeJar = Join-Path $taskRoot 'build/p08-altitude.jar'
    $taskAltitudeArchive = [IO.Compression.ZipFile]::OpenRead($taskAltitudeAar)
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($taskAltitudeArchive.GetEntry('classes.jar'), $taskAltitudeJar, $true)
    } finally { $taskAltitudeArchive.Dispose() }
    $taskRJar = Get-ChildItem -Path (Join-Path $taskRoot 'build/app/intermediates/compile_and_runtime_not_namespaced_r_class_jar/*/process*Resources/R.jar') |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
    if (!$taskRJar) { throw 'Build a local Android variant first to generate the current resource IDs.' }
    $taskTarget = @(
        $taskCoreJar
        $taskAltitudeJar
        Find-TaskJar 'org.json/json/20180813'
        $AndroidJar
        $FlutterJar
        Join-Path $taskRoot 'build/audio_service/intermediates/compile_library_classes_jar/debug/bundleLibCompileToJarDebug/classes.jar'
        $taskRJar
        Find-TaskJar 'org.jetbrains.kotlin/kotlin-stdlib/2.2.20'
        Find-TaskJar 'androidx.lifecycle/lifecycle-common-jvm/2.8.7'
        Find-TaskJar 'androidx.annotation/annotation-jvm/1.9.1'
    ) -join ';'
    New-Item -ItemType Directory -Force -Path build/p08-native-check | Out-Null
    # Reuse the newest generated IDs and compile every native feature dependency.
    $taskSources = Get-ChildItem -LiteralPath 'android/app/src/main/kotlin/com/haqfoundation/haq_app' -Filter '*.kt' |
        Select-Object -ExpandProperty FullName
    & $Java -cp $taskCompiler org.jetbrains.kotlin.cli.jvm.K2JVMCompiler -no-stdlib -no-reflect -jvm-target 17 `
        -classpath $taskTarget -d build/p08-native-check/classes `
        @taskSources `
        test/native/HaqReminderScheduleChecks.kt
    if ($LASTEXITCODE -ne 0) { throw 'Native source check failed.' }
    $taskRuntime = (Join-Path $taskRoot 'build/p08-native-check/classes') + ';' + $taskTarget
    & $Java -cp $taskRuntime com.haqfoundation.haq_app.HaqReminderScheduleChecksKt
    if ($LASTEXITCODE -ne 0) { throw 'Native scheduling checks failed.' }
} finally { Pop-Location }
