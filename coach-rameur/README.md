# Coach rameur

Application iPhone native qui observe ta posture au rameur avec la caméra, note chaque coup sur 100 et te dit à la voix quoi corriger. Swift, SwiftUI et le framework Vision d'Apple, sans dépendance. Les images sont analysées sur l'iPhone et n'en sortent pas.

## Installer sur ton iPhone

Il faut un Mac avec Xcode 16 ou plus récent, un iPhone sous iOS 17 ou plus récent et un compte Apple (gratuit).

1. Ouvre `CoachRameur.xcodeproj` (pas le dossier).
2. Dans **Signing & Capabilities**, choisis ton compte dans **Team**. Si l'identifiant est déjà pris, change `fr.neoloop.coachrameur`.
3. Branche l'iPhone, sélectionne-le en haut de la fenêtre, puis appuie sur ▶.
4. Au premier lancement, active le **mode développeur** (Réglages › Confidentialité et sécurité), puis fais confiance à ton compte (Réglages › Général › VPN et gestion de l'appareil).

Avec un compte gratuit, l'app est à réinstaller tous les 7 jours. Le programme développeur payant lève cette limite et permet TestFlight et l'App Store.

## Utiliser

Pose l'iPhone couché, de profil, à 2,5 ou 3 m et à la hauteur du siège. On doit te voir en entier, bras et jambes tendus. Si tu manques de recul, change d'objectif pour l'ultra grand-angle.

- **Démarrer** : analyse en direct, avec conseils parlés.
- **Vidéo** : analyse d'une vidéo de Photos, filmée de profil.
- **Démo** : un rameur simulé montre le fonctionnement.

## Ce qui est noté

| Point | Repère |
|---|---|
| Jambes avant le dos | le buste reste penché pendant la première moitié de la poussée |
| Siège et poignée ensemble | la poignée recule dès que le siège recule |
| Bras tendus à la poussée | les coudes ne plient pas avant la mi-poussée |
| Bras avant les genoux au retour | bras retendus avant que les genoux remontent |
| Buste à l'avant | penché de 12 à 38° |
| Tibias à l'avant | presque verticaux, genoux pas au-delà des chevilles |
| Buste à l'arrière | incliné de 8 à 30° |
| Jambes tendues à la fin | genou à 152° ou plus |
| Retour plus lent que la poussée | 1,5 fois plus long jusqu'à 20 coups/min, autant à partir de 32 |

Un conseil n'est donné que si le défaut apparaît sur 2 des 3 derniers coups. Les seuils sont des repères de départ, à ajuster dans `CoachRameur/Moteur/Notation.swift`.

L'app ne voit pas la courbure du dos (Vision ne donne que les épaules et les hanches) et ne remplace pas un entraîneur.

## Développer

Le moteur (`CoachRameur/Moteur`) ne dépend pas d'iOS : `swift test` le vérifie, y compris sous Linux. GitHub Actions compile l'app et lance la démo dans le simulateur.
