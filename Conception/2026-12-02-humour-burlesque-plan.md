# Bastions comique — plan de réalisation

> **Pour les agents :** exécuter tâche par tâche (superpowers:executing-plans). Cases `- [ ]` à cocher.

**But :** ajouter au jeu deux peuples de petites créatures burlesques (Bricolos côté joueur,
Ronchons côté ennemi), leurs voix en charabia et des variantes de textes drôles, sans changer
les règles.

**Architecture :** créatures dessinées en Core Graphics (comme `Art.swift`) et animées en
`SKAction`. Un « metteur en scène » (`Gags`) écoute les `GameEvent` déjà rendus par
`GameScene.play(_:)` et l'état de la scène. Les voix sont synthétisées dans `AudioManager`
sur des lecteurs dédiés. Seules retouches de la logique : son de fin et variantes de texte.

**Outils :** Swift 5, SpriteKit, SwiftUI, AVFoundation. iOS 17.

**Conception :** `Conception/2026-12-02-humour-burlesque.md` (à lire en entier avant de commencer).

## Contraintes globales

- Aucun changement de règle, durée, dégât, score, ni d'appel au générateur à graine : le hasard des gags = `Int.random` / `Double.random` / `Bool.random`.
- Aucun nouveau cas dans `GameEvent`, `NetMessage` ni dans les structures `Codable` sauvegardées.
- Plafond de créatures animées simultanées : **40**, **20** avec `reduceEffects`. Les équipages comptent dans le plafond ; un gag d'ambiance au-delà est sauté.
- « Rare » = probabilité **1/8**. Avec `reduceEffects`, les gags rares sont désactivés et `shake` n'est pas appelé par les gags.
- Voix : au plus **2 simultanées par camp** ; au-delà, la voix est sautée. Volume = réglage « Effets sonores ».
- Bricolos : corps `0x2ED3C6`, casque `0xFF9A3C` ; Ronchons : corps `0x7A4E9A`, ventre `0xC9A8E0`, casserole `0x9AA3B5`. Taille ≈ **14 × 16 pt**.
- Interdits : jaune + gélule, lunettes d'aviateur, salopette, mots « banana / bello / poulet tikka » ou autre charabia connu.
- Tout texte affiché passe par `L(...)` avec sa ligne dans `Resources/fr.lproj/Localizable.strings` **et** `Resources/en.lproj/Localizable.strings` (clé = texte français).
- Les créatures restent sous `fxLayer` en z et n'ont jamais d'interaction tactile (`isUserInteractionEnabled = false`).

## Points de vigilance (non couverts par une vérification automatique)

1. **Partie qui se termine pendant un gag** : la scène est détruite ; aucune action ne doit retenir `GameScene` (utiliser `[weak self]` dans les `SKAction.run`).
2. **Reprise d'une partie sauvegardée** en plein siège : les équipages doivent apparaître sur les engins restaurés (ils naissent avec `EnemyNode`, donc OK si on ne les crée pas sur un événement).
3. **Survie longue (vague 15+)** : beaucoup d'ennemis → le plafond de 40 doit tenir ; vérifier à l'œil qu'il n'y a pas de ralentissement.
4. **Invité de la citadelle commune** : il ne reçoit que des événements ; aucun gag ne doit dépendre de `GameSession` côté hôte (ex. `territory` est répliqué : OK).
5. **Écran portrait étroit / iPhone Duo** : la danse de fin ne doit pas pousser les boutons hors de l'écran (`AdaptiveStack`, `isNarrow`).

## Vérification possible sans Mac

Il n'y a ni cible de tests ni Xcode ici. Chaque tâche est vérifiée par :
- `swiftc -parse` sur les fichiers modifiés (syntaxe seulement, via le compilateur Linux dans le dossier de travail) ;
- relecture contre les signatures de ce plan.
La compilation, les tests visuels et `BalanceBot` (`-debugBalance 6`, résultats identiques avant/après) sont faits sur le Mac (tâche 9).

---

### Tâche 1 : planche des créatures (validation de Bruno)

**Fichiers :** Créer `Conception/planche-creatures.html` (SVG en ligne) et sa capture `Conception/planche-creatures.png`.

- [ ] Dessiner en SVG, à l'échelle ×6, un Bricolo et un Ronchon, chacun en 3 poses : debout, bras en l'air, panique. Mêmes couleurs que les contraintes globales, formes simples (ellipses, arcs, traits de 1,5 pt à l'échelle 1) : ce sont les formes qu'on recopiera en Core Graphics.
- [ ] Ajouter une ligne « à l'échelle du jeu » (×1, à côté d'un mur et d'une catapulte grossièrement esquissés) pour juger la lisibilité.
- [ ] Capture PNG (Playwright, deviceScaleFactor 2), envoyer à Bruno, **attendre sa validation** avant la tâche 2.
- [ ] Commit.

### Tâche 2 : textures et nœud de créature

**Fichiers :** Créer `Bastions/Scene/Creatures.swift`.

**Interfaces produites :**
```swift
enum Faction { case bricolo, ronchon }
enum CreaturePose: CaseIterable { case stand, cheer, panic, dizzy, sooty, cry, sleep, parachute, flag }
extension Art {
    static func creature(_ faction: Faction, _ pose: CreaturePose) -> SKTexture   // mis en cache via Art.texture(key:...)
    static func creatureImage(_ faction: Faction, _ pose: CreaturePose) -> UIImage // pour SwiftUI
}
final class CreatureNode: SKNode {
    let faction: Faction
    init(_ faction: Faction, pose: CreaturePose = .stand)
    func setPose(_ pose: CreaturePose)
    func idle()                                   // balancement léger en boucle (clé "idle")
    func hop(height: CGFloat = 8, then: CreaturePose? = nil)
    func runAway(to point: CGPoint, duration: Double = 1.2) // court, se retourne, s'efface et se retire
    func eject(to point: CGPoint, height: CGFloat, spin: Bool, completion: @escaping () -> Void)
}
enum CreatureCensus {                           // plafond global
    static private(set) var alive: Int
    static func canSpawn(reduceEffects: Bool) -> Bool   // alive < 40 (20)
}
```
`CreatureNode` incrémente `CreatureCensus.alive` à l'init et le décrémente dans `removeFromParent()` (surcharge). `cry` porte deux jets de larmes ; `sooty` = corps noirci + mèches en pétard ; `flag` = caleçon blanc sur un bâton ; `parachute` = caleçon à pois au-dessus.

- [ ] Recopier les formes validées en tâche 1 dans `Art.creature`, une texture 28 × 32 px (2×) par couple faction/pose.
- [ ] Écrire `CreatureNode` et `CreatureCensus`.
- [ ] `swiftc -parse Bastions/Scene/Creatures.swift` → aucune erreur.
- [ ] Commit.

### Tâche 3 : voix en charabia

**Fichiers :** Créer `Bastions/Services/Voice.swift` ; Modifier `Bastions/Services/AudioManager.swift` (synthèse des voix au `start()`, lecteurs dédiés).

**Interfaces produites :**
```swift
enum VoiceLine: CaseIterable {
    case bricoloScream, bricoloLaugh, bricoloOuch, bricoloTadaa, bricoloNope, bricoloSob,
         bricoloPhew, bricoloSnore, bricoloSong,
         ronchonScream, ronchonLaugh, ronchonOuch, ronchonWhee, ronchonGrumble
    var faction: Faction { get }
}
extension AudioManager { func play(_ line: VoiceLine) } // variante tirée au hasard parmi 3
enum Voice { static func play(_ line: VoiceLine) }      // = AudioManager.shared.play(line) ; point d'entrée unique (option B plus tard)
```
- Synthèse : suite de syllabes ; chaque syllabe = fondamentale (Bricolos **450–700 Hz**, Ronchons **250–400 Hz**) + vibrato ~6 Hz ±3 %, harmoniques 1 à 5 pondérées par voyelle (« i » : forte h3–h4 ; « o/ou » : h1–h2 ; « a » : h2–h3), enveloppe d'attaque 10 ms et chute ~80 ms. Montée de hauteur = joie/question, descente = déception. `bricoloWhee`-type : glissement long. `bricoloSong` ≈ 2,5 s, mélodie de 8 notes sur « la-la-pi-to ». `bricoloSob` ≈ 1,5 s « bou-hou-hou ».
- 3 variantes par ligne : même gabarit, syllabes, durées et hauteurs légèrement tirées (graine fixe par variante pour que ce soit reproductible).
- Lecteurs : 4 `AVAudioPlayerNode` dédiés (2 par camp), branchés sur `sfxMixer` ; une voix ne s'interrompt pas, si les 2 du camp jouent → sautée.

- [ ] Écrire `VoiceLine`, la synthèse dans `Synth`, les lecteurs dédiés.
- [ ] `swiftc -parse` sur les deux fichiers → aucune erreur.
- [ ] Commit.

### Tâche 4 : équipages ennemis et leur sortie de scène

**Fichiers :** Modifier `Bastions/Scene/EntityNodes.swift` (`EnemyNode`), `Bastions/Scene/GameScene.swift` (`syncEnemies`, `play`) ; Créer `Bastions/Scene/Gags.swift`.

**Interfaces :**
- Consomme : `CreatureNode`, `CreatureCensus`, `Voice` (tâches 2–3).
- Produit :
```swift
extension EnemyNode {
    var crew: [CreatureNode] { get }
    func detachCrew(into layer: SKNode) -> [CreatureNode]   // repositionne dans `layer`, garde la place à l'écran
    func crewTaunt()                                       // danse moqueuse + Voice.ronchonLaugh (cooldown 1 s)
    func crewPileUp()                                      // accordéon + étoiles (bélier)
}
final class Gags {
    init(scene: GameScene, layer: SKNode)
    var reduceEffects: Bool
    func orphanCrews(_ crews: [CreatureNode], kind: EnemyKind, at p: CGPoint) // appelé par syncEnemies
    func handle(_ event: GameEvent)                        // appelé au début de GameScene.play(_:)
    func endFrame()                                        // orphelins non réclamés → runAway
    func tick(_ dt: Double, phase: GamePhase)              // sieste, etc.
}
```
Équipage par engin (constructeur `EnemyNode`) : catapulte et baliste 2 Ronchons de part et d'autre ; bélier 3 derrière (suivent `body.zRotation`) ; dirigeable 1 en nacelle sous le ballon (dans `airLayer` comme l'engin) ; sapeur = la texture du sapeur est remplacée par un Ronchon avec mèche ; Colosse 1 chef avec couronne au sommet. Pas d'équipage si `!CreatureCensus.canSpawn`.

Sortie : `syncEnemies`, à la suppression d'un nœud, appelle `gags.orphanCrews(node.detachCrew(into: fxLayer), …)`. `handle(.enemyDestroyed(p, kind))` réclame les orphelins à moins de 1,5 case de `p` et les éjecte avec une variante parmi : chute sur la tête + fuite ; parachute (descente lente) ; chute hors de l'île + « ronchonWhee » + rebond sur nuage. `handle(.enemiesRetreat)` : tous les orphelins prennent la pose `flag`, puis `runAway`. `endFrame()` : les orphelins restants fuient.

- [ ] Ajouter les équipages à `EnemyNode`.
- [ ] Brancher `Gags` dans `GameScene` (propriété `gags`, appels dans `syncEnemies`, `play`, fin d'`update`).
- [ ] Éjection à 3 variantes, retraite au drapeau blanc.
- [ ] `swiftc -parse` → aucune erreur. Commit.

### Tâche 5 : moqueries, passager clandestin, carambolage

**Fichiers :** Modifier `Bastions/Scene/Gags.swift`, `Bastions/Scene/GameScene.swift` (exposer en lecture `enemyNodes`, `point(_:)`).

- `handle(.explosion(p, .playerMiss))` : l'`EnemyNode` le plus proche à moins de **2 cases** de `p` → `crewTaunt()` (cooldown 1 s par engin, ce qui absorbe les fragments).
- `handle(.explosion(p, .dust))` : si un `EnemyNode` de type **catapulte** est à moins de 0,5 case de `p` et tirage rare → un Ronchon de son équipage part sur le boulet : le gag cherche le `ProjectileNode` `.boulder` le plus récent issu de ce point (dans `projectileNodes`), y attache une `CreatureNode` en pose `panic` + `ronchonScream`, et à la disparition du projectile la détache en `hop` puis `runAway`. Jamais pour le Colosse.
- `handle(.wallHit(cell))` : si un bélier est à moins de 1 case de la cellule → `crewPileUp()` + `ronchonOuch`.

- [ ] Implémenter les trois gags.
- [ ] `swiftc -parse` → aucune erreur. Commit.

### Tâche 6 : les Bricolos sur le plateau

**Fichiers :** Modifier `Bastions/Scene/Gags.swift`, `Bastions/Scene/GameScene.swift` (`buildFixtures` : créer gardiens et canonniers via `gags`).

- **Gardiens** : 2 Bricolos de part et d'autre du cristal, en `idle`.
  - `crystalHit` : pose `panic`, course en cercle (rayon 18 pt, 1,2 s), `bricoloScream` ;
  - `shieldHit` : `bricoloPhew` + petit essuyage (hop) ;
  - enceinte fermée : détectée par la transition de `session.territory` de vide à non vide pendant la phase de construction (pas par le texte) → `hop(then: .cheer)` + `bricoloTadaa`.
- **Canonniers** : 1 Bricolo à côté de chaque `CannonNode` (décalé vers le cristal).
  - `cannonFired(id)` : pose `cheer` détournée en « mains sur les oreilles » (pose dédiée `cheer` suffit si lisible, sinon ajouter `earsCovered` à `CreaturePose`) + recul ;
  - `cannonHit(id)` : `sooty`, nuage de toux (`burst` gris), `bricoloOuch` ;
  - canon mort (`!cannon.isAlive`, lu dans `syncCannons`) : pose `dizzy` assise ; revient à `stand` quand le canon revit.
- **Construction** : `wallsPlaced(cells)` → un Bricolo surgit au centre des cases, `cheer`, `bricoloTadaa` (une fois sur deux pour ne pas lasser), s'efface après 0,6 s. `invalid` → un Bricolo qui secoue la tête (rotation ±0,25 rad ×3) + `bricoloNope`, une fois par seconde au plus.
- **Réparation** : `wallRepaired(cell)` → Bricolo au marteau (hop ×2) ; rare : pose `dizzy` + saut sur place + `bricoloOuch`.
- **Sieste** (`tick`) : en phase `.build` ou `.repair`, 8 s sans toucher (GameScene appelle `gags.touched()` dans `handle(_:_:)` et sur action manette) → un gardien en `sleep` + « zzz » flottant (`floatingText`-like) + `bricoloSnore` toutes les 3 s ; réveil au toucher : `hop(then: .panic)` puis `stand`.

- [ ] Implémenter, en ajoutant `func touched()` à `Gags`.
- [ ] `swiftc -parse` → aucune erreur. Commit.

### Tâche 7 : écran de fin

**Fichiers :** Créer `Bastions/UI/CreatureDance.swift` ; Modifier `Bastions/UI/GameOverlays.swift` (`ResultOverlay`), `Bastions/Game/GameSession.swift` (`finish` : remplacer `audio.play(victory ? .victory : .defeat)` par `Voice.play(victory ? .bricoloSong : .bricoloSob)`).

**Interfaces produites :**
```swift
struct CreatureDance: View { let victory: Bool }  // 5 Bricolos (3 en .isNarrow), Image(uiImage: Art.creatureImage(...))
```
Victoire : sauts décalés de 0,12 s, alternance `stand`/`cheer`, en boucle. Défaite : pose `cry`, léger tremblement. Respecte `accessibilityReduceMotion` (poses fixes). Placée sous le score, hauteur fixe 40 pt.

- [ ] Écrire la vue et l'insérer.
- [ ] Remplacer le jingle de fin.
- [ ] `swiftc -parse` → aucune erreur. Commit.

### Tâche 8 : textes drôles

**Fichiers :** Créer `Bastions/Services/Quips.swift` ; Modifier `Bastions/Game/GameSession.swift`, `Bastions/Game/GameSession+Siege.swift`, `Bastions/UI/GameOverlays.swift`, les deux `Localizable.strings`.

**Interface :** `enum Quips { static func pick(_ variants: [String]) -> String }` (`variants.randomElement()!`, tableau jamais vide).

- Textes flottants (variante tirée à l'`events.append`), chaque variante garde le mot-clé :
  - « Brèche ! » + 2 variantes ; « Canon hors service » + 2 ; « Vague repoussée +250 » + 2 (gardent « +250 ») ; « Cristal exposé ! » + 2.
- Sous-titres de `ResultOverlay` : 3 à 5 variantes par cas (victoire campagne, défaite campagne, survie avec `%lld`, duel gagné, citadelle alliée tombée), tirées **une fois** à l'apparition (`@State`). Titres inchangés.
- Toutes les variantes en FR et EN.

- [ ] Écrire `Quips` et les variantes.
- [ ] Ajouter les traductions anglaises.
- [ ] Vérifier : `grep` de chaque nouvelle clé dans les deux `.strings`.
- [ ] `swiftc -parse` → aucune erreur. Commit.

### Tâche 9 : vérification sur Mac (Bruno, ou Claude par Remote Control)

- [ ] `./lancer.sh` : compilation sans erreur ni avertissement nouveau.
- [ ] Lancer avec `-debugBalance 6` sur `main` puis sur la branche : taux de victoire identiques niveau par niveau.
- [ ] Jouer : un niveau par acte, un Colosse, une survie jusqu'à la vague 10, avec puis sans « Réduire les effets ».
- [ ] Citadelle commune sur deux appareils (gags visibles chez l'invité).
- [ ] Écran de fin en portrait étroit.
- [ ] Corriger, commit, pousser.
