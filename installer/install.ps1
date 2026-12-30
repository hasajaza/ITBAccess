# ITB Access - puts the mod into the game. Start install.cmd instead.
#
#   1. finds the game
#   2. installs ITB-ModLoader, if the game has none or an older one
#   3. copies the mod to mods\ITB_Access
#   4. sets version 2 aside, if it is there, because both would speak
#   5. corrects one setting without which the loader loads no mods
#   6. switches the mod on again, if it was unticked in the loader's list
#   7. hands Alt with the arrow keys to the game, for JAWS
#
# The mod itself changes no file of the game, and remove.cmd takes it out.
# The mod loader puts libraries of its own in front of two of the game's; its
# uninstall_modloader.bat brings the old state back.

param([string]$GameFolder = '')

. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'common.ps1')
Start-Speech
Say 'ITB Access is being installed.'

$source = Join-Parts $Package @('mod', $ModId)
if (-not (Test-Path -LiteralPath (Join-Parts $source @('native', 'itb_access.dll')))) {
    Stop-With 'The files of the mod are not beside this installer. Unpack the whole archive first, then start install.cmd in the unpacked folder.'
}

$game = Find-Game $GameFolder
Show "Game folder: $game"
if (Test-GameRunning) { Stop-With 'Into the Breach is running. Close the game first, then start install.cmd again.' }

$loader = Get-LoaderVersion $game
$loaderNew = $null -eq $loader
$loaderOld = $loader -and ([version]$loader -lt [version]$LoaderVersion)
$archive = Join-Path $Here $LoaderArchive
if (($loaderNew -or $loaderOld) -and -not (Test-Path -LiteralPath $archive)) {
    Stop-With "The mod loader $LoaderVersion is needed, and the file $LoaderArchive is not in the folder installer. Unpack the whole archive first, then start install.cmd in the unpacked folder."
}
if (-not (Test-CanWrite $game)) { Restart-AsAdministrator $MyInvocation.MyCommand.Path $game }

# ------------------------------------------------------- the mod loader

if ($loaderNew -or $loaderOld) {
    if ($loaderOld) { Say "The mod loader $loader is being updated to $LoaderVersion." }
    else { Say 'The game has no mod loader yet. It is being installed.' }
    try { Expand-Loader $archive $game }
    catch { Stop-With "The mod loader could not be installed. $($_.Exception.Message) Start install.cmd again to repeat it." }
    Show "The mod loader $LoaderVersion is in place."
} else {
    Show "The mod loader $loader is already there."
}

# -------------------------------------------------------------- the mod

$mods = Join-Path $game 'mods'
if (-not (Test-Path -LiteralPath $mods)) { [void](New-Item -ItemType Directory -Path $mods) }
$target = Join-Path $mods $ModId
try {
    # files of an older version must not stay behind
    if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
    Copy-Item -LiteralPath $source -Destination $target -Recurse
} catch {
    Stop-With "The mod could not be copied. $($_.Exception.Message)"
}

$missing = @()
foreach ($file in @(Get-ChildItem -LiteralPath $source -Recurse | Where-Object { -not $_.PSIsContainer })) {
    $copy = $target + $file.FullName.Substring($source.Length)
    if (-not (Test-Path -LiteralPath $copy) -or (Get-Item -LiteralPath $copy).Length -ne $file.Length) {
        $missing += $file.Name
    }
}
if ($missing.Count -gt 0) {
    Stop-With "These files did not arrive in the game folder: $($missing -join ', '). A virus scanner may have removed them."
}
Show 'The mod is in place.'

# ------------------------------------------------------------ version 2

$old = Join-Path $mods $OldModId
$setAside = $false
if (Test-Path -LiteralPath $old) {
    $aside = Join-Path $game $AsideName
    if (-not (Test-Path -LiteralPath $aside)) { [void](New-Item -ItemType Directory -Path $aside) }
    $place = Join-Path $aside $OldModId
    $number = 2
    while (Test-Path -LiteralPath $place) { $place = Join-Path $aside "$OldModId $number"; $number++ }
    # its speech program still runs for half a minute after the game
    for ($try = 1; $try -le 40 -and -not $setAside; $try++) {
        try {
            Move-Item -LiteralPath $old -Destination $place
            $setAside = $true
        } catch {
            if ($env:ITB_NO_WAIT) { break }
            if ($try -eq 1) { Say 'Version 2 is still in use. Waiting up to 40 seconds for it to close.' }
            Start-Sleep -Seconds 1
        }
    }
    if ($setAside) {
        Show "Version 2 was moved to the folder `"$AsideName`" in the game folder. remove.cmd puts it back."
    } else {
        Say 'Version 2, the folder mods\ITB_Speech, could not be moved. Turn it off in the mod loader, otherwise both versions speak at once.'
    }
}

# -------------------------------------------------- the game's settings

# With force_opengl_1 = 0 the mod loader waits forever for the main menu
# and loads no mods, and its message can only be clicked with a mouse.
$save = Get-SaveFolder
if ($save) {
    try {
        if (Edit-Word (Join-Path $save 'settings.lua') '(\["force_opengl_1"\]\s*=\s*)0' '1') {
            Show 'One setting of the game was corrected, so that the loader can load mods. The old file is kept as settings.lua.bak.'
        }
    } catch {
        Say 'The setting force_opengl_1 of the game could not be corrected. If the game shows a box named Restart Required, press its first button.'
    }
}

# A mod that was unticked in the loader's list of mods stays off, however
# often it is installed, and without the mod nothing reads that list.
$switchedOn = $false
foreach ($list in @(Get-ModLists $save)) {
    try {
        if (Edit-Word $list $ModOff 'true') { $switchedOn = $true }
    } catch {
        Say "The mod is switched off in the list of the mod loader, and that could not be changed. $($_.Exception.Message)"
    }
}
if ($switchedOn) { Show 'The mod was switched off in the list of the mod loader. It is on again.' }

# ------------------------------------------------------------------ JAWS

$keys = Set-JawsKeys

$text = 'ITB Access 3 is installed.'
if ($loaderNew) { $text = 'The mod loader and ITB Access 3 are installed.' }
if ($loaderOld) { $text += " The mod loader was updated from $loader to $LoaderVersion." }
if ($setAside) { $text += ' Version 2 is set aside, remove.cmd brings it back.' }
if ($switchedOn) { $text += ' It was switched off in the mod loader and is on again.' }
if ($keys -gt 0) { $text += ' Restart JAWS once, so that it reads its new key file.' }
$text += ' Now start the game. After about half a minute you hear: ITB Access 3.'
if ($loaderNew) { $text += ' The first start may show a box named Restart Required. Press Enter on OK, QUIT, and start the game again. If you hear nothing after two minutes, close the game with Alt F4 and start it again.' }
Say $text
Show "Spoken through: $(Get-SpeechEngine)"
Wait-Key
