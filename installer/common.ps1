# ITB Access - shared by install.ps1, remove.ps1 and check_start.ps1.
#
# Written for the Windows PowerShell 5.1 that is part of Windows. The .cmd
# files start the 32-bit one, for two reasons: the messages can then be
# spoken with the very same files the mod uses in the game, which is
# 32-bit, and only a 32-bit program can list what is loaded into the game.

$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Package = Split-Path -Parent $Here
$ModId = 'ITB_Access'
$OldModId = 'ITB_Speech'
$AsideName = 'ITB Access - set aside'
$SteamAppId = 590380
$LoaderVersion = '2.9.7'
$LoaderArchive = "ITB-ModLoader-$LoaderVersion.zip"
$LoaderMark = @('scripts', 'mod_loader', 'modapi', 'init.lua')

# Paths are built from parts, so that the scripts can be tested on a
# computer without Windows.
function Join-Parts([string]$Base, [string[]]$Parts) {
    $out = $Base
    foreach ($part in $Parts) { $out = Join-Path $out $part }
    return $out
}

# ---------------------------------------------------------------- speech

$SpeechReady = $false

function Start-Speech {
    $folder = Join-Parts $Package @('mod', $ModId, 'native')
    $library = Join-Path $folder 'UniversalSpeech.dll'
    if ([IntPtr]::Size -ne 4) { return }
    if (-not (Test-Path -LiteralPath $library)) { return }
    try {
        Add-Type -Name Speech -Namespace ItbAccess -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
public static extern System.IntPtr LoadLibraryExW(string path, System.IntPtr file, uint flags);
[System.Runtime.InteropServices.DllImport("UniversalSpeech.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, CallingConvention = System.Runtime.InteropServices.CallingConvention.Cdecl)]
public static extern int speechSay(string text, int interrupt);
[System.Runtime.InteropServices.DllImport("UniversalSpeech.dll", CallingConvention = System.Runtime.InteropServices.CallingConvention.Cdecl)]
public static extern int speechGetValue(int what);
[System.Runtime.InteropServices.DllImport("UniversalSpeech.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, CallingConvention = System.Runtime.InteropServices.CallingConvention.Cdecl)]
public static extern System.IntPtr speechGetString(int what);
'@
        $handle = [ItbAccess.Speech]::LoadLibraryExW($library, [IntPtr]::Zero, 8)
        if ($handle -ne [IntPtr]::Zero) { $script:SpeechReady = $true }
    } catch { $script:SpeechReady = $false }
}

# The name of the program that speaks, as Universal Speech sees it.
function Get-SpeechEngine {
    if (-not $SpeechReady) { return 'none' }
    try {
        $index = [ItbAccess.Speech]::speechGetValue(0x40000)
        if ($index -lt 0) { return 'none' }
        $text = [ItbAccess.Speech]::speechGetString(0x40000 + $index)
        return [System.Runtime.InteropServices.Marshal]::PtrToStringUni($text)
    } catch { return 'none' }
}

# Every step is printed. Only what matters is also spoken, because screen
# readers read a console window by themselves.
function Show([string]$Text) { Write-Host $Text }

function Say([string]$Text) {
    Write-Host $Text
    if ($SpeechReady) {
        try { [void][ItbAccess.Speech]::speechSay($Text, 1) } catch { }
    }
}

function Wait-Key {
    if ($env:ITB_NO_WAIT) { return }          # no keyboard in an automatic run
    Write-Host ''
    Write-Host 'Press any key to close this window.'
    try { [void]$Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { Start-Sleep 20 }
}

function Stop-With([string]$Text) {
    Say "Nothing more was done. $Text"
    Wait-Key
    exit 1
}

# -------------------------------------------------------------- the game

function Test-GameFolder([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    return (Test-Path -LiteralPath (Join-Path $Path 'Breach.exe')) -and
        (Test-Path -LiteralPath (Join-Parts $Path @('resources', 'resource.dat')))
}

function Get-SteamFolders {
    $out = @()
    foreach ($key in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam',
            'HKLM:\SOFTWARE\Valve\Steam')) {
        try {
            $entry = Get-ItemProperty -Path $key -ErrorAction Stop
            foreach ($name in @('SteamPath', 'InstallPath')) {
                if ($entry.$name) { $out += $entry.$name.Replace('/', '\') }
            }
        } catch { }
    }
    if (${env:ProgramFiles(x86)}) { $out += (Join-Path ${env:ProgramFiles(x86)} 'Steam') }
    if ($env:ITB_STEAM) { $out = @($env:ITB_STEAM) }      # for automatic runs

    # games on other drives are listed in libraryfolders.vdf
    $libraries = @()
    foreach ($steam in ($out | Select-Object -Unique)) {
        $libraries += $steam
        $list = Join-Parts $steam @('steamapps', 'libraryfolders.vdf')
        if (-not (Test-Path -LiteralPath $list)) { continue }
        foreach ($line in (Get-Content -LiteralPath $list)) {
            $match = [regex]::Match($line, '"path"\s+"([^"]+)"')
            if ($match.Success) { $libraries += $match.Groups[1].Value.Replace('\\', '\') }
        }
    }
    return @($libraries | Select-Object -Unique)
}

function Find-Game([string]$Given) {
    if ($Given) {
        $path = $Given.Trim().Trim('"').TrimEnd('\')
        if (Test-GameFolder $path) { return $path }
        Stop-With 'The folder you gave is not the folder of Into the Breach: Breach.exe is not in it.'
    }
    $candidates = @()
    foreach ($library in (Get-SteamFolders)) {
        $candidates += (Join-Parts $library @('steamapps', 'common', 'Into the Breach'))
    }
    foreach ($base in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
        if ($base) { $candidates += (Join-Path $base 'Into the Breach') }
    }
    foreach ($path in $candidates) { if (Test-GameFolder $path) { return $path } }

    if ($env:ITB_NO_WAIT) { Stop-With 'Into the Breach was not found.' }
    Say 'Into the Breach was not found. Type the full path of the game folder and press Enter, or press Enter alone to stop.'
    $typed = Read-Host 'Game folder'
    if ([string]::IsNullOrWhiteSpace($typed)) { Stop-With 'No folder was given.' }
    return (Find-Game $typed)
}

function Test-GameRunning {
    return @(Get-Process -Name 'Breach' -ErrorAction SilentlyContinue).Count -gt 0
}

# Where the game keeps settings, saved games and its logs.
function Get-SaveFolder {
    $documents = @()
    if ($env:ITB_DOCUMENTS) { $documents += $env:ITB_DOCUMENTS }      # for automatic runs
    else {
        $documents += [Environment]::GetFolderPath('MyDocuments')
        if ($env:USERPROFILE) {
            $documents += (Join-Path $env:USERPROFILE 'Documents')
            $documents += (Join-Parts $env:USERPROFILE @('OneDrive', 'Documents'))
        }
    }
    foreach ($base in $documents) {
        if (-not $base) { continue }
        $path = Join-Parts $base @('My Games', 'Into The Breach')
        if (Test-Path -LiteralPath $path) { return $path }
    }
    return $null
}

# Changes one word in a file of settings and keeps the old file as .bak.
# Every other byte stays as it is. The pattern puts what stands before the
# word in its first group. Returns whether there was anything to change.
function Edit-Word([string]$Path, [string]$Pattern, [string]$With) {
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $bytes = [System.Text.Encoding]::GetEncoding(28591)
    $text = [System.IO.File]::ReadAllText($Path, $bytes)
    if ($text -notmatch $Pattern) { return $false }
    Copy-Item -LiteralPath $Path -Destination "$Path.bak" -Force
    [System.IO.File]::WriteAllText($Path, ($text -replace $Pattern, ('${1}' + $With)), $bytes)
    return $true
}

# The mod loader keeps a list of the mods and whether each of them is on.
# Every profile can have a list of its own. In it a mod that was switched
# off looks like this: ["itb_access"] = { ["enabled"] = false;
$ModOff = '(\["itb_access"\]\s*=\s*\{(?:\s*\["options"\]\s*=\s*\{\s*\};|\s*\["version"\]\s*=\s*"[^"]*";)*\s*\["enabled"\]\s*=\s*)false'

function Get-ModLists([string]$Save) {
    $out = @()
    if (-not $Save) { return $out }
    $folders = @($Save)
    foreach ($folder in @(Get-ChildItem -LiteralPath $Save | Where-Object { $_.PSIsContainer -and $_.Name -like 'profile_*' })) {
        $folders += $folder.FullName
    }
    foreach ($folder in $folders) {
        $path = Join-Path $folder 'modcontent.lua'
        if (Test-Path -LiteralPath $path) { $out += $path }
    }
    return $out
}

function Test-CanWrite([string]$Folder) {
    $probe = Join-Path $Folder ('itb_access_' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [System.IO.File]::WriteAllText($probe, 'x')
        Remove-Item -LiteralPath $probe -Force
        return $true
    } catch { return $false }
}

# The version of the mod loader in the game folder: $null when there is no
# complete loader, an empty text when its version cannot be read.
function Get-LoaderVersion([string]$Game) {
    $mark = Join-Parts $Game $LoaderMark
    if (-not (Test-Path -LiteralPath (Join-Path $Game 'lua5.1-original.dll'))) { return $null }
    if (-not (Test-Path -LiteralPath $mark)) { return $null }
    $found = [regex]::Match([System.IO.File]::ReadAllText($mark), 'self\.version\s*=\s*"(\d+(\.\d+){1,3})"')
    if ($found.Success) { return $found.Groups[1].Value }
    return ''
}

# Unpacks the mod loader into the game folder, over an older one if there is
# one, as its own instructions say. The file with its version comes last, so
# an attempt that was broken off is made good by the next one.
function Expand-Loader([string]$Archive, [string]$Game) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $files = @($zip.Entries | Where-Object { -not $_.FullName.Replace('\', '/').EndsWith('/') })
        $last = $LoaderMark -join '/'
        $mark = @($files | Where-Object { $_.FullName.Replace('\', '/') -eq $last })
        $others = @($files | Where-Object { $_.FullName.Replace('\', '/') -ne $last })
        if ($mark.Count -ne 1) { throw 'The archive of the mod loader is not complete.' }
        foreach ($entry in ($others + $mark)) {
            $target = Join-Parts $Game $entry.FullName.Replace('\', '/').Split('/')
            $folder = Split-Path -Parent $target
            if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder) }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
        }
    } finally { $zip.Dispose() }
}

# Starts the same script again with the rights of an administrator.
function Restart-AsAdministrator([string]$Script, [string]$Game) {
    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Stop-With 'The game folder cannot be written to, even as administrator. Is the game still running?'
    }
    Say 'The game folder can only be changed by an administrator. Windows now asks for permission. Answer yes, and the work goes on in a new window.'
    try {
        $shell = (Get-Process -Id $PID).Path
        Start-Process -FilePath $shell -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$Script`"", "`"$Game`"")
        exit 0
    } catch {
        Stop-With 'Windows did not give the permission.'
    }
}

# ------------------------------------------------------- the keys in JAWS

# JAWS uses these combinations itself. A key map named after a program
# counts in that program only, and a key with nothing behind the equals
# sign is handed to the program.
$KeyMapName = 'Breach.jkm'
$KeyMapMark = '; Written by ITB Access'
$KeyMapLines = @(
    '[Common Keys]',
    "$KeyMapMark. These keys go to the game.",
    'Control+UPARROW=',
    'Control+DOWNARROW=',
    'Alt+UPARROW=',
    'Alt+DOWNARROW=',
    'Alt+LEFTARROW=',
    'Alt+RIGHTARROW='
)

# ...\JAWS\<version>\Settings\<three letters of the language>
function Get-JawsFolders {
    $out = @()
    if (-not $env:APPDATA) { return $out }
    $root = Join-Parts $env:APPDATA @('Freedom Scientific', 'JAWS')
    if (-not (Test-Path -LiteralPath $root)) { return $out }
    foreach ($version in @(Get-ChildItem -LiteralPath $root | Where-Object { $_.PSIsContainer })) {
        $settings = Join-Path $version.FullName 'Settings'
        if (-not (Test-Path -LiteralPath $settings)) { continue }
        foreach ($language in @(Get-ChildItem -LiteralPath $settings | Where-Object { $_.PSIsContainer })) {
            if ($language.Name -match '^[A-Za-z]{3}$') {
                $out += New-Object PSObject -Property @{
                    Path = (Join-Path $language.FullName $KeyMapName)
                    Name = "JAWS $($version.Name), $($language.Name)"
                }
            }
        }
    }
    return $out
}

# Returns the number of files written, and says which ones were left alone.
function Set-JawsKeys {
    $written = 0
    foreach ($place in @(Get-JawsFolders)) {
        try {
            if (Test-Path -LiteralPath $place.Path) {
                $old = [System.IO.File]::ReadAllText($place.Path)
                if ($old.IndexOf($KeyMapMark) -lt 0) {
                    Say "$($place.Name): there is a file $KeyMapName that is not from this mod, so it was left alone. Alt with the arrow keys may not reach the game."
                    continue
                }
            }
            [System.IO.File]::WriteAllText($place.Path, (($KeyMapLines -join "`r`n") + "`r`n"), [System.Text.Encoding]::ASCII)
            Show "$($place.Name): Alt with the arrow keys is handed to the game."
            $written++
        } catch {
            Say "$($place.Name): the key file could not be written. $($_.Exception.Message)"
        }
    }
    return $written
}

function Remove-JawsKeys {
    foreach ($place in @(Get-JawsFolders)) {
        try {
            if (-not (Test-Path -LiteralPath $place.Path)) { continue }
            if ([System.IO.File]::ReadAllText($place.Path).IndexOf($KeyMapMark) -lt 0) { continue }
            Remove-Item -LiteralPath $place.Path -Force
            Show "$($place.Name): the key file was removed."
        } catch { }
    }
}
