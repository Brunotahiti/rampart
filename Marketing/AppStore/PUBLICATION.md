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

Une adresse de politique de confidentialité reste obligatoire : une page qui reprend les
trois lignes ci-dessus suffit.

## 3. Game Center

Créer deux classements « Classic », score entier, ordre décroissant :

| Identifiant | Nom |
| --- | --- |
| `bastions.survie` | Survie / Survival |
| `bastions.defi` | Défi du jour / Daily Challenge |

Les identifiants doivent être strictement identiques à ceux de `GameCenter.swift`.
Sans ces classements, l'option reste sans effet mais ne provoque aucune erreur.

## 4. Visuels fournis

| Élément | Emplacement | Format |
| --- | --- | --- |
| Captures iPhone 6,9" | `iPhone-6.9-pouces/` | 2868×1320, sans transparence |
| Captures iPad 13" | `iPad-13-pouces/` | 2752×2064, sans transparence |
| Aperçu vidéo iPhone | `apercu-video/apercu-iphone-6.9.mp4` | 1920×886, 30 i/s, 27 s |

L'aperçu vidéo est une vraie séquence de jeu, pilotée par le mode démo. Sa piste audio est
silencieuse : le simulateur n'enregistre pas le son. Les captures sont en français ; il n'y
a pas encore de jeu de captures anglais.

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
• Campagne de 12 niveaux
• Mode survie et défi du jour
• Six améliorations permanentes
• Entièrement hors connexion, sans compte, sans publicité ni achat intégré

**Description (EN)**
In an archipelago of floating citadels, protect the crystal that keeps your fortress alive.
Lay your ramparts piece by piece, close the walls, then drive back catapults, ballistas,
rams and airships with cannon fire — and mind the wind. Between waves, repair your walls
and pick an upgrade.
• 12-level campaign
• Survival mode and daily challenge
• Six permanent upgrades
• Fully offline, no account, no ads, no in-app purchases

**Mots-clés (FR)** : stratégie,forteresse,rempart,siège,canon,défense,puzzle,château,tour
**Keywords (EN)** : strategy,fortress,rampart,siege,cannon,defense,puzzle,castle,tower

**Catégorie** : Jeux → Stratégie. **Classification d'âge** : violence fantastique légère.
