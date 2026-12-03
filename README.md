# Jeux de Zen Studios dans Cyber Pinball, via un faux Steam

[Cyber Pinball](https://github.com/gocode/cyberpinball) trouve Pinball FX, Pinball FX Midnight et
Pinball FX3 par Steam. Pinball FX Midnight ne passe même que par Steam. `install.ps1` crée un faux
Steam minimal qui fait trouver et lancer ces jeux quand ils sont simplement posés dans un dossier.

## Utilisation

1. Copier `install.ps1` et `.env.example` sur le PC, dans le même dossier.
2. Renommer `.env.example` en `.env` et renseigner le dossier de chaque jeu présent :

   | Clé | Jeu | Le dossier doit contenir |
   |---|---|---|
   | `PINBALLFX_DIR` | Pinball FX | `PinballFX.exe` |
   | `PINBALLFX_MIDNIGHT_DIR` | Pinball FX Midnight | `PinballM.exe` et `PinballM\Binaries\Win64\PinballM-Win64-Shipping.exe` |
   | `PINBALLFX3_DIR` | Pinball FX3 | `Pinball FX Classic.exe` (ou `Pinball FX3.exe`) et `data\steam` |

   Chaque clé est optionnelle. `FAKE_STEAM_DIR` change le dossier du faux Steam, `C:\FakeSteam` par
   défaut.
3. Lancer `install.ps1` (clic droit > « Exécuter avec PowerShell »). Il ne demande pas les droits
   administrateur.
4. Faire les tests manuels qu'il affiche, puis lancer les tables depuis Cyber Pinball.

Relancer le script après toute modification de `.env`. Un jeu dont la clé est vidée, ou dont le
dossier n'est pas valide (faute de frappe, fichier attendu absent), est retiré du faux Steam : seuls
sa jonction et son manifest sont supprimés, jamais le contenu du jeu. Corriger `.env` et relancer
le réinstalle. Si aucune clé n'est remplie, le script s'arrête sans rien modifier.

**Retrait complet** : `.\install.ps1 -Uninstall`. Il supprime les jonctions, sans jamais toucher au
contenu des jeux, puis les fichiers du faux Steam et les clés de registre.

## Ce que fait le script

Dans `C:\FakeSteam` :

- **Pour chaque jeu** :
  - une jonction `steamapps\common\<nom>` vers le dossier du jeu. C'est un lien : le jeu n'est ni
    copié ni modifié ;
  - un manifest `steamapps\appmanifest_<appid>.acf` avec `StateFlags = 4`, qui veut dire
    « installé » ;
  - un fichier `fake-steam-<appid>.txt` qui indique l'exe à lancer.
- **Une seule fois** :
  - `steamapps\libraryfolders.vdf`, qui déclare les jeux installés ;
  - un faux `steam.exe`, compilé sur place. Il reçoit `-applaunch <appid> <args>`, lance l'exe du
    jeu avec ces arguments, et note chaque appel dans `fake-steam.log`.

Dans le registre, `HKCU\Software\Valve\Steam\SteamPath` et `SteamExe`.

**Garde-fous** : le script s'arrête si le dossier contient un vrai `steam.exe`, ou si `SteamPath`
pointe déjà ailleurs.

| Jeu | appid | Commande lancée par Cyber Pinball | Fenêtre attendue |
|---|---|---|---|
| Pinball FX | 2328760 | `-applaunch 2328760 -Table <n> -GameMode <mode>` | `PinballFX` |
| Pinball FX Midnight | 2337640 | `-applaunch 2337640 -Table <n> -GameMode <mode>` | `Pinball FX Midnight` / `Pinball M` |
| Pinball FX3 | 442120 | `-applaunch 442120 [-class] -table_<fichier>` | `Pinball FX Classic` / `Pinball FX3` |

Modes (`<mode>`), choisis dans Cyber Pinball après « Jouer » :

- **Pinball FX** :
  - `Classic` (par défaut) ;
  - `Pro`, sur les tables Williams seulement ;
  - `Practice` ;
  - `Hotseat_2` à `Hotseat_4`, pour 2 à 4 joueurs ;
  - `Challenge_BallLimited`, `Challenge_TimeLimited`, `Challenge_DistanceLimited`, `Challenge_FlipLimited`.
- **Pinball FX Midnight** : `Classic` et `Hotseat_2` à `Hotseat_4`.
- **Pinball FX3** : pas de mode. `-class` joue les tables Williams et Bally dans leur mode classique.

Le faux `steam.exe` transmet les arguments tels quels : tous les modes passent.

Source : `packages/core/src/steam.ts`, `pinballfx.ts`, `pinballfx-midnight.ts` et `pinballfx3.ts`
de Cyber Pinball, au commit `c604266`.

## Dépannage

- **Rien ne se lance** : lire `C:\FakeSteam\fake-steam.log`.
  - Pas de ligne `appel` : Cyber Pinball n'a pas trouvé le jeu. Relire la vérification affichée
    par le script.
  - Une ligne `lance` présente mais pas de fenêtre : c'est le jeu lui-même qui refuse de démarrer
    sans le vrai client Steam.
- **Pinball FX3** :
  - le lancement direct d'une table demande que le mode borne ait été activé une fois dans le jeu ;
  - si un dossier FX3 a été choisi à la main dans Cyber Pinball, il passe avant Steam. Faire
    « Oublier ce dossier » pour utiliser le faux Steam.

## Licence

[Apache 2.0](LICENSE).
