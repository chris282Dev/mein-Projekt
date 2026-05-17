# Windows 11 Cleanup Script
# Ausfuehren als Administrator: Rechtsklick auf PowerShell -> "Als Administrator ausfuehren"
# Dann: Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
#       .\Cleanup-Windows11.ps1

#Requires -RunAsAdministrator

$ErrorActionPreference = "SilentlyContinue"

function Write-Section($title) {
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host " $title" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
}

function Get-FreeSpace {
    $disk = Get-PSDrive C
    return [math]::Round($disk.Free / 1GB, 2)
}

$freeAtStart = Get-FreeSpace
Write-Host "Freier Speicher zu Beginn: $freeAtStart GB" -ForegroundColor Yellow

# ── 1. Temp-Dateien ──────────────────────────────────────────────────────────
Write-Section "1/5  Temporaere Dateien loeschen"

$tempPaths = @(
    $env:TEMP,
    $env:TMP,
    "C:\Windows\Temp",
    "C:\Windows\Prefetch"
)

foreach ($path in $tempPaths) {
    if (Test-Path $path) {
        $count = (Get-ChildItem $path -Recurse -Force).Count
        Remove-Item "$path\*" -Recurse -Force
        Write-Host "  Geloescht: $path ($count Elemente)" -ForegroundColor Green
    }
}

# ── 2. Windows Update Cache ───────────────────────────────────────────────────
Write-Section "2/5  Windows Update Cache leeren"

Stop-Service -Name wuauserv -Force
Stop-Service -Name bits -Force

$updateCache = "C:\Windows\SoftwareDistribution\Download"
if (Test-Path $updateCache) {
    Remove-Item "$updateCache\*" -Recurse -Force
    Write-Host "  Update-Cache geleert: $updateCache" -ForegroundColor Green
}

Start-Service -Name wuauserv
Start-Service -Name bits

# ── 3. Papierkorb leeren ──────────────────────────────────────────────────────
Write-Section "3/5  Papierkorb leeren"

Clear-RecycleBin -Force -ErrorAction SilentlyContinue
Write-Host "  Papierkorb geleert." -ForegroundColor Green

# ── 4. Datentraegerbereinigung (Disk Cleanup) ─────────────────────────────────
Write-Section "4/5  Windows Datentraegerbereinigung"

# Alle Cleanup-Kategorien aktivieren (0 = loeschen)
$regPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches"
$categories = Get-ChildItem $regPath | Select-Object -ExpandProperty PSChildName

foreach ($cat in $categories) {
    Set-ItemProperty -Path "$regPath\$cat" -Name "StateFlags0064" -Value 2 -Type DWord
}

Write-Host "  Starte Disk Cleanup (kann einige Minuten dauern)..." -ForegroundColor Yellow
Start-Process -FilePath cleanmgr.exe -ArgumentList "/sagerun:64" -Wait
Write-Host "  Disk Cleanup abgeschlossen." -ForegroundColor Green

# ── 5. Autostart-Programme anzeigen ──────────────────────────────────────────
Write-Section "5/5  Autostart-Programme"

Write-Host "`n  Aktuelle Autostart-Eintraege:" -ForegroundColor Yellow

$startupItems = @()

# Registry: aktueller Benutzer
$regUser = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
if (Test-Path $regUser) {
    Get-ItemProperty $regUser | Get-Member -MemberType NoteProperty |
        Where-Object { $_.Name -notlike "PS*" } |
        ForEach-Object {
            $startupItems += [PSCustomObject]@{
                Quelle = "Registry (Benutzer)"
                Name   = $_.Name
                Pfad   = (Get-ItemProperty $regUser).$($_.Name)
            }
        }
}

# Registry: alle Benutzer
$regMachine = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
if (Test-Path $regMachine) {
    Get-ItemProperty $regMachine | Get-Member -MemberType NoteProperty |
        Where-Object { $_.Name -notlike "PS*" } |
        ForEach-Object {
            $startupItems += [PSCustomObject]@{
                Quelle = "Registry (System)"
                Name   = $_.Name
                Pfad   = (Get-ItemProperty $regMachine).$($_.Name)
            }
        }
}

# Autostart-Ordner
$startupFolders = @(
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup",
    "C:\ProgramData\Microsoft\Windows\Start Menu\Programs\StartUp"
)
foreach ($folder in $startupFolders) {
    if (Test-Path $folder) {
        Get-ChildItem $folder | ForEach-Object {
            $startupItems += [PSCustomObject]@{
                Quelle = "Autostart-Ordner"
                Name   = $_.Name
                Pfad   = $_.FullName
            }
        }
    }
}

$startupItems | Format-Table -AutoSize

Write-Host "`n  Tipp: Autostart verwalten -> Task-Manager -> Tab 'Autostart'" -ForegroundColor Cyan
Write-Host "  Oder: Win+R -> 'shell:startup' -> Verknuepfungen hier loeschen" -ForegroundColor Cyan

# ── 6. Installierte Programme anzeigen ───────────────────────────────────────
Write-Section "Bonus  Installierte Programme"

Write-Host "`n  Liste wird nach: $env:USERPROFILE\Desktop\Installierte-Programme.txt gespeichert" -ForegroundColor Yellow

Get-Package | Sort-Object Name | Select-Object Name, Version |
    Format-Table -AutoSize |
    Out-File "$env:USERPROFILE\Desktop\Installierte-Programme.txt" -Encoding UTF8

Write-Host "  Datei gespeichert. Oeffne sie und deinstalliere nicht benoetigte Programme" -ForegroundColor Green
Write-Host "  via: Einstellungen -> Apps -> Installierte Apps" -ForegroundColor Cyan

# ── Zusammenfassung ───────────────────────────────────────────────────────────
$freeAtEnd = Get-FreeSpace
$freed = [math]::Round($freeAtEnd - $freeAtStart, 2)

Write-Host "`n========================================" -ForegroundColor Green
Write-Host " FERTIG!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host " Vorher: $freeAtStart GB frei" -ForegroundColor White
Write-Host " Nachher: $freeAtEnd GB frei" -ForegroundColor White
if ($freed -gt 0) {
    Write-Host " Freigegeben: +$freed GB" -ForegroundColor Green
} else {
    Write-Host " Freigegeben: $freed GB" -ForegroundColor Yellow
}
Write-Host "`n Naechste Schritte:" -ForegroundColor Cyan
Write-Host "  1. Autostart-Liste oben pruefen -> nicht benoetigte deaktivieren" -ForegroundColor White
Write-Host "  2. Desktop-Datei oeffnen -> alte Programme deinstallieren" -ForegroundColor White
Write-Host "  3. Neustart empfohlen" -ForegroundColor White
