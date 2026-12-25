# ITB Access - Ctrl + Up and Ctrl + Down past JAWS (2.14.1). Optional.
#
# JAWS uses Ctrl + Up and Down for its own paragraph commands. A key map
# named after a program's exe applies in that program only, and a key with
# nothing after the equals sign is handed to the program. This is how Say
# the Spire 2 lets the same keys through.
#
# It writes one file, Breach.jkm, into the settings folder of each JAWS
# version and language found for this Windows user. No other JAWS file is
# touched, and a Breach.jkm that this script did not write is left alone.
#
#     jaws_keys.cmd           put it in
#     jaws_keys.cmd remove    take it out

param([string]$Action = "")

$ErrorActionPreference = 'Stop'
$name = 'Breach.jkm'
$mark = '; Written by ITB Access'
$body = @(
    '[Common Keys]',
    "$mark. Ctrl + Up and Down go to the game.",
    'Control+UPARROW=',
    'Control+DOWNARROW='
)

$jaws = $null
try { $jaws = New-Object -ComObject FreedomSci.JawsApi } catch { $jaws = $null }

function Say($text) {
    Write-Host $text
    if ($jaws -ne $null) { try { [void]$jaws.SayString($text, $false) } catch { } }
}

function Finish($code) {
    Write-Host ""
    Write-Host "Press any key to close."
    # A test has no keyboard to press.
    if (-not $env:ITB_NO_WAIT) {
        try { [void]$Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { Start-Sleep 20 }
    }
    exit $code
}

$remove = $false
if ($Action -eq 'remove') { $remove = $true }
elseif ($Action -ne '') {
    Say "The only word this understands is remove. Nothing was changed."
    Finish 1
}

# ...\JAWS\<year>\Settings\<three-letter language>
$folders = @()
if ($env:APPDATA) {
    $root = Join-Path (Join-Path $env:APPDATA 'Freedom Scientific') 'JAWS'
    if (Test-Path $root) {
        foreach ($version in (Get-ChildItem $root | Where-Object { $_.PSIsContainer })) {
            $settings = Join-Path $version.FullName 'Settings'
            if (-not (Test-Path $settings)) { continue }
            foreach ($lang in (Get-ChildItem $settings | Where-Object { $_.PSIsContainer })) {
                if ($lang.Name -match '^[A-Za-z]{3}$') {
                    $folders += @{ Path = $lang.FullName; Name = "JAWS $($version.Name), $($lang.Name)" }
                }
            }
        }
    }
}

if ($folders.Count -eq 0) {
    Say "No JAWS settings folder was found for this Windows user, so nothing was changed. Page Up and Page Down read the lines without it."
    Finish 1
}

$changed = 0
$failed = 0
foreach ($folder in $folders) {
    $path = Join-Path $folder.Path $name
    try {
        $there = Test-Path $path
        if ($there) {
            $old = [System.IO.File]::ReadAllText($path)
            if ($old.IndexOf($mark) -lt 0) {
                Say "$($folder.Name): there is already a $name here that is not mine, so it was left alone."
                $failed++
                continue
            }
        }
        if ($remove) {
            if ($there) {
                Remove-Item $path
                Say "$($folder.Name): removed."
                $changed++
            } else {
                Say "$($folder.Name): there was nothing to remove."
            }
        } else {
            [System.IO.File]::WriteAllText($path, (($body -join "`r`n") + "`r`n"),
                [System.Text.Encoding]::ASCII)
            Say "$($folder.Name): done."
            $changed++
        }
    } catch {
        Say "$($folder.Name): that did not work. $($_.Exception.Message)"
        $failed++
    }
}

if ($changed -gt 0) {
    Say "Restart JAWS so that it reads the change."
}
if ($failed -gt 0) { Finish 1 }
Finish 0
