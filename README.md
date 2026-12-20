# NotflixApple (iOS, iPadOS & tvOS)

Application SwiftUI native inspirée de Notflix, compatible avec vos manifestes **AIOStreams / Stremio** (`manifest.json`), sans dépendance externe.

## Fonctionnalités
- **Multi-profils AIOStreams** (ajout/sélection de liens `manifest.json` dans *Paramètres*)
- **Accueil** style Notflix avec lignes horizontales par catalogue
- **Recherche unifiée** + recherche directe par identifiant IMDb (`tt...`)
- **Séries & Films** : sélection des saisons/épisodes et liste des flux débridés (`[AD⚡]`)
- **Lecteur natif `AVPlayer`** compatible iPhone, iPad et Apple TV (Siri Remote)

## Compiler les `.ipa` gratuitement (sans Mac)
1. Créez un dépôt GitHub (privé ou public) et poussez ce dossier (`git push`).
2. Dans l'onglet **Actions** de GitHub, le workflow **Build iOS, iPadOS & tvOS IPA** (`macos-latest`) compile automatiquement :
   - `NotflixApple-iOS-iPadOS.ipa` (pour iPhone / iPad)
   - `NotflixApple-tvOS.ipa` (pour Apple TV, à installer via **ATV Loadly**)
3. Téléchargez l'archive **NotflixApple-IPAs** dans les *Artifacts* du run.
