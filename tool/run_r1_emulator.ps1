param(
    [ValidatePattern('^[a-zA-Z0-9._-]+$')]
    [string]$Serial = 'emulator-5554',
    [switch]$Physical,
    [ValidateSet('Store', 'Media', 'Frames', 'App')]
    [string]$Mode = 'Store'
)

$ErrorActionPreference = 'Stop'
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
$adb = Join-Path $sdk 'platform-tools\adb.exe'
$package = 'com.varian.canvas.r1qa'

function Invoke-VarianAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE -ne 0) { throw "ADB failed on $Serial" }
}

function Start-VarianActivity([string]$Route) {
    Invoke-VarianAdb shell am start -S -W -n "$package/com.varian.canvas.MainActivity" --es route $Route
}

function Wait-VarianProbe([string]$Marker) {
    $processId = Invoke-VarianAdb shell pidof $package
    $deadline = (Get-Date).AddMinutes(8)
    do {
        Start-Sleep -Seconds 3
        $events = Invoke-VarianAdb logcat -d "--pid=$processId" -s flutter |
            Select-String 'R1_|R0_CANVAS|Unhandled Exception'
        if ($events -match 'R1_FAILED|R1_MEDIA FAIL|Unhandled Exception') {
            throw ($events -join [Environment]::NewLine)
        }
        if ($events -match $Marker) {
            if ($Physical -and !($events -match 'R1_ANDROID mode=profile')) {
                throw 'Missing Android profile marker'
            }
            return $events
        }
        if ((Invoke-VarianAdb shell pidof $package) -ne $processId) {
            throw 'Probe exited before completion'
        }
    } while ((Get-Date) -lt $deadline)
    throw "Timed out waiting for $Marker"
}

$isEmulator = "$(Invoke-VarianAdb shell getprop ro.kernel.qemu)".Trim() -eq '1'
if ($Physical) {
    if (!$PSBoundParameters.ContainsKey('Serial') -or $Serial -like 'emulator-*' -or $isEmulator -or
        "$(Invoke-VarianAdb shell getprop ro.boot.qemu)".Trim() -eq '1') {
        throw 'Specify the USB serial of a physical QA phone'
    }
    if ("$(Invoke-VarianAdb get-serialno)".Trim() -ne $Serial) { throw 'Unexpected device' }
} elseif ($Serial -notmatch '^emulator-[0-9]+$' -or !$isEmulator) {
    throw 'Expected an Android emulator'
}
if (!((Invoke-VarianAdb shell pm path $package) -match '^package:')) {
    throw 'Install the isolated R1 QA package first'
}
switch ($Mode) {
    'Store' {
        Start-VarianActivity '/store'
        Wait-VarianProbe 'R1_READY'
        Start-VarianActivity '/store'
        $second = Wait-VarianProbe 'R1_READY'
        $second
        if (@($second -match 'R1_REOPEN').Count -ne 2) {
            throw 'Expected both documents to survive force-stop'
        }
    }
    'Frames' {
        Start-VarianActivity '/frames'
        $frames = Wait-VarianProbe 'R0_CANVAS done'
        $frames
        if ($Physical) {
            foreach ($size in @(250, 5000)) {
                $measure = @($frames -match "R0_CANVAS nodes=$size ")
                if ($measure.Count -ne 1 -or
                    !("$($measure[0])" -match 'frames=[1-9][0-9]* p95_us=([1-9][0-9]*)')) {
                    throw "Missing timings for $size nodes"
                }
                $limit = if ($size -eq 250) { 16000 } else { 32000 }
                if ([long]$Matches[1] -gt $limit) { throw "Frame budget exceeded for $size nodes" }
            }
        }
    }
    'Media' {
        if ($Physical) {
            # Profile installs may not support run-as. Read only this process's log.
            Invoke-VarianAdb shell am start -S -n "$package/com.varian.canvas.MainActivity" --es route /media
            $events = Wait-VarianProbe 'R1_MEDIA PASS'
            $line = @($events -match 'R1_MEDIA PASS')
            if ($line.Count -ne 1) { throw 'Expected one codec report' }
            $results = ("$($line[0])" -replace '^.*R1_MEDIA PASS ', '') | ConvertFrom-Json
            if (($results.name -join ',') -ne 'mp3,ogg,m4a,wav') { throw 'Incomplete codec report' }
            $results
            break
        }
        # Ensure a failed launch cannot be mistaken for a previous successful run.
        Invoke-VarianAdb shell run-as $package rm -f files/media_decoder_runtime_probe.json
        # The decoder exits without drawing a frame. Wait for the new report,
        # not Activity Manager's first-frame callback.
        Invoke-VarianAdb shell am start -S -n "$package/com.varian.canvas.MainActivity" --es route /media
        $deadline = (Get-Date).AddMinutes(4)
        do {
            if ((Get-Date) -gt $deadline) { throw 'Media probe timed out' }
            Start-Sleep -Seconds 1
            & $adb -s $Serial shell run-as $package test -s files/media_decoder_runtime_probe.json
        } while ($LASTEXITCODE -ne 0 -or (& $adb -s $Serial shell pidof $package))
        $results = Invoke-VarianAdb shell run-as $package cat files/media_decoder_runtime_probe.json |
            ConvertFrom-Json
        $results
        if (($results.name -join ',') -ne 'mp3,ogg,m4a,wav' -or ($results | Where-Object {
            $_.status -ne 'passed' -or $_.waveformSamples -le 0 -or
            !$_.trimmedWav -or !$_.transcodedWav
        })) { throw 'Media probe failed' }
    }
    'App' {
        $reverse = Invoke-VarianAdb reverse --list
        if (!($reverse -match ' tcp:54331 tcp:54331\s*$')) {
            Invoke-VarianAdb reverse --no-rebind tcp:54331 tcp:54331
        }
        Start-VarianActivity '/'
    }
}
