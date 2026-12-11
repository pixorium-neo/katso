#Requires -Version 5.1
<#
    Katso.Core.psm1 - this is the engine, the GUI just calls into it

    A few house rules I stuck to in here:
      * every remote call goes through Resolve-KatsoTarget first, I did this
        because I never want Katso touching anything outside the networks you allow in Settings
      * there's no delete anywhere, not files, not registry, not services,
        not even old entries in the library, I did this on purpose so nobody
        can wreck a PC with it
      * it all runs as whoever opened Katso, the AMT password is the only
        remote password I ever ask for, and it's never saved
#>

$script:ModulePath = $PSCommandPath
$script:AppRoot    = Split-Path -Parent $PSCommandPath
$script:DataDir    = Join-Path $env:LOCALAPPDATA 'Katso'
$script:Config     = $null

# I block these because killing any of them either bluescreens the PC or kicks the user out
$script:ProtectedProcesses = @('system','idle','smss.exe','csrss.exe','wininit.exe','winlogon.exe',
                               'services.exe','lsass.exe','lsaiso.exe','fontdrvhost.exe','dwm.exe',
                               'svchost.exe','memory compression','registry','secure system')

if (-not (Test-Path -LiteralPath $script:DataDir)) {
    New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null
}

#region ---------------------------------------------------------------- Basics

function Get-KatsoModulePath { $script:ModulePath }
function Get-KatsoDataDir    { $script:DataDir }

function Write-KatsoLog {
    param([Parameter(Mandatory)][string]$Message)
    try {
        $line = '{0:yyyy-MM-dd HH:mm:ss}  {1}  {2}' -f (Get-Date), $env:USERNAME, $Message
        Add-Content -LiteralPath (Join-Path $script:DataDir 'katso.log') -Value $line -Encoding UTF8
    } catch { }
}

function Get-KatsoSettingsPath { Join-Path $script:DataDir 'settings.json' }

function Get-KatsoSettingsRaw {
    # I read the per-user settings into a plain hashtable so I can update one bit without losing the rest
    $h = [ordered]@{}
    $p = Get-KatsoSettingsPath
    if (Test-Path -LiteralPath $p) {
        $o = Get-Content -LiteralPath $p -Raw | ConvertFrom-Json
        if ($o) { $o.PSObject.Properties | ForEach-Object { $h[$_.Name] = $_.Value } }
    }
    return $h
}

function Save-KatsoSettingsRaw {
    param([Parameter(Mandatory)]$Settings)
    $p = Get-KatsoSettingsPath
    $tmp = "$p.new"
    ConvertTo-Json -InputObject ([pscustomobject]$Settings) -Depth 5 | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $p -Force
}

function Get-KatsoPasswordHash {
    param([Parameter(Mandatory)][Security.SecureString]$Password, [Parameter(Mandatory)][byte[]]$Salt, [int]$Iterations = 200000)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)
    try {
        $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
        $kdf   = New-Object Security.Cryptography.Rfc2898DeriveBytes($plain, $Salt, $Iterations, [Security.Cryptography.HashAlgorithmName]::SHA256)
        $hash  = [Convert]::ToBase64String($kdf.GetBytes(32))
        $kdf.Dispose()
        return $hash
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

function Test-KatsoPasswordSet {
    $h = Get-KatsoSettingsRaw
    return [bool]($h.Contains('PasswordHash') -and $h['PasswordHash'])
}

function Test-KatsoPassword {
    # No password set means the lock is off, so anything passes
    param([Security.SecureString]$Password)
    $h = Get-KatsoSettingsRaw
    if (-not ($h.Contains('PasswordHash') -and $h['PasswordHash'])) { return $true }
    if (-not $Password) { return $false }
    $iter = if ($h.Contains('PasswordIterations')) { [int]$h['PasswordIterations'] } else { 200000 }
    $calc = Get-KatsoPasswordHash -Password $Password -Salt ([Convert]::FromBase64String([string]$h['PasswordSalt'])) -Iterations $iter
    return ($calc -ceq [string]$h['PasswordHash'])
}

function Set-KatsoPassword {
    <#
        I only ever store a salted PBKDF2-SHA256 hash, never the password itself
        Leave NewPassword empty to turn the lock off again
    #>
    param([Security.SecureString]$CurrentPassword, [Security.SecureString]$NewPassword)
    if (-not (Test-KatsoPassword -Password $CurrentPassword)) { throw 'The current Katso password is wrong.' }
    $h = Get-KatsoSettingsRaw
    if (-not $NewPassword -or $NewPassword.Length -eq 0) {
        foreach ($k in 'PasswordHash', 'PasswordSalt', 'PasswordIterations') { if ($h.Contains($k)) { $h.Remove($k) } }
        Save-KatsoSettingsRaw $h
        Write-KatsoLog 'App password turned off'
        return 'Password removed, Katso opens without one now.'
    }
    if ($NewPassword.Length -lt 6) { throw 'Use at least 6 characters.' }
    $salt = New-Object byte[] 16
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($salt); $rng.Dispose()
    $h['PasswordSalt'] = [Convert]::ToBase64String($salt)
    $h['PasswordIterations'] = 200000
    $h['PasswordHash'] = Get-KatsoPasswordHash -Password $NewPassword -Salt $salt -Iterations 200000
    Save-KatsoSettingsRaw $h
    Write-KatsoLog 'App password set'
    'Password saved.'
}

function Get-KatsoConfig {
    param([switch]$Reload)
    $path = Join-Path $script:AppRoot 'katso.config.json'
    $user = Get-KatsoSettingsPath
    # I stamp both files so every open window and background job picks up new settings without a restart
    $stamp = '{0}|{1}' -f $(if (Test-Path -LiteralPath $path) { (Get-Item -LiteralPath $path).LastWriteTimeUtc.Ticks }),
                          $(if (Test-Path -LiteralPath $user) { (Get-Item -LiteralPath $user).LastWriteTimeUtc.Ticks })
    if ($script:Config -and -not $Reload -and $script:ConfigStamp -eq $stamp) { return $script:Config }
    $raw = if (Test-Path -LiteralPath $path) { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }

    $list    = @($raw.Scopes)
    $tls     = [bool]$raw.AmtUseTls
    $amtUser = 'admin'
    $saved   = Get-KatsoSettingsRaw
    # I let the Settings screen win over the shipped file so each person can set their own networks
    if ($saved.Contains('Scopes') -and @($saved['Scopes']).Count) { $list = @($saved['Scopes']) }
    if ($saved.Contains('AmtUseTls')) { $tls = [bool]$saved['AmtUseTls'] }
    if ($saved.Contains('AmtUser') -and $saved['AmtUser']) { $amtUser = [string]$saved['AmtUser'] }

    $scopes = @()
    foreach ($x in $list) {
        if (-not $x -or -not $x.Range) { continue }
        # older settings files used a VLAN number, I just turn those into a label
        $label = if ($x.PSObject.Properties['Label'] -and $x.Label) { [string]$x.Label } elseif ($x.PSObject.Properties['Vlan']) { "VLAN $($x.Vlan)" } else { 'Network' }
        $scopes += ConvertFrom-KatsoRange -Range ([string]$x.Range) -Label $label
    }

    $script:ConfigStamp = $stamp
    $script:Config = [pscustomobject]@{
        Scopes              = $scopes
        AmtUser             = $amtUser
        AmtUseTls           = $tls
        AmtIgnoreCertErrors = [bool]$raw.AmtIgnoreCertErrors
        PingTimeoutMs       = [int]$(if ($raw.PingTimeoutMs) { $raw.PingTimeoutMs } else { 600 })
        TcpProbe            = [bool]$raw.TcpProbeWhenNoPing
    }
    return $script:Config
}

function Get-KatsoScopeText {
    $s = @((Get-KatsoConfig).Scopes)
    if ($s.Count -eq 0) { return 'no networks set up yet' }
    $s | ForEach-Object { '{0}: {1}' -f $_.Label, $_.Range }
}

function Save-KatsoSettings {
    # I ask for the Katso password here (if one is set) because changing the scope is the one thing that could point this at the wrong network
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Scopes, [bool]$AmtUseTls, [string]$AmtUser = 'admin',
          [Security.SecureString]$Password)
    if (-not (Test-KatsoPassword -Password $Password)) { throw 'Wrong Katso password, settings were not saved.' }
    $clean = @()
    foreach ($x in $Scopes) {
        $parsed = ConvertFrom-KatsoRange -Range ([string]$x.Range) -Label ([string]$x.Label)
        $clean += [pscustomobject][ordered]@{ Label = $parsed.Label; Range = $parsed.Range }
    }
    if ($clean.Count -gt 8) { throw 'Katso keeps it to 8 networks at most.' }
    $total = 0
    foreach ($x in $clean) { $pr = ConvertFrom-KatsoRange -Range $x.Range -Label $x.Label; $total += ($pr.End - $pr.Start + 1) }
    if ($total -gt 16384) { throw "That's $total addresses in total, Katso allows 16384 at most so a scan stays quick and polite." }
    $AmtUser = $AmtUser.Trim()
    if ($AmtUser -notmatch '^[A-Za-z0-9._\\@-]{1,64}$') { throw "'$AmtUser' doesn't look like an AMT user name." }
    $h = Get-KatsoSettingsRaw
    $h['Scopes'] = $clean; $h['AmtUseTls'] = $AmtUseTls; $h['AmtUser'] = $AmtUser
    Save-KatsoSettingsRaw $h
    [void](Get-KatsoConfig -Reload)
    Write-KatsoLog ("Settings saved, scope is now " + ((Get-KatsoScopeText) -join '; ') + ", AMT user $AmtUser, AMT TLS $AmtUseTls")
    'Settings saved.'
}

#endregion

#region ---------------------------------------------------------------- Scope guard (only the networks from Settings)

function ConvertTo-KatsoIPInt {
    param([Parameter(Mandatory)][string]$IP)
    $addr = $null
    if (-not [Net.IPAddress]::TryParse($IP, [ref]$addr)) { throw "Not an IP address: $IP" }
    if ($addr.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) { throw "Not an IPv4 address: $IP" }
    $b = $addr.GetAddressBytes()
    return ([int64]$b[0] * 16777216) + ([int64]$b[1] * 65536) + ([int64]$b[2] * 256) + [int64]$b[3]
}

function ConvertFrom-KatsoIPInt {
    param([Parameter(Mandatory)][int64]$Value)
    '{0}.{1}.{2}.{3}' -f [int][math]::Floor($Value / 16777216), [int]([math]::Floor($Value / 65536) % 256),
                         [int]([math]::Floor($Value / 256) % 256), [int]($Value % 256)
}

function ConvertFrom-KatsoRange {
    # I take three styles here because people write ranges differently: 10.0.5.2-254, 10.0.5.2-10.0.5.254 or 10.0.5.0/24
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Range, [AllowEmptyString()][string]$Label = 'Network')
    $Label = $Label.Trim()
    if ($Label -notmatch '^[A-Za-z0-9][A-Za-z0-9 _.\-]{0,23}$') { throw "Network name '$Label' should be 1-24 letters, numbers, spaces, dots or dashes." }
    $r = $Range.Trim()
    if ($r -match '^(\d{1,3}(?:\.\d{1,3}){3})\s*/\s*(\d{1,2})$') {
        $prefix = [int]$Matches[2]
        if ($prefix -lt 19 -or $prefix -gt 30) { throw "${Label}: '$r' has to be between /19 and /30." }
        $ipInt = ConvertTo-KatsoIPInt $Matches[1]
        $size  = [int64][math]::Pow(2, 32 - $prefix)
        $net   = $ipInt - ($ipInt % $size)
        $start = $net + 1; $end = $net + $size - 2
    } elseif ($r -match '^(\d{1,3}(?:\.\d{1,3}){3})\s*-\s*(\d{1,3}(?:\.\d{1,3}){3})$') {
        $start = ConvertTo-KatsoIPInt $Matches[1]; $end = ConvertTo-KatsoIPInt $Matches[2]
    } elseif ($r -match '^(\d{1,3}\.\d{1,3}\.\d{1,3}\.)(\d{1,3})\s*-\s*(\d{1,3})$') {
        $start = ConvertTo-KatsoIPInt ($Matches[1] + $Matches[2]); $end = ConvertTo-KatsoIPInt ($Matches[1] + $Matches[3])
    } else {
        throw "${Label}: I can't read '$r', try something like 10.0.5.2-254 or 10.0.5.0/24"
    }
    if ($end -lt $start) { throw "${Label}: the range '$r' ends before it starts." }
    if (($end - $start + 1) -gt 8192) { throw "${Label}: '$r' is too big, keep each range to 8192 addresses or fewer." }
    # I refuse loopback, multicast and broadcast space because scanning those never makes sense
    $first = [math]::Floor($start / 16777216); $last = [math]::Floor($end / 16777216)
    if ($first -eq 0 -or $first -eq 127 -or $last -ge 224) { throw "${Label}: '$r' isn't a normal host range." }
    [pscustomobject]@{
        Label = $Label
        Range = '{0}-{1}' -f (ConvertFrom-KatsoIPInt $start), (ConvertFrom-KatsoIPInt $end)
        Start = $start
        End   = $end
    }
}

function Get-KatsoNetworkForIP {
    param([Parameter(Mandatory)][string]$IP)
    $i = $null
    try { $i = ConvertTo-KatsoIPInt $IP } catch { return $null }
    foreach ($s in (Get-KatsoConfig).Scopes) {
        if ($i -ge $s.Start -and $i -le $s.End) { return $s.Label }
    }
    return $null
}

function Get-KatsoScopeForIP {
    param([Parameter(Mandatory)][string]$IP)
    $i = ConvertTo-KatsoIPInt $IP
    (Get-KatsoConfig).Scopes | Where-Object { $i -ge $_.Start -and $i -le $_.End } | Select-Object -First 1
}

function Test-KatsoInScope {
    param([Parameter(Mandatory)][string]$IP)
    return ($null -ne (Get-KatsoNetworkForIP $IP))
}

function Resolve-KatsoTarget {
    # I did this as the one gatekeeper, it hands back the PC or throws if it's outside the networks allowed in Settings
    param([Parameter(Mandatory)][string]$ComputerName)
    if (@((Get-KatsoConfig).Scopes).Count -eq 0) { throw 'No networks are set up yet. Open Settings and add the IP ranges Katso is allowed to use.' }
    $name = $ComputerName.Trim().TrimStart('\')
    if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9\.\-]{0,252}$') { throw "'$ComputerName' is not a valid computer name or IPv4 address." }

    $parsed = $null
    if ([Net.IPAddress]::TryParse($name, [ref]$parsed)) {
        if (-not (Test-KatsoInScope $name)) { throw "BLOCKED: $name is outside the Katso scope ($((Get-KatsoScopeText) -join ', '))." }
        $host_ = $name
        try { $host_ = ([Net.Dns]::GetHostEntry($name)).HostName } catch { }
        return [pscustomobject]@{ Input = $ComputerName; Name = $host_; IP = $name; Network = Get-KatsoNetworkForIP $name }
    }

    try { $addrs = [Net.Dns]::GetHostAddresses($name) } catch { throw "Cannot resolve '$name' in DNS." }
    $v4 = @($addrs | Where-Object { $_.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork } | ForEach-Object { $_.IPAddressToString })
    if ($v4.Count -eq 0) { throw "'$name' has no IPv4 address in DNS." }
    $outside = @($v4 | Where-Object { -not (Test-KatsoInScope $_) })
    if ($outside.Count -gt 0) {
        throw "BLOCKED: $name resolves to $($outside -join ', '), which is outside the Katso scope ($((Get-KatsoScopeText) -join ', '))."
    }
    return [pscustomobject]@{ Input = $ComputerName; Name = $name; IP = $v4[0]; Network = Get-KatsoNetworkForIP $v4[0] }
}

#endregion

#region ---------------------------------------------------------------- CIM plumbing (current user's credentials)

function New-KatsoCimSession {
    param([Parameter(Mandatory)]$Target)
    try {
        return New-CimSession -ComputerName $Target.Name -OperationTimeoutSec 30 -ErrorAction Stop
    } catch {
        # I fall back to DCOM here because plenty of PCs don't have WinRM on, and it's what WMIC used anyway
        $opt = New-CimSessionOption -Protocol Dcom
        return New-CimSession -ComputerName $Target.Name -SessionOption $opt -OperationTimeoutSec 30 -ErrorAction Stop
    }
}

function Invoke-KatsoCim {
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][scriptblock]$Script)
    $t = Resolve-KatsoTarget $ComputerName
    $s = New-KatsoCimSession $t
    try { & $Script $s $t } finally { if ($s) { $s | Remove-CimSession -ErrorAction SilentlyContinue } }
}

function Get-KatsoRegValue {
    # I kept this read-only on purpose, it only ever reads values, never writes or deletes
    param($Session, [string]$Key, [string]$Value, [ValidateSet('String','MultiString','DWord','KeyExists','EnumKey')][string]$Type = 'String')
    $HKLM = [uint32]2147483650
    $m = switch ($Type) {
        'String'      { 'GetStringValue' }
        'MultiString' { 'GetMultiStringValue' }
        'DWord'       { 'GetDWORDValue' }
        default       { 'EnumKey' }
    }
    $a = @{ hDefKey = $HKLM; sSubKeyName = $Key }
    if ($Type -in 'String','MultiString','DWord') { $a.sValueName = $Value }
    $r = Invoke-CimMethod -CimSession $Session -Namespace root/default -ClassName StdRegProv -MethodName $m -Arguments $a -ErrorAction Stop
    switch ($Type) {
        'KeyExists'   { return ($r.ReturnValue -eq 0) }
        'EnumKey'     { if ($r.ReturnValue -eq 0) { return @($r.sNames) } else { return @() } }
        'String'      { return $r.sValue }
        'MultiString' { return @($r.sValue) }
        'DWord'       { return $r.uValue }
    }
}

#endregion

#region ---------------------------------------------------------------- Computer library (scan the allowed networks)

function Get-KatsoLibraryPath { Join-Path $script:DataDir 'library.json' }

function Get-KatsoLibrary {
    $p = Get-KatsoLibraryPath
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    $items = @((Get-Content -LiteralPath $p -Raw | ConvertFrom-Json) | ForEach-Object { $_ })
    # I filter again here because someone might hand edit the json and sneak an out of scope IP in
    $items = @($items | Where-Object { $_ -and $_.IP -and (Test-KatsoInScope $_.IP) })
    # older libraries don't have every column yet, I just add the missing ones as blanks
    foreach ($e in $items) {
        foreach ($p in 'Network', 'Kind', 'Services', 'Web', 'User', 'Model', 'Serial', 'OS', 'MAC', 'AMT', 'Details') {
            if (-not $e.PSObject.Properties[$p]) { $e | Add-Member -NotePropertyName $p -NotePropertyValue '' }
        }
        $e.Network = Get-KatsoNetworkForIP $e.IP
    }
    return $items
}

function Save-KatsoLibrary {
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items)
    $p = Get-KatsoLibraryPath
    $tmp = "$p.new"
    ConvertTo-Json -InputObject @($Items) -Depth 4 | Set-Content -LiteralPath $tmp -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $p -Force
}

function New-KatsoLibraryEntry {
    param($IP, $Name, $Network)
    [pscustomobject][ordered]@{
        Name = $Name; IP = $IP; Network = $Network; Online = $true
        Kind = ''; Services = ''; Web = ''
        User = ''; Model = ''; Serial = ''; OS = ''; MAC = ''; AMT = ''
        FirstSeen = (Get-Date).ToString('yyyy-MM-dd HH:mm'); LastSeen = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Details = ''
    }
}

function Invoke-KatsoScan {
    # I only sweep the networks from Settings, and PCs that don't answer
    # just get marked offline, I did this so nothing ever drops out of the library
    $cfg = Get-KatsoConfig
    $ips = New-Object System.Collections.Generic.List[string]
    foreach ($s in $cfg.Scopes) {
        for ($i = $s.Start; $i -le $s.End; $i++) { $ips.Add((ConvertFrom-KatsoIPInt $i)) }
    }
    foreach ($ip in $ips) { if (-not (Test-KatsoInScope $ip)) { throw "Internal scope error on $ip" } }

    $alive = New-Object System.Collections.Generic.HashSet[string]
    $batch = 128
    for ($o = 0; $o -lt $ips.Count; $o += $batch) {
        $chunk = $ips.GetRange($o, [math]::Min($batch, $ips.Count - $o))
        $pairs = foreach ($ip in $chunk) {
            $p = New-Object Net.NetworkInformation.Ping
            [pscustomobject]@{ IP = $ip; Ping = $p; Task = $p.SendPingAsync($ip, $cfg.PingTimeoutMs) }
        }
        try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($pairs | ForEach-Object Task), ($cfg.PingTimeoutMs + 3000)) } catch { }
        foreach ($x in $pairs) {
            if ($x.Task.Status -eq 'RanToCompletion' -and $x.Task.Result.Status -eq 'Success') { [void]$alive.Add($x.IP) }
            $x.Ping.Dispose()
        }
    }

    if ($cfg.TcpProbe) {
        # I added this because a lot of PCs block ping but still answer on SMB or RPC
        $rest = @($ips | Where-Object { -not $alive.Contains($_) })
        for ($o = 0; $o -lt $rest.Count; $o += $batch) {
            $chunk = $rest[$o..([math]::Min($o + $batch, $rest.Count) - 1)]
            $pairs = foreach ($ip in $chunk) {
                foreach ($port in 445, 135) {
                    $c = New-Object Net.Sockets.TcpClient
                    [pscustomobject]@{ IP = $ip; Client = $c; Task = $c.ConnectAsync($ip, $port) }
                }
            }
            try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($pairs | ForEach-Object Task), 800) } catch { }
            foreach ($x in $pairs) {
                if ($x.Task.Status -eq 'RanToCompletion' -and $x.Client.Connected) { [void]$alive.Add($x.IP) }
                try { $x.Client.Close() } catch { }
            }
        }
    }

    $lib   = @(Get-KatsoLibrary)
    $now   = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    foreach ($e in $lib) { $e.Online = $false }
    $found = 0
    foreach ($ip in $alive) {
        $name = ''
        try { $name = ([Net.Dns]::GetHostEntry($ip)).HostName.Split('.')[0].ToUpper() } catch { }
        $match = $null
        if ($name) { $match = $lib | Where-Object { $_.Name -eq $name } | Select-Object -First 1 }
        if (-not $match) { $match = $lib | Where-Object { $_.IP -eq $ip -and (-not $_.Name -or -not $name) } | Select-Object -First 1 }
        if ($match) {
            $match.IP = $ip; $match.Network = Get-KatsoNetworkForIP $ip; $match.Online = $true; $match.LastSeen = $now
            if ($name) { $match.Name = $name }
        } else {
            $lib += New-KatsoLibraryEntry -IP $ip -Name $name -Network (Get-KatsoNetworkForIP $ip)
        }
        $found++
    }
    Save-KatsoLibrary -Items $lib
    Write-KatsoLog "Scan finished: $found online of $($ips.Count) addresses ($((Get-KatsoScopeText) -join '; '))"
    return @(Get-KatsoLibrary)
}

function Get-KatsoQuickInventory {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $cs   = Get-CimInstance -CimSession $s Win32_ComputerSystem -ErrorAction Stop
        $os   = Get-CimInstance -CimSession $s Win32_OperatingSystem -ErrorAction SilentlyContinue
        $bios = Get-CimInstance -CimSession $s Win32_BIOS -ErrorAction SilentlyContinue
        $nic  = Get-CimInstance -CimSession $s Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = TRUE' -ErrorAction SilentlyContinue |
                Where-Object { $_.IPAddress -contains $t.IP } | Select-Object -First 1
        $amt  = Test-KatsoTcpPort -IP $t.IP -Port 16992 -TimeoutMs 700
        [pscustomobject]@{
            User   = [string]$cs.UserName
            Model  = ('{0} {1}' -f $cs.Manufacturer, $cs.Model).Trim()
            Serial = [string]$(if ($bios) { $bios.SerialNumber })
            OS     = [string]$(if ($os) { '{0} ({1})' -f ($os.Caption -replace 'Microsoft ', ''), $os.BuildNumber })
            MAC    = [string]$(if ($nic) { $nic.MACAddress })
            AMT    = $(if ($amt) { 'Yes' } else { 'No' })
        }
    }
}

function Invoke-KatsoEnrich {
    # I run 12 at a time here because doing every PC one by one was painfully slow
    $lib = @(Get-KatsoLibrary)
    $targets = @($lib | Where-Object { $_.Online })
    if ($targets.Count -eq 0) { return $lib }
    $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass
    $iss.ImportPSModule($script:ModulePath)
    $pool = [runspacefactory]::CreateRunspacePool(1, 12, $iss, $Host)
    $pool.Open()
    $jobs = foreach ($e in $targets) {
        $ps = [powershell]::Create(); $ps.RunspacePool = $pool
        $key = if ($e.Name) { $e.Name } else { $e.IP }
        [void]$ps.AddCommand('Get-KatsoQuickInventory').AddParameter('ComputerName', $key)
        [pscustomobject]@{ Entry = $e; PS = $ps; Handle = $ps.BeginInvoke() }
    }
    foreach ($j in $jobs) {
        try {
            $r = $j.PS.EndInvoke($j.Handle) | Select-Object -First 1
            if ($r) {
                foreach ($p in 'User','Model','Serial','OS','MAC','AMT') { if ($r.$p) { $j.Entry.$p = $r.$p } }
                $j.Entry.Details = 'OK ' + (Get-Date).ToString('yyyy-MM-dd HH:mm')
            } elseif ($j.PS.Streams.Error.Count) {
                $j.Entry.Details = 'No access: ' + $j.PS.Streams.Error[0].Exception.Message
            }
        } catch { $j.Entry.Details = 'No access: ' + $_.Exception.Message }
        $j.PS.Dispose()
    }
    $pool.Close(); $pool.Dispose()
    Save-KatsoLibrary -Items $lib
    Write-KatsoLog "Library details refreshed for $($targets.Count) machines"
    return @(Get-KatsoLibrary)
}

#endregion

#region ---------------------------------------------------------------- Service scan (read-only: servers, BMC/IPMI, printers, web UIs...)

$script:ServicePorts = [ordered]@{
    22 = 'SSH'; 23 = 'Telnet'; 80 = 'HTTP'; 135 = 'RPC'; 443 = 'HTTPS'; 445 = 'SMB'; 631 = 'IPP'; 1433 = 'SQL'
    3306 = 'MySQL'; 3389 = 'RDP'; 5900 = 'VNC'; 5985 = 'WinRM'; 8080 = 'HTTP-alt'; 8443 = 'HTTPS-alt'; 9100 = 'Printer'
    16992 = 'AMT'; 17988 = 'iLO-VM'; 5120 = 'BMC-media'
}

function Test-KatsoIpmi {
    # I send the standard ASF/RMCP "presence ping" on UDP 623, it's the polite way to ask "is there a BMC here?" and needs no login
    param([Parameter(Mandatory)][string]$IP, [int]$TimeoutMs = 700)
    if (-not (Test-KatsoInScope $IP)) { throw "BLOCKED: $IP is outside the Katso scope." }
    $u = New-Object Net.Sockets.UdpClient
    try {
        $u.Client.ReceiveTimeout = $TimeoutMs
        $ping = [byte[]](0x06, 0x00, 0xFF, 0x06, 0x00, 0x00, 0x11, 0xBE, 0x80, 0x00, 0x00, 0x00)
        [void]$u.Send($ping, $ping.Length, $IP, 623)
        $ep = New-Object Net.IPEndPoint([Net.IPAddress]::Any, 0)
        $resp = $u.Receive([ref]$ep)
        return ($resp.Length -ge 9 -and $resp[8] -eq 0x40)   # 0x40 = presence pong
    } catch { return $false } finally { $u.Close() }
}

function Get-KatsoWebTitle {
    # Read-only peek at a web UI: one GET, no login, no form posts, no following redirects off the box
    param([Parameter(Mandatory)][string]$IP, [int]$Port, [bool]$Tls)
    if (-not (Test-KatsoInScope $IP)) { throw "BLOCKED: $IP is outside the Katso scope." }
    $scheme = if ($Tls) { 'https' } else { 'http' }
    $url = '{0}://{1}:{2}/' -f $scheme, $IP, $Port
    for ($hop = 0; $hop -lt 2; $hop++) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $req = [Net.HttpWebRequest]::Create($url)
            $req.Method = 'GET'; $req.Timeout = 2500; $req.ReadWriteTimeout = 2500; $req.AllowAutoRedirect = $false
            $req.UserAgent = 'Katso read-only service scan'
            # I accept self-signed certs here only because this is a look-only probe, nothing is ever sent
            if ($Tls) { $req.ServerCertificateValidationCallback = [KatsoTls]::Callback }
            try { $resp = $req.GetResponse() } catch {
                # a 401 login page still has a useful title, so I dig the response out of the error
                $we = $_.Exception; while ($we -and -not ($we -is [Net.WebException])) { $we = $we.InnerException }
                if (-not $we -or -not $we.Response) { return '' }
                $resp = $we.Response
            }
            $code = [int]$resp.StatusCode
            $server = [string]$resp.Headers['Server']
            if ($code -ge 300 -and $code -lt 400 -and $resp.Headers['Location']) {
                $loc = [string]$resp.Headers['Location']; $resp.Close()
                # I only follow a redirect if it stays on the same box
                $next = $null
                if ($loc.StartsWith('/')) { $next = '{0}://{1}:{2}{3}' -f $scheme, $IP, $Port, $loc }
                elseif ($loc -match "^(https?)://$([regex]::Escape($IP))(:\d+)?(/.*)?$") { $next = $loc }
                if ($next) { $url = $next; if ($next.StartsWith('https')) { $Tls = $true }; continue }
                return "redirects elsewhere"
            }
            $rd = New-Object IO.StreamReader($resp.GetResponseStream())
            $buf = New-Object char[] 32768
            $n = $rd.Read($buf, 0, $buf.Length); $rd.Close(); $resp.Close()
            $html = New-Object string($buf, 0, [math]::Max(0, $n))
            $title = if ($html -match '(?is)<title[^>]*>\s*(.*?)\s*</title>') { ($Matches[1] -replace '\s+', ' ') } else { '' }
            if ($title.Length -gt 60) { $title = $title.Substring(0, 60) }
            $out = @($title, $server) | Where-Object { $_ }
            return ($out -join ' | ')
        } catch { return '' }
    }
    return ''
}

function Get-KatsoHostServices {
    <#
        Read-only fingerprint of one host: which common ports answer, is there a BMC/IPMI, and what do its
        web pages call themselves. It never logs in, never sends a password, never changes anything
    #>
    param([Parameter(Mandatory)][string]$IP)
    if (-not (Test-KatsoInScope $IP)) { throw "BLOCKED: $IP is outside the Katso scope." }
    $open = New-Object System.Collections.Generic.List[int]
    $pairs = foreach ($port in $script:ServicePorts.Keys) {
        $c = New-Object Net.Sockets.TcpClient
        [pscustomobject]@{ Port = [int]$port; Client = $c; Task = $c.ConnectAsync($IP, [int]$port) }
    }
    try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($pairs | ForEach-Object Task), 1200) } catch { }
    foreach ($x in $pairs) {
        if ($x.Task.Status -eq 'RanToCompletion' -and $x.Client.Connected) { $open.Add($x.Port) }
        try { $x.Client.Close() } catch { }
    }
    $ipmi = Test-KatsoIpmi -IP $IP
    $names = @($open | Sort-Object | ForEach-Object { $script:ServicePorts[[object]$_] })
    if ($ipmi) { $names += 'IPMI' }

    $web = ''
    foreach ($w in @(@{ P = 443; T = $true }, @{ P = 80; T = $false }, @{ P = 8443; T = $true }, @{ P = 8080; T = $false })) {
        if ($open.Contains($w.P)) { $web = Get-KatsoWebTitle -IP $IP -Port $w.P -Tls $w.T; if ($web) { break } }
    }

    # I guess what the box is from what answered, it's a hint, not gospel
    $bmcWords = 'iDRAC|iLO|Integrated Lights|IPMI|BMC|Supermicro|MegaRAC|XClarity|IMM|Lenovo XCC|AMI'
    $kind = if ($ipmi -or $open.Contains(17988) -or $open.Contains(5120) -or $web -match $bmcWords) { 'BMC / IPMI' }
            elseif ($open.Contains(9100) -or ($open.Contains(631) -and -not $open.Contains(445)) -or $web -match 'printer|LaserJet|Brother|Canon|Epson|Xerox|Kyocera|Ricoh|Lexmark') { 'Printer' }
            elseif ($open.Contains(16992) -and $open.Contains(445)) { 'Windows PC (AMT)' }
            elseif ($open.Contains(445) -and ($open.Contains(1433) -or $open.Contains(5985)) -and -not $open.Contains(3389)) { 'Windows server' }
            elseif ($open.Contains(445) -or $open.Contains(135)) { 'Windows PC' }
            elseif ($open.Contains(22) -and ($open.Contains(3306) -or $open.Contains(80) -or $open.Contains(443))) { 'Linux / Unix server' }
            elseif ($open.Contains(22)) { 'Linux / Unix / network gear' }
            elseif ($web -match 'switch|router|UniFi|Cisco|Aruba|MikroTik|Netgear|TP-Link|Ubiquiti|Fortinet|pfSense|Synology|QNAP') { 'Network / NAS device' }
            elseif ($open.Count -gt 0) { 'Network device' }
            else { 'Quiet host' }
    [pscustomobject]@{ IP = $IP; Kind = $kind; Services = ($names -join ', '); Web = $web }
}

function Invoke-KatsoServiceScan {
    <# Runs the read-only fingerprint on every online library host, 16 at a time #>
    $lib = @(Get-KatsoLibrary)
    $targets = @($lib | Where-Object { $_.Online })
    if ($targets.Count -eq 0) { return $lib }
    $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass
    $iss.ImportPSModule($script:ModulePath)
    $pool = [runspacefactory]::CreateRunspacePool(1, 16, $iss, $Host)
    $pool.Open()
    $jobs = foreach ($e in $targets) {
        $ps = [powershell]::Create(); $ps.RunspacePool = $pool
        [void]$ps.AddCommand('Get-KatsoHostServices').AddParameter('IP', $e.IP)
        [pscustomobject]@{ Entry = $e; PS = $ps; Handle = $ps.BeginInvoke() }
    }
    foreach ($j in $jobs) {
        try {
            $r = $j.PS.EndInvoke($j.Handle) | Select-Object -First 1
            if ($r) { $j.Entry.Kind = $r.Kind; $j.Entry.Services = $r.Services; $j.Entry.Web = $r.Web }
        } catch { }
        $j.PS.Dispose()
    }
    $pool.Close(); $pool.Dispose()
    Save-KatsoLibrary -Items $lib
    Write-KatsoLog "Read-only service scan finished for $($targets.Count) hosts"
    return @(Get-KatsoLibrary)
}

#endregion

#region ---------------------------------------------------------------- Remote task manager

function Get-KatsoProcess {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $cores = (Get-CimInstance -CimSession $s Win32_ComputerSystem).NumberOfLogicalProcessors
        if (-not $cores) { $cores = 1 }
        $perf = @{}
        Get-CimInstance -CimSession $s Win32_PerfFormattedData_PerfProc_Process -ErrorAction SilentlyContinue |
            ForEach-Object { $perf[[int]$_.IDProcess] = $_.PercentProcessorTime }
        Get-CimInstance -CimSession $s Win32_Process -ErrorAction Stop | ForEach-Object {
            $cpu = 0
            if ($perf.ContainsKey([int]$_.ProcessId)) { $cpu = [math]::Round($perf[[int]$_.ProcessId] / $cores, 1) }
            [pscustomobject][ordered]@{
                Name     = $_.Name
                PID      = [int]$_.ProcessId
                'CPU %'  = $cpu
                'Mem MB' = [math]::Round($_.WorkingSetSize / 1MB, 1)
                Session  = $_.SessionId
                Threads  = $_.ThreadCount
                Path     = $_.ExecutablePath
            }
        } | Sort-Object 'Mem MB' -Descending
    }
}

function Stop-KatsoProcess {
    # Same as End Task in Task Manager, I made sure it only stops the process and doesn't remove anything
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][int]$ProcessId)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $p = Get-CimInstance -CimSession $s Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction Stop
        if (-not $p) { throw "Process $ProcessId is no longer running." }
        if ($p.Name.ToLower() -in $script:ProtectedProcesses -or $ProcessId -le 4) {
            throw "Katso will not end $($p.Name): it is a core Windows process."
        }
        $r = Invoke-CimMethod -InputObject $p -MethodName Terminate -ErrorAction Stop
        Write-KatsoLog "End process $($p.Name) ($ProcessId) on $($t.Name) -> $($r.ReturnValue)"
        if ($r.ReturnValue -ne 0) {
            # I fall back to taskkill /f here because WMI sometimes says access denied on apps that taskkill can still close
            $out = & taskkill.exe /s $t.Name /pid $ProcessId /f 2>&1
            Write-KatsoLog "taskkill fallback for $ProcessId on $($t.Name) -> $LASTEXITCODE"
            if ($LASTEXITCODE -ne 0) { throw "Windows refused to end $($p.Name) (WMI code $($r.ReturnValue), taskkill said: $out)" }
        }
        # I double check it's really gone so the status bar never lies to you
        Start-Sleep -Milliseconds 700
        if (Get-CimInstance -CimSession $s Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction SilentlyContinue) {
            throw "$($p.Name) is still running after the kill, it might be stuck, try again in a few seconds"
        }
        "Ended $($p.Name) (PID $ProcessId) on $($t.Name)."
    }
}

function Restart-KatsoProcess {
    <#
        I end the app and start the same exe with the same arguments again
        If it was running in someone's desktop session I relaunch it through a scheduled task as that
        user (interactive, no password needed) because a plain remote start would land in session 0
        where nobody can see it. The task is always called "Katso Restart App" and just gets
        overwritten next time, I never delete it
    #>
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][int]$ProcessId)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $p = Get-CimInstance -CimSession $s Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction Stop
        if (-not $p) { throw "Process $ProcessId is no longer running." }
        if ($p.Name.ToLower() -in $script:ProtectedProcesses -or $ProcessId -le 4) { throw "Katso will not restart $($p.Name): it is a core Windows process." }
        $exe = $p.ExecutablePath
        if (-not $exe) { throw "I can't see where $($p.Name) lives, so I can't start it again (it may be protected)" }

        # I grab the original arguments so it comes back the way it was started
        $cmd = [string]$p.CommandLine
        $arg = ''
        if ($cmd) {
            if ($cmd.StartsWith('"')) { $end = $cmd.IndexOf('"', 1); if ($end -gt 0) { $arg = $cmd.Substring($end + 1).Trim() } }
            elseif ($cmd.ToLower().StartsWith($exe.ToLower())) { $arg = $cmd.Substring($exe.Length).Trim() }
            else { $sp = $cmd.IndexOf(' '); if ($sp -gt 0) { $arg = $cmd.Substring($sp + 1).Trim() } }
        }
        $session = [int]$p.SessionId
        $owner = $null
        if ($session -gt 0) {
            $o = Invoke-CimMethod -InputObject $p -MethodName GetOwner -ErrorAction SilentlyContinue
            if ($o -and $o.User) { $owner = if ($o.Domain) { "$($o.Domain)\$($o.User)" } else { $o.User } }
        }

        [void](Stop-KatsoProcess -ComputerName $t.Name -ProcessId $ProcessId)
        Start-Sleep -Seconds 1

        if ($owner) {
            $action    = if ($arg) { New-ScheduledTaskAction -Execute $exe -Argument $arg -CimSession $s } else { New-ScheduledTaskAction -Execute $exe -CimSession $s }
            $principal = New-ScheduledTaskPrincipal -UserId $owner -LogonType Interactive -RunLevel Limited -CimSession $s
            $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -CimSession $s
            [void](Register-ScheduledTask -CimSession $s -TaskName 'Katso Restart App' -Action $action -Principal $principal -Settings $settings -Force -ErrorAction Stop)
            Start-ScheduledTask -CimSession $s -TaskName 'Katso Restart App' -ErrorAction Stop
            Write-KatsoLog "Restart app $exe on $($t.Name) as $owner"
            return "Restarted $($p.Name) on $($t.Name) in $owner's session."
        }
        $line = if ($arg) { "`"$exe`" $arg" } else { "`"$exe`"" }
        $r = Invoke-CimMethod -CimSession $s -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $line }
        Write-KatsoLog "Restart background app $exe on $($t.Name) -> $($r.ReturnValue)"
        if ($r.ReturnValue -ne 0) { throw "Ended $($p.Name) but couldn't start it again (code $($r.ReturnValue))" }
        "Restarted $($p.Name) on $($t.Name) in the background (PID $($r.ProcessId))."
    }
}

#endregion

#region ---------------------------------------------------------------- Remote services

$script:SvcCodes = @{ 0='Success'; 1='Not supported'; 2='Access denied'; 3='Dependent services are running'; 5='Cannot accept control now';
                      6='Service not active'; 7='Request timed out'; 10='Already running'; 14='Service is disabled'; 15='Dependency failed' }

function Get-KatsoService {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        Get-CimInstance -CimSession $s Win32_Service -ErrorAction Stop | Sort-Object DisplayName | ForEach-Object {
            [pscustomobject][ordered]@{
                'Display Name' = $_.DisplayName; Name = $_.Name; State = $_.State; Startup = $_.StartMode
                'Log On As' = $_.StartName; PID = $_.ProcessId
            }
        }
    }
}

function Set-KatsoServiceState {
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][string]$Name,
          [Parameter(Mandatory)][ValidateSet('Start','Stop','Restart')][string]$Action)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $safe = $Name -replace "'", "''"
        $svc = Get-CimInstance -CimSession $s Win32_Service -Filter "Name = '$safe'" -ErrorAction Stop
        if (-not $svc) { throw "Service '$Name' not found on $($t.Name)." }
        $msgs = @()
        if ($Action -in 'Stop','Restart') {
            $r = Invoke-CimMethod -InputObject $svc -MethodName StopService
            if ($r.ReturnValue -notin 0, 5, 6) { throw "Stop failed: $($script:SvcCodes[[int]$r.ReturnValue]) (code $($r.ReturnValue))." }
            for ($i = 0; $i -lt 30; $i++) {
                $svc = Get-CimInstance -CimSession $s Win32_Service -Filter "Name = '$safe'"
                if ($svc.State -eq 'Stopped') { break }
                Start-Sleep -Seconds 1
            }
            $msgs += "Stopped ($($svc.State))"
        }
        if ($Action -in 'Start','Restart') {
            $r = Invoke-CimMethod -InputObject $svc -MethodName StartService
            if ($r.ReturnValue -notin 0, 10) { throw "Start failed: $($script:SvcCodes[[int]$r.ReturnValue]) (code $($r.ReturnValue))." }
            $msgs += 'Started'
        }
        Write-KatsoLog "Service $Action $Name on $($t.Name)"
        "$($svc.DisplayName) on $($t.Name): $($msgs -join ', ')."
    }
}

#endregion

#region ---------------------------------------------------------------- Users (query / log off / message)

function Get-KatsoSession {
    param([Parameter(Mandatory)][string]$ComputerName)
    $t = Resolve-KatsoTarget $ComputerName
    $out = & quser.exe "/server:$($t.Name)" 2>&1 | ForEach-Object { "$_" }
    $lines = @($out | Where-Object { $_ -match '\S' })
    if ($lines.Count -lt 2) {
        if ("$out" -match 'No User exists') { return @() }
        if ($lines.Count -eq 0) { return @() }
        throw "quser: $($lines -join ' ')"
    }
    foreach ($l in $lines[1..($lines.Count - 1)]) {
        $parts = @(($l.Substring(1).Trim()) -split '\s{2,}')
        if ($parts.Count -ge 6) {
            $o = [ordered]@{ User = $parts[0]; Session = $parts[1]; ID = $parts[2]; State = $parts[3]; Idle = $parts[4]; 'Logon Time' = $parts[5] }
        } elseif ($parts.Count -eq 5) {
            $o = [ordered]@{ User = $parts[0]; Session = ''; ID = $parts[1]; State = $parts[2]; Idle = $parts[3]; 'Logon Time' = $parts[4] }
        } else { continue }
        [pscustomobject]$o
    }
}

function Invoke-KatsoLogoff {
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][int]$SessionId)
    $t = Resolve-KatsoTarget $ComputerName
    $out = & logoff.exe $SessionId "/server:$($t.Name)" 2>&1
    $code = $LASTEXITCODE
    Write-KatsoLog "Log off session $SessionId on $($t.Name) -> $code"
    if ($code -ne 0) { throw "logoff failed (code $code): $out" }
    "Session $SessionId on $($t.Name) was logged off."
}

function Send-KatsoMessage {
    param([Parameter(Mandatory)][string]$ComputerName, [string]$SessionId = '*', [Parameter(Mandatory)][string]$Text)
    $t = Resolve-KatsoTarget $ComputerName
    if ($SessionId -ne '*' -and $SessionId -notmatch '^\d+$') { throw 'Session must be a number or *.' }
    $out = & msg.exe $SessionId "/server:$($t.Name)" /time:300 $Text 2>&1
    if ($LASTEXITCODE -ne 0) { throw "msg failed: $out" }
    Write-KatsoLog "Message to $($t.Name) session $SessionId"
    "Message sent to $($t.Name)."
}

#endregion

#region ---------------------------------------------------------------- Diagnostics

function Get-KatsoDisk {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        Get-CimInstance -CimSession $s Win32_LogicalDisk -Filter 'DriveType = 3' -ErrorAction Stop | ForEach-Object {
            $pct = if ($_.Size) { [math]::Round(100 * $_.FreeSpace / $_.Size, 1) } else { 0 }
            [pscustomobject][ordered]@{
                Drive = $_.DeviceID; Label = $_.VolumeName; 'Size GB' = [math]::Round($_.Size / 1GB, 1)
                'Free GB' = [math]::Round($_.FreeSpace / 1GB, 1); 'Free %' = $pct; FS = $_.FileSystem
                Status = $(if ($pct -lt 10) { 'LOW' } elseif ($pct -lt 20) { 'Watch' } else { 'OK' })
            }
        }
    }
}

function Get-KatsoHealthReport {
    # I wanted one button that tells me what's wrong with a PC, so this just reads stuff and builds a text report
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $sb = New-Object Text.StringBuilder
        $warn = New-Object Collections.Generic.List[string]
        function Add-Line([string]$x) { [void]$sb.AppendLine($x) }

        $cs   = Get-CimInstance -CimSession $s Win32_ComputerSystem -ErrorAction Stop
        $os   = Get-CimInstance -CimSession $s Win32_OperatingSystem
        $bios = Get-CimInstance -CimSession $s Win32_BIOS
        $cpu  = @(Get-CimInstance -CimSession $s Win32_Processor)

        Add-Line ("KATSO DIAGNOSTIC SCAN - {0}  ({1}, {2})" -f $t.Name.ToUpper(), $t.IP, $t.Network)
        Add-Line ("Run {0:yyyy-MM-dd HH:mm} by {1}" -f (Get-Date), [Security.Principal.WindowsIdentity]::GetCurrent().Name)
        Add-Line ('=' * 64)
        Add-Line ("Model        : {0} {1}" -f $cs.Manufacturer, $cs.Model)
        Add-Line ("Serial / BIOS: {0}  /  {1}" -f $bios.SerialNumber, $bios.SMBIOSBIOSVersion)
        Add-Line ("OS           : {0} {1} (build {2})" -f $os.Caption, $os.OSArchitecture, $os.BuildNumber)
        Add-Line ("Domain       : {0}" -f $cs.Domain)
        Add-Line ("Signed in    : {0}" -f $(if ($cs.UserName) { $cs.UserName } else { '(nobody at the console)' }))
        $up = (Get-Date) - $os.LastBootUpTime
        Add-Line ("Last boot    : {0:yyyy-MM-dd HH:mm}  (up {1}d {2}h)" -f $os.LastBootUpTime, $up.Days, $up.Hours)
        if ($up.TotalDays -gt 7) { $warn.Add("Up for $($up.Days) days - a restart is overdue.") }

        Add-Line ''
        Add-Line '--- CPU / MEMORY ---'
        foreach ($c in $cpu) { Add-Line ("CPU          : {0} - load {1}%" -f $c.Name.Trim(), $c.LoadPercentage) }
        if (($cpu | Measure-Object LoadPercentage -Average).Average -gt 85) { $warn.Add('CPU load above 85%.') }
        $totMB = [math]::Round($os.TotalVisibleMemorySize / 1KB); $freeMB = [math]::Round($os.FreePhysicalMemory / 1KB)
        $usedPct = if ($totMB) { [math]::Round(100 * ($totMB - $freeMB) / $totMB) } else { 0 }
        Add-Line ("Memory       : {0:N0} MB total, {1:N0} MB free ({2}% used)" -f $totMB, $freeMB, $usedPct)
        if ($usedPct -gt 90) { $warn.Add("Memory $usedPct% used.") }

        Add-Line ''
        Add-Line '--- DISKS ---'
        foreach ($d in Get-CimInstance -CimSession $s Win32_LogicalDisk -Filter 'DriveType = 3') {
            $pct = if ($d.Size) { [math]::Round(100 * $d.FreeSpace / $d.Size, 1) } else { 0 }
            Add-Line ("{0}  {1,8:N1} GB free of {2,8:N1} GB  ({3}% free)" -f $d.DeviceID, ($d.FreeSpace / 1GB), ($d.Size / 1GB), $pct)
            if ($pct -lt 10) { $warn.Add("Drive $($d.DeviceID) only $pct% free.") }
        }
        try {
            $pd = @(Get-CimInstance -CimSession $s -Namespace root/Microsoft/Windows/Storage MSFT_PhysicalDisk -ErrorAction Stop)
            foreach ($p in $pd) {
                $h = switch ([int]$p.HealthStatus) { 0 { 'Healthy' } 1 { 'Warning' } 2 { 'Unhealthy' } default { 'Unknown' } }
                Add-Line ("Physical     : {0} ({1:N0} GB) - {2}" -f $p.FriendlyName, ($p.Size / 1GB), $h)
                if ($h -in 'Warning','Unhealthy') { $warn.Add("Physical disk $($p.FriendlyName) reports $h.") }
            }
        } catch { Add-Line 'Physical     : (health not readable)' }

        Add-Line ''
        Add-Line '--- PENDING RESTART ---'
        $reasons = @()
        try {
            if (Get-KatsoRegValue $s 'SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending' -Type KeyExists) { $reasons += 'Windows servicing' }
            if (Get-KatsoRegValue $s 'SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' -Type KeyExists) { $reasons += 'Windows Update' }
            $pfr = @(Get-KatsoRegValue $s 'SYSTEM\CurrentControlSet\Control\Session Manager' 'PendingFileRenameOperations' -Type MultiString | Where-Object { $_ })
            if ($pfr.Count) { $reasons += 'pending file renames' }
            Add-Line $(if ($reasons) { 'YES - ' + ($reasons -join ', ') } else { 'No' })
            if ($reasons) { $warn.Add('A restart is pending (' + ($reasons -join ', ') + ').') }
        } catch { Add-Line '(could not read registry)' }

        Add-Line ''
        Add-Line '--- SECURITY ---'
        try {
            $mp = Get-CimInstance -CimSession $s -Namespace root/Microsoft/Windows/Defender MSFT_MpComputerStatus -ErrorAction Stop
            Add-Line ("Defender     : AV {0}, real-time {1}, signatures {2:yyyy-MM-dd}" -f $mp.AntivirusEnabled, $mp.RealTimeProtectionEnabled, $mp.AntivirusSignatureLastUpdated)
            if (-not $mp.RealTimeProtectionEnabled) { $warn.Add('Defender real-time protection is off.') }
            if ($mp.AntivirusSignatureLastUpdated -and ((Get-Date) - $mp.AntivirusSignatureLastUpdated).TotalDays -gt 3) { $warn.Add('Defender signatures are more than 3 days old.') }
        } catch { Add-Line 'Defender     : (not readable / third-party AV)' }
        try {
            $last = Get-CimInstance -CimSession $s Win32_QuickFixEngineering -ErrorAction Stop | Where-Object { $_.InstalledOn } |
                    Sort-Object InstalledOn -Descending | Select-Object -First 1
            if ($last) { Add-Line ("Last update  : {0} on {1:yyyy-MM-dd}" -f $last.HotFixID, $last.InstalledOn)
                         if (((Get-Date) - $last.InstalledOn).TotalDays -gt 45) { $warn.Add('No Windows update installed in 45+ days.') } }
        } catch { }

        Add-Line ''
        Add-Line '--- NETWORK ---'
        foreach ($n in Get-CimInstance -CimSession $s Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = TRUE') {
            Add-Line ("{0}" -f $n.Description)
            Add-Line ("   IP {0}  GW {1}  DNS {2}" -f (($n.IPAddress | Where-Object { $_ -notmatch ':' }) -join ','), ($n.DefaultIPGateway -join ','), ($n.DNSServerSearchOrder -join ','))
            Add-Line ("   MAC {0}  DHCP {1}" -f $n.MACAddress, $n.DHCPEnabled)
        }

        $bat = Get-CimInstance -CimSession $s Win32_Battery -ErrorAction SilentlyContinue
        if ($bat) { Add-Line ''; Add-Line ("Battery      : {0}% charged" -f $bat.EstimatedChargeRemaining) }

        Add-Line ''
        Add-Line '--- SYSTEM LOG: ERRORS IN THE LAST 24 HOURS ---'
        try {
            $since = [Management.ManagementDateTimeConverter]::ToDmtfDateTime((Get-Date).AddDays(-1))
            $ev = @(Get-CimInstance -CimSession $s Win32_NTLogEvent -OperationTimeoutSec 90 -ErrorAction Stop `
                    -Filter "Logfile = 'System' AND EventType <= 2 AND TimeWritten >= '$since'")
            Add-Line ("{0} critical/error events" -f $ev.Count)
            foreach ($e in ($ev | Sort-Object TimeWritten -Descending | Select-Object -First 10)) {
                $m = ([string]$e.Message -replace '\s+', ' ')
                if ($m.Length -gt 90) { $m = $m.Substring(0, 90) + '...' }
                Add-Line ("  {0:MM-dd HH:mm}  {1} ({2})  {3}" -f $e.TimeGenerated, $e.SourceName, $e.EventCode, $m)
            }
            if ($ev.Count -gt 25) { $warn.Add("$($ev.Count) system errors in 24 hours.") }
        } catch { Add-Line '(event log not readable)' }

        $hdr = New-Object Text.StringBuilder
        [void]$hdr.AppendLine($(if ($warn.Count) { "RESULT: $($warn.Count) THING(S) NEED A LOOK" } else { 'RESULT: ALL CHECKS OK' }))
        foreach ($w in $warn) { [void]$hdr.AppendLine("  ! $w") }
        [void]$hdr.AppendLine('')
        Write-KatsoLog "Diagnostic scan on $($t.Name): $($warn.Count) warnings"
        $hdr.ToString() + $sb.ToString()
    }
}

function Get-KatsoSoftware {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $roots = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
        $seen = @{}
        foreach ($root in $roots) {
            foreach ($k in (Get-KatsoRegValue $s $root -Type EnumKey)) {
                $path = "$root\$k"
                $n = Get-KatsoRegValue $s $path 'DisplayName'
                if (-not $n -or $seen.ContainsKey($n)) { continue }
                $seen[$n] = 1
                [pscustomobject][ordered]@{
                    Name = $n; Version = Get-KatsoRegValue $s $path 'DisplayVersion'
                    Publisher = Get-KatsoRegValue $s $path 'Publisher'; Installed = Get-KatsoRegValue $s $path 'InstallDate'
                    Arch = $(if ($root -match 'WOW6432') { 'x86' } else { 'x64' })
                }
            }
        }
    } | Sort-Object Name
}

function Get-KatsoHotfix {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        Get-CimInstance -CimSession $s Win32_QuickFixEngineering -ErrorAction Stop | Sort-Object InstalledOn -Descending |
            ForEach-Object { [pscustomobject][ordered]@{ KB = $_.HotFixID; Type = $_.Description; 'Installed On' = $(if ($_.InstalledOn) { $_.InstalledOn.ToString('yyyy-MM-dd') }); By = $_.InstalledBy } }
    }
}

function Get-KatsoPrinter {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        Get-CimInstance -CimSession $s Win32_Printer -ErrorAction Stop |
            ForEach-Object { [pscustomobject][ordered]@{ Name = $_.Name; Driver = $_.DriverName; Port = $_.PortName; Default = $_.Default; Offline = $_.WorkOffline; Status = $_.PrinterStatus } }
    }
}

function Test-KatsoTcpPort {
    param([Parameter(Mandatory)][string]$IP, [Parameter(Mandatory)][int]$Port, [int]$TimeoutMs = 1000)
    if (-not (Test-KatsoInScope $IP)) { throw "BLOCKED: $IP is outside the Katso scope." }
    $c = New-Object Net.Sockets.TcpClient
    try {
        $task = $c.ConnectAsync($IP, $Port)
        return ($task.Wait($TimeoutMs) -and $c.Connected)
    } catch { return $false } finally { $c.Close() }
}

function Test-KatsoConnectivity {
    param([Parameter(Mandatory)][string]$ComputerName)
    $t = Resolve-KatsoTarget $ComputerName
    $p = New-Object Net.NetworkInformation.Ping
    $rows = @()
    $replies = foreach ($i in 1..4) { try { $p.Send($t.IP, 1000) } catch { $null } }
    $ok = @($replies | Where-Object { $_ -and $_.Status -eq 'Success' })
    $avg = if ($ok.Count) { [math]::Round(($ok | Measure-Object RoundtripTime -Average).Average) } else { '-' }
    $rows += [pscustomobject][ordered]@{ Check = 'Ping'; Port = ''; Result = "$($ok.Count)/4 replies, avg $avg ms" }
    $ports = [ordered]@{ 'RPC / WMI (DCOM)' = 135; 'SMB / file share' = 445; 'Remote Desktop' = 3389; 'WinRM' = 5985; 'Intel AMT' = 16992; 'Intel AMT TLS' = 16993 }
    foreach ($k in $ports.Keys) {
        $rows += [pscustomobject][ordered]@{ Check = $k; Port = $ports[$k]; Result = $(if (Test-KatsoTcpPort -IP $t.IP -Port $ports[$k]) { 'Open' } else { 'Closed / filtered' }) }
    }
    $rows
}

#endregion

#region ---------------------------------------------------------------- Handy actions

function Invoke-KatsoGpUpdate {
    param([Parameter(Mandatory)][string]$ComputerName)
    Invoke-KatsoCim $ComputerName {
        param($s, $t)
        $r = Invoke-CimMethod -CimSession $s -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = 'gpupdate.exe /target:computer /force' }
        Write-KatsoLog "gpupdate on $($t.Name) -> $($r.ReturnValue)"
        if ($r.ReturnValue -ne 0) { throw "Could not start gpupdate (code $($r.ReturnValue))." }
        "Computer policy refresh started on $($t.Name) (PID $($r.ProcessId))."
    }
}

function Invoke-KatsoRestart {
    param([Parameter(Mandatory)][string]$ComputerName, [int]$DelaySeconds = 120, [switch]$Cancel)
    $t = Resolve-KatsoTarget $ComputerName
    if ($Cancel) {
        $out = & shutdown.exe /a /m "\\$($t.Name)" 2>&1
    } else {
        $out = & shutdown.exe /r /m "\\$($t.Name)" /t $DelaySeconds /d p:0:0 /c "IT support will restart this PC in $([math]::Round($DelaySeconds/60,1)) minute(s). Please save your work." 2>&1
    }
    $code = $LASTEXITCODE
    Write-KatsoLog "Restart $(if ($Cancel) {'cancel'} else {"in $DelaySeconds s"}) on $($t.Name) -> $code"
    if ($code -ne 0) { throw "shutdown.exe failed (code $code): $out" }
    if ($Cancel) { "Pending restart on $($t.Name) cancelled." } else { "$($t.Name) will restart in $DelaySeconds seconds (user was warned)." }
}

function Send-KatsoWakeOnLan {
    # I only send the magic packet inside the PC's own network so it never leaks anywhere else
    param([Parameter(Mandatory)][string]$MAC, [Parameter(Mandatory)][string]$IP)
    $net = Get-KatsoNetworkForIP $IP
    if ($null -eq $net) { throw "BLOCKED: $IP is outside the Katso scope." }
    $hex = $MAC -replace '[^0-9A-Fa-f]', ''
    if ($hex.Length -ne 12) { throw "Bad MAC address '$MAC'." }
    $macBytes = [byte[]](0..5 | ForEach-Object { [Convert]::ToByte($hex.Substring($_ * 2, 2), 16) })
    $packet = [byte[]]((@(0xFF) * 6) + ($macBytes * 16))
    # If the allowed range sits inside one /24 I aim at its .255, otherwise I stick to the local-only broadcast
    $ipi = ConvertTo-KatsoIPInt $IP
    $sc = Get-KatsoScopeForIP $IP
    if ([math]::Floor($sc.Start / 256) -eq [math]::Floor($sc.End / 256)) { $bcast = ConvertFrom-KatsoIPInt ($ipi - ($ipi % 256) + 255) } else { $bcast = '255.255.255.255' }
    $u = New-Object Net.Sockets.UdpClient
    try {
        $u.EnableBroadcast = $true
        [void]$u.Send($packet, $packet.Length, $bcast, 9)
    } finally { $u.Close() }
    Write-KatsoLog "Wake-on-LAN $MAC via $bcast"
    "Wake-up packet sent to $MAC on $net ($bcast)."
}

#endregion

#region ---------------------------------------------------------------- Run as another account / install over SSH

function Get-KatsoPrefsPath { Join-Path $script:DataDir 'prefs.json' }

function Get-KatsoPref {
    # I keep little stuff like the last account name here, never passwords
    param([Parameter(Mandatory)][string]$Name, $Default = $null)
    $p = Get-KatsoPrefsPath
    if (Test-Path -LiteralPath $p) {
        $o = Get-Content -LiteralPath $p -Raw | ConvertFrom-Json
        if ($o.PSObject.Properties[$Name] -and $o.$Name) { return $o.$Name }
    }
    return $Default
}

function Set-KatsoPref {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $p = Get-KatsoPrefsPath
    $h = [ordered]@{}
    if (Test-Path -LiteralPath $p) { (Get-Content -LiteralPath $p -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $h[$_.Name] = $_.Value } }
    $h[$Name] = $Value
    ConvertTo-Json -InputObject ([pscustomobject]$h) | Set-Content -LiteralPath $p -Encoding UTF8
}

function Test-KatsoAccountName {
    # I'm strict here because the name ends up on a command line and I don't want anything sneaky riding along
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Account)
    $a = $Account.Trim()
    if ($a -match '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}\\[A-Za-z0-9._$-]{1,64}$') { return $a }
    if ($a -match '^[A-Za-z0-9._$-]{1,64}@[A-Za-z0-9][A-Za-z0-9.-]{1,253}$') { return $a }
    throw "'$Account' doesn't look like an account, use DOMAIN\user like CORP\svc-deploy"
}

function Get-KatsoRunAsCommand {
    # I use runas so Windows itself asks for the password, Katso never sees it or stores it
    # /netonly is the default because the account only needs to work on the network, it doesn't need to log on to this PC
    param([Parameter(Mandatory)][string]$Account, [switch]$FullLogon)
    $acct = Test-KatsoAccountName $Account
    $ps1  = Join-Path $script:AppRoot 'Katso.ps1'
    if ($ps1 -match '"') { throw 'The Katso folder path has a quote in it, move it somewhere simpler' }
    $inner = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"{0}\" -NetUser {1}' -f $ps1, $acct
    $mode  = if ($FullLogon) { '' } else { '/netonly ' }
    Write-KatsoLog "Relaunch requested as $acct ($(if ($FullLogon) { 'full logon' } else { 'netonly' }))"
    [pscustomobject]@{ Exe = 'runas.exe'; Arguments = '{0}/user:{1} "{2}"' -f $mode, $acct, $inner }
}

function Get-KatsoSshInstallCommand {
    <#
        I build the ssh line here and the GUI opens it in a console, so you type the account
        password straight into ssh and Katso never touches it
        The remote side is just: pushd to the share, run the installer, popd, pause so you can read it
    #>
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][string]$Account,
          [string]$InstallerPath, [switch]$ShellOnly)
    $t    = Resolve-KatsoTarget $ComputerName
    $acct = Test-KatsoAccountName $Account
    $ssh  = Get-Command ssh.exe -ErrorAction SilentlyContinue
    if (-not $ssh) { throw 'ssh.exe is missing, turn on the "OpenSSH Client" optional feature in Windows Settings' }
    if ($ShellOnly) {
        Write-KatsoLog "SSH console to $($t.Name) as $acct"
        return [pscustomobject]@{ Exe = $ssh.Source; Arguments = ('-l {0} {1}' -f $acct, $t.Name) }
    }
    $path = ([string]$InstallerPath).Trim()
    # I only allow UNC paths with no shell characters because this string runs in cmd on the other PC
    if ($path -notmatch '^\\\\[A-Za-z0-9._-]+\\[^"&|<>^%!]+$') { throw "Use a share path like \\server\share\folder\install.bat (no quotes or & | < > ^ % !)" }
    $ext = [IO.Path]::GetExtension($path).ToLower()
    if ($ext -notin '.bat', '.cmd', '.msi') { throw 'I only run .bat, .cmd or .msi installers' }
    $folder = Split-Path -Parent $path
    $file   = Split-Path -Leaf $path
    $run    = if ($ext -eq '.msi') { 'msiexec /i \"{0}\" /qn /norestart' -f $file } else { 'call \"{0}\"' -f $file }
    $remote = 'pushd \"{0}\" && {1} & popd & echo. & echo Katso: installer finished, press a key to close & pause >nul' -f $folder, $run
    Write-KatsoLog "SSH install on $($t.Name) as ${acct}: $path"
    [pscustomobject]@{ Exe = $ssh.Source; Arguments = ('-t -l {0} {1} "{2}"' -f $acct, $t.Name, $remote) }
}

#endregion

#region ---------------------------------------------------------------- Intel AMT (WS-Management, digest auth)

if (-not ('KatsoTls' -as [type])) {
    Add-Type -TypeDefinition @'
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;
public static class KatsoTls {
    public static bool AcceptAll(object s, X509Certificate c, X509Chain ch, SslPolicyErrors e) { return true; }
    public static RemoteCertificateValidationCallback Callback { get { return new RemoteCertificateValidationCallback(AcceptAll); } }
}
'@
}

$script:AmtPowerNames = @{ 2 = 'On'; 3 = 'Sleep (light)'; 4 = 'Sleep (deep)'; 5 = 'Power cycle (soft)'; 6 = 'Off (hard)'; 7 = 'Hibernate';
                           8 = 'Off (soft)'; 9 = 'Power cycle (hard)'; 10 = 'Reset'; 12 = 'Off (soft, graceful)'; 13 = 'Off (hard, graceful)'; 14 = 'Reset (graceful)' }

function Invoke-KatsoAmtRequest {
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][Security.SecureString]$Password,
          [Parameter(Mandatory)][string]$Action, [Parameter(Mandatory)][string]$ResourceUri,
          [string]$Selectors = '', [string]$Body = '')
    $t   = Resolve-KatsoTarget $ComputerName
    $cfg = Get-KatsoConfig
    $scheme = if ($cfg.AmtUseTls) { 'https' } else { 'http' }
    $port   = if ($cfg.AmtUseTls) { 16993 } else { 16992 }
    $uri    = '{0}://{1}:{2}/wsman' -f $scheme, $t.IP, $port

    $env = @"
<?xml version="1.0" encoding="UTF-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:w="http://schemas.dmtf.org/wbem/wsman/1/wsman.xsd">
<s:Header>
<a:Action s:mustUnderstand="true">$Action</a:Action>
<a:To s:mustUnderstand="true">$uri</a:To>
<w:ResourceURI s:mustUnderstand="true">$ResourceUri</w:ResourceURI>
<a:MessageID s:mustUnderstand="true">uuid:$([guid]::NewGuid())</a:MessageID>
<a:ReplyTo><a:Address>http://schemas.xmlsoap.org/ws/2004/08/addressing/role/anonymous</a:Address></a:ReplyTo>
<w:OperationTimeout>PT60S</w:OperationTimeout>
$Selectors
</s:Header>
<s:Body>$Body</s:Body>
</s:Envelope>
"@
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $req = [Net.HttpWebRequest]::Create($uri)
    $req.Method = 'POST'; $req.ContentType = 'application/soap+xml;charset=UTF-8'; $req.Timeout = 20000
    $req.KeepAlive = $true
    $cache = New-Object Net.CredentialCache
    $cache.Add([uri]$uri, 'Digest', (New-Object Net.NetworkCredential($cfg.AmtUser, $Password)))
    $req.Credentials = $cache
    if ($cfg.AmtUseTls -and $cfg.AmtIgnoreCertErrors) { $req.ServerCertificateValidationCallback = [KatsoTls]::Callback }
    $bytes = [Text.Encoding]::UTF8.GetBytes($env)
    $req.ContentLength = $bytes.Length
    try {
        $st = $req.GetRequestStream(); $st.Write($bytes, 0, $bytes.Length); $st.Close()
        $resp = $req.GetResponse()
        $rd = New-Object IO.StreamReader($resp.GetResponseStream())
        $text = $rd.ReadToEnd(); $rd.Close(); $resp.Close()
        return $text
    } catch {
        $we = $_.Exception
        while ($we -and -not ($we -is [Net.WebException])) { $we = $we.InnerException }
        if (-not $we) { throw }
        $r = $we.Response
        if ($r -and [int]$r.StatusCode -eq 401) { throw "AMT on $($t.Name) rejected the login for user 'admin'. Check the AMT password." }
        if ($r) {
            $body = (New-Object IO.StreamReader($r.GetResponseStream())).ReadToEnd()
            $reason = if ($body -match '<\w*:?Text[^>]*>([^<]+)<') { $Matches[1] } else { $r.StatusDescription }
            throw "AMT error from $($t.Name): $reason"
        }
        throw "Cannot reach Intel AMT on $($t.Name) port $port ($($we.Message)). Is AMT provisioned and on this network?"
    }
}

function Get-KatsoAmtPowerState {
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][Security.SecureString]$Password)
    $res = 'http://schemas.dmtf.org/wbem/wscim/1/cim-schema/2/CIM_AssociatedPowerManagementService'
    $enum = Invoke-KatsoAmtRequest -ComputerName $ComputerName -Password $Password -ResourceUri $res `
              -Action 'http://schemas.xmlsoap.org/ws/2004/09/enumeration/Enumerate' `
              -Body '<Enumerate xmlns="http://schemas.xmlsoap.org/ws/2004/09/enumeration" />'
    if ($enum -notmatch '<(?:\w+:)?EnumerationContext>([^<]+)</') { throw 'AMT did not return an enumeration context.' }
    $ctx = $Matches[1]
    $pull = Invoke-KatsoAmtRequest -ComputerName $ComputerName -Password $Password -ResourceUri $res `
              -Action 'http://schemas.xmlsoap.org/ws/2004/09/enumeration/Pull' `
              -Body "<Pull xmlns=`"http://schemas.xmlsoap.org/ws/2004/09/enumeration`"><EnumerationContext>$ctx</EnumerationContext><MaxElements>5</MaxElements></Pull>"
    if ($pull -notmatch '<(?:\w+:)?PowerState>(\d+)</') { throw 'AMT answered but did not report a power state.' }
    $code = [int]$Matches[1]
    $name = if ($script:AmtPowerNames.ContainsKey($code)) { $script:AmtPowerNames[$code] } else { "Unknown ($code)" }
    Write-KatsoLog "AMT power state of $ComputerName = $name"
    "AMT power state of ${ComputerName}: $name"
}

function Invoke-KatsoAmtPower {
    param([Parameter(Mandatory)][string]$ComputerName, [Parameter(Mandatory)][Security.SecureString]$Password,
          [Parameter(Mandatory)][ValidateSet('PowerOn','PowerOff','Shutdown','Reset','Restart','PowerCycle')][string]$Operation)
    $state = @{ PowerOn = 2; PowerOff = 8; Shutdown = 12; Reset = 10; Restart = 14; PowerCycle = 5 }[$Operation]
    $res = 'http://schemas.dmtf.org/wbem/wscim/1/cim-schema/2/CIM_PowerManagementService'
    $sel = @'
<w:SelectorSet>
<w:Selector Name="CreationClassName">CIM_PowerManagementService</w:Selector>
<w:Selector Name="Name">Intel(r) AMT Power Management Service</w:Selector>
<w:Selector Name="SystemCreationClassName">CIM_ComputerSystem</w:Selector>
<w:Selector Name="SystemName">Intel(r) AMT</w:Selector>
</w:SelectorSet>
'@
    $body = @"
<p:RequestPowerStateChange_INPUT xmlns:p="$res">
<p:PowerState>$state</p:PowerState>
<p:ManagedElement>
<a:Address>http://schemas.xmlsoap.org/ws/2004/08/addressing/role/anonymous</a:Address>
<a:ReferenceParameters>
<w:ResourceURI>http://schemas.dmtf.org/wbem/wscim/1/cim-schema/2/CIM_ComputerSystem</w:ResourceURI>
<w:SelectorSet>
<w:Selector Name="CreationClassName">CIM_ComputerSystem</w:Selector>
<w:Selector Name="Name">ManagedSystem</w:Selector>
</w:SelectorSet>
</a:ReferenceParameters>
</p:ManagedElement>
</p:RequestPowerStateChange_INPUT>
"@
    $r = Invoke-KatsoAmtRequest -ComputerName $ComputerName -Password $Password -ResourceUri $res -Selectors $sel -Body $body `
           -Action "$res/RequestPowerStateChange"
    $rv = if ($r -match '<(?:\w+:)?ReturnValue>(\d+)</') { [int]$Matches[1] } else { -1 }
    Write-KatsoLog "AMT $Operation on $ComputerName -> $rv"
    switch ($rv) {
        0       { "AMT accepted '$Operation' for $ComputerName." }
        2       { throw "AMT says '$Operation' is not valid in the PC's current power state." }
        default { throw "AMT returned code $rv for '$Operation'." }
    }
}

function Get-KatsoAmtWebUrl {
    param([Parameter(Mandatory)][string]$ComputerName)
    $t = Resolve-KatsoTarget $ComputerName
    if ((Get-KatsoConfig).AmtUseTls) { "https://$($t.IP):16993/" } else { "http://$($t.IP):16992/" }
}

#endregion

Export-ModuleMember -Function *-Katso*
