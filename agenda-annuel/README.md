# Agenda annuel

Toute l'année sur un écran d'iPhone, à partir des agendas déjà configurés dans iOS
(Google, Microsoft 365, iCloud…). Le script n'envoie aucune donnée ; les modifications passent par la fiche d'évènement d'iOS.

## Installation

1. Vérifier que les agendas apparaissent dans l'app **Calendrier d'Apple**. Sinon, ajouter
   les comptes dans *Réglages > Apps > Calendrier > Comptes* (avoir l'app Outlook ou
   Google Agenda ne suffit pas).
2. Installer [Scriptable](https://apps.apple.com/app/scriptable/id1405459188) (gratuit).
3. Dans Scriptable, appuyer sur **+**, coller le contenu de `Agenda annuel.js`, puis ▶︎.
4. Autoriser l'**accès complet** aux calendriers.
5. Facultatif : dans les réglages du script, *Add to Home Screen* pour avoir une icône.

## Utilisation

- **Année | 3 mois | Mois** : changer de vue. Toucher le nom d'un mois ouvre ce mois.
- **‹ ›** : reculer ou avancer d'un an, d'un trimestre ou d'un mois selon la vue
  (de l'an dernier à dans deux ans). Glisser le doigt fait de même en vue 3 mois et Mois.
- **Agendas** : choisir les agendas affichés.
- **Toucher un jour** : voir tous ses évènements, y compris les rendez-vous à heure fixe.
  Toucher ensuite un évènement ouvre la fiche d'iOS pour le modifier ou le supprimer
  (sauf agendas en lecture seule). La modification est réelle et synchronisée avec le compte.
- **+** : créer un évènement.

Les barres montrent les évènements sur toute la journée ou d'au moins 24 h.
Trois barres au plus s'affichent côte à côte, les plus longues d'abord ; un trait rouge
signale les jours où il y en a d'autres : toucher le jour pour les voir.
Un même évènement présent dans deux agendas n'est affiché qu'une fois.

## Widget « prochains évènements »

1. Appui long sur l'écran d'accueil, *Modifier* > *Ajouter un widget* > **Scriptable**,
   format moyen ou grand conseillé.
2. Appui long sur le widget, *Modifier le widget* > *Script* : **Agenda annuel**.

Il liste les évènements des 30 prochains jours, réunions comprises, pour les agendas cochés
dans **Agendas**. Le toucher ouvre le calendrier annuel. iOS décide de la fréquence de mise à jour.
