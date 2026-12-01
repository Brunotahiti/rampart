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
| Captures iPad 13" (FR) | `iPad-13-pouces/` | 2064×2752 (portrait), sans transparence |
| Captures iPhone 6,9" (EN) | `en/iPhone-6.9-pouces/` | 2868×1320, sans transparence |
| Captures iPad 13" (EN) | `en/iPad-13-pouces/` | 2064×2752 (portrait), sans transparence |
| Pages personnalisées (EN) | `en/pages-personnalisees/` | mêmes formats que les françaises |
| En-tête de la fiche | `en-tete/en-tete-3840x1646-fr.png` / `-en.png` | 3840×1646, avec le titre |
| Résultats de recherche | `en-tete/recherche-1920x1280-fr.png` / `-en.png` (ou 3840×2560, plus flou) | 1920×1280, avec le titre |
| Aperçu vidéo iPhone | `apercu-video/apercu-iphone-6.9.mp4` | 1920×886, 30 i/s, 29 s |
| Aperçu vidéo iPhone (EN) | `apercu-video/apercu-iphone-6.9-en.mp4` | 1920×886, 30 i/s, 29 s |

L'aperçu vidéo est une vraie séquence de jeu, pilotée par le mode démo. Sa piste audio est
silencieuse : le simulateur n'enregistre pas le son. Les captures existent en français et en anglais :
dans App Store Connect, ajoute la langue « Anglais » à la fiche et glisse-y le dossier `en/`.
L'aperçu vidéo existe lui aussi dans les deux langues.

Langue du jeu : l'anglais est la langue par défaut (tout appareil qui n'est pas en français
l'affiche en anglais). Les réglages du jeu permettent de forcer l'anglais ou le français ;
le changement s'applique au lancement suivant.

La vidéo `higgsfield/intro.mp4` est une cinématique générée : elle sert d'intro dans le jeu
et de matériel promotionnel, pas d'aperçu App Store.

La vidéo `higgsfield/fin.mp4` (8 s, générée elle aussi) est jouée quand le dernier niveau de
la campagne est gagné, avant l'écran de résultat ; elle peut être passée.

Les captures, les pages personnalisées, l'aperçu vidéo et les images du site ont été refaits
le 1er décembre 2026, après le passage au « château contre château ».

Les 20 visuels de la page principale (iPhone et iPad, français et anglais) associent une
capture réelle du jeu à une illustration générée avec Higgsfield (modèle GPT Image 2.6) ; les
illustrations sont dans `Marketing/higgsfield/visuels/`. Les pages personnalisées gardent
l'illustration d'origine en fond.

Les décors peints du jeu (`Bastions/Resources/decor-*.jpg`) ont été générés avec Higgsfield ;
les originaux sont dans `Marketing/higgsfield/decors/`.

## 5. Textes de la fiche

**Nom** : Bastions : L'Ère des sièges
**Sous-titre (FR)** : Bâtis, défends, répare
**Sous-titre (EN)** : Build, defend, repair

**Description (FR)**
Château contre château, dans un archipel de citadelles flottantes. Pose tes remparts pièce
par pièce, ferme l'enceinte autour de ton cristal, puis bombarde le château d'en face :
perce son rempart, frappe son donjon et rase-le avant que ses catapultes, balistes, béliers
et dirigeables n'aient raison du tien — en tenant compte du vent. Entre deux vagues,
répare tes murs et choisis une amélioration.
• Campagne de 30 niveaux en trois actes : chacun a son décor et son château ennemi
• Cinq combats contre les Colosses, gardiens des donjons
• Mode survie et défi du jour
• Deux joueurs à proximité : duel, alliance ou citadelle commune
• Six améliorations permanentes
• Entièrement hors connexion, sans compte, sans publicité ni achat intégré

**Description (EN)**
Castle against castle, in an archipelago of floating citadels. Lay your ramparts piece by
piece, close the walls around your crystal, then shell the castle across the way: breach
its walls, hit its keep and raze it before its catapults, ballistas, rams and airships
bring yours down — and mind the wind. Between waves, repair your walls and pick an upgrade.
• 30-level campaign in three acts: each has its own scenery and enemy castle
• Five fights against the Colossi, guardians of the keeps
• Survival mode and daily challenge
• Two players nearby: duel, alliance or shared citadel
• Six permanent upgrades
• Fully offline, no account, no ads, no in-app purchases

**Mots-clés (FR)** : stratégie,forteresse,rempart,siège,canon,défense,puzzle,château,tour
**Keywords (EN)** : strategy,fortress,rampart,siege,cannon,defense,puzzle,castle,tower

**Prix** : 2,99 € en achat unique (palier à choisir dans App Store Connect, rubrique
« Tarifs et disponibilité »). Lancement possible à 1,99 € la première semaine.

**Catégorie** : Jeux → Stratégie. **Classification d'âge** : violence fantastique légère.
