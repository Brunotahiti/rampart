# Bastions — rendre le jeu comique (conception)

Date : 2 décembre 2026 · Version visée : 1.1 (après la vérification de la 1.0)

> Emplacement : ce document n'est pas dans `docs/`, car ce dossier est le site public
> (manaprocess.com/bastions et GitHub Pages). *Choix de Claude.*

## 1. Intention

Bruno veut que **les joueurs rient en jouant**. La référence donnée est **les Minions** :
de petites créatures maladroites qui baragouinent un charabia, se cognent, paniquent,
font la fête au mauvais moment. Un humour burlesque, visuel et sonore, compréhensible
sans lire de texte.

Aujourd'hui le ton est sérieux : les ennemis sont des machines sans personne dedans,
une destruction se résume à une explosion et un score, et les messages sont neutres.

Décisions de Bruno :
- Des petites créatures **dans les deux camps** : l'équipage des engins ennemis *et*
  la petite équipe de la citadelle du joueur.
- Tout est **dessiné, animé et sonorisé par le code** (option A), comme le reste du jeu :
  aucun fichier d'image ou de son ajouté, le jeu reste entièrement hors connexion.

## 2. Objectifs, non-objectifs, anti-objectifs

**Objectifs**
- Un gag visible au moins toutes les quelques secondes d'action, sans que le joueur
  ait à le chercher.
- Des personnages auxquels on s'attache (camp du joueur) et dont on se moque gentiment
  (camp ennemi).
- Des voix en charabia aiguës, propres à chaque camp.

**Non-objectifs**
- Aucun changement de règles, de dégâts, de vitesse, de score ou d'équilibre des 30 niveaux.
  Tout est de la mise en scène greffée sur les événements existants.
- Pas de nouveaux niveaux, modes ou écrans.
- Pas de doublage réel (option B écartée pour l'instant ; voir §8).

**Anti-objectifs** (échec même si « ça marche »)
- **Copier les Minions** : pas de créatures jaunes en forme de gélule, pas de lunettes
  d'aviateur, pas de salopette en jean, pas de mots connus de leur charabia
  (« banana », « bello »…). Apple refuserait l'app, et c'est une marque protégée.
- Un gag qui **cache une information de jeu** : trajectoire, impact, mur abîmé, état
  du cristal, ennemi à viser. Les créatures restent petites, au sol, sous les effets
  et les indicateurs de visée.
- Un gag qui **ralentit le jeu** : aucun gag ne met la partie en pause ni ne retarde
  une action du joueur, sauf sur l'écran de fin.
- De la **cruauté** : les créatures ne meurent jamais à l'écran. Elles sont éjectées,
  s'enfuient, rebondissent sur un nuage, mais repartent toujours vivantes et vexées.
- La **répétition lassante** : chaque réaction a plusieurs variantes tirées au hasard,
  et les gags rares restent rares.

## 3. Contraintes

- **Rendu** : SpriteKit (`Bastions/Scene/`), textures dessinées en Core Graphics dans
  `Art.swift`, animations en `SKAction`. Les nouvelles créatures suivent ce modèle.
- **Son** : `AudioManager.swift` synthétise tous les sons au lancement (`Synth`).
  Les voix y sont ajoutées sous forme de nouveaux cas de `Sound`, synthétisés de la
  même façon.
- **Événements** : la logique (`GameSession`) émet des `GameEvent` que la scène
  transforme en effets (`GameScene.play(_:)`). En solo et chez l'hôte, les sons sont
  joués directement par la logique (`audio.play` à côté de chaque `events.append`) ;
  `GameSession.playSound(for:)` ne sert qu'à l'invité de la citadelle commune.
  **Les gags et leurs voix se déclenchent donc depuis `GameScene.play(_:)`**, qui tourne
  sur tous les appareils.
  *Choix de Claude :* pas de nouveau cas dans `GameEvent`. Comme l'énumération est
  `Codable` et transmise en citadelle commune, en ajouter casserait la compatibilité
  réseau. Tout ce qu'il faut se déduit des événements existants et de l'état de la
  scène (position des ennemis, des canons, du cristal).
- **Retouches de la logique autorisées, mais uniquement cosmétiques** (*choix de
  Claude*) : changer le son joué en fin de partie (`GameSession.finish`) et tirer au
  hasard les variantes de texte là où le texte est créé. Aucune règle, durée, dégât
  ou score ne bouge, et `BalanceBot` le vérifie (§9).
- **Disparition des ennemis** : quand `enemyDestroyed` ou `enemiesRetreat` arrive,
  `syncEnemies()` a déjà retiré le `EnemyNode` (fondu de 0,25 s). Les équipages
  éjectés ou en fuite sont donc **détachés de leur engin et rattachés à la scène**
  (à la position de l'engin), ou recréés à partir de la position portée par
  l'événement. Pour la retraite, qui ne porte pas de position, la scène relève la
  position des équipages avant de retirer les engins.
- **Repérer un texte précis** (ex. « Enceinte fermée ! ») : jamais en comparant la
  chaîne traduite, car l'invité la reçoit dans la langue de l'hôte. Le gag se déduit
  de l'état (ex. `territory` qui devient fermé), ou il est ignoré chez l'invité.
- **Hasard** : les variantes de gags utilisent le hasard système (`Int.random`), jamais
  le générateur à graine de la partie. Sinon le défi du jour et les parties à deux
  divergeraient.
- **Multijoueur** : comme les gags ne sont que du rendu d'événements, l'invité de la
  citadelle commune les voit aussi (les événements lui sont déjà relayés). Les deux
  écrans ne montrent pas forcément la même variante, et c'est acceptable.
- **« Réduire les effets »** (`settings.reduceEffects`) : avec ce réglage, moins de
  créatures simultanées, pas de secousses ajoutées, gags rares désactivés. Les voix
  restent.
- **Performances** : au plus 40 créatures animées en même temps sur le plateau
  (20 avec « Réduire les effets ») ; au-delà, les nouveaux gags d'ambiance sont sautés.
- **Langues** : tout nouveau texte passe par `L(...)` avec sa traduction dans
  `Resources/fr.lproj` et `Resources/en.lproj`. Le charabia n'est jamais écrit à
  l'écran, il est seulement entendu.
- **Accessibilité** : les créatures ne portent jamais seules une information (elles
  doublent les indicateurs existants, sans les remplacer).
- **Compilation** : cette machine ne compile pas d'app iOS. Le code est écrit sans
  compilateur, puis Bruno compile et teste sur son Mac (ou Claude s'y connecte par
  Remote Control si Bruno l'active).

## 4. Approches envisagées

| | Approche | Pour | Contre |
|---|---|---|---|
| **A — retenue** | Créatures dessinées et animées par le code, voix synthétisées | Même style que le jeu, rien à télécharger, hors connexion, entièrement faisable ici | Voix synthétiques moins drôles qu'une vraie voix |
| B | Comme A, mais voix enregistrées par Bruno puis accélérées | Le plus drôle, voix uniques | 20 min d'enregistrement ; ajout de fichiers audio |
| C | Créatures dessinées par une IA d'images | Rendu plus détaillé | Style qui jure avec le jeu, une image par pose, animation raide |

**Bruno a choisi A.** Pour pouvoir passer à B plus tard, les voix sont regroupées
derrière une seule fonction (`Voice.play(_:)`), qu'on pourra brancher sur des fichiers
sans toucher aux gags.

## 5. Les personnages

*Noms, looks et couleurs : choix de Claude, à valider par Bruno.*

### Les Bricolos — l'équipe du joueur
- **Silhouette** : petit galet rond, plus large que haut, **couleur turquoise**
  (`0x2ED3C6`, la couleur du joueur dans le jeu), deux pieds ronds, deux petits bras.
- **Tête** : un **casque de chantier orange beaucoup trop grand** qui leur tombe sur les
  yeux ; on voit **deux grands yeux blancs** dessous, avec des pupilles qui regardent.
- **Voix** : aiguë, enjouée, syllabes courtes en « pi / ta / bo / doudou ».

### Les Ronchons — l'équipage ennemi
- **Silhouette** : petite poire **violet prune** (`0x7A4E9A`), ventre clair, pieds pointus.
- **Tête** : **un seul gros sourcil** froncé en permanence, **une casserole en guise de
  casque**, un œil unique ou deux petits yeux rapprochés (au choix du constructeur,
  tant que ça se distingue clairement des Bricolos).
- **Voix** : un peu plus grave que les Bricolos, râleuse, syllabes en « grou / bah / nak ».

### Taille et poses
- Environ **14 × 16 points** à l'échelle du plateau (une case fait `Board.cellSize`) :
  lisibles mais jamais plus gros qu'un engin.
- Poses dessinées (textures fixes, combinées à des rotations, échelles et sauts en
  `SKAction`) : debout, bras en l'air, panique (bouche ouverte), sonné (étoiles),
  noirci (après explosion), en pleurs, endormi, en parachute.
  *Le constructeur peut fusionner ou ajouter des poses.*

## 6. Les gags

Chaque gag dit **sur quel événement il se déclenche**, ce qu'on voit et ce qu'on entend.
« Rare » = environ 1 fois sur 8, sinon systématique.

### Camp ennemi (Ronchons)

1. **Équipages visibles.** Chaque engin porte son équipage, attaché au `EnemyNode`
   et qui bouge avec lui :
   - catapulte et baliste : 2 Ronchons à côté, qui se balancent ;
   - bélier : 3 Ronchons derrière, qui poussent en trottinant ;
   - dirigeable : 1 Ronchon qui pédale dans une nacelle ;
   - sapeur : le sapeur *est* un Ronchon qui court avec sa mèche allumée ;
   - Colosse : un **chef Ronchon minuscule** avec une couronne, perché dessus.
2. **Éjection à la destruction** (`enemyDestroyed`). L'équipage est projeté en cloche
   en tournoyant. Variantes tirées au hasard :
   - il retombe sur la tête, rebondit, et s'enfuit hors de l'écran en courant ;
   - il ouvre un **parachute en caleçon à pois** et descend lentement ;
   - il tombe de l'île dans le vide avec un « wiiiii » qui s'éloigne, puis rebondit
     sur un nuage (cruauté exclue : on le voit rebondir).
3. **Raté moqueur** (`explosion(.playerMiss)` à moins de 2 cases d'un ennemi) :
   l'équipage le plus proche fait une **danse moqueuse** et un rire « nak nak nak ».
   Un même équipage ne se moque qu'une fois par seconde : les fragments d'un seul tir
   produisent chacun leur propre raté, et ne doivent pas relancer la danse.
4. **Passager clandestin** (rare, au tir d'une **catapulte seulement**) : un Ronchon
   s'accroche au boulet et part avec en criant. Le boulet ne change pas ; au point
   d'impact, le Ronchon rebondit et s'enfuit.
   *Note pour le constructeur : le tir émet `.explosion(from, .dust)` à la position de
   l'engin. Le gag se déclenche quand cette position est celle d'une catapulte, et
   jamais pour le Colosse, qui tire lui aussi des `.boulder`.*
5. **Carambolage du bélier** (`wallHit` sur une case qu'un bélier touche) : les pousseurs
   s'écrasent les uns sur les autres en accordéon, des étoiles tournent au-dessus d'eux.
6. **Retraite** (`enemiesRetreat`) : les équipages encore présents brandissent un
   **drapeau blanc** (un caleçon sur un bâton) avant de disparaître.

### Camp du joueur (Bricolos)

7. **Gardiens du cristal.** Deux Bricolos vivent près du cristal en permanence :
   - `crystalHit` : ils **paniquent** et courent en rond en criant ;
   - `shieldHit` : ils s'essuient le front, « ouf » ;
   - « Enceinte fermée ! » (`text` correspondant) : ils sautent de joie.
8. **Canonniers.** Un Bricolo à côté de chaque canon :
   - `cannonFired` : il se **bouche les oreilles** et recule d'un petit saut ;
   - `cannonHit` : il devient **noirci, les cheveux en pétard**, tousse un nuage ;
   - canon hors service : il reste assis par terre, l'air sonné.
9. **Construction** (`wallsPlaced`) : un Bricolo surgit de la pièce posée en faisant
   « tadaa », bras en l'air, puis s'efface.
   **Pose impossible** (`invalid`) : un Bricolo secoue la tête « nan nan nan ».
10. **Réparation** (`wallRepaired`) : un Bricolo tape au marteau ; rare : il se tape
    sur le doigt, saute sur un pied, « OUILLE ! ».
11. **Sieste** : en phase de construction ou de réparation, si le joueur ne touche à rien
    pendant 8 secondes, un gardien du cristal s'endort (« zzz » qui flotte) et se
    réveille en sursaut au prochain toucher.

### Écran de fin

12. **Victoire** : en bas de `ResultOverlay`, une rangée de Bricolos fait une **danse
    de victoire** (sauts décalés, bras en l'air) sur une petite **chanson chantée en
    charabia**, qui remplace le jingle `.victory`.
13. **Défaite** : les Bricolos **pleurent à chaudes larmes**, avec deux jets de larmes
    en arc. Un « bouhouhou » remplace le jingle `.defeat`.
    *Dans l'écran de fin SwiftUI, les Bricolos sont des vues SwiftUI qui réutilisent
    les mêmes textures (converties en `UIImage`), animées en SwiftUI.*

### Textes

14. **Sous-titres de fin** : chaque sous-titre de `ResultOverlay` reçoit 3 à 5
    variantes drôles, tirées au hasard, qui gardent le sens. Exemples :
    - victoire : « Les Ronchons rentrent chez leur maman. » / « Cristal sauvé. Les
      Bricolos réclament une prime. »
    - défaite : « Le cristal s'est éteint. Quelqu'un a pensé à le recharger ? »
    Le titre (« Victoire ! », « Défaite », « Citadelle tombée » en survie) ne change pas.
    Les variantes en survie gardent le nombre de vagues (« Vagues repoussées : %lld »).
    Les jingles `.victory` et `.defeat` sont remplacés dans `GameSession.finish`.
15. **Textes flottants** : « Brèche ! », « Canon hors service », « Vague repoussée »
    reçoivent quelques variantes drôles **qui gardent le mot-clé** (le joueur doit
    toujours comprendre en un coup d'œil). Ex. : « Brèche ! Oups. »,
    « Canon hors service (il boude) ».
    *Le constructeur écrit les variantes, en français et en anglais.* Ces textes sont
    créés dans `GameSession` : la variante y est tirée au moment de l'`events.append`.

## 7. Les voix

Nouveaux sons synthétisés, en plus des sons existants. *Choix de Claude :* il y a une
dizaine de sons par camp, avec 2 ou 3 variantes chacun pour éviter la répétition.

| Son | Bricolos | Ronchons |
|---|---|---|
| Cri / panique | ✓ | ✓ |
| Rire | ✓ (« hihi ») | ✓ (« nak nak ») |
| Ouille | ✓ | ✓ |
| Wiii (chute) | | ✓ |
| Tadaa / hourra | ✓ | |
| Nan nan nan | ✓ | |
| Bouhouhou | ✓ | |
| Ouf | ✓ | |
| Ronflement | ✓ | |
| Râlerie (bla-bla vexé) | | ✓ |
| Chanson de victoire | ✓ | |

Principe de synthèse (*le constructeur peut l'affiner*) : une suite de syllabes. Chaque
syllabe a une hauteur de voix aiguë (Bricolos 450 à 700 Hz, Ronchons 250 à 400 Hz) avec
un léger vibrato, une enveloppe courte et une couleur de voyelle obtenue par
un mélange d'harmoniques. Les glissements de hauteur donnent l'expression
(montée = question ou joie, descente = déception). Les voix suivent le volume
« Effets sonores ».

Pour ne pas saturer : au plus 2 voix simultanées par camp ; une voix demandée alors
que le quota est plein est sautée.

*Le lecteur audio actuel tourne sur 8 lecteurs partagés qui s'interrompent
(`.interrupts`) ; le constructeur l'adapte (lecteurs dédiés aux voix) pour respecter
ce quota sans couper les tirs et explosions.*

## 8. Ordre de travail et ce qui est laissé au constructeur

**Ordre** (*choix de Claude*) :
1. Une **planche des deux créatures** (debout + 2 poses) que Bruno valide avant tout
   le reste, pour ne pas redessiner 16 poses.
2. Les voix, puis les gags camp par camp, puis l'écran de fin et les textes.

**Branche** : le travail se fait sur la branche de développement de Claude, séparée
de `main`. Un éventuel correctif demandé par Apple pour la 1.0 partirait de `main`,
sans se mélanger à la 1.1.

- Le dessin exact des créatures dans les limites du §5 et des anti-objectifs.
- Le découpage du code (un fichier `Creatures.swift` pour les textures et nœuds,
  un `Gags.swift` pour le branchement sur les événements, un `Voice.swift` pour la
  synthèse : simple suggestion).
- Les variantes de texte et leurs traductions.
- Les réglages fins (durées, hauteurs, probabilités) dans les bornes données.

**Après cette version, hors de ce travail :**
- Mettre à jour les captures, l'aperçu vidéo et la description App Store pour montrer
  le nouveau ton.
- Option B (voix enregistrées) si les voix synthétiques ne font pas assez rire.

## 9. Vérification

- Compilation et test sur le Mac de Bruno (simulateur puis appareil réel).
- Vérifier sur au moins un niveau de chaque acte, un combat de Colosse, la survie,
  et une partie en citadelle commune à deux appareils.
- Vérifier avec « Réduire les effets » activé.
- `BalanceBot` doit donner les mêmes résultats qu'avant : la logique n'a pas changé.
