# Pinball FX dans Cyber Pinball, sans Steam ni Epic

[Cyber Pinball](https://github.com/gocode/cyberpinball) ne trouve Pinball FX que s'il est installé par
Steam ou par Epic. `install.ps1` le fait trouver quand le jeu est simplement posé dans un dossier, en
écrivant un manifest Epic qui pointe dessus.

## Utilisation

1. Copier `install.ps1` et `.env.example` sur le PC, dans le même dossier.
2. Renommer `.env.example` en `.env` et renseigner `PINBALLFX_DIR` : le dossier racine du jeu, celui
   qui contient `PinballFX.exe` et le sous-dossier `PinballFX\`.
3. Clic droit sur `install.ps1` > « Exécuter avec PowerShell ». Il se relance en administrateur.
4. Vérifier le rapport (aussi enregistré sur le Bureau : `install-pinballfx-<NOMPC>.txt`), puis lancer
   une table depuis Cyber Pinball.

Relancer le script après avoir déplacé le jeu ou modifié `.env`.

## Ce que fait le script

- Lit `.env` et trouve l'exécutable à la racine du dossier : `PinballFX.exe` en priorité. Pour imposer
  un autre fichier, renseigner `PINBALLFX_EXE`, en chemin relatif au dossier du jeu.
- Écrit `C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests\fake-pinballfx.item`, en JSON sans BOM :
  ```json
  { "DisplayName": "Pinball FX", "InstallLocation": "<PINBALLFX_DIR>", "LaunchExecutable": "PinballFX.exe" }
  ```
- Relit le manifest et vérifie que l'exécutable existe.
- Signale tout autre manifest « Pinball FX » et toute trace de Steam dans le registre
  (`HKCU\Software\Valve\Steam\SteamPath`).

## Pourquoi ça marche

D'après le code de Cyber Pinball, `packages/core/src/pinballfx.ts`, au commit `c604266` :

- **Détection** : Steam d'abord, puis Epic. Pour Epic, il retient le premier `*.item` dont
  `DisplayName` vaut « Pinball FX » (sans tenir compte de la casse) et dont `InstallLocation` existe.
- **Lancement Epic** : il lance directement
  `<InstallLocation>\<LaunchExecutable> -Table <n> -GameMode Classic`, sans le lanceur Epic. Il
  reconnaît ensuite le jeu à sa fenêtre « PinballFX ».
- **Mode borne** : il écrit dans `<InstallLocation>\PinballFX\Mods\Cabinet` (`Settings.ini` et les
  images de fronton `Table_<n>.png`).

## Dépannage

- **Cyber Pinball propose « Install Pinball FX »** : relire le rapport du script. Si un Steam est
  présent dans le registre, Cyber Pinball l'essaie avant Epic.
- **Tester sans Cyber Pinball** (Win+R) : `"<PINBALLFX_DIR>\PinballFX.exe" -Table 156 -GameMode Classic`.
  Si ça ne marche pas à la main, ça ne marchera pas dans Cyber Pinball non plus.
- **Le lanceur Epic est installé** : il peut voir `fake-pinballfx.item`, qu'il ne connaît pas. Le supprimer
  à la main en cas de souci.
- **Désinstaller** : supprimer `fake-pinballfx.item`.
