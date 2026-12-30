# ITB Access - finds out why the game does not start while a screen reader
# is running. Start check_start.cmd instead.
#
# It starts the game through Steam, watches it for up to a minute and a
# half, and writes a report in plain text: how long the game ran, how it
# ended, which programs had loaded files into it, and what the game, the
# mod loader and Windows wrote about it. The report opens in Notepad.
#
# Nothing is changed and nothing is sent anywhere. The name of the Windows
# account and of the computer are replaced in the report.

param([string]$GameFolder = '', [int]$Seconds = 90)

. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'common.ps1')

$Report = New-Object System.Collections.ArrayList
function Add-Line([string]$Text) { [void]$Report.Add($Text) }

# The report must not give away who made it.
function Hide-Names([string]$Text) {
    $pairs = @()
    if ($env:TEMP) { $pairs += , @($env:TEMP, '%TEMP%') }
    if ($env:USERPROFILE) { $pairs += , @($env:USERPROFILE, '%USERPROFILE%') }
    if ($env:USERNAME -and $env:USERNAME.Length -gt 2) { $pairs += , @($env:USERNAME, 'USER') }
    if ($env:COMPUTERNAME -and $env:COMPUTERNAME.Length -gt 2) { $pairs += , @($env:COMPUTERNAME, 'COMPUTER') }
    foreach ($pair in $pairs) {
        foreach ($form in @($pair[0], $pair[0].Replace('\', '/'), $pair[0].Replace('\', '\\'))) {
            $Text = [regex]::Replace($Text, [regex]::Escape($form), $pair[1], 'IgnoreCase')
        }
    }
    return $Text
}

function Add-FileEnd([string]$Path, [string]$Title, [int]$Lines, [datetime]$Since) {
    if (-not (Test-Path -LiteralPath $Path)) { Add-Line "$Title does not exist."; return }
    $item = Get-Item -LiteralPath $Path
    Add-Line ''
    if ($item.LastWriteTime -lt $Since) {
        Add-Line "$Title was not written during this check. Last change $($item.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))."
        return
    }
    Add-Line "$Title, last $Lines lines:"
    foreach ($line in @(Get-Content -LiteralPath $Path -Tail $Lines -Encoding UTF8 -ErrorAction SilentlyContinue)) { Add-Line "    $line" }
}

# ------------------------------------------------------- crash records

<#
    Reads the small crash record (a minidump) that the game writes: what
    went wrong, at which place, and which places are on the stack. That
    shows whose code was running without anybody sending the file itself.
    Works in the same way for a record of a program that hangs.
#>
function Read-CrashRecord([string]$Path) {
    $out = @()
    $data = [System.IO.File]::ReadAllBytes($Path)
    $u32 = { param($at) [BitConverter]::ToUInt32($data, $at) }
    $u64 = { param($at) [BitConverter]::ToUInt64($data, $at) }
    if ($data.Length -lt 32 -or (& $u32 0) -ne 0x504D444D) { return @('This is not a crash record.') }

    $streams = @{}
    $directory = [int](& $u32 12)
    for ($i = 0; $i -lt (& $u32 8); $i++) {
        $entry = $directory + 12 * $i
        $streams[[int](& $u32 $entry)] = [int](& $u32 ($entry + 8))
    }
    $modules = @()
    if ($streams.ContainsKey(4)) {
        $at = $streams[4]
        for ($i = 0; $i -lt (& $u32 $at); $i++) {
            $m = $at + 4 + 108 * $i
            $nameAt = [int](& $u32 ($m + 20))
            $name = [System.Text.Encoding]::Unicode.GetString($data, $nameAt + 4, [int](& $u32 $nameAt))
            $modules += New-Object PSObject -Property @{
                Base = [uint64](& $u64 $m); Size = [uint64](& $u32 ($m + 8)); Name = ($name -split '[\\/]')[-1]
            }
        }
    }
    $place = {
        param($address)
        foreach ($m in $modules) {
            if ($address -ge $m.Base -and $address -lt $m.Base + $m.Size) {
                return ('{0} + {1:x}' -f $m.Name, ($address - $m.Base))
            }
        }
        return $null
    }
    # The thread that failed. A record of a running program names none; then
    # it is the first one, which draws the game and reads the input.
    $thread = $null
    $context = 0
    if ($streams.ContainsKey(6)) {
        $e = $streams[6]
        $thread = & $u32 $e
        $context = [int](& $u32 ($e + 164))
        $address = [uint64](& $u64 ($e + 24))
        $where = & $place $address
        if (-not $where) { $where = 'no known file' }
        $out += ('Error {0:x8} at {1:x8}, in {2}' -f (& $u32 ($e + 8)), $address, $where)
        if ((& $u32 ($e + 8)) -eq 3221225477 -and (& $u32 ($e + 32)) -ge 2) {      # c0000005
            $kind = 'reading'
            if ((& $u64 ($e + 40)) -eq 1) { $kind = 'writing' }
            $out += ('The program was {0} at {1:x8}' -f $kind, (& $u64 ($e + 48)))
        }
    }

    # the stack of that thread: every value that points into a program file
    if ($streams.ContainsKey(3)) {
        $at = $streams[3]
        for ($i = 0; $i -lt (& $u32 $at); $i++) {
            $t = $at + 4 + 48 * $i
            if ($null -ne $thread -and (& $u32 $t) -ne $thread) { continue }
            if ($null -eq $thread) {
                $context = [int](& $u32 ($t + 44))
                $where = & $place ([uint64](& $u32 ($context + 0xB8)))
                if (-not $where) { $where = 'no known file' }
                $out += "The first thread is in $where"
            }
            $esp = [uint64](& $u32 ($context + 0xC4))
            $start = [uint64](& $u64 ($t + 24))
            $size = [int](& $u32 ($t + 32))
            $from = [int](& $u32 ($t + 36))
            $offset = 0
            if ($esp -ge $start -and $esp -lt $start + $size) { $offset = [int]($esp - $start) }
            $found = 0
            $out += 'On the stack, newest first:'
            for ($k = $offset; $k + 4 -le $size -and $found -lt 40; $k += 4) {
                $name = & $place ([uint64](& $u32 ($from + $k)))
                if ($name) { $out += "    $name"; $found++ }
            }
            break
        }
    }
    $names = @($modules | ForEach-Object { $_.Name })
    $out += "Files in the program at that moment: $($names -join ', ')"
    return $out
}

# The same record, made of a program that is still running.
function Get-HangLines($Process) {
    $path = Join-Path ([System.IO.Path]::GetTempPath()) 'itb_access_hang.dmp'
    try {
        Add-Type -Name Dump -Namespace ItbAccess -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("dbghelp.dll", SetLastError = true)]
public static extern bool MiniDumpWriteDump(System.IntPtr process, uint id, System.IntPtr file, int kind, System.IntPtr error, System.IntPtr user, System.IntPtr callback);
'@
        $zero = [IntPtr]::Zero
        $stream = [System.IO.File]::Create($path)
        try {
            $ok = [ItbAccess.Dump]::MiniDumpWriteDump($Process.Handle, [uint32]$Process.Id,
                $stream.SafeFileHandle.DangerousGetHandle(), 0, $zero, $zero, $zero)
        } finally { $stream.Close() }
        if (-not $ok) { return @('Windows did not let the check look into the game.') }
        return Read-CrashRecord $path
    } catch { return @("The check could not look into the game: $($_.Exception.Message)") }
    finally { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}

# -------------------------------------------------------- the computer

function Get-ReaderLines {
    $out = @()
    foreach ($reader in @(@('jfw', 'JAWS'), @('nvda', 'NVDA'), @('Narrator', 'Narrator'), @('ZoomText', 'ZoomText'))) {
        foreach ($p in @(Get-Process -Name $reader[0] -ErrorAction SilentlyContinue)) {
            $version = 'version unknown'
            try { if ($p.Path) { $version = "version $((Get-Item -LiteralPath $p.Path).VersionInfo.ProductVersion)" } } catch { }
            $out += "$($reader[1]) is running, $version"
        }
    }
    if ($out.Count -eq 0) { $out += 'No screen reader was found running.' }
    return $out
}

# -------------------------------------------------------------- the check

if ($env:ITB_TEST_DUMP) {                         # for automatic runs
    Read-CrashRecord $env:ITB_TEST_DUMP | ForEach-Object { Write-Host $_ }
    exit 0
}

Start-Speech
$game = Find-Game $GameFolder
if (Test-GameRunning) { Stop-With 'Into the Breach is already running. Close it first, then start check_start.cmd again.' }
$save = Get-SaveFolder

Say "The game is started now and watched for up to $Seconds seconds. Please do not press anything until you hear that the check is finished."

Add-Line 'ITB Access, start check'
Add-Line "Date: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
try { $os = Get-CimInstance Win32_OperatingSystem; Add-Line "Windows: $($os.Caption), $($os.Version)" } catch { }
try { foreach ($card in @(Get-CimInstance Win32_VideoController)) { Add-Line "Graphics: $($card.Name), driver $($card.DriverVersion)" } } catch { }
foreach ($line in (Get-ReaderLines)) { Add-Line $line }
Add-Line "Speech of this check: $(Get-SpeechEngine)"
foreach ($name in @('Breach.exe', 'opengl32.dll', 'lua5.1.dll', 'lua5.1-original.dll', 'SDL2.dll', 'SDL2-original.dll')) {
    $path = Join-Path $game $name
    if (Test-Path -LiteralPath $path) {
        $item = Get-Item -LiteralPath $path
        Add-Line "File $name, $($item.Length) bytes, $($item.LastWriteTime.ToString('yyyy-MM-dd'))"
    } else { Add-Line "File $name is missing." }
}
$mods = Join-Path $game 'mods'
if (Test-Path -LiteralPath $mods) {
    $names = @(Get-ChildItem -LiteralPath $mods | Where-Object { $_.PSIsContainer } | ForEach-Object { $_.Name })
    Add-Line "Mods: $($names -join ', ')"
}
$switchedOff = $false
foreach ($list in @(Get-ModLists $save)) {
    if ([System.IO.File]::ReadAllText($list) -match $ModOff) { $switchedOff = $true }
}
if ($switchedOff) { Add-Line 'ITB Access is switched off in the list of the mod loader.' }
if ($save -and (Test-Path -LiteralPath (Join-Path $save 'settings.lua'))) {
    foreach ($line in (Get-Content -LiteralPath (Join-Path $save 'settings.lua'))) {
        if ($line -match '"(force_opengl_1|fullscreen|launch_failed|fbo_support)"') { Add-Line "Setting $($line.Trim())" }
    }
}
Add-Line ''

$started = Get-Date
$launch = "steam://rungameid/$SteamAppId"
if ($env:ITB_LAUNCH) { $launch = $env:ITB_LAUNCH }           # for automatic runs
Start-Process $launch

$process = $null
$runs = 0
$files = New-Object System.Collections.ArrayList
$window = $null
$reached = $null
$nextLook = Get-Date
$modLog = $null
if ($save) { $modLog = Join-Path $save 'itb_access.log' }

function Since([datetime]$Time) { return ('{0:0.0}' -f ((Get-Date) - $Time).TotalSeconds) }

while (((Get-Date) - $started).TotalSeconds -lt $Seconds) {
    Start-Sleep -Milliseconds 250
    if (-not $process) {
        $process = @(Get-Process -Name 'Breach' -ErrorAction SilentlyContinue)[0]
        if ($process) {
            $runs++
            $born = Get-Date
            $window = $null
            try { [void]$process.Handle } catch { }       # keeps the exit code readable
            Add-Line "Run $($runs): Breach.exe appeared $(Since $started) seconds after the start"
        } elseif ($runs -gt 0 -and ((Get-Date) - $ended).TotalSeconds -gt 12) { break }
        continue
    }
    $process.Refresh()
    if ($process.HasExited) {
        $code = 'unknown'
        try { $code = '{0} (hexadecimal {0:x8})' -f $process.ExitCode } catch { }
        Add-Line "Run $($runs): Breach.exe ended after $(Since $born) seconds with code $code"
        $ended = Get-Date
        $process = $null
        continue
    }
    if (-not $window -and $process.MainWindowHandle -ne 0) {
        $window = $process.MainWindowTitle
        Add-Line "Run $($runs): a window opened after $(Since $born) seconds, title: $window"
    }
    if ((Get-Date) -ge $nextLook) {
        $nextLook = (Get-Date).AddSeconds(1)
        try {
            foreach ($m in $process.Modules) {
                if (-not $files.Contains($m.FileName)) { [void]$files.Add($m.FileName) }
            }
        } catch { }
        if (-not $reached -and $modLog -and (Test-Path -LiteralPath $modLog) -and (Get-Item -LiteralPath $modLog).LastWriteTime -gt $started) {
            $text = ''
            try { $text = [System.IO.File]::ReadAllText($modLog) } catch { }     # being written
            if ($text -match 'screen: main_menu') {
                $reached = Since $born
                Add-Line "Run $($runs): the mod reported the main menu after $reached seconds"
            }
        }
        if ($reached -and ((Get-Date) - $born).TotalSeconds -gt [double]$reached + 10) { break }
    }
}

$result = ''
$hang = @()
if ($process -and -not $reached) { $hang = @(Get-HangLines $process) }
if ($process) {
    if ($reached) { $result = 'The game started and runs, and the mod has read the main menu.' }
    elseif ($process.Responding) { $result = "The game is running, but the mod has not reported the main menu within $Seconds seconds." }
    else { $result = 'The game is running but does not answer.' }
} elseif ($runs -gt 0) { $result = 'The game started and closed by itself.' }
else { $result = "The game did not appear within $Seconds seconds after Steam was asked to start it." }
if ($switchedOff -and -not $reached) { $result += ' ITB Access is switched off in the mod loader. Start install.cmd, it switches the mod on again.' }
Add-Line "Result: $result"
if ($hang.Count -gt 0) {
    Add-Line ''
    Add-Line 'What the game was doing at the end of the check:'
    foreach ($line in $hang) { Add-Line "    $line" }
}

# --------------------------------------------------- what was left behind

if (-not $env:ITB_NO_WAIT) { Start-Sleep -Seconds 2 }        # Windows writes its events late
$system = $env:SystemRoot
Add-Line ''
Add-Line 'Files loaded into the game that belong neither to Windows nor to the game:'
$foreign = @($files | Where-Object { $_ -and -not $_.StartsWith($game, 'OrdinalIgnoreCase') -and
    -not ($system -and $_.StartsWith($system, 'OrdinalIgnoreCase')) })
if ($foreign.Count -eq 0) { Add-Line '    none seen' }
foreach ($path in $foreign) {
    $version = ''
    try { $info = (Get-Item -LiteralPath $path).VersionInfo; $version = ", $($info.CompanyName), $($info.FileVersion)" } catch { }
    Add-Line "    $path$version"
}
Add-Line "All files seen in the game: $(@($files | ForEach-Object { ($_ -split '[\\/]')[-1] }) -join ', ')"

$dumps = @()
foreach ($folder in @($save, $game)) {
    if ($folder) { $dumps += @(Get-ChildItem -LiteralPath $folder -Filter '*.dmp' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $started }) }
}
foreach ($dump in $dumps) {
    Add-Line ''
    Add-Line "Crash record $($dump.Name), $($dump.Length) bytes:"
    try { foreach ($line in (Read-CrashRecord $dump.FullName)) { Add-Line "    $line" } }
    catch { Add-Line "    could not be read: $($_.Exception.Message)" }
}

try {
    $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000, 1001, 1002; StartTime = $started } -ErrorAction Stop |
        Where-Object { $_.Message -match 'Breach' })
    foreach ($found in $events) {
        Add-Line ''
        Add-Line "Windows event $($found.Id):"
        foreach ($line in ($found.Message -split "`r?`n")) { if ($line.Trim()) { Add-Line "    $($line.Trim())" } }
    }
} catch { Add-Line 'Windows has recorded no error of the game.' }

if ($save) {
    Add-FileEnd (Join-Path $save 'log.txt') 'The log of the game, log.txt' 40 $started
    Add-FileEnd (Join-Path $save 'error.txt') 'The errors of the game, error.txt' 40 $started
    Add-FileEnd (Join-Path $save 'itb_access.log') 'The log of the mod, itb_access.log' 60 $started
} else { Add-Line 'The folder with the saved games was not found.' }
Add-FileEnd (Join-Path $game 'modloader.log') 'The log of the mod loader, modloader.log' 60 $started

$path = Join-Path $Package 'start check report.txt'
[System.IO.File]::WriteAllText($path, (Hide-Names (($Report -join "`r`n") + "`r`n")), (New-Object System.Text.UTF8Encoding($true)))
Say "The check is finished. $result The report opens in Notepad now. It is the file: start check report, in the folder of ITB Access."
if (-not $env:ITB_NO_WAIT) { Start-Process notepad.exe "`"$path`"" }
Wait-Key
