# ITB Access - takes the mod out again. Start remove.cmd instead.

param([string]$GameFolder = '')

. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'common.ps1')
Start-Speech
Say 'ITB Access is being removed.'

$game = Find-Game $GameFolder
Show "Game folder: $game"
if (Test-GameRunning) { Stop-With 'Into the Breach is running. Close the game first, then start remove.cmd again.' }
if (-not (Test-CanWrite $game)) { Restart-AsAdministrator $MyInvocation.MyCommand.Path $game }

$mods = Join-Path $game 'mods'
$target = Join-Path $mods $ModId
$parts = @()
if (Test-Path -LiteralPath $target) {
    try { Remove-Item -LiteralPath $target -Recurse -Force }
    catch { Stop-With "The folder mods\$ModId could not be removed. $($_.Exception.Message)" }
    $parts += 'ITB Access 3 is removed.'
} else {
    $parts += 'ITB Access 3 was not installed.'
}

# version 2 goes back to its place, unless a newer copy is there already
$aside = Join-Path $game $AsideName
$back = $false
if (Test-Path -LiteralPath $aside) {
    $kept = @(Get-ChildItem -LiteralPath $aside | Where-Object { $_.PSIsContainer } | Sort-Object LastWriteTime -Descending)
    $old = Join-Path $mods $OldModId
    if ($kept.Count -gt 0 -and -not (Test-Path -LiteralPath $old)) {
        Move-Item -LiteralPath $kept[0].FullName -Destination $old
        $back = $true
        $parts += 'Version 2 is back in its place.'
    }
    if (@(Get-ChildItem -LiteralPath $aside).Count -eq 0) { Remove-Item -LiteralPath $aside -Force }
}
# version 2 needs the same key file, so it only goes when nothing is left
if (-not $back -and -not (Test-Path -LiteralPath (Join-Path $mods $OldModId))) { Remove-JawsKeys }

Say ($parts -join ' ')
Wait-Key
