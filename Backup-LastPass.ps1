#Requires -Version 5.1
param(
    [string]$CsvPath = "$env:USERPROFILE\Downloads\lastpass_export.csv",
    [string]$BackupDir = "$env:USERPROFILE\Documents\Backups",
    [string]$SevenZipPath = "C:\Program Files\7-Zip\7z.exe"
)

function Exit-WithPause {
    param([int]$Code = 0)
    Write-Host ""
    Read-Host "Press Enter to exit" | Out-Null
    exit $Code
}

# 1. Verify prerequisites
if (-not (Test-Path $SevenZipPath)) {
    Write-Error "7-Zip not found at '$SevenZipPath'. Install 7-Zip or update -SevenZipPath."
    Exit-WithPause 1
}

if (-not (Test-Path $CsvPath)) {
    # Fallback: check for any recent lastpass*.csv in Downloads
    $latestCsv = Get-ChildItem -Path "$env:USERPROFILE\Downloads" -Filter "*lastpass*.csv" -ErrorAction SilentlyContinue |
                 Sort-Object LastWriteTime -Descending |
                 Select-Object -First 1
    if ($latestCsv) {
        $CsvPath = $latestCsv.FullName
        Write-Host "Found export file: $CsvPath" -ForegroundColor Cyan
    } else {
        Write-Error "LastPass CSV not found. Export your vault to Downloads or pass -CsvPath."
        Exit-WithPause 1
    }
}

if (-not (Test-Path $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}

# 2. Prompt securely for archive password (twice to confirm)
$secPass1 = Read-Host -Prompt "Enter encryption password for backup" -AsSecureString
$secPass2 = Read-Host -Prompt "Confirm encryption password" -AsSecureString

$bstr1 = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secPass1)
$bstr2 = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secPass2)
try {
    $plainPass1 = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr1)
    $plainPass2 = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr2)

    if ([string]::IsNullOrWhiteSpace($plainPass1) -or ($plainPass1 -ne $plainPass2)) {
        Write-Error "Passwords did not match or were empty. Aborting."
        Exit-WithPause 1
    }

    # 3. Create AES-256 encrypted 7z archive with encrypted headers (-mhe=on)
    $timestamp = Get-Date -Format "yyyy-MM-dd_HHmm"
    $archivePath = Join-Path $BackupDir "LastPass_Backup_$timestamp.7z"

    Write-Host "Encrypting to $archivePath..." -ForegroundColor Yellow
    & $SevenZipPath a -t7z -mhe=on -mx=9 "-p$plainPass1" "$archivePath" "$CsvPath" | Out-Null

    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $archivePath)) {
        Write-Error "7-Zip failed (exit code $LASTEXITCODE). Plain-text CSV was NOT deleted."
        Exit-WithPause 1
    }
}
finally {
    # Scrub plain-text passwords from memory
    if ($bstr1 -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr1) }
    if ($bstr2 -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr2) }
    $plainPass1 = $null
    $plainPass2 = $null
    [System.GC]::Collect()
}

# 4. Overwrite the plain-text CSV with random bytes before deleting
Write-Host "Shredding plain-text CSV..." -ForegroundColor Yellow
$fileInfo = Get-Item $CsvPath
$length = $fileInfo.Length
if ($length -gt 0) {
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $randomBytes = New-Object byte[] $length
    $rng.GetBytes($randomBytes)
    [System.IO.File]::WriteAllBytes($CsvPath, $randomBytes)
    $rng.Dispose()
}
Remove-Item -Path $CsvPath -Force

# 5. Optional: Wipe free space on the drive where the CSV lived (handles NTFS/SSD wear-leveling best-effort)
$driveLetter = (Split-Path -Qualifier $CsvPath)
Write-Host "Running Windows cipher /w on $driveLetter to scrub deleted free space (Ctrl+C to skip)..." -ForegroundColor DarkGray
cipher /w:$driveLetter | Out-Null

Write-Host "Done! Encrypted backup saved to: $archivePath" -ForegroundColor Green

Exit-WithPause 0
