#requires -Version 5.1

[CmdletBinding()]
param(
    [string]$KeyPath
)

$ErrorActionPreference = 'Stop'

function Stop-PrepareSoup {
    param([Parameter(Mandatory)][string]$Message)
    [Console]::Error.WriteLine("ERROR: $Message")
    exit 1
}

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    Stop-PrepareSoup 'Run this script from Windows PowerShell on your computer, not on the VPS.'
}

$sshKeygen = Get-Command ssh-keygen.exe -ErrorAction SilentlyContinue
$ssh = Get-Command ssh.exe -ErrorAction SilentlyContinue
$icacls = Get-Command icacls.exe -ErrorAction SilentlyContinue
if (-not $sshKeygen -or -not $ssh -or -not $icacls) {
    Stop-PrepareSoup 'OpenSSH Client and icacls.exe are required. Install or enable OpenSSH Client in Windows Settings, then try again.'
}

if ([string]::IsNullOrWhiteSpace($KeyPath)) {
    $KeyPath = Join-Path $HOME '.ssh\id_ed25519'
}

$privateKey = [IO.Path]::GetFullPath($KeyPath)
$publicKey = "$privateKey.pub"
$keyDirectory = Split-Path -Parent $privateKey

if ((Test-Path -LiteralPath $privateKey -PathType Leaf) -and
    (Test-Path -LiteralPath $publicKey -PathType Leaf)) {
    Write-Output "Using existing SSH key: $privateKey"
}
elseif ((Test-Path -LiteralPath $privateKey) -or
    (Test-Path -LiteralPath $publicKey)) {
    Stop-PrepareSoup 'Only one file of the SSH key pair exists. Resolve the incomplete key pair first; no files were overwritten.'
}
else {
    if (-not (Test-Path -LiteralPath $keyDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $keyDirectory -Force | Out-Null
    }

    Write-Output "Creating an Ed25519 SSH key at $privateKey"
    & $sshKeygen.Source -t ed25519 -C 'Alma-Soup setup' -f $privateKey
    if ($LASTEXITCODE -ne 0) {
        Stop-PrepareSoup 'SSH key creation failed. No existing key files were overwritten.'
    }
}

if (-not (Test-Path -LiteralPath $privateKey -PathType Leaf) -or
    (Get-Item -LiteralPath $privateKey).Length -eq 0) {
    Stop-PrepareSoup "Private key is missing or empty: $privateKey"
}
if (-not (Test-Path -LiteralPath $publicKey -PathType Leaf) -or
    (Get-Item -LiteralPath $publicKey).Length -eq 0) {
    Stop-PrepareSoup "Public key is missing or empty: $publicKey"
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
& $icacls.Source $privateKey '/reset'
if ($LASTEXITCODE -ne 0) {
    Stop-PrepareSoup 'Could not reset private-key permissions before securing the file.'
}
& $icacls.Source $privateKey '/inheritance:r' '/grant:r' "${identity}:(F)"
if ($LASTEXITCODE -ne 0) {
    Stop-PrepareSoup "Could not restrict the private key to your Windows account. Check file permissions for $privateKey."
}

$derivedPublicKey = & $sshKeygen.Source -y -f $privateKey
if ($LASTEXITCODE -ne 0) {
    Stop-PrepareSoup 'Could not read the private key. Check that it is valid and enter its passphrase if prompted.'
}

$storedPublicKey = (Get-Content -LiteralPath $publicKey -TotalCount 1).Trim()
$derivedParts = "$derivedPublicKey".Trim() -split '\s+'
$storedParts = $storedPublicKey -split '\s+'
if ($derivedParts.Count -lt 2 -or $storedParts.Count -lt 2 -or
    $derivedParts[0] -ne $storedParts[0] -or
    $derivedParts[1] -ne $storedParts[1]) {
    Stop-PrepareSoup 'The private and public key files do not match. No files were overwritten.'
}

Write-Output ''
Write-Output 'Your public key (safe to add to your VPS account):'
Write-Output ''
Write-Output $storedPublicKey
Write-Output ''
Write-Output 'Do not share your private key.'
Write-Output 'Add the public key above to your non-root administrator account using your VPS provider console.'
[void](Read-Host 'Press Enter after it has been added, or Ctrl+C to stop')

$vpsUser = Read-Host 'VPS administrator username'
if ($vpsUser -notmatch '^[A-Za-z0-9._-]+$') {
    Stop-PrepareSoup 'Enter a username containing only letters, numbers, periods, underscores, or hyphens.'
}

$vpsHost = Read-Host 'VPS IP address or hostname'
if ([string]::IsNullOrWhiteSpace($vpsHost) -or
    $vpsHost -match '[\s@/]' -or
    $vpsHost.StartsWith('-')) {
    Stop-PrepareSoup 'Enter an IP address or hostname without spaces, @, /, or a leading hyphen.'
}

$sshTarget = "$vpsUser@$vpsHost"
$sshOptions = @(
    '-i', $privateKey,
    '-o', 'IdentitiesOnly=yes',
    '-o', 'PreferredAuthentications=publickey',
    '-o', 'PasswordAuthentication=no',
    '-o', 'KbdInteractiveAuthentication=no',
    '-o', 'ConnectTimeout=10'
)

Write-Output ''
Write-Output "Testing key-only SSH authentication to $sshTarget..."
Write-Output 'This test will not open an interactive shell or fall back to your VPS account password.'
& $ssh.Source @sshOptions -T $sshTarget 'true'
if ($LASTEXITCODE -ne 0) {
    Stop-PrepareSoup 'SSH key authentication failed. Check the username, address, host fingerprint, and authorized_keys entry.'
}

Write-Output ''
Write-Output 'Key-based SSH authentication succeeded. Opening an interactive session.'
Write-Output 'Keep it open while you install Alma-Soup.'
& $ssh.Source @sshOptions $sshTarget
if ($LASTEXITCODE -ne 0) {
    Stop-PrepareSoup 'The interactive SSH connection failed after the key test. Check the connection before running InstallSoup.sh.'
}

Write-Output ''
Write-Output 'SSH session closed. Re-run this script if you need to connect again.'
