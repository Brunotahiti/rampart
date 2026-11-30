# Bastions : L'Ère des sièges — fiche de publication

Ce qu'il reste à faire à la main dans App Store Connect, et les réponses à y saisir.

## 1. Compte et signature (à faire par toi)

1. Compte Apple Developer actif.
2. Dans Xcode : cible Bastions → Signing & Capabilities → choisir l'équipe. La capacité
   Game Center est déjà déclarée dans `Bastions/Bastions.entitlements`.
3. Remplacer l'identifiant `com.bastions2026.app` par le tien dans `project.yml`, puis
   `xcodegen generate`.

## 2. Confidentialité (« App Privacy »)

Le jeu ne collecte rien. Réponses à saisir :

| Question | Réponse |
| --- | --- |
| L'app collecte-t-elle des données ? | Non |
| Suivi publicitaire (tracking) | Non |
| Publicités, achats intégrés, compte obligatoire | Aucun |

Justification : la progression et les réglages sont enregistrés uniquement sur l'appareil
(UserDefaults). Le fichier `Bastions/PrivacyInfo.xcprivacy` le déclare (motif CA92.1).
Game Center est facultatif, désactivé par défaut, et géré par Apple.


Adresses à saisir dans App Store Connect :

| Champ | Adresse |
| --- | --- |
| URL de politique de confidentialité | https://manaprocess.com/bastions/confidentialite.html |
| URL d'assistance | https://manaprocess.com/bastions/ |
| URL marketing (facultatif) | https://manaprocess.com/bastions/ |

Le site est le dossier `docs/`. Il est servi par le conteneur `bastions-site` du VPS
(`/opt/bastions-site/`, compose versionné dans `deploy/compose.bastions-site.yml`). Pour le
mettre à jour : `rsync -a --delete --exclude .nojekyll docs/ manaprocess.cloud:/opt/bastions-site/site/`.
Une copie est aussi publiée par GitHub Pages sur https://brunotahiti.github.io/rampart/.

## 3. Game Center

Créer deux classements « Classic », score entier, ordre décroissant :

| Identifiant | Nom |
| --- | --- |
| `bastions.survie` | Survie / Survival |
| `bastions.defi` | Défi du jour / Daily Challenge |

Les identifiants doivent être strictement identiques à ceux de `GameCenter.swift`.
Sans ces classements, l'option reste sans effet mais ne provoque aucune erreur.

Succès : créer un succès par identifiant `bastions.<nom>`, avec les noms suivants :
`first_win`, `three_stars`, `flawless`, `half`, `all`, `stars30`, `d100`, `d500`, `boss`,
`surv5`, `surv10`, `daily3`, `daily7`, `upg6`, `maxed`, `duo`. Les succès fonctionnent déjà
dans le jeu sans Game Center ; ces identifiants ne servent qu'à les y faire remonter.

Le jeu en ligne à distance (bouton « En ligne » de l'écran Deux joueurs) passe par la mise
en relation de Game Center : il n'apparaît que si l'option Game Center est activée.

## 3 bis. Capacités à activer sur l'identifiant d'app

| Capacité | Sert à | Déclarée dans |
| --- | --- | --- |
| Game Center | classements, succès, jeu en ligne | `Bastions.entitlements` |
| iCloud, stockage clé-valeur | retrouver sa progression sur un autre appareil | `Bastions.entitlements` |

Le mode deux joueurs de proximité demande l'accès au réseau local au premier lancement ;
les textes d'autorisation sont dans `project.yml`.

## 4. Visuels fournis

| Élément | Emplacement | Format |
| --- | --- | --- |
| Captures iPhone 6,9" (FR) | `iPhone-6.9-pouces/` | 2868×1320, sans transparence |
| Captures iPhone 6,3" (FR et EN) | `iPhone-6.3-pouces/`, `en/iPhone-6.3-pouces/` | 2622×1206, redimensionnées depuis les 6,9" |
| Captures iPad 13" (FR) | `iPad-13-pouces/` | 2752×2064, sans transparence |
| Captures iPhone 6,9" (EN) | `en/iPhone-6.9-pouces/` | 2868×1320, sans transparence |
| Captures iPad 13" (EN) | `en/iPad-13-pouces/` | 2064×2752 (portrait), sans transparence |
| Pages personnalisées (EN) | `en/pages-personnalisees/` | mêmes formats que les françaises |
| Aperçu vidéo iPhone | `apercu-video/apercu-iphone-6.9.mp4` | 1920×886, 30 i/s, 27 s |
| En-tête de la page produit | `en-tete-et-recherche/en-tete-3840x1646.png` | 3840×1646 (21:9), PNG sans transparence |
| Image des résultats de recherche | `en-tete-et-recherche/resultats-recherche-3504x2336.png` | 3504×2336 (3:2), PNG sans transparence |

L'aperçu vidéo est une vraie séquence de jeu, pilotée par le mode démo. Sa piste audio est
silencieuse : le simulateur n'enregistre pas le son. Les captures existent en français et en anglais :
dans App Store Connect, ajoute la langue « Anglais » à la fiche et glisse-y le dossier `en/`.
L'aperçu vidéo, lui, montre l'interface en français.

L'en-tête et l'image des résultats de recherche sont des illustrations générées avec
Higgsfield à partir de `higgsfield/keyart.png`. Elles portent le titre du jeu : « L'Ère des sièges »
dans `en-tete-et-recherche/`, « The Age of Sieges » dans `en/en-tete-et-recherche/`.
La citadelle et le titre sont placés au centre, dans la zone sûre indiquée par Apple ; vérifie
le cadrage avec le bouton « Aperçu » d'App Store Connect.

La vidéo `higgsfield/intro.mp4` est une cinématique générée : elle sert d'intro dans le jeu
et de matériel promotionnel, pas d'aperçu App Store.

## 5. Textes de la fiche

**Nom** : Bastions : L'Ère des sièges
**Sous-titre (FR)** : Bâtis, défends, répare
**Sous-titre (EN)** : Build, defend, repair

**Description (FR)**
Dans un archipel de citadelles flottantes, protège le cristal qui fait vivre ta forteresse.
Pose tes remparts pièce par pièce, ferme l'enceinte, puis repousse catapultes, balistes,
béliers et dirigeables à coups de canon — en tenant compte du vent. Entre deux vagues,
répare tes murs et choisis une amélioration.
• Campagne de 18 niveaux, dont deux combats contre le Colosse
• Mode survie et défi du jour
• Deux joueurs à proximité : duel, alliance ou citadelle commune
• Six améliorations permanentes
• Entièrement hors connexion, sans compte, sans publicité ni achat intégré

**Description (EN)**
In an archipelago of floating citadels, protect the crystal that keeps your fortress alive.
Lay your ramparts piece by piece, close the walls, then drive back catapults, ballistas,
rams and airships with cannon fire — and mind the wind. Between waves, repair your walls
and pick an upgrade.
• 18-level campaign, with two Colossus boss fights
• Survival mode and daily challenge
• Two players nearby: duel, alliance or shared citadel
• Six permanent upgrades
• Fully offline, no account, no ads, no in-app purchases

**Mots-clés (FR)** : stratégie,forteresse,rempart,siège,canon,défense,puzzle,château,tour
**Keywords (EN)** : strategy,fortress,rampart,siege,cannon,defense,puzzle,castle,tower

**Prix** : 2,99 € en achat unique (palier à choisir dans App Store Connect, rubrique
« Tarifs et disponibilité »). Lancement possible à 1,99 € la première semaine.

**Catégorie** : Jeux → Stratégie. **Classification d'âge** : violence fantastique légère.
