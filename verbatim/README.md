# Verbatim

Enregistreur de réunions pour iPhone et Mac : transcription sur l'appareil, compte rendu, tâches et carte mentale. Sans abonnement ni serveur.

## Ce que fait l'app

- **Enregistrer** : iPhone (écran verrouillé compris) ; sur Mac, micro seul, ou micro et son des autres participants d'un appel.
- **Détecter les appels sur Mac** : Zoom, Teams, Webex, Slack, WhatsApp, FaceTime, navigateur. L'app propose d'enregistrer ou démarre seule.
- **Importer** des fichiers audio, dont ceux exportés de Plaud.
- **Coller un texte** (résumé, notes, transcription) pour en tirer le même compte rendu, les tâches et la carte mentale.
- **Transcrire** avec le modèle d'Apple, sur l'appareil.
- **Résumer** avec Apple Intelligence (sur l'appareil) ou Claude (votre clé API).
- **Carte mentale** tirée du compte rendu, exportable en image.
- **Envoyer** vers Obsidian ou OneNote ; partager en Markdown ou en sous-titres SRT.
- **Synchroniser** iPhone et Mac par un dossier iCloud Drive.

## Ce qu'elle ne fait pas

- **Reconnaître les voix.** Pour un appel sur Mac, elle distingue « Moi » et « Interlocuteurs ». Pour une réunion autour d'une table, vous attribuez les passages à la main.
- **Enregistrer un appel téléphonique ou Teams sur l'iPhone** : iOS l'interdit aux apps. Pendant un appel téléphonique, l'enregistrement est suspendu.
- **Tout ce que fait MacParsley** : pas d'infographie, de reconnaissance automatique des voix, de connexion directe à Plaud ni de serveur MCP.
- **Se connecter au boîtier Plaud** : seuls les fichiers audio exportés sont repris.

## Installer

Il faut un Mac sous macOS 26, Xcode 26 et un iPhone sous iOS 26. Apple Intelligence demande un iPhone 15 Pro ou plus récent, ou un Mac Apple Silicon.

1. Ouvrez `Verbatim.xcodeproj` dans Xcode.
2. Cible **Verbatim** › **Signing & Capabilities** : choisissez votre équipe (votre identifiant Apple suffit). Si l'identifiant `org.neoloop.verbatim` est refusé, changez-le.
3. Choisissez **My Mac**, puis ⌘R. Faites de même avec votre iPhone branché. Sur l'iPhone, activez le mode développeur si iOS le demande.
4. Sur Mac, au premier appel enregistré, autorisez l'enregistrement de l'écran et de l'audio système, puis relancez l'app. L'image n'est jamais enregistrée.

Avec un compte Apple gratuit, l'app iPhone expire au bout de 7 jours : il faut la réinstaller depuis Xcode. Le programme développeur payant porte ce délai à un an.

## Régler

**iPhone et Mac.** Créez un dossier dans iCloud Drive et choisissez-le dans les réglages des deux appareils. Faites-le avant d'enregistrer : les réunions déjà présentes ne sont pas déplacées.

**Obsidian.** Choisissez le dossier de votre coffre. Chaque réunion devient une note dans `Réunions`, avec sa carte mentale. Les tâches s'ajoutent à `Tâches de réunion.md`. Un nouvel envoi remplace la note de réunion, mais n'ajoute que les tâches manquantes à la liste et ne touche pas à celles que vous avez cochées.

**OneNote.** Microsoft demande de déclarer l'app une fois :

1. Sur [entra.microsoft.com](https://entra.microsoft.com), **Inscriptions d'applications** › **Nouvelle inscription**. Comptes pris en charge : organisation et comptes Microsoft personnels.
2. **Authentification** : autorisez les flux de clients publics.
3. **API autorisées** › Microsoft Graph › autorisations déléguées : ajoutez `Notes.Create`.
4. Copiez l'**ID d'application (client)** dans les réglages de Verbatim, puis **Se connecter**.

Chaque envoi crée une nouvelle page dans la section « Verbatim » du bloc-notes par défaut. Un compte professionnel peut exiger l'accord de votre administrateur.

**Claude.** Créez une clé sur [platform.claude.com](https://platform.claude.com). Elle est gardée dans le trousseau. Seul le texte est envoyé, jamais l'audio. L'app utilise Claude Opus 5.6, qui demande une conservation des données de 30 jours.

## Vie privée et droit

Prévenez les participants et obtenez leur accord avant d'enregistrer.

## Développer

`VerbatimKit/Sources/VerbatimCore` contient la logique sans framework Apple. `swift test --filter VerbatimCoreTests` fonctionne aussi sous Linux. Lancez l'app avec `-demo` pour l'ouvrir avec une réunion fictive.

Un enregistrement est écrit en continu dans un fichier local. Après un plantage, il est récupéré au lancement suivant.
