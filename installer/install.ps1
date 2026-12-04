# ITB Access - one-step installer
#
# Installs, into a Steam copy of Into the Breach:
#   1. the Into the Breach Mod Loader 2.9.6, into the game's base folder
#   2. the ITB Access Speech mod, into mods\ITB_Speech
#   3. NVDA's controller client DLL, beside the speech companion
#
# Run install.cmd rather than this file. Everything is spoken aloud as well
# as printed, because the person installing this cannot see the window.
#
# The game folder can be given as an argument to skip the search:
#     install.cmd "D:\Games\Into the Breach"

param([string]$GameFolder = "")

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$log  = Join-Path $root 'install.log'   # before P is declared

# ------------------------------------------------------------------ output

# The installer talks the way the mod does: the player's own screen
# reader first, the Windows voice only if there is none.
#
# 2.12.7, and this was my mistake: the first version went straight to
# SAPI, so a JAWS user heard the Windows voice talking over JAWS reading
# the same console. The mod has spoken through JAWS since 0.98.0; the
# thing that installs it had no business doing otherwise.
#
# 2.13.21: AND NVDA, WHICH IT HAD STILL NEVER TRIED.
#
#     "sapi was reading the steps and not NVDA (not a big problem)"
#
# It is not a big problem and it was still wrong for the same reason as
# 2.12.7: this installs an NVDA client for the mod to speak through and
# then talked over NVDA in the Windows voice. The mod's companion speaks
# to NVDA through nvdaControllerClient; so does this now.
#
# The client has to match THIS window, not the game: the call is made
# from here. The one shipped beside the installer is 32-bit, because the
# game is, and Explorer starts this script 64-bit - so NVDA's own folder
# is looked at as well, and if nothing matches, SAPI is used and the
# reason is said once rather than left as a silence to wonder about.

# What a DLL is built for, from its PE header. Needed here, and again
# later for the client the companion will load.
function Get-DllBits($path) {
    try {
        $fs = [System.IO.File]::OpenRead($path)
        try {
            $br = New-Object System.IO.BinaryReader($fs)
            [void]$fs.Seek(0x3C, 'Begin')
            $peAt = $br.ReadInt32()
            [void]$fs.Seek($peAt + 4, 'Begin')
            $machine = $br.ReadUInt16()
            if ($machine -eq 0x8664) { return 64 }
            if ($machine -eq 0x014C) { return 32 }
            return 0
        } finally { $fs.Close() }
    } catch { return 0 }
}

$jaws  = $null
$voice = $null
$nvda  = $null
$nvdaNote = $null

try { $jaws = New-Object -ComObject FreedomSci.JawsApi } catch { $jaws = $null }
if ($jaws -ne $null) {
    # Created is not the same as answering. One real call decides.
    try { if (-not $jaws.SayString(" ", $true)) { $jaws = $null } }
    catch { $jaws = $null }
}

if ($jaws -eq $null) {
    $hereBits = [IntPtr]::Size * 8
    $clients = @()
    foreach ($dir in @($root, "${env:ProgramFiles(x86)}\NVDA",
                       "$env:ProgramFiles\NVDA", "$env:APPDATA\nvda",
                       "$env:LOCALAPPDATA\Programs\NVDA")) {
        if ([string]::IsNullOrWhiteSpace($dir)) { continue }
        if (-not (Test-Path $dir)) { continue }
        $clients += @(Get-ChildItem -Path $dir -Recurse `
            -Filter 'nvdaControllerClient*.dll' -ErrorAction SilentlyContinue)
    }

    $match = $null
    $anyClient = $false
    foreach ($dll in $clients) {
        $bits = Get-DllBits $dll.FullName
        if ($bits -ne 0) { $anyClient = $true }
        if ($bits -eq $hereBits) { $match = $dll.FullName; break }
    }

    if ($match -ne $null) {
        try {
            Add-Type -Name NvdaApi -Namespace ItbAccess -MemberDefinition @"
[System.Runtime.InteropServices.DllImport(@"$match", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern int nvdaController_speakText(string text);
[System.Runtime.InteropServices.DllImport(@"$match")]
public static extern int nvdaController_testIfRunning();
"@
            # Running is what decides, exactly as with JAWS: the DLL
            # loads whether or not NVDA is there.
            if ([ItbAccess.NvdaApi]::nvdaController_testIfRunning() -eq 0) {
                $nvda = $true
            }
        } catch { $nvda = $null }
    } elseif ($anyClient) {
        $nvdaNote = "One note. NVDA could not be used for this installer's own speech, because the client beside it is built for the game and this window is $hereBits-bit. The Windows voice is reading instead. It makes no difference to the mod, which speaks through NVDA normally."
    }

    if ($nvda -eq $null) {
        try { $voice = New-Object -ComObject SAPI.SpVoice } catch { }
    }
}

function Say($text) {
    Write-Host $text
    try { Add-Content -Path $log -Value $text -Encoding UTF8 } catch { }
    # Spoken, and spoken in order: an installer that talks over itself is
    # worse than one that is silent.
    if ($jaws -ne $null) {
        try { if ($jaws.SayString($text, $true)) { return } } catch { }
    }
    if ($nvda -ne $null) {
        try {
            if ([ItbAccess.NvdaApi]::nvdaController_speakText($text) -eq 0) {
                return
            }
        } catch { }
    }
    if ($voice -ne $null) { try { [void]$voice.Speak($text, 0) } catch { } }
}

function Fail($text) {
    Say "Install failed. $text"
    Say "The whole run is written to install.log beside this installer."
    if ($voice -ne $null) { try { [void]$voice.Speak("Press a key to close.", 0) } catch { } }
    Write-Host ""
    Write-Host "Press any key to close."
    try { [void]$Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { Start-Sleep 20 }
    exit 1
}

"=== ITB Access install, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===" |
    Out-File -FilePath $log -Encoding UTF8

Say "Into the Breach accessibility installer."
if ($nvdaNote -ne $null) { Say $nvdaNote }

# Paths are built from parts rather than written with backslashes, so the
# same code can be run and checked off Windows as well as on it.
function P($base, [string[]]$parts) {
    $out = $base
    foreach ($bit in $parts) { $out = Join-Path $out $bit }
    return $out
}

# ------------------------------------------------- what we are installing

$mlZip  = P $root @('ITB-ModLoader-2.9.6.zip')
$modDir = P $root @('ITB_Speech')
$nvdaDlls = @(Get-ChildItem -Path $root -Filter 'nvdaControllerClient*.dll' `
    -ErrorAction SilentlyContinue)

if (-not (Test-Path $mlZip)) {
    Fail "ITB-ModLoader-2.9.6.zip is not in this folder. Unzip the whole download and keep the files together."
}
if (-not (Test-Path (P $modDir @('scripts', 'init.lua')))) {
    Fail "The ITB_Speech folder is not in this folder, or is incomplete. Unzip the whole download and keep the files together."
}

# ------------------------------------------------------- find the game

# resources\resource.dat is the marker. The mod loader's own uninstaller
# backs that file up, so it is there in every install, modded or not -
# which makes it a better test than guessing at the name of the exe.
function Is-GameFolder($path) {
    if ([string]::IsNullOrWhiteSpace($path)) { return $false }
    return (Test-Path (P $path @('resources', 'resource.dat'))) -and
           (Test-Path (P $path @('scripts')))
}

function Find-SteamLibraries {
    $libs = New-Object System.Collections.ArrayList
    $steam = $null
    foreach ($key in @('HKCU:\Software\Valve\Steam',
                       'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam',
                       'HKLM:\SOFTWARE\Valve\Steam')) {
        try {
            $p = Get-ItemProperty -Path $key -ErrorAction Stop
            foreach ($name in @('SteamPath', 'InstallPath')) {
                if ($p.$name) { $steam = $p.$name; break }
            }
            if ($steam) { break }
        } catch { }
    }
    if ($steam) {
        [void]$libs.Add($steam)
        # Other drives are listed in libraryfolders.vdf, with the path on
        # its own line as "path"  "D:\\SteamLibrary".
        foreach ($vdf in @((P $steam @('steamapps', 'libraryfolders.vdf')),
                           (P $steam @('config', 'libraryfolders.vdf')))) {
            if (Test-Path $vdf) {
                foreach ($line in (Get-Content $vdf)) {
                    $m = [regex]::Match($line, '"(?:path|\d+)"\s+"([^"]+)"')
                    if ($m.Success) {
                        $cand = $m.Groups[1].Value -replace '\\\\', '\'
                        if ($cand -match '^[A-Za-z]:') { [void]$libs.Add($cand) }
                    }
                }
            }
        }
    }
    return $libs
}

$found = $null

if ($GameFolder -ne "") {
    $GameFolder = $GameFolder.Trim('"').TrimEnd('\')
    if (Is-GameFolder $GameFolder) {
        $found = $GameFolder
        Say "Using the folder you gave."
    } else {
        Fail "That folder does not look like Into the Breach: there is no resources\resource.dat in it."
    }
}

if (-not $found) {
    Say "Looking for Into the Breach."
    foreach ($lib in (Find-SteamLibraries)) {
        $cand = P $lib @('steamapps', 'common', 'Into the Breach')
        if (Is-GameFolder $cand) { $found = $cand; break }
    }
}

if (-not $found) {
    foreach ($cand in @(
        "${env:ProgramFiles(x86)}\Steam\steamapps\common\Into the Breach",
        "$env:ProgramFiles\Steam\steamapps\common\Into the Breach",
        "${env:ProgramFiles(x86)}\Into the Breach",
        "$env:ProgramFiles\Into the Breach",
        "$env:LOCALAPPDATA\Programs\Into the Breach")) {
        if (Is-GameFolder $cand) { $found = $cand; break }
    }
}

if (-not $found) {
    Say "I could not find Into the Breach by myself."
    Say "Type the full path to the game folder and press Enter, or press Enter on its own to stop."
    Write-Host ""
    Write-Host "Game folder: " -NoNewline
    $typed = Read-Host
    $typed = $typed.Trim().Trim('"').TrimEnd('\')
    if ($typed -eq "") { Fail "Nothing was typed, so nothing was changed." }
    if (-not (Is-GameFolder $typed)) {
        Fail "There is no resources\resource.dat in that folder, so it is not the game folder. The usual one is C:\Program Files (x86)\Steam\steamapps\common\Into the Breach."
    }
    $found = $typed
}

Say "Found the game at $found"

# -------------------------------------------------- can we write there

$probe = Join-Path $found ('itb_access_write_test_' + [guid]::NewGuid().ToString('N') + '.tmp')
$canWrite = $false
try {
    [void](New-Item -ItemType File -Path $probe -Force)
    Remove-Item $probe -Force
    $canWrite = $true
} catch { }

if (-not $canWrite) {
    # Program Files needs administrator rights. Ask Windows for them and
    # start again rather than failing half way through.
    $elevated = ([Security.Principal.WindowsPrincipal] `
        [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($elevated) {
        Fail "The game folder cannot be written to even as administrator. Check that the game is not running and that the folder is not read only."
    }
    Say "The game folder needs administrator rights. Windows will ask you to allow this. Answer yes, and the install will carry on in a new window."
    try {
        $self = $MyInvocation.MyCommand.Path
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass',
            '-File', "`"$self`"", "`"$found`"")
        exit 0
    } catch {
        Fail "Windows would not raise the rights. Right click install.cmd and choose Run as administrator."
    }
}

# ------------------------------------------------ 1. the mod loader

Say "Step one of three. Installing the mod loader."

$already = Test-Path (P $found @('lua5.1-original.dll'))
if ($already) {
    Say "A mod loader is already here. It will be replaced with version 2.9.6."
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$count = 0
try {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($mlZip)
    try {
        foreach ($entry in $zip.Entries) {
            if ($entry.FullName.EndsWith('/')) { continue }
            $dest = P $found ($entry.FullName -split '/')
            $dir  = Split-Path $dest -Parent
            if (-not (Test-Path $dir)) {
                [void](New-Item -ItemType Directory -Path $dir -Force)
            }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile(
                $entry, $dest, $true)
            $count++
        }
    } finally { $zip.Dispose() }
} catch {
    Fail "The mod loader could not be unpacked. $($_.Exception.Message)"
}
Say "Mod loader installed, $count files."

# ------------------------------------------------ 2. the speech mod

Say "Step two of three. Installing the speech mod."

# The folder name is not free: the mod and its speech companion talk
# through mods\ITB_Speech\speech.txt, a path fixed in the mod's own code.
$modsRoot = P $found @('mods')
$target   = P $modsRoot @('ITB_Speech')
if (-not (Test-Path $modsRoot)) {
    [void](New-Item -ItemType Directory -Path $modsRoot -Force)
}

# An older copy's scripts are removed first, so a module that was deleted
# in a later version cannot be left behind to load.
$oldScripts = P $target @('scripts')
if (Test-Path $oldScripts) {
    Say "Replacing the scripts of an older copy."
    try { Remove-Item $oldScripts -Recurse -Force } catch { }
}
if (-not (Test-Path $target)) {
    [void](New-Item -ItemType Directory -Path $target -Force)
}

try {
    Copy-Item -Path (P $modDir @('*')) -Destination $target `
        -Recurse -Force
} catch {
    Fail "The speech mod could not be copied. $($_.Exception.Message)"
}

$modVersion = 'unknown'
try {
    $initPath = P $target @('scripts', 'init.lua')
    $m = [regex]::Match((Get-Content $initPath -Raw),
        'version\s*=\s*"(\d+\.\d+\.\d+)"')
    if ($m.Success) { $modVersion = $m.Groups[1].Value }
} catch { }
Say "Speech mod $modVersion installed."

# ------------------------------------------------ 3. the NVDA client

Say "Step three of three. Setting up speech output."

# What a DLL is built for, from its PE header. A client of the wrong
# architecture cannot be loaded at all, and the failure is silent apart
# from one line in the companion's log - so it is worth measuring rather
# than assuming.
#[[ 2.12.8: THE COMPANION'S BITNESS IS THE GAME'S, NOT THIS SCRIPT'S.
#
#      "I tryed NVDA with this 32 build and it works normally with the
#       game"
#
#   He is right and I was wrong, at a level below the message. 2.12.3
#   compared the NVDA client against [IntPtr]::Size - the bitness of THIS
#   installer, which Explorer starts, so 64. But this script is not what
#   loads the DLL. The companion is, and the companion is started by the
#   game, through run_hidden.vbs.
#
#   Into the Breach is a 32-bit process. The mod loader's own proxies
#   prove it: opengl32.dll, lua5.1.dll, itb_io.dll and ftldat.dll are all
#   x86, and a proxy DLL has to match the process it is loaded into.
#
#   A 32-bit process that launches "powershell" by name gets it through
#   WOW64 redirection, which maps System32 to SysWOW64 - so the companion
#   runs as 32-bit PowerShell and wants the 32-bit client. Which is
#   exactly what he observed.
#
#   So the game's own DLL is measured instead of this script. ]]
$psBits = 0
foreach ($probe in @(@('lua5.1-original.dll'), @('lua5.1.dll'),
                     @('opengl32.dll'), @('itb_io.dll'))) {
    $path = P $found $probe
    if (Test-Path $path) {
        $psBits = Get-DllBits $path
        if ($psBits -ne 0) {
            Say "The game is $psBits-bit, so the speech companion is too."
            break
        }
    }
}
if ($psBits -eq 0) {
    # Nothing to measure. The game has always been 32-bit, so say so
    # rather than reporting this installer's own bitness, which is not
    # what loads the DLL.
    $psBits = 32
}

# NVDA installs both builds beside itself, so the matching one is taken
# from there when it can be - better than shipping a guess.
$fromNvda = @()
foreach ($dir in @("${env:ProgramFiles(x86)}\NVDA", "$env:ProgramFiles\NVDA",
                   "$env:APPDATA\nvda", "$env:LOCALAPPDATA\Programs\NVDA")) {
    if ([string]::IsNullOrWhiteSpace($dir)) { continue }
    if (Test-Path $dir) {
        $fromNvda += @(Get-ChildItem -Path $dir -Recurse `
            -Filter 'nvdaControllerClient*.dll' -ErrorAction SilentlyContinue)
    }
}

$installedBits = @()
foreach ($dll in ($nvdaDlls + $fromNvda)) {
    $bits = Get-DllBits $dll.FullName
    if ($bits -eq 0) { continue }
    $name = "nvdaControllerClient$bits.dll"
    try {
        Copy-Item -Path $dll.FullName -Destination (P $target @($name)) -Force
        if ($installedBits -notcontains $bits) { $installedBits += $bits }
    } catch { }
}

# JAWS needs nothing installed: the companion reaches it through its own
# COM interface and retries every three seconds, because the game will not
# start while JAWS is running and so the companion always starts first.
# Only NVDA needs a file put in place, and SAPI is the last resort.
# What is said here depends on who is listening. A JAWS user does not
# need to hear about NVDA's DLL at all, and being told something "cannot
# load" reads as a fault in the install when it is not one.
if ($jaws -ne $null) {
    Say "JAWS is running, and the mod speaks through JAWS. Nothing was needed for that."
} else {
    Say "JAWS needs nothing installed. It is used whenever it is running."
}

if ($installedBits -contains $psBits) {
    Say "NVDA is set up as well."
} elseif ($installedBits.Count -gt 0) {
    $bitsText = $installedBits -join ' and '
    if ($jaws -ne $null) {
        Say "One note, which does not affect you while you use JAWS. The NVDA client supplied is $bitsText-bit and the speech companion runs $psBits-bit, so NVDA could not use it. Nothing is broken."
    } else {
        Say "The NVDA client supplied is $bitsText-bit and the speech companion runs $psBits-bit, so NVDA cannot load it. JAWS is unaffected, and the Windows voice is used otherwise."
        Say "To use NVDA, copy nvdaControllerClient$psBits.dll from NVDA's own folder into the mod folder at $target"
    }
    Say "companion.log in the mod folder records which build loaded and which speech the mod is using, if you want to check."
} else {
    Say "No NVDA client was installed. JAWS is unaffected, and the Windows voice is used if you have neither."
    Say "To use NVDA, copy nvdaControllerClient$psBits.dll from NVDA's folder into $target"
}

# --------------------------------------------- the game's own settings
#
# WHY THE INSTALLER TOUCHES settings.lua.
#
# 4 Dec, a fresh install of everything, and the game sat on a box that
# cannot be reached without a mouse:
#
#     Restart Required
#     Mod loader has updated game settings, please restart the game
#     for the changes to take effect.
#
# His log of that launch ends at
#
#     07:36:47  Initialized mod [ITB Access Speech] ... successfully!
#
# and nothing follows it - no "--------LOADING MODS--------" - thirteen
# minutes later. The loader's own source says why that is not a stall
# but a dead end:
#
#     modApi.events.onInitialLoadingFinished:subscribe(function()
#         self:loadModContent(...)      (mod_loader.lua 185)
#
#     if not initialLoadingFinishedEventFired and bgRobot:wasDrawn() then
#         modApi.events.onInitialLoadingFinished:dispatch()
#                                       (modui/root.lua 248)
#
# Mods are loaded when the big main-menu robot, img/main_menus/bg3.png,
# is first seen drawn. And modui/popup_opengl.lua says in its own header
# that "when OpenGL 1.0 is disabled, the regular way of detecting main
# menu doesn't work (is the big robot visible?)" - which is exactly the
# state a fresh settings.lua is in, force_opengl_1 = 0.
#
# So on a fresh install the robot is never seen, mods are NEVER loaded,
# and the mod cannot read that box, announce it or press it: it has run
# its init and nothing more. The box is the only way out and it is
# mouse-only. The loader tries to fix the setting itself and warns, in
# that same box, that the game overwrites the file unless you quit
# through its first button - which is why quitting any other way brings
# it straight back.
#
# One line of settings.lua removes the whole trap, and the installer
# runs while the game is closed, which is the only safe moment to write
# it.

Say "Checking the game's own settings."

function Settings-Dirs {
    $out = @()
    # A test can point this at a folder of its own.
    if ($env:ITB_SETTINGS_DIR) { $out += $env:ITB_SETTINGS_DIR }
    try {
        $docs = [Environment]::GetFolderPath('MyDocuments')
        if ($docs) { $out += (P $docs @('My Games', 'Into The Breach')) }
    } catch { }
    if ($env:USERPROFILE) {
        $out += (P $env:USERPROFILE @('Documents', 'My Games',
            'Into The Breach'))
        $out += (P $env:USERPROFILE @('OneDrive', 'Documents', 'My Games',
            'Into The Breach'))
    }
    return $out
}

$settingsPath = $null
foreach ($dir in (Settings-Dirs)) {
    $cand = P $dir @('settings.lua')
    if (Test-Path $cand) { $settingsPath = $cand; break }
}

if ($settingsPath -eq $null) {
    Say "I could not find the game's own settings file, so there is one thing to watch for. If the first start shows a box called Restart Required, it can only be pressed with the mouse: with NVDA, recognise the screen with NVDA and R, move the review cursor onto OK QUIT, bring the mouse there with NVDA and numpad slash, then click with numpad slash on its own. With JAWS, use the JAWS cursor. Press OK QUIT and not the other button, because quitting any other way undoes the fix and the box comes back."
} else {
    $raw = Get-Content $settingsPath -Raw
    if ($raw -match '\["force_opengl_1"\]\s*=\s*1') {
        Say "The game's settings are already right."
    } elseif ($raw -match '\["force_opengl_1"\]\s*=\s*0') {
        try {
            Copy-Item $settingsPath "$settingsPath.bak" -Force
            $fixed = $raw -replace '\["force_opengl_1"\]\s*=\s*0',
                '["force_opengl_1"] = 1'
            Set-Content -Path $settingsPath -Value $fixed -NoNewline
            Say "The game was set to run without OpenGL one, which stops the mod loader from loading any mods at all. That is now fixed, so you will not meet the Restart Required box that can only be clicked with a mouse. The old file is kept beside it as settings.lua.bak."
        } catch {
            Say "I could not write to the game's settings file. If the first start shows a box called Restart Required, press its first button, OK QUIT, with the mouse or with your screen reader's mouse cursor."
        }
    } else {
        Say "The game's settings file does not have the OpenGL line in it yet, which is normal before the game has been run once. If a box called Restart Required appears, press its first button, OK QUIT, and the game will close; start it again and it will not come back."
    }
}

# ------------------------------------------------------------- checking

Say "Checking the install."

$problems = @()
foreach ($rel in @(@('lua5.1.dll'), @('opengl32.dll'), @('ftldat.dll'),
                   @('itb_io.dll'), @('scripts', 'mod_loader'),
                   @('mods', 'ITB_Speech', 'scripts', 'init.lua'),
                   @('mods', 'ITB_Speech', 'speak.ps1'),
                   @('mods', 'ITB_Speech', 'run_hidden.vbs'))) {
    if (-not (Test-Path (P $found $rel))) { $problems += ($rel -join '\') }
}

if ($problems.Count -gt 0) {
    Fail "These are missing after the install: $($problems -join ', ')"
}

Say "Everything is in place."

#[[ The mod loader repacks resources\resource.dat the first time it runs
#   and keeps the original as resource.dat.bak - which the loader's own
#   uninstaller restores. So the absence of that .bak is how we know the
#   loader has never started here, and that the first launch will load no
#   mods at all. A blind player with no speech on the first start has no
#   way to know a restart is all it needs. ]]
#[[ 2.13.21: MAY, NOT WILL.
#
#      "everything worked without the need to restart the game. but ...
#       at the end the message about the need to restart the game is
#       still present"
#
#   He is right. His 08:31 log is a fresh install of everything, and the
#   first launch loaded the mods on its own:
#
#       08:32:03  Loading ftldat.dll... Successfully loaded ftldat.dll!
#       08:32:17  --------LOADING MODS--------
#       08:32:19  ITB Speech: loading successful (2.13.20)
#
#   The repack can finish inside the same launch, so telling him the
#   mods WILL not load and he MUST restart was simply false, and it is
#   the kind of false that makes someone restart a working game and
#   wonder what else they have been told wrongly. The advice is worth
#   keeping as a what-if, because the first launch is the one that can
#   go quiet; the certainty is not. ]]
$firstEver = -not (Test-Path (P $found @('resources', 'resource.dat.bak')))
if ($firstEver) {
    Say "One thing about the first start. The mod loader has to repack the game's files once, and it can only do that while the game is running, so the very first launch can take longer than usual and may load no mods at all."
    Say "Usually it manages both in the same launch and you will hear the ready line as normal. If you hear nothing on that first start, quit the game and start it again; from then on it works every time."
}

Say "Start Into the Breach. About a second after the mods load you should hear: Into the Breach accessibility ready."
Say "If you hear nothing, open the mods, ITB_Speech folder in the game directory and run start_speech.cmd. The README in that folder has the keys and how to report a problem."
Say "Done."

Write-Host ""
Write-Host "Press any key to close."
try { [void]$Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { Start-Sleep 20 }
