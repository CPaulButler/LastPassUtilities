# LastPass Encrypted Backup Utilities

PowerShell scripts for exporting, encrypting, and searching a LastPass vault backup on Windows.

## Prerequisites

- Windows PowerShell 5.1 or later
- [7-Zip](https://www.7-zip.org/) installed at `C:\Program Files\7-Zip\7z.exe` (or provide `-SevenZipPath`)
- A LastPass CSV export

## Enable PowerShell Script Execution

Windows may block local scripts by default. Open PowerShell and allow locally created scripts for your user account:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

Confirm the change when prompted. This setting is less restrictive for local scripts while still requiring downloaded scripts to be signed. To verify the effective policy, run:

```powershell
Get-ExecutionPolicy -List
```

For a temporary, session-only exception, use:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Only change script execution policies when you trust the scripts you run.

## Scripts

### `Backup-LastPass.ps1`

Creates a strongly encrypted 7-Zip archive, then deletes the original plain-text CSV.

```powershell
.\Backup-LastPass.ps1
```

Default paths:

- CSV: `$env:USERPROFILE\Downloads\lastpass_export.csv`
- Backup directory: `$env:USERPROFILE\Documents\Backups`

Custom paths:

```powershell
.\Backup-LastPass.ps1 -CsvPath "C:\Exports\lastpass.csv" `
  -BackupDir "D:\VaultBackups" `
  -SevenZipPath "C:\Program Files\7-Zip\7z.exe"
```

The script creates an archive named `LastPass_Backup_yyyy-MM-dd_HHmm.7z` using AES-256 encryption and encrypted headers. It prompts for a backup password twice, then deletes the CSV after successfully creating the archive. Deletion is not secure erasure; keep the CSV on encrypted storage.

### `Find-LastPassEntry.ps1`

Decrypts an archive in memory and searches the CSV entries by name, URL, or username.

```powershell
.\Find-LastPassEntry.ps1 -SearchTerm "example"
```

Search the newest backup in the default backup directory:

```powershell
.\Find-LastPassEntry.ps1 "example"
```

Search a specific archive:

```powershell
.\Find-LastPassEntry.ps1 "example" `
  -ArchivePath "C:\Users\Me\Documents\Backups\LastPass_Backup_2026-12-12_1415.7z"
```

Copy a password to the clipboard when exactly one entry matches:

```powershell
.\Find-LastPassEntry.ps1 -SearchTerm "example" -CopyPassword
```

Custom backup directory or 7-Zip path:

```powershell
.\Find-LastPassEntry.ps1 "example" `
  -BackupDir "D:\VaultBackups" `
  -SevenZipPath "C:\Program Files\7-Zip\7z.exe"
```

## Exporting from LastPass

1. Sign in to LastPass through a trusted device.
2. Export your vault to CSV using the official LastPass export interface.
3. Save the CSV to the default Downloads location or pass `-CsvPath` to `Backup-LastPass.ps1`.
4. Store the backup password separately from the backup archive and do not use a weak or reused password.

## Security Notes

- The CSV export contains plaintext passwords and must be treated as highly sensitive.
- Deleting the CSV does not securely erase residual data from storage; keep it on encrypted storage.
- `Find-LastPassEntry.ps1` displays passwords in the terminal and can copy one to the clipboard.
- Anyone with the backup password may decrypt all entries in the archive.
- Keep backups on encrypted storage and follow your organization's data handling policy.
