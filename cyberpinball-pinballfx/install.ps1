# Installation Pinball FX pour Cyber Pinball, hors Steam : ecrit un manifest Epic
#   C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests\fake-pinballfx.item
# Cyber Pinball y lit DisplayName / InstallLocation / LaunchExecutable, puis lance directement
#   "<InstallLocation>\<LaunchExecutable>" -Table <n> -GameMode <mode>
# et ecrit son mode borne dans <InstallLocation>\PinballFX\Mods\Cabinet.
# Config : .env a cote du script (PINBALLFX_DIR obligatoire, PINBALLFX_EXE optionnel).
# Usage : clic droit > "Executer avec PowerShell"
#   ou : powershell -ExecutionPolicy Bypass -File .\install.ps1
# Droits administrateur demandes (dossier ProgramData\Epic) : le script se relance en admin si besoin.
# Rapport : Bureau\install-pinballfx-<NOMPC>.txt

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
  Start-Process powershell -Verb RunAs -ArgumentList @('-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
  exit
}

$out = New-Object System.Collections.Generic.List[string]
function Log($s = '') { $out.Add($s); Write-Host $s }
function Finish([int]$code = 0) {
  $file = Join-Path ([Environment]::GetFolderPath('Desktop')) "install-pinballfx-$env:COMPUTERNAME.txt"
  $out | Set-Content -Path $file -Encoding UTF8
  Write-Host ""
  Write-Host "Rapport enregistre : $file"
  if ($Host.Name -eq 'ConsoleHost') { Read-Host "Appuie sur Entree pour fermer" | Out-Null }
  exit $code
}
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)   # Cyber Pinball fait JSON.parse : pas de BOM

Log "=== Installation Pinball FX (manifest Epic) - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm') ==="
Log ""

# 1. Config (.env : CLE=valeur, # = commentaire)
Log "--- 1. Config ---"
$envFile = Join-Path $PSScriptRoot '.env'
if (-not (Test-Path $envFile)) { Log "!! Fichier absent : $envFile"; Finish 1 }
$cfg = @{}
foreach ($line in Get-Content $envFile) {
  if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') { $cfg[$Matches[1]] = $Matches[2].Trim('"', "'") }
}
Log "Config lue : $envFile"

$gameDir = $cfg['PINBALLFX_DIR']
if (-not $gameDir) { Log "!! PINBALLFX_DIR vide dans .env"; Finish 1 }
$gameDir = $gameDir.TrimEnd('\', '/')
if (-not (Test-Path $gameDir -PathType Container)) { Log "!! Dossier du jeu introuvable : $gameDir"; Finish 1 }
Log "Dossier du jeu : $gameDir"

$exeName = $cfg['PINBALLFX_EXE']
if ($exeName) {
  if (-not (Test-Path (Join-Path $gameDir $exeName) -PathType Leaf)) { Log "!! PINBALLFX_EXE introuvable : $(Join-Path $gameDir $exeName)"; Finish 1 }
} else {
  # Detection : PinballFX.exe, sinon PinballFX*.exe, sinon premier .exe (hors outils) a la racine
  $cands = @(Get-ChildItem $gameDir -Filter '*.exe' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notmatch 'crash|unins|redist|setup' })
  $pick = @($cands | Where-Object { $_.Name -eq 'PinballFX.exe' }) + @($cands | Where-Object { $_.Name -like 'PinballFX*.exe' }) + $cands |
    Select-Object -First 1
  if (-not $pick) { Log "!! Aucun .exe a la racine de $gameDir : renseigner PINBALLFX_EXE dans .env"; Finish 1 }
  $exeName = $pick.Name
}
Log "Executable : $exeName"
$cab = Join-Path $gameDir 'PinballFX\Mods\Cabinet'
Log ("Dossier mode borne {0} : {1}" -f $cab, $(if (Test-Path $cab) { 'OK' } else { "absent (normal si 'Cabinet Support' jamais ouvert dans le jeu)" }))
Log ""

# 2. Manifest Epic
Log "--- 2. Manifest Epic ---"
$manDir = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
$item = Join-Path $manDir 'fake-pinballfx.item'
# Cyber Pinball prend le premier manifest "Pinball FX" valide : signaler les autres
foreach ($f in Get-ChildItem $manDir -Filter '*.item' -ErrorAction SilentlyContinue) {
  if ($f.FullName -eq $item) { continue }
  try { $j = Get-Content $f.FullName -Raw | ConvertFrom-Json } catch { continue }
  if ("$($j.DisplayName)".Trim() -eq 'Pinball FX') {
    Log "!! Autre manifest Pinball FX : $($f.FullName) -> $($j.InstallLocation) (peut passer avant le notre)"
  }
}
$manifest = [ordered]@{
  FormatVersion    = 0
  AppName          = 'fake-pinballfx'
  DisplayName      = 'Pinball FX'
  InstallLocation  = $gameDir
  LaunchExecutable = $exeName
}
try {
  New-Item -ItemType Directory -Path $manDir -Force -ErrorAction Stop | Out-Null
  [IO.File]::WriteAllText($item, ($manifest | ConvertTo-Json), $utf8NoBom)
  Log "Ecrit : $item"
} catch {
  Log ("!! Echec ecriture {0} : {1}" -f $item, $_.Exception.Message)
  Finish 1
}
# Relecture, comme Cyber Pinball
$j = Get-Content $item -Raw | ConvertFrom-Json
$launch = Join-Path $j.InstallLocation $j.LaunchExecutable
Log ("  DisplayName      = {0}" -f $j.DisplayName)
Log ("  InstallLocation  = {0}" -f $j.InstallLocation)
Log ("  LaunchExecutable = {0}" -f $j.LaunchExecutable)
Log ("  Exe lance        : {0} : {1}" -f $launch, $(if (Test-Path $launch -PathType Leaf) { 'OK' } else { 'ABSENT' }))
Log ""

# 3. Steam passe avant Epic dans Cyber Pinball
Log "--- 3. Steam ---"
$steamPath = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction SilentlyContinue).SteamPath
if ($steamPath) {
  Log "!! HKCU\Software\Valve\Steam\SteamPath = $steamPath"
  Log "   Cyber Pinball essaie Steam avant Epic. Restes du faux Steam ? -> lancer cleanup.ps1"
} else {
  Log "Pas de Steam dans le registre : Cyber Pinball utilisera le manifest Epic."
}
Log ""

Log "Test manuel a faire ensuite (Win+R) :"
Log "  `"$launch`" -Table 156 -GameMode Classic"
Finish 0
