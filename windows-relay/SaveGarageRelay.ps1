# Save Garage Windows Upload Relay. GNU GPL v3; see LICENSE.
# A tiny LAN server for the Save Garage iPhone app. It lets the phone upload edited GTA VI saves to Xbox Cloud
# through this PC's Xbox app sign-in, which is the only sign-in Xbox Connected Storage lets write saves.
#
# How it works: the upstream broker (launch_xbox_app_broker.ps1 + native_storage_broker.ps1, copied unchanged from
# engine/xbox_cloud/windows) is started inside the Xbox app's package, exactly as Save Garage on Windows starts it.
# The broker signs and sends each request itself with the Xbox app's own credentials; this relay only passes the
# phone's JSON commands to the broker's named pipe and passes the broker's answers back. No token ever reaches
# this script, the phone, or the disk.
#
# Pure Windows PowerShell 5.1 (the PowerShell that ships with Windows 10/11). No Python, Node or install needed.
# System.Net.Sockets.TcpListener binds the port without Administrator rights or a netsh urlacl reservation.
param(
    [ValidateRange(1024, 65535)][int]$Port = 8787,
    [ValidatePattern('^$|^[0-9]{6}$')][string]$Pin = ''
)
$ErrorActionPreference = 'Stop'
$Version = '1.0.0'
$MaxBody = 96MB
$DataDir = Join-Path $env:LOCALAPPDATA 'SaveGarageRelay'
$PinFile = Join-Path $DataDir 'pin.txt'
$BrokerDir = Join-Path $DataDir 'broker'

function Write-Note([string]$text, [string]$color = 'Gray') { Write-Host $text -ForegroundColor $color }
function Now-Text { (Get-Date).ToString('HH:mm:ss') }

# ---------------- PIN ----------------
function New-Pin {
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $bytes = New-Object byte[] 4
        do {
            $rng.GetBytes($bytes)
            $value = [BitConverter]::ToUInt32($bytes, 0)
        } while ($value -ge ([uint32]::MaxValue - ([uint32]::MaxValue % 1000000)))
        return ($value % 1000000).ToString('D6')
    } finally { $rng.Dispose() }
}
function Get-RelayPin {
    if ($Pin) {
        [IO.Directory]::CreateDirectory($DataDir) | Out-Null
        [IO.File]::WriteAllText($PinFile, $Pin)
        return $Pin
    }
    if (Test-Path -LiteralPath $PinFile) {
        $saved = ([IO.File]::ReadAllText($PinFile)).Trim()
        if ($saved -match '^[0-9]{6}$') { return $saved }
    }
    $fresh = New-Pin
    [IO.Directory]::CreateDirectory($DataDir) | Out-Null
    [IO.File]::WriteAllText($PinFile, $fresh)
    return $fresh
}
function Test-PinEqual([string]$given, [string]$expected) {
    if ($null -eq $given) { return $false }
    $a = [Text.Encoding]::UTF8.GetBytes($given)
    $b = [Text.Encoding]::UTF8.GetBytes($expected)
    $diff = $a.Length -bxor $b.Length
    for ($i = 0; $i -lt $b.Length; $i++) {
        $x = 0
        if ($i -lt $a.Length) { $x = $a[$i] }
        $diff = $diff -bor ($x -bxor $b[$i])
    }
    return $diff -eq 0
}

# ---------------- network ----------------
function Get-LanAddresses {
    $found = @()
    try {
        foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($nic.OperationalStatus -ne 'Up') { continue }
            if ($nic.NetworkInterfaceType -eq 'Loopback') { continue }
            foreach ($ua in $nic.GetIPProperties().UnicastAddresses) {
                $ip = $ua.Address
                if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { continue }
                $text = $ip.ToString()
                if ($text.StartsWith('127.') -or $text.StartsWith('169.254.')) { continue }
                $found += $text
            }
        }
    } catch { }
    return @($found | Select-Object -Unique)
}
function Test-XboxAppInstalled {
    try {
        $pkg = Get-AppxPackage -Name 'Microsoft.GamingApp' -ErrorAction Stop
        return ($null -ne $pkg)
    } catch { return $false }
}

# ---------------- the Xbox app broker (same launch as Save Garage on Windows) ----------------
$script:Broker = $null      # @{ Pipe; Reader; Writer; Job; Xuid; Gamertag; Scid }

function Stop-Broker {
    $b = $script:Broker
    $script:Broker = $null
    if ($null -eq $b) { return }
    try { if ($b.Writer) { $b.Writer.WriteLine('{"command":"close"}'); $b.Writer.Flush() } } catch { }
    try { if ($b.Pipe) { $b.Pipe.Dispose() } } catch { }
    try { if ($b.Job) { Remove-Item -LiteralPath $b.Job -Recurse -Force -ErrorAction SilentlyContinue } } catch { }
}

function Read-JsonFile([string]$path) {
    try {
        $text = [IO.File]::ReadAllText($path)
        if (-not $text.Trim()) { return $null }
        return ($text | ConvertFrom-Json)
    } catch { return $null }
}

function Start-Broker([string]$xuid, [string]$scid) {
    Stop-Broker
    $launcher = Join-Path $PSScriptRoot 'launch_xbox_app_broker.ps1'
    if (-not (Test-Path -LiteralPath $launcher)) { throw 'launch_xbox_app_broker.ps1 is missing next to SaveGarageRelay.ps1' }
    if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'native_storage_broker.ps1'))) { throw 'native_storage_broker.ps1 is missing next to SaveGarageRelay.ps1' }
    $job = Join-Path $BrokerDir ([guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($job) | Out-Null
    $metadata = Join-Path $job 'target.json'
    $ready = Join-Path $job 'state.json'
    foreach ($p in @($metadata, $ready, $launcher)) {
        if ($p.Contains('"') -or $p.Contains("`r") -or $p.Contains("`n")) { throw 'The relay folder path holds a quote, which the Xbox broker cannot use' }
    }
    $target = [ordered]@{ xuid = $xuid; scid = $scid }
    [IO.File]::WriteAllText($metadata, ($target | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
    $pipeName = 'XboxSaveTransfer-' + [guid]::NewGuid().ToString('N')
    $windowsDir = $env:SystemRoot
    if (-not $windowsDir) { $windowsDir = $env:windir }
    if (-not $windowsDir) { $windowsDir = 'C:\Windows' }
    $powershell = Join-Path $windowsDir 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $launcher + '" -Metadata "' + $metadata + '" -Output "' + $ready + '" -PipeName ' + $pipeName
    $proc = Start-Process -FilePath $powershell -ArgumentList $arguments -WindowStyle Hidden -PassThru

    $deadline = (Get-Date).AddSeconds(90)
    $state = $null
    while ((Get-Date) -lt $deadline) {
        if (Test-Path -LiteralPath $ready) {
            $state = Read-JsonFile $ready
            if ($null -ne $state) {
                if ($state.launcherError) {
                    Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
                    throw ('The Xbox app helper did not start: ' + [string]$state.launcherError)
                }
                if ($state.errorType) {
                    $why = [string]$state.reason
                    if (-not $why) { $why = [string]$state.errorType + ' at stage ' + [string]$state.stage }
                    Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
                    throw ('The Xbox app broker could not start: ' + $why)
                }
                if ($state.ready -eq $true) { break }
            }
        }
        if ($proc.HasExited -and -not (Test-Path -LiteralPath $ready)) {
            Start-Sleep -Milliseconds 500
            if (-not (Test-Path -LiteralPath $ready)) {
                Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
                throw 'The Xbox app helper exited without starting the broker. Is the Xbox app installed and signed in?'
            }
        }
        Start-Sleep -Milliseconds 150
    }
    if ($null -eq $state -or $state.ready -ne $true) {
        Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
        throw 'The Xbox app broker did not become ready within 90 seconds'
    }
    if ($state.server_profile_verified -ne $true) {
        Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
        throw 'The Xbox app broker did not verify the Xbox account'
    }
    if ($xuid -and [string]$state.xuid -ne $xuid) {
        Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
        throw 'The Xbox app on this PC is signed in to a different Xbox account than the iPhone'
    }
    $pipe = New-Object System.IO.Pipes.NamedPipeClientStream('.', $pipeName, [System.IO.Pipes.PipeDirection]::InOut)
    try { $pipe.Connect(15000) } catch {
        $pipe.Dispose()
        Remove-Item -LiteralPath $job -Recurse -Force -ErrorAction SilentlyContinue
        throw 'Could not connect to the Xbox app broker pipe'
    }
    $utf8 = New-Object Text.UTF8Encoding $false
    $reader = New-Object IO.StreamReader($pipe, $utf8, $false, 65536, $true)
    $writer = New-Object IO.StreamWriter($pipe, $utf8, 65536, $true)
    $writer.NewLine = "`n"
    $writer.AutoFlush = $true
    $script:Broker = @{ Pipe = $pipe; Reader = $reader; Writer = $writer; Job = $job; Xuid = [string]$state.xuid; Gamertag = [string]$state.gamertag; Scid = $scid }
    return $script:Broker
}

function Get-Broker([string]$xuid, [string]$scid) {
    $b = $script:Broker
    if ($null -ne $b -and $b.Pipe.IsConnected -and $b.Scid -eq $scid -and ((-not $xuid) -or $b.Xuid -eq $xuid)) { return $b }
    return (Start-Broker $xuid $scid)
}

function Send-BrokerCommand($command) {
    $b = $script:Broker
    if ($null -eq $b) { throw 'The Xbox app broker is not running' }
    $line = $command | ConvertTo-Json -Depth 8 -Compress
    try {
        $b.Writer.WriteLine($line)
        $b.Writer.Flush()
        $answer = $b.Reader.ReadLine()
    } catch {
        Stop-Broker
        throw 'The Xbox app broker closed its connection'
    }
    if ($null -eq $answer) {
        Stop-Broker
        throw 'The Xbox app broker closed its connection'
    }
    return $answer
}

# ---------------- HTTP/1.1 over TcpListener ----------------
function Read-Request($stream) {
    $buffer = New-Object IO.MemoryStream
    $one = New-Object byte[] 1
    $headerEnd = -1
    while ($headerEnd -lt 0) {
        $n = $stream.Read($one, 0, 1)
        if ($n -le 0) { return $null }
        $buffer.WriteByte($one[0])
        if ($buffer.Length -gt 16384) { throw 'Request headers too large' }
        if ($buffer.Length -ge 4) {
            $bytes = $buffer.GetBuffer()
            $len = [int]$buffer.Length
            if ($bytes[$len-4] -eq 13 -and $bytes[$len-3] -eq 10 -and $bytes[$len-2] -eq 13 -and $bytes[$len-1] -eq 10) { $headerEnd = $len }
        }
    }
    $head = [Text.Encoding]::ASCII.GetString($buffer.GetBuffer(), 0, $headerEnd)
    $lines = $head -split "`r`n"
    $parts = $lines[0] -split ' '
    if ($parts.Count -lt 2) { throw 'Bad request line' }
    $headers = @{}
    for ($i = 1; $i -lt $lines.Count; $i++) {
        $idx = $lines[$i].IndexOf(':')
        if ($idx -gt 0) { $headers[$lines[$i].Substring(0, $idx).Trim().ToLowerInvariant()] = $lines[$i].Substring($idx + 1).Trim() }
    }
    $length = 0
    if ($headers.ContainsKey('content-length')) { [void][int]::TryParse($headers['content-length'], [ref]$length) }
    if ($length -lt 0 -or $length -gt $MaxBody) { throw 'Request body too large' }
    $body = New-Object byte[] $length
    $read = 0
    while ($read -lt $length) {
        $n = $stream.Read($body, $read, $length - $read)
        if ($n -le 0) { break }
        $read += $n
    }
    $text = ''
    if ($length -gt 0) { $text = [Text.Encoding]::UTF8.GetString($body, 0, $read) }
    $path = $parts[1]
    $q = $path.IndexOf('?')
    if ($q -ge 0) { $path = $path.Substring(0, $q) }
    return @{ Method = $parts[0].ToUpperInvariant(); Path = $path.TrimEnd('/'); Headers = $headers; Body = $text }
}

function Send-Response($stream, [int]$status, [string]$json) {
    $reason = switch ($status) { 200 { 'OK' } 400 { 'Bad Request' } 401 { 'Unauthorized' } 404 { 'Not Found' } 405 { 'Method Not Allowed' } 502 { 'Bad Gateway' } 503 { 'Service Unavailable' } default { 'OK' } }
    $payload = [Text.Encoding]::UTF8.GetBytes($json)
    $head = "HTTP/1.1 $status $reason`r`nContent-Type: application/json; charset=utf-8`r`nContent-Length: $($payload.Length)`r`nConnection: close`r`nCache-Control: no-store`r`n`r`n"
    $headBytes = [Text.Encoding]::ASCII.GetBytes($head)
    $stream.Write($headBytes, 0, $headBytes.Length)
    $stream.Write($payload, 0, $payload.Length)
    $stream.Flush()
}

function ConvertTo-JsonText($value) { return ($value | ConvertTo-Json -Depth 8 -Compress) }

function Get-BodyObject([string]$text) {
    if (-not $text -or -not $text.Trim()) { return (New-Object PSObject) }
    return ($text | ConvertFrom-Json)
}

function Invoke-RelayRequest($req, [string]$relayPin) {
    $path = $req.Path
    if ($path -eq '') { $path = '/' }
    $givenPin = ''
    if ($req.Headers.ContainsKey('x-relay-pin')) { $givenPin = [string]$req.Headers['x-relay-pin'] }

    if ($path -eq '/health' -and $req.Method -eq 'GET') {
        $installed = Test-XboxAppInstalled
        $health = [ordered]@{
            ok = $true
            service = 'save-garage-relay'
            version = $Version
            hostname = [string][System.Net.Dns]::GetHostName()
            ips = @(Get-LanAddresses)
            port = $Port
            pinRequired = $true
            xboxAppInstalled = $installed
            xboxAppReady = $installed
            brokerReady = ($null -ne $script:Broker -and $script:Broker.Pipe.IsConnected)
        }
        if ($givenPin) {
            $health.pinValid = (Test-PinEqual $givenPin $relayPin)
            if ($health.pinValid -and $null -ne $script:Broker) {
                $health.gamertag = $script:Broker.Gamertag
                $health.xuid = $script:Broker.Xuid
            }
        }
        return @{ Status = 200; Json = (ConvertTo-JsonText $health) }
    }

    if ($path -notin @('/v1/broker/start', '/v1/broker/exchange', '/v1/broker/close')) {
        return @{ Status = 404; Json = '{"ok":false,"error":"not_found"}' }
    }
    if ($req.Method -ne 'POST') { return @{ Status = 405; Json = '{"ok":false,"error":"method_not_allowed"}' } }
    if (-not (Test-PinEqual $givenPin $relayPin)) {
        Write-Note ("[{0}] {1} rejected: wrong or missing PIN" -f (Now-Text), $path) 'Yellow'
        return @{ Status = 401; Json = '{"ok":false,"error":"pin_rejected"}' }
    }

    try { $body = Get-BodyObject $req.Body } catch { return @{ Status = 400; Json = '{"ok":false,"error":"bad_json"}' } }

    if ($path -eq '/v1/broker/close') {
        Stop-Broker
        return @{ Status = 200; Json = '{"ok":true,"closed":true}' }
    }

    if ($path -eq '/v1/broker/start') {
        $xuid = [string]$body.xuid
        $scid = ([string]$body.scid).ToLowerInvariant()
        if ($xuid -and $xuid -notmatch '^[0-9]{1,20}$') { return @{ Status = 400; Json = '{"ok":false,"error":"bad_xuid"}' } }
        if ($scid -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { return @{ Status = 400; Json = '{"ok":false,"error":"bad_scid"}' } }
        try {
            $b = Get-Broker $xuid $scid
        } catch {
            Write-Note ("[{0}] broker start failed: {1}" -f (Now-Text), $_.Exception.Message) 'Red'
            return @{ Status = 503; Json = (ConvertTo-JsonText ([ordered]@{ ok = $false; error = 'broker_unavailable'; detail = [string]$_.Exception.Message })) }
        }
        Write-Note ("[{0}] Xbox app broker ready for {1}" -f (Now-Text), $b.Gamertag) 'Green'
        return @{ Status = 200; Json = (ConvertTo-JsonText ([ordered]@{ ok = $true; ready = $true; xuid = $b.Xuid; gamertag = $b.Gamertag; server_profile_verified = $true })) }
    }

    # /v1/broker/exchange: one broker command, exactly as Save Garage on Windows writes it to the pipe.
    $command = ([string]$body.command)
    if ($command -notin @('http', 'close')) { return @{ Status = 400; Json = '{"ok":false,"error":"bad_command"}' } }
    if ($null -eq $script:Broker) {
        return @{ Status = 503; Json = '{"ok":false,"error":"broker_not_started","detail":"Call /v1/broker/start first"}' }
    }
    if ($command -eq 'close') {
        Stop-Broker
        return @{ Status = 200; Json = '{"closed":true}' }
    }
    $headers = New-Object PSObject
    if ($null -ne $body.headers) { $headers = $body.headers }
    $forward = [ordered]@{
        command = 'http'
        method = ([string]$body.method).ToUpperInvariant()
        url = [string]$body.url
        headers = $headers
        body_base64 = [string]$body.body_base64
    }
    if ($body.force_refresh -eq $true) { $forward.force_refresh = $true }
    if ($body.fresh_connection -eq $true) { $forward.fresh_connection = $true }
    try {
        $answer = Send-BrokerCommand $forward
    } catch {
        Write-Note ("[{0}] broker exchange failed: {1}" -f (Now-Text), $_.Exception.Message) 'Red'
        return @{ Status = 502; Json = (ConvertTo-JsonText ([ordered]@{ ok = $false; error = 'broker_disconnected'; detail = [string]$_.Exception.Message })) }
    }
    # The broker already limits itself to this account's GTA VI Title Hub and Connected Storage requests.
    try {
        $parsed = $answer | ConvertFrom-Json
        if ($null -ne $parsed.status) { Write-Note ("[{0}] {1} -> HTTP {2}" -f (Now-Text), $forward.method, $parsed.status) }
        elseif ($parsed.native_error) { Write-Note ("[{0}] {1} -> broker error {2}" -f (Now-Text), $forward.method, $parsed.native_error) 'Yellow' }
    } catch { }
    return @{ Status = 200; Json = $answer }
}

# ---------------- main ----------------
$relayPin = Get-RelayPin
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
try {
    $listener.Start()
} catch {
    Write-Note ("Could not listen on port {0}: {1}" -f $Port, $_.Exception.Message) 'Red'
    Write-Note 'Close whatever is using that port, or start the relay with another one: SaveGarageRelay.ps1 -Port 8788' 'Yellow'
    exit 1
}

Write-Host ''
Write-Note '  Save Garage Windows Upload Relay' 'Magenta'
Write-Note ("  Version {0}  -  keep this window open while you send saves from your iPhone" -f $Version)
Write-Host ''
$ips = @(Get-LanAddresses)
if ($ips.Count -eq 0) { Write-Note '  No LAN address found. Connect this PC to your network.' 'Yellow' }
foreach ($ip in $ips) { Write-Note ("  iPhone relay address:  {0}   port {1}" -f $ip, $Port) 'Cyan' }
Write-Note ("  Pairing PIN:           {0}" -f $relayPin) 'Green'
if (Test-XboxAppInstalled) {
    Write-Note '  Xbox app:              installed (it must be signed in to the same Xbox account as your iPhone)' 'Green'
} else {
    Write-Note '  Xbox app:              NOT installed for this Windows user. Install it from the Microsoft Store and sign in.' 'Yellow'
}
Write-Host ''
Write-Note '  If Windows Firewall asks, allow access on Private networks.'
Write-Note '  Press Ctrl+C to stop.'
Write-Host ''

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 30000
            $client.SendTimeout = 60000
            $stream = $client.GetStream()
            $req = Read-Request $stream
            if ($null -ne $req) {
                $result = Invoke-RelayRequest $req $relayPin
                Send-Response $stream $result.Status $result.Json
            }
        } catch {
            try { Send-Response $client.GetStream() 400 (ConvertTo-JsonText ([ordered]@{ ok = $false; error = 'bad_request'; detail = [string]$_.Exception.Message })) } catch { }
        } finally {
            try { $client.Close() } catch { }
        }
    }
} finally {
    Stop-Broker
    $listener.Stop()
}
