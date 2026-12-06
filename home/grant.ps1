<#
.SYNOPSIS
  Gives a player shop unlocks and skins without buying them (your own
  account, a tester), or takes such a gift back. Run it on the server PC.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File home\grant.ps1 -Name Tal
  powershell -ExecutionPolicy Bypass -File home\grant.ps1 -Name Sam -Id founder
  powershell -ExecutionPolicy Bypass -File home\grant.ps1 -Player <player id> -Id founder
  powershell -ExecutionPolicy Bypass -File home\grant.ps1 -Name Tal -Id founder -Revoke
  powershell -ExecutionPolicy Bypass -File home\grant.ps1 -Name Tal -ResetAge

  -Name is the player's name as the game shows it (any capitals). -Id is
  all (the default: every unlock and skin, including ones added later),
  or one store id: founder (custom companies), designer (custom card art),
  plus, or a skin such as back_gilded.
  -ResetAge only forgets the player's age answer (for a wrong tap: the app
  itself only accepts a younger age), so the app asks again; nothing is
  granted. A gift survives store syncs, and
  -Revoke never takes away something the player paid for.
#>
param(
    [string]$Name = '',
    [string]$Player = '',
    [string]$Id = 'all',
    [switch]$Revoke,
    [switch]$ResetAge
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
if (-not $Name -and -not $Player) { throw 'Give -Name <player name> or -Player <player id>.' }
$Root = Split-Path -Parent $PSScriptRoot
$EnvFile = Join-Path $Root '.env.home'
if (-not (Test-Path $EnvFile)) { throw '.env.home not found; run home\setup.ps1 first.' }
$httpKey = (Get-Content $EnvFile | Where-Object { $_ -match '^NAKAMA_HTTP_KEY=' } | Select-Object -First 1) -replace '^NAKAMA_HTTP_KEY=', ''
if (-not $httpKey) { throw 'NAKAMA_HTTP_KEY is missing from .env.home.' }

function Invoke-Rpc($name, $body) {
    $json = $body | ConvertTo-Json -Compress
    $uri = "http://127.0.0.1:7350/v2/rpc/${name}?http_key=$([uri]::EscapeDataString($httpKey))&unwrap"
    $r = Invoke-WebRequest -Method Post -Uri $uri -Body ([Text.Encoding]::UTF8.GetBytes($json)) -ContentType 'application/json' -UseBasicParsing
    return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
}

if ($ResetAge) {
    $who = @{}
    if ($Player) { $who.userId = $Player } else { $who.username = $Name }
    try { $res = Invoke-Rpc 'reset_age' $who }
    catch { throw "The server refused: $($_.ErrorDetails.Message) (is it updated? run home\update.ps1)" }
    $was = if ($res.was) { $res.was } else { 'no answer' }
    Write-Host "Done: age answer cleared (it was: $was). Open Designer or Founder in the app and answer again." -ForegroundColor Green
    exit 0
}

$body = @{ id = $Id; revoke = [bool]$Revoke }
if ($Player) { $body.userId = $Player } else { $body.username = $Name }
$json = $body | ConvertTo-Json -Compress
$uri = "http://127.0.0.1:7350/v2/rpc/grant_unlock?http_key=$([uri]::EscapeDataString($httpKey))&unwrap"
try {
    # WHY not Invoke-RestMethod: Windows PowerShell 5.1 reads a reply with no
    # charset as Latin-1, which garbles Hebrew names.
    $r = Invoke-WebRequest -Method Post -Uri $uri -Body ([Text.Encoding]::UTF8.GetBytes($json)) -ContentType 'application/json' -UseBasicParsing
} catch {
    $msg = $_.ErrorDetails.Message
    if ($msg -match 'no player with that name') { throw "No player is called '$Name'. Use the name exactly as the game shows it, or -Player <id>." }
    if ($msg -match 'unknown id') { throw "'$Id' is not a store id (try all, founder or designer)." }
    throw "The server refused: $msg (is it updated? run home\update.ps1)"
}
$res = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
$who = if ($res.username) { $res.username } else { $res.userId }
$verb = if ($Revoke) { 'took back' } else { 'gave' }
Write-Host "Done: $verb '$Id' for $who. They now own: $(@($res.owned) -join ', ')" -ForegroundColor Green
Write-Host "Account $($res.userId), created $($res.created), last signed in $($res.lastSeen)."
Write-Host 'If that is not the account on your phone, check the name on the phone (tap your profile) and run this again with it.' -ForegroundColor DarkGray
Write-Host 'In the game, close and reopen the Shop to see it.'
