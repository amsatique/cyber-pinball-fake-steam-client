# Jeux de Zen Studios pour Cyber Pinball, via un faux Steam : Pinball FX, Pinball FX Midnight, Pinball FX3.
# Cyber Pinball (packages/core/src/steam.ts, pinballfx*.ts) trouve un jeu Steam par :
#   - HKCU\Software\Valve\Steam\SteamPath, et <SteamPath>\steam.exe ;
#   - <SteamPath>\steamapps\libraryfolders.vdf, puis appmanifest_<appid>.acf avec StateFlags & 4 ;
#   - le dossier steamapps\common\<installdir> (Midnight : + PinballM\...\PinballM-Win64-Shipping.exe) ;
# et lance : steam.exe -applaunch <appid> <arguments de la table>.
# Ce script cree dans FAKE_STEAM_DIR (defaut C:\FakeSteam), pour chaque jeu renseigne dans .env :
#   - une jonction steamapps\common\<installdir> -> dossier du jeu (le jeu n'est ni copie ni modifie) ;
#   - appmanifest_<appid>.acf, et fake-steam-<appid>.txt (exe a lancer) quand l'exe est connu ;
# puis libraryfolders.vdf, un faux steam.exe (compile ici) et SteamPath / SteamExe dans HKCU.
# Un jeu retire de .env est retire du faux Steam au lancement suivant.
# Supprime aussi l'ancien manifest Epic (fake-pinballfx.item) : Pinball FX passe desormais par Steam.
# Pas besoin des droits administrateur (sauf pour supprimer l'ancien manifest Epic : demande a part).
# Usage   : powershell -ExecutionPolicy Bypass -File .\install.ps1
# Retrait : powershell -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall
#   (supprime les jonctions sans toucher aux jeux, les fichiers du faux Steam et les cles HKCU)
param([switch]$Uninstall)

$RegKey   = 'HKCU:\Software\Valve\Steam'
$EpicItem = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests\fake-pinballfx.item'
# Exes : exe a lancer (premier present) ; vide = choix du faux steam.exe (.exe a la racine, sinon *-Shipping.exe)
# Need : chemins exiges dans le dossier du jeu ; Test : arguments du test manuel
$Games = @(
  [pscustomobject]@{ Key = 'PINBALLFX_DIR'; AppId = '2328760'; Name = 'Pinball FX'; InstallDir = 'Pinball FX'
    Exes = @('PinballFX.exe'); Need = @(); Test = '-Table 156 -GameMode Classic' },
  [pscustomobject]@{ Key = 'PINBALLFX_MIDNIGHT_DIR'; AppId = '2337640'; Name = 'Pinball FX Midnight'; InstallDir = 'Pinball FX Midnight'
    Exes = @(); Need = @('PinballM\Binaries\Win64\PinballM-Win64-Shipping.exe'); Test = '-Table 174 -GameMode Classic' },
  [pscustomobject]@{ Key = 'PINBALLFX3_DIR'; AppId = '442120'; Name = 'Pinball FX3'; InstallDir = 'Pinball FX3'
    Exes = @('Pinball FX Classic.exe', 'Pinball FX3.exe'); Need = @('data\steam'); Test = '-class -table_WMS_Fish_Tales' }
)

function Log($s = '') { Write-Host $s }
function Finish([int]$code = 0) {
  Write-Host ""
  if ($Host.Name -eq 'ConsoleHost') { Read-Host "Appuie sur Entree pour fermer" | Out-Null }
  exit $code
}
function IsLink($p) { (Test-Path $p) -and ((Get-Item $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) }
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
function WriteText($path, $text) { [IO.File]::WriteAllText($path, $text, $utf8NoBom) }

# Source du faux steam.exe (C# 5, compile par Add-Type : pas de Linq ni d'interpolation)
$fakeSteamSrc = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;

[assembly: AssemblyProduct("fake-steam")]
[assembly: AssemblyTitle("fake-steam")]

public static class FakeSteam
{
    static readonly string Root = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);

    static void Log(string s)
    {
        try
        {
            File.AppendAllText(Path.Combine(Root, "fake-steam.log"),
                DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + s + Environment.NewLine);
        }
        catch { }
    }

    static string Quote(string a)
    {
        if (a.Length > 0 && a.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) return a;
        return "\"" + a.Replace("\"", "\\\"") + "\"";
    }

    static bool IsTool(string file)
    {
        string n = Path.GetFileName(file).ToLowerInvariant();
        return n.Contains("crash") || n.Contains("unins") || n.Contains("redist") || n.Contains("setup");
    }

    // Exe du jeu : fake-steam-<appid>.txt (ecrit par install.ps1), sinon manifest -> installdir ->
    // .exe a la racine (comme Steam), sinon *-Win64-Shipping.exe
    static string FindExe(string appId)
    {
        string ov = Path.Combine(Root, "fake-steam-" + appId + ".txt");
        if (File.Exists(ov))
        {
            string p = File.ReadAllText(ov).Trim();
            if (File.Exists(p)) return p;
            Log("!! " + ov + " : " + p + " absent");
        }
        List<string> libs = new List<string>();
        libs.Add(Root);
        string vdf = Path.Combine(Root, @"steamapps\libraryfolders.vdf");
        if (File.Exists(vdf))
            foreach (Match m in Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\""))
                libs.Add(m.Groups[1].Value.Replace(@"\\", @"\"));
        foreach (string lib in libs)
        {
            string acf = Path.Combine(lib, @"steamapps\appmanifest_" + appId + ".acf");
            if (!File.Exists(acf)) continue;
            Match d = Regex.Match(File.ReadAllText(acf), "\"installdir\"\\s+\"([^\"]+)\"");
            if (!d.Success) continue;
            string dir = Path.Combine(lib, @"steamapps\common\" + d.Groups[1].Value);
            Log("dossier du jeu : " + dir);
            if (!Directory.Exists(dir)) { Log("!! dossier absent"); continue; }
            foreach (string f in Directory.GetFiles(dir, "*.exe"))
                if (!IsTool(f)) return f;
            foreach (string f in Directory.GetFiles(dir, "*-Win64-Shipping.exe", SearchOption.AllDirectories))
                return f;
            Log("!! aucun .exe dans " + dir);
        }
        return null;
    }

    public static int Main(string[] args)
    {
        Log("appel : " + string.Join(" ", args));
        string appId = null;
        int start = args.Length;
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i].Equals("-applaunch", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
            {
                appId = args[i + 1];
                start = i + 2;
                break;
            }
        }
        if (appId == null) { Log("rien a lancer"); return 0; }

        string exe = FindExe(appId);
        if (exe == null) { Log("!! exe introuvable pour l'app " + appId); return 1; }

        StringBuilder sb = new StringBuilder();
        for (int i = start; i < args.Length; i++) sb.Append(i > start ? " " : "").Append(Quote(args[i]));
        try
        {
            ProcessStartInfo psi = new ProcessStartInfo(exe, sb.ToString());
            psi.WorkingDirectory = Path.GetDirectoryName(exe);
            psi.UseShellExecute = false;
            Process.Start(psi);
            Log("lance : \"" + exe + "\" " + sb);
            return 0;
        }
        catch (Exception e)
        {
            Log("!! echec lancement : " + e.Message);
            return 1;
        }
    }
}
'@

Log "=== Jeux Zen pour Cyber Pinball (faux Steam) - $(if ($Uninstall) { 'RETRAIT' } else { 'INSTALLATION' }) ==="
Log ""

# Config (.env : CLE=valeur, # = commentaire)
$envFile = Join-Path $PSScriptRoot '.env'
$cfg = @{}
if (Test-Path $envFile) {
  foreach ($line in Get-Content $envFile) {
    if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') { $cfg[$Matches[1]] = $Matches[2].Trim('"', "'") }
  }
} elseif (-not $Uninstall) {
  Log "!! Fichier absent : $envFile"; Finish 1
}
$SteamRoot = if ($cfg['FAKE_STEAM_DIR']) { $cfg['FAKE_STEAM_DIR'].TrimEnd('\', '/') } else { 'C:\FakeSteam' }
$fwd       = $SteamRoot -replace '\\', '/'
$steamExe  = Join-Path $SteamRoot 'steam.exe'
$steamapps = Join-Path $SteamRoot 'steamapps'
$common    = Join-Path $steamapps 'common'
Log "Faux Steam : $SteamRoot"

# Garde-fous : ne jamais toucher a un vrai Steam
if ((Test-Path $steamExe) -and ((Get-Item $steamExe).VersionInfo.ProductName -ne 'fake-steam')) {
  Log "!! Vrai steam.exe dans $SteamRoot : abandon."; Finish 1
}
$cur = (Get-ItemProperty $RegKey -Name SteamPath -ErrorAction SilentlyContinue).SteamPath
if ($cur -and (($cur -replace '/', '\').TrimEnd('\') -ne $SteamRoot)) {
  Log "!! SteamPath pointe deja sur $cur (vrai Steam ?) : abandon."; Finish 1
}
Log ""

# Retire un jeu du faux Steam : jonction (lien seul, jamais le contenu), manifest, exe force
function Remove-Game($g) {
  $link = Join-Path $common $g.InstallDir
  if (IsLink $link) { [IO.Directory]::Delete($link, $false); Log "  Supprime : $link (jonction)" }
  elseif (Test-Path $link) { Log "  !! $link est un vrai dossier : conserve" }
  foreach ($p in (Join-Path $steamapps "appmanifest_$($g.AppId).acf"), (Join-Path $SteamRoot "fake-steam-$($g.AppId).txt")) {
    if (Test-Path $p) { Remove-Item $p -Force; Log "  Supprime : $p" }
  }
}

# Ancien manifest Epic d'install.ps1 v1 : cree en admin, donc supprime en admin si besoin
function Remove-EpicItem {
  if (-not (Test-Path $EpicItem)) { return }
  try {
    Remove-Item $EpicItem -Force -ErrorAction Stop
  } catch {
    Log "Droits admin demandes pour supprimer l'ancien manifest Epic..."
    try {
      Start-Process powershell -Verb RunAs -Wait -ArgumentList @('-NoProfile', '-Command', "Remove-Item -LiteralPath '$EpicItem' -Force")
    } catch { }
  }
  if (Test-Path $EpicItem) { Log "!! Toujours present (a supprimer a la main) : $EpicItem" }
  else { Log "Supprime : $EpicItem (ancien manifest Epic)" }
}

if ($Uninstall) {
  foreach ($g in $Games) { Log "--- $($g.Name) ---"; Remove-Game $g }
  Log "--- Faux Steam ---"
  foreach ($n in 'SteamPath', 'SteamExe') {
    if ((Get-ItemProperty $RegKey -Name $n -ErrorAction SilentlyContinue).$n) {
      Remove-ItemProperty $RegKey -Name $n; Log "Supprime : $RegKey\$n"
    }
  }
  foreach ($k in $RegKey, 'HKCU:\Software\Valve') {
    if ((Test-Path $k) -and ($i = Get-Item $k) -and $i.ValueCount -eq 0 -and $i.SubKeyCount -eq 0) { Remove-Item $k; Log "Supprime : $k (cle vide)" }
  }
  foreach ($p in $steamExe, (Join-Path $SteamRoot 'fake-steam.log'), (Join-Path $steamapps 'libraryfolders.vdf')) {
    if (Test-Path $p) { Remove-Item $p -Force; Log "Supprime : $p" }
  }
  foreach ($d in $common, $steamapps, $SteamRoot) {
    if ((Test-Path $d) -and -not (Get-ChildItem $d -Force | Select-Object -First 1)) { Remove-Item $d -Force; Log "Supprime : $d" }
    elseif (Test-Path $d) { Log "Conserve : $d (non vide)" }
  }
  Remove-EpicItem
  Finish 0
}

# .env non rempli : arret avant toute modification (sinon chaque jeu deja installe serait retire)
if (-not ($Games | Where-Object { $cfg[$_.Key] })) {
  Log "!! Aucun dossier de jeu renseigne dans $envFile : rien n'est modifie."
  Log "   Renseigner au moins une cle : $(($Games | ForEach-Object { $_.Key }) -join ', ')"
  Log "   (pour tout retirer : .\install.ps1 -Uninstall)"
  Finish 1
}

# 1. Jeux
New-Item -ItemType Directory -Path $common -Force | Out-Null
$installed = @()
foreach ($g in $Games) {
  Log "--- $($g.Name) ($($g.AppId)) ---"
  $dir = $cfg[$g.Key]
  if (-not $dir) { Log "$($g.Key) vide : non installe"; Remove-Game $g; Log ""; continue }
  $dir = $dir.TrimEnd('\', '/')
  Log "Dossier : $dir"
  $err = $null
  if (-not (Test-Path $dir -PathType Container)) { $err = "dossier introuvable" }
  else {
    foreach ($n in $g.Need) { if (-not (Test-Path (Join-Path $dir $n))) { $err = "absent : $(Join-Path $dir $n) (exige par Cyber Pinball)"; break } }
  }
  $exe = $null
  if (-not $err -and $g.Exes.Count) {
    $exe = $g.Exes | Where-Object { Test-Path (Join-Path $dir $_) -PathType Leaf } | Select-Object -First 1
    if (-not $exe) { $err = "aucun de ces exe dans le dossier : $($g.Exes -join ', ')" }
  }
  if ($err) { Log "!! $err : jeu ignore"; Remove-Game $g; Log ""; continue }

  $link = Join-Path $common $g.InstallDir
  try {
    if (IsLink $link) { [IO.Directory]::Delete($link, $false) }
    elseif (Test-Path $link) { throw "$link est un vrai dossier" }
    New-Item -ItemType Junction -Path $link -Target $dir -ErrorAction Stop | Out-Null
    Log "Jonction : $link"

    $kv = [ordered]@{
      appid = $g.AppId; universe = '1'; name = $g.Name; StateFlags = '4'   # 4 = installe completement
      installdir = $g.InstallDir; LastUpdated = "$([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())"; SizeOnDisk = '0'; buildid = '0'
    }
    $acf = "`"AppState`"`r`n{`r`n"
    foreach ($k in $kv.Keys) { $acf += "`t`"$k`"`t`t`"$($kv[$k])`"`r`n" }
    $acf += "}`r`n"
    $acfPath = Join-Path $steamapps "appmanifest_$($g.AppId).acf"
    WriteText $acfPath $acf
    Log "Manifest : $acfPath"

    $ovr = Join-Path $SteamRoot "fake-steam-$($g.AppId).txt"
    if ($exe) { WriteText $ovr (Join-Path $link $exe); Log "Exe lance : $exe" }
    else { if (Test-Path $ovr) { Remove-Item $ovr -Force }; Log "Exe lance : choisi par le faux steam.exe" }
    $installed += $g
  } catch {
    Log ("!! Echec : {0}" -f $_.Exception.Message)
  }
  Log ""
}
if (-not $installed) { Log "!! Aucun jeu installe : renseigner au moins un dossier dans $envFile"; Finish 1 }

# 2. Faux Steam : libraryfolders.vdf, registre HKCU, steam.exe
Log "--- Faux Steam ---"
try {
  $apps = ($installed | ForEach-Object { "`t`t`t`"$($_.AppId)`"`t`t`"0`"`r`n" }) -join ''
  $esc = $SteamRoot -replace '\\', '\\'
  $vdf = "`"libraryfolders`"`r`n{`r`n`t`"0`"`r`n`t{`r`n`t`t`"path`"`t`t`"$esc`"`r`n`t`t`"apps`"`r`n`t`t{`r`n$apps`t`t}`r`n`t}`r`n}`r`n"
  WriteText (Join-Path $steamapps 'libraryfolders.vdf') $vdf
  Log "Ecrit : $(Join-Path $steamapps 'libraryfolders.vdf')"

  if (-not (Test-Path $RegKey)) { New-Item -Path $RegKey -Force -ErrorAction Stop | Out-Null }
  New-ItemProperty -Path $RegKey -Name SteamPath -Value $fwd -PropertyType String -Force -ErrorAction Stop | Out-Null
  New-ItemProperty -Path $RegKey -Name SteamExe -Value "$fwd/steam.exe" -PropertyType String -Force -ErrorAction Stop | Out-Null
  Log "$RegKey\SteamPath = $fwd"

  if (Test-Path $steamExe) { Remove-Item $steamExe -Force -ErrorAction Stop }   # garde-fou : forcement le notre
  Add-Type -TypeDefinition $fakeSteamSrc -OutputAssembly $steamExe -OutputType WindowsApplication -ErrorAction Stop
  Log "Compile : $steamExe"
} catch {
  Log ("!! Echec : {0}" -f $_.Exception.Message); Finish 1
}
Remove-EpicItem
Log ""

# 3. Verification, comme Cyber Pinball
Log "--- Verification ---"
$base = @{
  'SteamPath (HKCU)' = [bool](Get-ItemProperty $RegKey -Name SteamPath -ErrorAction SilentlyContinue).SteamPath
  'steam.exe'        = Test-Path $steamExe -PathType Leaf
}
foreach ($c in $base.Keys) { Log ("  {0,-34} : {1}" -f $c, $(if ($base[$c]) { 'OK' } else { 'ECHEC' })) }
foreach ($g in $installed) {
  $acfPath = Join-Path $steamapps "appmanifest_$($g.AppId).acf"
  $flags = [regex]::Match((Get-Content $acfPath -Raw), '"StateFlags"\s+"(\d+)"').Groups[1].Value
  $link = Join-Path $common $g.InstallDir
  $ok = ($flags -and ([int]$flags -band 4)) -and (Test-Path $link)
  foreach ($n in $g.Need) { $ok = $ok -and (Test-Path (Join-Path $link $n)) }
  Log ("  {0,-34} : {1}" -f "$($g.Name) (manifest + dossier)", $(if ($ok) { 'OK' } else { 'ECHEC' }))
}
Log ""
Log "Tests manuels (Win+R), puis lire $(Join-Path $SteamRoot 'fake-steam.log') :"
foreach ($g in $installed) { Log "  `"$steamExe`" -applaunch $($g.AppId) $($g.Test)" }
Finish 0
