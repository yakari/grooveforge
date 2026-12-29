# Changelog

Toutes les modifications notables apportées à ce projet seront documentées dans ce fichier.

Le format est basé sur [Keep a Changelog](https://keepachangelog.com/fr/1.0.0/),
et ce projet adhère à la [Gestion Sémantique de Version](https://semver.org/lang/fr/).

## [X.x.x]

### Ajouté
- Looper MIDI : chaque projet en a désormais un, sous la barre de transport plutôt que dans le rack, et sa barre est toujours là. Un sélecteur Rack | Looper au bout de la barre affiche le looper en plein écran, avec en bas un clavier pour jouer et enregistrer un instrument du rack (nombre de touches, hauteur et gestes de balayage réglables comme sur un GF Keyboard). Les anciens projets s'ouvrent avec leurs boucles et leurs réglages de pédale en place.
- Grille du Looper MIDI : une ligne par instrument, une colonne par partie de la forme du morceau, plus Libre. Touchez une case vide pour enregistrer cet instrument dans cette partie ; appuyez longuement pour écrire les notes à la place. Les réglages d'un clip règlent sa vitesse, son sens, son volume, le rendent muet, le déplacent vers un autre instrument, ou rendent muettes et effacent ses couches une à une.
- Piano roll du Looper MIDI : touchez un clip pour dessiner, déplacer, allonger et effacer ses notes et régler leur vélocité, chaque couche dans sa couleur, avec les accords du morceau au-dessus et les notes des autres instruments en gris. L'en-tête dit quels blocs du morceau la modification touche.
- Vue Morceau du Looper MIDI : les clips de chaque instrument le long de la forme du morceau. Toucher un bloc montre quels autres blocs jouent le même clip ; « Détacher ce bloc » lui en donne une copie à lui, et « Revenir au clip » le relie à nouveau à sa partie.
- Forme du morceau : un bloc peut rejoindre une part à lui (« Couplet B »), avec ses propres clips du looper et ses accords ; la batterie et la basse le jouent toujours comme un couplet. Renommer une part renomme tous ses blocs, et ses clips et accords suivent.
- Looper MIDI : import d'un fichier MIDI (formats 0 et 1). Ses blocs de 4 ou 8 mesures forment la forme du morceau, ceux qui jouent les mêmes notes partageant une part (A, B…) ; chaque piste va sur un nouveau clavier soundfont, un instrument du rack, ou dans la colonne Libre. En chiptune, le morceau entre dans l'une de sept machines d'époque, chacune avec ses voix (la batterie au bruit, la grosse caisse et la caisse claire passant avant les cymbales frappées en même temps, la basse au triangle, les accords en arpège ou sur plusieurs voix FM, ce qui n'a pas de place mis de côté ou fusionné avec une piste placée du même genre en un seul arpège rapide (une par voix, les plus fournies d'abord), et jamais plus de pistes que de Chips libres dans le rack), ou dans un mélange Libre de puces.
- Looper MIDI : figer un Drum ou Bass Generator en notes. Sa ligne devient un clip modifiable par partie (un bloc au fill différent devient un bloc détaché) ; « Revenir au générateur » le fait rejouer et garde les clips de côté. Une aide en quatre cartes l'explique.
- Piano roll : une vue grille de batterie, une ligne par fût avec les noms General MIDI ; un toucher sur un pas pose un coup fort, moyen ou doux, et la bande du bas règle les vélocités. Les clips de batterie s'y ouvrent.
- Tracker du Looper MIDI : un toucher sur l'en-tête d'une partie dans la grille, ou le bouton tracker du piano roll, montre la partie ligne par ligne, une colonne par instrument. Notes, volumes et effets se tapent sur un pavé ou au clavier de l'ordinateur ; dix effets ProTracker (arpège, montées, glissé, vibrato, volume, répétition, coupure, retard) se choisissent par leur nom et passent par le pitch bend et l'expression.
- Les éditeurs du Looper MIDI suivent la tête de lecture : le piano roll tourne la page, la grille de batterie montre la mesure jouée, le tracker garde la ligne jouée au milieu. Un défilement à la main fige la vue jusqu'à ce que la tête de lecture y revienne.
- Bibliothèque de sons du Looper MIDI : « Nouvelle piste », sous la grille, ajoute une piste qui joue un son de la bibliothèque (un preset d’usine, ou la copie d’un Chip du rack) au lieu d’un module du rack ; un toucher sur son en-tête modifie, change ou retire son son. Un Chip du rack peut charger un son de la bibliothèque ou y enregistrer le sien. Pistes de sons et modules Chip se partagent les huit Chips.

### Modifié
- Bass Generator : la walking bass est réécrite d'après de vraies lignes de bassistes (corpus FiloBass) ; un nouveau réglage Couleur choisit Simple (notes de la gamme, par défaut) ou Jazz (approches chromatiques).
- Bureau : la fenêtre s'ouvre maximisée.
- La vue des câblages se choisit dans le sélecteur au bout de la barre du looper (rack, câblages, looper), et non plus dans la barre d'application ; le titre de celle-ci nomme la vue affichée (Câblages, Looper / Séq.) au lieu d'une flèche de retour.

### Corrigé
- Looper MIDI : les pitch bends et contrôleurs enregistrés dans une boucle (molette de modulation, pédale de sustain) sont maintenant rejoués avec ses notes.
- Bass Generator : la walking bass suit la bonne gamme sur les accords demi-diminués et les accords mineurs sans septième. Les arpèges ne montent plus dans le registre d'un ténor et n'arrivent plus d'une mauvaise octave.

### Supprimé
- Affichage compact : le bouton qui repliait les barres sous le transport. Il cachait la forme du morceau, que tout le groupe suit ; la barre du looper et la forme du morceau restent maintenant toujours à l'écran.

### Architecture
- Format de projet 2.8.0 : le slot `looper` quitte le rack ; sa session est enregistrée sous l'identifiant de projet `looper`, et les associations CC de l'ancien slot le suivent.
- Format de projet 2.9.0 : les boucles du looper sont enregistrées sous `sequencer` en pistes (une par instrument), clips (un par partie du morceau) et couches (une par passe d'enregistrement) de notes ; les anciennes boucles sont converties à l'ouverture et rejouent les mêmes événements.
- Les blocs de la forme du morceau gardent un identifiant à eux au fil des modifications ; le clip d'un bloc détaché est enregistré avec lui (`block`).
- Une part du morceau est un type de bloc plus un nom facultatif (`SongPart`), enregistré en `part` sur les blocs, `partName` sur les clips et en clés `verse/Nom` pour les accords.
- Un lecteur de fichiers MIDI maison (`midi_file_reader.dart`, sans nouvelle dépendance) et un plan d'import pur (`midi_import_plan.dart`), que l'écran d'import montre avant que `applyMidiImport` construise le projet.
- Les lignes figées sont enregistrées dans `frozenGenerators` de la session du looper ; leurs clips rejouent sur les cibles du MIDI OUT du générateur. Le moteur de batterie calcule une mesure avec la fonction pure `hitsOfBar`, partagée par la lecture et `freezeForm`.
- Les effets du tracker sont enregistrés par couche (`effects` : temps, longueur, code et paramètre MOD) et rendus à la lecture sur six ticks par ligne (`renderTracker`), avec l'amplitude de pitch bend de l'instrument (celle du Chip pour un Chip).
- La session du looper enregistre la bibliothèque sous `sounds` (nom, moteur, paramètres du `.gfpd`) et `soundTracks` (id d’instance, son) ; le rack fait tourner un Chip caché par piste de son, hors de ses emplacements (`syncSoundVoices`), qui reçoit ses notes par son id.

## [4.2.0] - 2026-12-20

### Ajouté
- Chip : un nouvel instrument, un canal d'une puce sonore d'époque (2A03, LR35902, SN76489, AY-3-8910, les puces FM YM2612 et YM3812, et le 6581 avec ses ondes combinables, sa synchro, sa modulation en anneau, son ADSR et son filtre résonant) comme un instrument de tracker, avec une vingtaine de presets par puce rangés par catégorie (leads, basses, claviers, cuivres, nappes, effets, batterie), une onde et une enveloppe à dessiner, les algorithmes et opérateurs FM (désaccord, extinction, suivi du clavier, LFO de la puce), l'arpège rapide et une batterie avec toutes les percussions General MIDI ; sur le YM2612, la batterie peut jouer des échantillons 8 bits sur le convertisseur de la puce (trois kits, quatre fréquences). Le rack fait jouer jusqu'à huit Chips ; le menu d'ajout prévient quand il est plein.
- Drum Generator : une sortie MIDI ; branchée sur un instrument (la batterie d'un Chip, par exemple), les coups y jouent au lieu de la soundfont. Le menu « Joue sur » pose ce câble.

### Modifié
- Bass Generator : il joue sur les instruments branchés à sa nouvelle sortie MIDI, plusieurs à la fois si on veut ; le menu « Joue sur » pose ce câble, et les projets enregistrés gardent leur instrument.

### Corrigé
- Xen : Riff joué par câble depuis un clavier sur un autre canal suit maintenant la gamme de ce clavier, au lieu de rester en tempérament égal.
- Google Play : les appareils sans caméra arrière ou sans micro (Chromebooks, certaines tablettes) peuvent installer l'app. Seuls le Thérémine à la caméra et les fonctions au micro en ont besoin.
- Android : les launchers qui trient les applis par catégorie rangent GrooveForge dans la musique au lieu des médias.

### Architecture
- `gf_chip.c`/`.h` : le moteur de Chip, les puces 2A03, LR35902, SN76489 et AY-3-8910 jouées canal par canal (ondes en marches à bande limitée, registres de bruit, registres de période, enveloppes et arpèges par image, batterie General MIDI). `gf_chip_smoke_test`.
- `gfpa_chip.cpp` : un pool de huit Chips derrière le handle GFPA, piloté par les mêmes appels de note, d'accord et de rendu que Riff ; slots du bus Android 108-115. `gf_chip_pool_smoke_test`.
- `gf_chip_fm.cpp`/`.h` : les YM2612 et YM3812 via les cœurs ymfm intégrés au dépôt (BSD-3, `native_audio/third_party/ymfm`, notice sur la page des licences), rééchantillonnés à la fréquence du flux par un filtre sinc fenêtré, et non cadencés quand ils se taisent ; le registre de relâche du YM2612 avance d'un cran pour qu'un même réglage de Relâche dure autant sur les deux puces.
- `gf_chip_sid.c`/`.h` : une voix de 6581 maison (reSID est sous GPL) : ondes combinables à bande limitée avec synchro et modulation en anneau, registre de bruit 23 bits, table des durées ADSR de la puce, et un filtre à variables d'état par note, avec la saturation du 6581 ou le 8580 plus net.
- Drum et Bass Generators : leur trajet est le câble de leur sortie MIDI (`generator_routing.dart`) au lieu d'un champ `targetSlotId` ; le format de projet 2.7.0 transforme ce champ en câble.
- `gf_chip_dac.c`/`.h` : la batterie échantillonnée du YM2612, synthétisée au démarrage dans un pool statique 8 bits (aucun fichier d'échantillons), mixée en logiciel et envoyée au registre DAC d'ymfm à la fréquence choisie.

## [4.1.3] - 2026-12-16

### Ajouté
- Préférences (version Google Play) : des pourboires facultatifs, en trois montants. Ils ne débloquent rien, tout reste gratuit.
- Vue patch : le MIDI OUT libre d'un MIDI FX affiche des pointillés vers le clavier auquel il renvoie les notes ; touchez-les pour savoir ce qu'ils font.
- Vue patch : le MIDI OUT d'un MIDI FX peut être relié à son propre clavier. Avec un second câble vers un autre instrument, les deux jouent le résultat.

### Modifié
- Le mode compact est désormais activé par défaut sur les téléphones, pliables compris même dépliés ; tablettes et ordinateurs gardent l'affichage standard. Un choix fait dans les Préférences est conservé.
- Vue patch : un AUDIO IN et un AUDIO OUT stéréo par module au lieu des prises L et R. Le câble R ne transportait jamais de son ; les projets enregistrés sont convertis.

### Corrigé
- Vue patch : avec les câbles en lanes, certains patchs faisaient clignoter tout l'écran (#32).
- Vue patch : le refus d'un câble audio vers un effet ne dépend plus de l'ordre de branchement (#32).
- Les MIDI FX (Transposer, Velocity Curve, Arpeggiator…) n'affichent plus de sorties audio : ils ne produisent aucun son, et un câble qui en partait restait muet.
- Looper Audio : en attendant la mesure pour enregistrer, il affichait VIDE, et Annuler n'empêchait pas l'enregistrement de démarrer.
- Aide : la section Mode Jam décrivait encore l'ancien panneau (MASTER, CIBLES).

## [4.1.2] - 2026-12-15

### Ajouté
- Préférences : une nouvelle entrée à la fin de la section À propos.

## [4.1.1] - 2026-12-15

### Modifié
- Les onglets Rack et Répéter disparaissent et rendent leur hauteur au rack : Répéter s'ouvre depuis le menu Projets (une icône dans la barre du haut sur les écrans larges), et un morceau ouvert le reste quand vous revenez au rack.
- Harmoniseur MIDI : chaque voix peut maintenant descendre jusqu'à deux octaves sous la note, en plus de monter, comme l'Harmoniseur audio. Les projets enregistrés gardent leurs intervalles.
- Harmoniseur MIDI et Chord Expand : le bouton Verrou gamme disparaît. Leurs notes sont jouées par votre clavier, qui les garde déjà dans sa gamme (venant du Mode Jam, de Xen ou de son propre verrou) ; le bouton ne changeait rien, sauf que, sans rien de câblé, il suivait la gamme du clavier 1 (une voix de l'Harmoniseur MIDI à l'octave sous C#4 sortait en C3).

### Corrigé
- Répétition : « Enlever la fuite du haut-parleur » enlève maintenant aussi les cymbales et les charleys ; il laissait avant l'essentiel des aigus.

## [4.1.0] - 2026-12-12

### Ajouté
- Mode d'affichage compact (Préférences > Affichage) : potards plus petits qui affichent leur bulle agrandie pendant qu'on les tourne, sélecteurs plus petits avec leur libellé sur la même ligne, onglets et en-têtes réduits, contrôles qui partagent leurs lignes au lieu de s'étirer sur toute la carte, explications regroupées derrière un seul « ? » (classées par carte et par bloc) et réglages du contrôleur MIDI (pédale MIDI comprise) derrière un bouton CC dans l'en-tête de chaque module, et pistes du MIDI Looper sur une seule ligne fine avec Mute et À l'envers en icônes. Les barres du haut se replient sur la ligne du transport.
- Historique du projet : Annuler dans la barre du haut (Ctrl+Z, Ctrl+Maj+Z pour rétablir), et une liste Historique dans le menu du projet qui montre chaque changement avec son heure (« MIDI Looper : 2 pistes effacées », « Ajout : Reverb »). Toucher une entrée ramène le projet à cet état, et ce retour s'annule lui aussi. Les 100 derniers états sont gardés d'un lancement à l'autre.

### Modifié
- Le Mode Jam nomme les modules qu'il suit comme le rack (leur nom de module, ou celui que vous leur avez donné) au lieu d'un nom de soundfont coupé à 12 caractères, et affiche le patch d'un clavier à côté dans la liste des modules.
- L'Harmoniseur MIDI revient dans les MIDI FX intégrés : il ajoute des notes d'harmonie que l'instrument joue avec son propre son, et prend ses intervalles sur les accords d'un clavier. L'effet audio s'appelle maintenant Harmoniseur audio, et la description de chacun et le guide disent lequel choisir.

### Corrigé
- La corbeille de la barre du MIDI Looper épinglée sous le transport effaçait toutes les boucles en un seul appui, juste sous le bouton Play du transport. Elle demande maintenant confirmation, comme le panneau du looper : un deuxième appui dans les 3 secondes efface.
- Les potards, faders et sliders verticaux se manipulent de nouveau dans le rack qui défile : le moindre mouvement vertical faisait défiler le rack à la place. Un glissé commencé sur l'un d'eux reste sur lui ; les sliders horizontaux laissent toujours défiler le rack.

## [4.0.2] - 2026-12-11

### Ajouté
- Rack : Dupliquer, dans l'en-tête d'un module (le menu ⋮ sur téléphone), ajoute juste en dessous une copie avec tous ses réglages, sur un canal MIDI libre ; les câbles et les assignations CC restent à l'original. Absent du MIDI Looper, du Mode Jam, du Stiletto, du Thérémine, du Live Input et des plugins VST3.

### Modifié
- Song form : une barre sous la barre de transport montre les blocs et l'endroit où en est le morceau. Toucher un bloc y emmène : à l'arrêt, Play fait le décompte et démarre à ce bloc ; en lecture, le morceau y saute à la mesure suivante. La batterie, la basse, les accords et les loopers suivent.
- MIDI Looper : son écran n'affiche plus la song form, passée sous la barre de transport ; le lien dans Enregistrement ne reste que si la song form est désactivée. Stop coupe les boucles, et un deuxième appui arrête le transport, que suivent la batterie et la basse ; une phrase sous les boutons le précise. Play et Tout effacer n'affichent plus que leur icône. Quand le transport s'arrête, le curseur de la song form et Bloc suivant reviennent au début du morceau. Le bouton Rec d'une section affiche sa couleur et, en Bloc suivant, le bloc réellement enregistré ; une ligne en dessous indique l'attente (mesures et secondes), et la barre de song form surligne tous les blocs de cette section. Un saut pendant l'attente d'une section la recherche depuis le nouvel endroit ; une section en cours d'enregistrement est abandonnée.
- Stiletto et Thérémine : un de chaque par rack, et le menu d'ajout le dit pour un deuxième. Le Thérémine reste unique, car il peut se jouer à la caméra ; le Stiletto n'a qu'un synthé pour l'instant.
- Dos du rack (câbles) : chaque module a le même en-tête que sur sa face avant, avec la couleur de sa famille, et un bouton dans chaque en-tête de face avant retourne le rack, avec la même icône que le bouton de la barre du haut ; le texte [FACE] devient un bouton à icône, à côté d'une × qui supprime le module, comme sur la face avant.
- Mode Jam : la carte où l'on choisit ce que suit la gamme s'appelle maintenant Source (au lieu de Gamme), pour que l'écran « Aucune source » y renvoie.
- Panneaux des modules : sur un écran bas de moins de 900 px de large (un Fold 6 ouvert, en portrait ou en paysage), ils passent en onglets comme sur téléphone, au lieu d'empiler toutes leurs cartes ; les blocs d'un onglet s'y placent côte à côte quand ils tiennent (Tenue et Larsen de Riff). Sur téléphone, un potard seul dans son bloc se place à gauche du sélecteur ou de la phrase qui le suit (Feedback et Main qui glisse de Riff).
- Harmoniseur : deux cartes, Voix (Nombre de voix avec le dry/wet à côté, puis les voix, tous les potards dans une colonne) et Suivi (verrou gamme, Note seule muette, sources d'accords et de gamme), côte à côte sur ordinateur.
- Thérémine : nouveau panneau. Le pad en façade, ses octaves tracées et nommées, la note et la fréquence affichées pendant qu'il sonne ; Son règle l'octave de départ, l'étendue et le vibrato ; tactile ou caméra, couper le son et hauteur du pad dans Réglages fins, avec une carte Contrôleur MIDI.
- Le Stylophone devient le Stiletto, avec un nouveau panneau : un clavier métallique dans un boîtier à grille chromée, dont les reflets suivent l'inclinaison du téléphone, le stylet sous le doigt, une à trois octaves ; Son réunit un nouveau volume (un huitième de l'ancien niveau par défaut, la moitié au maximum), forme d'onde, rapport cyclique, vibrato et couper le son ; bruit, sous-oscillateur, résolution et arpège dans Effets 8 bits, avec une carte Contrôleur MIDI.
- Rack : l'en-tête de chaque module est un bandeau à la couleur de sa famille (instruments, effets audio, MIDI FX, rythme et boucles, outils de gamme), avec un filet sur son bord gauche et un écart avant le module suivant.
- Riff : nouveau panneau. Ce qu'on joue en façade, le reste dans Réglages fins ; un onglet par section sur téléphone. Les interrupteurs sont des pastilles, chaque knob affiche sa valeur, chaque section dit ce qu'elle fait. HD devient Cordes : Simulées | Enregistrées.
- Ampli et Wah : le même nouveau panneau. Ampli : Drive et Ampli en façade, le baffle et son fichier IR dans Réglages fins. Wah : seul ce que le mode utilise s'affiche (pédale en Manuel, LFO en Auto, Division en synchro BPM).
- Delay, Chorus, Reverb et Compresseur : le même nouveau panneau, une carte chacun. En synchro BPM, le Delay et le Chorus remplacent Temps ou Vitesse par Division.
- EQ : le même nouveau panneau. Les quatre gains en façade en faders verticaux partant de 0 dB (un double appui en remet un à 0 dB), avec À plat dessous ; les fréquences et la largeur (Q) des bandes médiums dans Réglages fins.
- Autotune : le même nouveau panneau. Les notes et la correction en façade, avec une phrase sur Retune, Humaniser et Flex ; dans Réglages fins, la Transposition garde sa réglette en demi-tons qui nomme l'intervalle, avec le Mix à sa droite. La carte Notes choisit le module Xen ou Jam qui pilote Tonalité et Gamme, alors grisées au lieu de toute la rangée ; les listes de cibles de Xen et de Jam proposent maintenant l'Autotune et l'Audio Harmonizer.
- MIDI FX (Arpégiateur, Chord Expand, Gate, Transposeur, Courbe de vélocité, Microtone) : le même nouveau panneau, une carte chacun, avec une phrase sur ce que font les réglages. Le Gate nomme ses notes (C4), le Transposeur utilise la réglette d'intervalle, et la Durée de l'Arpégiateur affiche la vraie longueur des notes (10 à 100 %).
- Harmoniseur et Harmoniseur MIDI : le même nouveau panneau. Le nombre de voix et le Verrou gamme, puis une réglette par voix jouée (les autres sont masquées), toutes sur la même échelle pour que les curseurs dessinent l'accord ; le Niveau de chaque voix sur sa ligne. La carte se termine par le clavier qui donne les accords et, pour l'Audio Harmonizer, le module Xen ou Jam qui donne la gamme.
- Drum Generator : les mêmes cartes que les autres modules. Batterie en façade (une pastille Jouer, le style, Swing et Feeling humain en knobs, la grille du morceau), Structure et Son dans Réglages fins, à côté sur grand écran, un onglet chacune sur téléphone. Décompte et breaks en segments ; avec une grille du morceau, les breaks se verrouillent et disent pourquoi.
- Xen : les mêmes cartes. Gamme en façade (l'écran ambre, la liste des familles avec leur nombre de gammes, les gammes en pastilles), Tonique à côté (une octave de touches, la note tenue allumée, une pastille pour la fixer), Modules dans Réglages fins (Verrouiller sur la gamme et Réaccorder en pastilles qui disent ce qu'elles font, puis les modules pilotés par leur nom). Sur téléphone, l'écran reste au-dessus des onglets. Le bouton ON passe dans l'en-tête du module, comme partout.
- Xen : un câble depuis Xen verrouille et réaccorde toujours le module où il va, Riff compris ; son panneau n'affiche plus qu'une liste de cibles. Les anciens projets fusionnent leurs deux listes.
- Looper MIDI et Looper audio : les mêmes cartes. En façade, un écran qui dit ce que fait le looper et un gros bouton qui nomme son action suivante (Enregistrer, Jouer la boucle, Superposer…), avec Stop et Tout effacer, qui demande confirmation. Looper MIDI : pistes rangées par section, chacune avec son instrument, Muet, À l'envers, vitesse et volume, repliée sur une ligne sur téléphone ; quantification en choix de grilles ; les CC de la pédale MIDI appris depuis leur carte. Looper audio : liste des sources, Caler sur la mesure et À l'envers en pastilles, Volume en potard, et la même carte Pédale MIDI. La pédale de chaque looper pilote ce looper ; les anciennes assignations restent affichées et marchent toujours.
- Looper MIDI : une section choisie s'enregistre directement avec le bouton Rec (« Rec Refrain »), sans passer par Play ; l'écran montre la song form avec un curseur et le bloc en cours d'enregistrement.
- Jam : les mêmes cartes. Gamme en façade (un écran ambre qui nomme la gamme en entier et ce qu'elle suit, puis les listes Suivre et Gamme, la grille du morceau quand c'est elle que la gamme suit) et Modules à côté (les modules qui jouent dans la gamme, par canal et nom, et Ajouter un module). En réglages fins : Écoute (accord ou note de basse, et quand la gamme change, chacun avec sa phrase), Affichage (Encadrer la gamme, Griser les fausses notes et Épingler sous le transport en pastilles), et une carte Contrôleur MIDI qui lie un CC à son activation, son type de gamme ou sa détection. Le bouton ON passe dans l'en-tête du module, comme partout.
- Vocodeur : les mêmes cartes. Son en façade (le mode en sélecteur avec une phrase pour chacun, puis Netteté, Réactivité et Souffle en potards avec leur valeur, cachés en Harmonie, qui ne s'en sert pas) et Entrée à côté (les niveaux de l'entrée et de la sortie avec une phrase sur ce qui se passe, Sensibilité et Gate en dB) ; une carte Contrôleur MIDI dans les Réglages fins. Sur téléphone, les niveaux restent au-dessus des onglets.
- Vocodeur : c'est maintenant un effet joué par câbles, sans canal MIDI à lui : la voix arrive sur son AUDIO IN (un Live Input, ou n'importe quel son), les notes d'un clavier sur son MIDI IN, micro-intervalles de Xen compris. Ajouté depuis le menu, il arrive câblé au Live Input et au premier clavier ; son panneau dit quel câble manque. Chaque Vocodeur a ses propres réglages. Les anciens projets reçoivent un clavier sur l'ancien canal du Vocodeur et le Live Input câblé.
- Barre audio et Préférences : le potard Sensibilité du micro disparaît (il ne réglait que le Vocodeur, qui a le sien) ; les Préférences gardent le niveau d'entrée.
- Harmoniseur : l'Harmoniseur audio s'appelle désormais Harmoniseur. Nouvelle option Note seule muette (désactivée par défaut) : avec un clavier sur son MIDI IN, une touche seule ne laisse que l'entrée, et l'accord suivant ramène les voix. Le guide l'explique.
- Guide : l'onglet Conseils de jeu disparaît ; ses conseils pour improviser suivent maintenant le Mode Jam dans l'onglet Modules.
- Riff : le Mode Jam peut aussi le verrouiller sur sa gamme, par un câble vers son MIDI IN.
- Chaque module redessiné (Riff, effets, MIDI FX, Drum Generator, Xen, Vocodeur) gagne une carte Contrôleur MIDI dans les Réglages fins : ce qu'un CC peut piloter, appris sur place. Elle remplace le bouton CC de l'en-tête.
- Vue de câblage : pendant qu'on tient un câble, toutes les prises où il ne peut pas aller sont grisées, y compris celles du même côté.

### Supprimé
- Harmoniseur MIDI : plus proposé ; l'Harmoniseur fait la même chose sur n'importe quel son. Les projets qui l'utilisent s'ouvrent toujours et sonnent pareil.

### Corrigé
- MIDI Looper : sur un pliable ouvert (ou une fenêtre basse d'environ 700 px de large), l'onglet Pistes affichait une erreur rouge au lieu des pistes.
- Stiletto : un projet enregistré avec l'arpège sur « Notes tenues » jouait un arpège (une quinte) sur une seule touche à sa réouverture ; une touche seule joue maintenant seule, jusqu'à ce que d'autres touches soient tenues.
- Stiletto (anciennement Stylophone) : avec l'arpège sur « Notes tenues », un accord tenu à plusieurs doigts sur le clavier tactile joue maintenant, comme depuis un clavier MIDI ; sinon il reste à une note à la fois, et relâcher la dernière touche appuyée fait rejouer celle encore tenue, comme le legato de Riff.
- Vue des câbles : un câble dont la prise sortait de l'écran passait par-dessus la barre de transport et les barres épinglées ; il s'arrête maintenant au bord du rack.
- Stylophone (désormais Stiletto) : avec l'arpège, la dernière note ne résonne plus seule après le relâchement ; l'arpège s'arrête net, comme sur une console.
- Vocodeur : ses réglages n'étaient plus enregistrés avec le projet, et le rouvrir remettait ceux de sa création.
- MIDI Bluetooth : un contrôleur allumé après l'app se reconnecte désormais tout seul, sans relancer de recherche.
- Métronome : sans Drum Generator dans le rack, le clic jouait des notes de piano au lieu de percussions.
- Xen : en français, douze noms de gammes restaient en anglais (les makams turcs, la cornemuse des Highlands, les gammes byzantines et à pas égaux, les séries harmoniques, entre autres).

### Architecture
- Vocodeur : un moteur natif par module (`gf_vocoder.c`), joué comme effet d'insertion GFPA (`gfpa_vocoder_*`), avec notes, pitch bend et CC passés sans verrou au thread audio, et une table de 128 écarts en cents pour l'accordage du clavier qui le joue. Câblé depuis un Live Input, il lit directement l'anneau du micro (`gf_mic_read`) au lieu du tampon de ~64 ms du Live Input. L'ancien vocodeur global, son emplacement de bus Oboe et son type de source sont supprimés. Format de projet 2.4.0.
- `.gfpd` : le descripteur et son chargeur lisent la mise en page `panel` (`zone`, `blocks`, `visibleWhen`, `lockedWhen`, `caption`/`captions`, les `options` propres à un contrôle, `center`, `zeroLabel`, `below`, `knobsPerRow`), et un contrôle sans `type:` prend le widget que demande son paramètre. Le générateur de panneaux l'affiche : une face avant et un panneau Réglages fins repliable, en cartes sur grand écran, un onglet par carte sur téléphone, des pastilles à LED pour les interrupteurs, des rangées équilibrées, des contrôles masqués ou verrouillés, des textes d'explication, une valeur sous chaque knob, les notes par leur nom (`display: note`), les sliders dessinés en faders verticaux et une réglette d'intervalle sur toute sa ligne avec ses knobs à droite (des réglettes empilées mettent leur nom à côté, sur une même règle), les listes déroulantes avec leur libellé à gauche (`GFDropdownSelector.labelBeside`, désormais par défaut), plusieurs à la suite alignées en tableau (nouveaux `GFPadToggle`, `GFSegmentedChoice`, `GFFader` ; `RotaryKnob` gagne `arcOrigin` et `enabled`). Tous les knobs ont la même taille, une carte n'est guère plus large que son contenu, les cartes de réglage fin qui tiennent à côté de la face avant s'y affichent sans barre, un téléphone range un bloc de sortie sur la ligne de knobs qui le précède, un module d'une seule carte n'affiche pas de titre de carte, les vumètres se rangent avec les knobs en n'y prenant que leur propre largeur, les quantités de 0 à 1 s'affichent en pourcentage, et l'hôte peut terminer une carte par son propre widget (`groupFooters`). La mise en page elle-même est un `GFModulePanel` public (des cartes de `GFPanelBlock`, des `GFPanelMetrics` partagés), que le Drum Generator, Xen, les deux loopers, Jam et le Vocodeur utilisent aussi (`narrowHeader` garde un widget au-dessus des onglets d'un téléphone ; `GFPadToggle` accepte un `accent` ; une carte `givesWay` passe seule sous les Réglages fins quand elle empêche les autres de tenir à côté de la façade ; l'hôte ajoute des cartes à un panneau `.gfpd` via `extraCards`). Riff, l'Ampli, le Wah, le Delay, le Chorus, la Reverb, le Compresseur, l'EQ, l'Autotune, l'Harmoniseur et tous les MIDI FX l'utilisent ; le veto `laneEnabled` de l'hôte y verrouille les contrôles d'une carte, et une liste déroulante verrouillée est grisée.

## [3.9.3] - 2026-12-06

### Ajouté
- Stylophone : glissez vers le haut ou le bas sur la bande pour un vibrato, comme sur le clavier.
- Réglages du clavier : une marge entre les touches et la barre de défilement (aucune, petite, normale, grande).
- MIDI FX : une prise MIDI OUT, pour enchaîner les FX par câble ou envoyer leur sortie vers un autre instrument ; laissée libre, les notes reviennent au clavier. Les anciens projets sont recâblés en chaîne, même son.
- Vue de câblage : une prise câblée affiche un + sous son nom ; maintenez-le pour tirer un câble de plus depuis cette prise. Plus rapide, modules pliés compris : double appui sur la prise en gardant le second, ou Maj + clic sur ordinateur.
- Riff : le module Xen peut le réaccorder (un câble du Xen vers son MIDI IN, ou choix dans le panneau du Xen), pour jouer en maqam Rast et autres gammes microtonales.

### Modifié
- Vue de câblage : prises ACCORD, GAMME et TUNE fusionnées dans MIDI. Le MIDI OUT d'un clavier vers le Mode Jam ou Xen leur donne ses accords ; leur MIDI OUT vers un clavier le verrouille et le réaccorde. Les prises qui n'en feraient rien restent sombres.
- Harmoniseur MIDI : son clavier d'accords se choisit dans son panneau (Accords de).
- Vue de câblage : prises SEND et RETURN retirées ; elles ne faisaient rien.
- Android : une soundfont n'occupe de la mémoire que si un instrument la joue, plus du seul fait d'être dans la bibliothèque.

### Corrigé
- Stylophone : glisser verticalement sur la bande faisait défiler le rack.
- Clavier : la barre de défilement sautait au moindre contact et continuait de glisser après le lâcher ; seul son curseur la déplace désormais.
- Clavier : il revenait au Do central après être sorti de l'écran.
- Android : une seconde source câblée dans un effet sortait sans effet tout en paraissant branchée ; la vue de câblage la refuse désormais et propose d'ajouter un autre effet.
- Android : avec plusieurs claviers et soundfonts, un clavier pouvait rester muet tout en s'allumant.
- Les mappings CC vers un module, le transport ou une action globale ne réagissaient plus après avoir tourné ou plié/déplié le téléphone, alors que l'apprentissage MIDI fonctionnait toujours.
- Android : avec la barre de navigation à 3 boutons, le bas des panneaux Grille du morceau et de l'aide Sortie USB directe était caché dessous.

## [3.9.2] - 2026-12-02

### Ajouté
- Looper MIDI : boucles par section du morceau. Choisissez une section à côté de Rec : le looper attend son prochain bloc, l'enregistre en entier et le rejoue dans chaque bloc de cette section. Les boucles libres sont toujours là.
- Grille du morceau : une grille d'accords par section (tous les refrains partagent les accords du refrain), écrite à la main ou lue dans la boucle de la section avec **Détecter depuis la boucle**.
- Mode Jam : **Grille d'accords du morceau** comme master, pour que la gamme suive les accords écrits sans que personne ne les joue.
- Générateur de basse : un nouveau module qui joue une ligne de basse sur les accords du morceau, sur l'instrument de votre choix (un Riff par exemple), dans cinq styles (dont une walking bass qui mène à chaque accord et des arpèges en quatre motifs), calé ou non sur la grosse caisse.

### Modifié
- Looper MIDI : plus de câbles. Il entend tous les instruments, après leurs MIDI FX, et donne à chaque instrument joué sa propre piste, rejouée sur cet instrument. Un menu **Rec** n'enregistre qu'un seul instrument.
- Looper MIDI : touchez le nom d'instrument d'une piste pour la rejouer sur un autre instrument.
- Looper MIDI : il est toujours en haut du rack. Son panneau arrière montre ce qu'il écoute, l'instrument et les MIDI FX de chaque piste, et pourquoi rien ne s'enregistre.
- Looper MIDI : ses commandes compactes apparaissent d'elles-mêmes sous le transport dès qu'on le dépasse en défilant ; l'option « Épingler sous le transport » disparaît.
- Les anciens projets s'ouvrent avec leurs pistes de looper sur l'instrument qui les jouait, et sans les câbles du looper.
- Grille du morceau : une seule par projet, partagée par tous les générateurs de batterie et le looper, et modifiée depuis un nouveau bouton de la barre de transport (plus besoin de générateur de batterie) ; les anciens projets gardent celle de leur premier générateur de batterie.

### Corrigé
- Looper MIDI : les boucles jouées à travers l'Harmoniseur ou l'Arpégiateur sont maintenant rejouées avec eux.
- Looper MIDI : les notes des VST3, de Riff, du vocodeur, du stylophone, du thérémine et de l'arpégiateur sont maintenant enregistrées.
- Looper MIDI : le bouton CC du looper pouvait agir sur un looper supprimé.
- Générateur de batterie : les coups juste après chaque premier temps pouvaient traîner, ce qui rendait le groove irrégulier, presque swingué.
- Mode Jam : avec la gamme Standard, un accord dont la fondamentale n'est pas Do se calait sur le mauvais mode (F donnait F mixolydien, avec un Mi bémol, au lieu de F majeur).
- Linux : allumer ou brancher un clavier MIDI USB pendant que l'app tourne pouvait la figer, et un clavier éteint puis rallumé ne se reconnectait pas ; il se connecte maintenant tout seul dès qu'il est prêt.

## [3.9.1] - 2026-11-30

### Ajouté
- Vue de câblage : dans la barre d'un câble sélectionné, touchez le nom d'un des deux bouts pour le brancher sur un autre module, choisi dans une liste.

### Modifié
- Vue de câblage : maintenir une sortie en arrache le dernier câble, comme pour une entrée. Maintenir une prise libre, entrée ou sortie, en tire un nouveau câble.

## [3.9.0] - 2026-11-29

### Ajouté
- Riff : **Médiator**, le clic et le frottement du médiator sur chaque note attaquée, et son frisement sur une corde qui sonne encore. Les hammer-ons et pull-offs n'en ont pas : Legato et Overlap s'entendent enfin, même à travers un Ampli saturé.
- Riff : **Étouffer**, la main gauche qui étouffe les cordes : chaque note devient le court « tchk » de la guitare rythmique funk. À mettre sur un pad, ou réglez **Fantômes** sur une vélocité pour jouer les touches douces en notes étouffées.
- Mappings CC : un mode **maintien**, actif seulement tant que le pad est enfoncé. Riff gagne Palm mute, Étouffement main gauche et Legato (maintenu), qui marchent aussi avec les pads qui envoient 0 à l'appui comme au relâchement (Alesis Vortex).
- Riff : **Frise**, les cordes qui frappent les frettes comme sur une guitare réglée trop bas. Un peu ne fait friser que les notes jouées fort, à l'attaque ; plus fait friser toutes les notes. La frise de chaque note s'éteint avec elle.
- Riff : **Doigts**, le couinement des doigts qui glissent sur les cordes filées et le petit bruit d'un doigt qu'on lève d'une note frettée. **Glissés auto** couine de temps en temps quand on lâche toutes les touches ; **Glissé** le fait suivre un ruban tactile ou un slider.
- Riff : **Étouffement main gauche (slider)**, une cible CC qui étouffe dès qu'un slider ou une molette quitte 0.
- Vue de câblage : touchez le nom d'un module pour mettre ses câbles en évidence, et maintenez une prise d'entrée pour en sortir le câble et le rebrancher ailleurs.
- Vue de câblage : les panneaux arrière affichent l'icône du module et une poignée ; maintenez-la pour déplacer le module, ses câbles suivent.
- Renommez un module en touchant son nom ; le nouveau nom apparaît dans la vue de câblage, les assignations CC et les choix de modules, et il est enregistré avec le projet.
- Touchez la poignée d'un module pour le replier sur son en-tête (la poignée pivote pour le signaler) ; il continue de jouer, et le pliage est enregistré avec le projet. En vue de câblage, un module replié garde toutes ses prises, en plus petit, sur une ou deux lignes.
- Menu Projet : Enregistrer réécrit le projet ouvert dans son fichier, après un avertissement.
- MIDI Bluetooth : le choix d'appareil MIDI trouve les contrôleurs et dongles MIDI BLE (Android, iOS, macOS), et le dernier utilisé se reconnecte tout seul.
- Riff : **HD** sur la folk joue les notes enregistrées du pack Yamaha FG460s (quatre couches de vélocité) avec le jeu de Riff : bends, glissés, hammer-ons, palm mute et étouffement suivent. Allumé sans le pack, il propose de le télécharger. Sur la classique, HD joue la guitare classique espagnole FreePats (CC0), désormais dans la bibliothèque de sons.
- Riff : un sélecteur **Guitare**, Électrique, Folk ou Classique. Les guitares acoustiques sonnent juste sans Ampli : pas de micros, une caisse en bois, des cordes acier ou nylon. **Caisse** règle combien on entend la caisse.
- Riff : **Bruits seuls** garde le médiator, la frise et les doigts et coupe le son des cordes : branchez un clavier qui joue une soundfont de guitare sur Riff pour donner ces bruits aux samples.
- Un clavier qui joue une soundfont fait aussi jouer les instruments branchés sur son MIDI OUT sur d'autres canaux, depuis ses touches comme depuis un contrôleur : une soundfont de guitare peut piloter Riff en Bruits seuls.
- Préférences : une **bibliothèque de sons** télécharge des banques trop lourdes pour être livrées avec l'app, à commencer par une guitare folk Yamaha FG460s (30 Mo, CC BY 4.0, par Mitrofanis George Gemitros).
- À propos : une page **Crédits** liste les sons et bibliothèques qu'utilise GrooveForge, leurs auteurs et leurs licences.
- Riff : **Enregistrés** joue les glissés, bruits de doigts et attaques de médiator enregistrés dans la banque FG460s au lieu de les synthétiser ; au ruban, le glissé enregistré suit la vitesse du doigt.

### Modifié
- Vue de câblage : un appui n'importe où sur un câble le sélectionne pour le débrancher. Une préférence range les câbles dans des couloirs à côté des modules au lieu de les laisser pendre.
- Vue de câblage : les entrées sont à gauche de chaque module et les sorties à droite, pour que les câbles pendent en diagonale sans retomber sur les prises du dessous.
- Chaque module qu'on peut éteindre a son bouton marche/arrêt dans son en-tête ; effets et effets MIDI n'y consacrent plus une ligne.
- Sur téléphone, l'en-tête d'un module affiche son nom en entier : le badge de canal n'affiche plus que le numéro, et réglages du clavier, CC et suppression passent dans un menu ⋮.
- L'icône d'un module s'allume quand des notes jouent, à la place du point vert à côté.
- Déplacer un module : maintenez sa poignée ; il suit le doigt, transparent et bordé de violet, et une zone violette montre où il va tomber. Une préférence replie tout le rack pendant le déplacement, en vue de câblage aussi, où les modules repliés gardent leurs prises.

### Corrigé
- Riff, Legato : une note jouée après avoir relâché la touche précédente restait liée, sans l'attaque du médiator. Elle est maintenant grattée ; relâcher juste avant la touche suivante (moins de 40 ms) lie toujours.
- Glisser un module faisait défiler le rack aussitôt et le déposait loin du doigt ; la liste ne défile plus qu'au bord, d'autant plus vite qu'on s'en approche.
- Un CC assigné au bypass de Jam Mode affichait la notification mais laissait Jam actif.
- Un CC assigné au bypass de Xen laissait le clavier corriger les notes vers la gamme.
- Android : enregistrer un projet sous un nom existant créait « project.gf (1) », que Ouvrir ne proposait pas. Désormais « project (1).gf », et Ouvrir accepte les anciens.

### Architecture
- `gf_riff.c` : les bruits du médiator (le niveau du frottement est calé sur une vraie guitare folk : l'énergie au-dessus de 3 kHz juste après chaque note est la même au réglage par défaut). L'impulsion d'attaque gagne un décrochage (la corde entraînée, puis relâchée d'un coup) filtré plus haut que la poussée ; le frottement est un bruit filtré dans la bande que passent les micros, accordé sur le filage des cordes filées ; le frisement est un bruit qui suit l'amplitude de la corde qui sonne pendant l'étouffement d'une réattaque. Nouvelle section 4d de `gf_riff_smoke_test`.
- `gf_riff.c` : les notes étouffées sonnent 30 ms (12 ms pour les aigus) via les mêmes filtres de pertes que le palm mute ; les notes fantômes sont ramenées à une vélocité de 64 à 110. Section 4e de `gf_riff_smoke_test`.
- `gf_riff.c` : la frise est une barrière d'un seul côté sur le plan de vibration face à la touche, la corde y rebondit en gardant 85 % de ce qui dépasse, et chaque frappe fait sonner un court « ping » métallique (un passe-bande autour de 3 kHz) aussi fort que la corde arrive, si bien que la frise est accordée sur la note. L'écart se resserre avec le bouton et s'ouvre de 1/12 par case. Section 4f de `gf_riff_smoke_test`.
- `gf_riff.c` : un couinement est une suite de clics, un par spire du filage, à une cadence fixée par la vitesse de la main, avec un souffle de peau, passé dans un passe-bande autour de 2,5 kHz et mixé avant la résonance du micro. Glissés auto en tire un au hasard quand toutes les touches sont levées après une note frettée sur une corde filée (plus probable après une note longue, au plus un par 0,5 s) ; la vitesse du contrôle Glissé est mesurée sur 64 ms, car un ruban sans fil envoie ses mouvements par paquets toutes les ~32 ms ; un mouvement après une immobilité, un saut ou une chute à 0 (ruban relâché) est muet. Calibré et testé sur un geste capturé sur le ruban d'un Alesis Vortex. Le bruit de doigt levé est un bruit filtré autour de 900 Hz. Bruits de doigts et couinements ont leurs propres générateurs aléatoires : ils ne changent jamais le son du médiator. Section 4g de `gf_riff_smoke_test`.
- `gf_riff.c` : les guitares acoustiques entendent la pente des cordes au chevalet au lieu des micros, à travers le rayonnement de la table (un passe-bas à deux pôles réglé par Timbre) et une banque de 12 à 15 résonateurs, un par mode de caisse (mode d'air vers 100 Hz, table vers 200 Hz, modes de plaque jusqu'à 4,6 kHz), d'après les modèles modaux de Karjalainen et Smith ; Caisse garde le niveau constant. Chaque guitare a ses propres cordes (raideur, décroissance, brillance, glissement de hauteur, cordes filées) et un larsen à moitié moins fort ; un plafond doux à -3 dBFS rattrape la crête d'une attaque forte au chevalet. Spectres calés sur la Studio FG460s et une guitare nylon GM. Sur la folk, la boucle de chaque corde a un filtre de pertes pôle-zéro ajusté sur la décroissance harmonique par harmonique de la FG460s, mesurée note par note et regroupée par corde ; ses deux plans de vibration battent et s'éteignent comme mesuré (battements plus lents, second plan plus léger, frappé avec une inclinaison tirée à chaque attaque pour que chaque harmonique batte à sa propre profondeur). Son timbre aussi : la table coupe à 16 kHz au lieu de 6,5 kHz, une égalisation (neuf biquads) ajustée sur le spectre moyen d'un corpus de jeu face à la FG460s, une poussée du médiator plus courte et une position plus proche du chevalet, bruits recalés. La raideur de chaque corde et la brillance de l'attaque selon la vélocité y sont mesurées aussi. La classique reçoit le même calage sur la guitare nylon FreePats : décroissance et raideur par corde, une table ouverte de 1,3 à 8 kHz et sa propre égalisation ; jouée aux doigts, elle garde un dixième du clic de décrochage du médiator et un frottement plus grave, son attaque désormais juste sous celle de la FreePats. Le `activeWhen` des groupes accepte une borne `atMost` : la ligne Micros s'estompe sur les acoustiques, la ligne Caisse sur l'électrique. Section 6b de `gf_riff_smoke_test`.
- `gf_riff.c` : Bruits seuls laisse tourner les cordes pour les bruits qui en dépendent (les pings de la frise suivent l'amplitude de la corde) et n'envoie aux micros ou au chevalet que les bruits, les cordes s'effaçant en 20 ms. Chaque guitare dose les bruits de ses cordes ; ceux de la folk sont à 0,47, car son chevalet nu laissait passer le frottement du médiator 6,6 dB plus fort que les micros de l'électrique. Section 6c de `gf_riff_smoke_test`.
- `gf_riff_samples.c` : lit les samples de bruits d'une soundfont (glissés d'accords, bruits de doigts, attaques de médiator par touche de son instrument `Kof_Ws`) hors du thread audio, en coupant et en égalisant les glissés ; Riff les joue sur 12 voix, le contrôle de glissé lisant un glissé à la vitesse du doigt, chacun au niveau RMS du bruit synthétisé qu'il remplace. Le rack charge la banque dès que la FG460s fait partie des soundfonts chargées. La bibliothèque de sons télécharge en flux HTTPS et vérifie la taille et le SHA-256 avant que le fichier ne remplace quoi que ce soit. La section 4h de `gf_riff_smoke_test` écrit sa propre soundfont. Mode HD : la banque lit aussi les zones bouclées à une touche des quatre instruments de notes, en échantillons 16 bits (environ 27 Mo pour la FG460s) ; chaque corde en joue une par un lecteur Hermite qui suit sa hauteur, avec la courbe de vélocité de FluidSynth et la décroissance de 4 dB/s de la soundfont étirée par Sustain, étouffée comme la corde modélisée, et fondue en 5 ms à la re-attaque. Une soundfont sans les couches de la FG460s donne son premier instrument comme couche unique, zones sur plusieurs touches et notes sans boucle comprises ; le pool garde une seconde banque pour la classique (`gfpa_riff_load_classical_bank`).

## [3.6.1] - 2026-11-26

### Corrigé
- F-Droid : la compilation échouait depuis la 3.5.0, l'app y restait en 3.3.0.

## [3.6.0] - 2026-11-26

### Ajouté
- Vos propres effets audio .gfpd traitent maintenant le son : leur graphe tourne en natif, et le panneau prévient s'il ne peut pas être construit.
- Les instruments VST3 reçoivent maintenant le pitch bend, la molette de modulation, l'aftertouch et les autres CC, depuis un contrôleur ou le clavier à l'écran.
- Un fichier .gfpd peut donner ses libellés en plusieurs langues (label: {en: …, fr: …}).
- Vos propres plugins .gfpd restent dans le menu + après un redémarrage, et un projet enregistre une copie de ceux qu'il utilise.
- Générateur de batterie : un réglage Breaks, et des interrupteurs pour le crash après le fill et la montée dynamique (qui fait enfin quelque chose).
- Les touches à l'écran jouent plus fort près de leur bord avant. Préférences > Vélocité des touches permet de fixer une seule force.
- Générateur de batterie : une grille de morceau enchaîne intro, couplets, refrains, breaks et fin en blocs ; chaque style fourni a sa propre fin.
- Format .gfdrum : swing sur les croches (`swing_unit: 8`), grilles sur deux mesures, grilles en triolets et un `kit` par style (balais, TR-808, orchestre...).

### Modifié
- Les nouveaux projets démarrent avec le module Xen éteint : le clavier joue toutes les notes jusqu'à ce que vous choisissiez une gamme, ce qui l'allume. Les projets sauvegardés gardent Xen tel quel.
- Aide réécrite : elle commence par la façon de brancher les modules et des recettes courtes, chacune avec une vidéo du geste sur le site.
- La latence d'overdub passe de « À propos » à la rubrique Sortie Audio des Préférences.
- Générateur de batterie : les 35 styles fournis retravaillés d'après de vraies transcriptions et leurs batteurs de référence ; Celtic Plinn passe en 4/4.

### Corrigé
- Linux : les plugins VST3 jouaient faux quand JACK ou PipeWire tournait à 44,1 kHz ; ils suivent maintenant la fréquence du serveur.
- Windows : le bouton VST3 d'ouverture de la fenêtre du plugin échouait toujours avec un message propre à Linux ; il est masqué en attendant que la fenêtre soit prise en charge.
- Linux : charger un plugin VST3 à plusieurs sorties, comme Surge XT, faisait planter l'app dès que le son démarrait.
- De nombreux panneaux, menus et messages restaient en anglais en français : Mode Jam, panneaux des modules, Vocodeur, Thérémine, Stylophone, VST3, assignations CC, noms et origines des gammes, notifications de l'app.
- Les listes d'assignations CC affichaient des identifiants internes (palm_mute, slot-3) au lieu des noms du module et du paramètre.
- Recharger un fichier .gfpd modifié gardait l'ancienne version jusqu'au redémarrage ; les modules du rack passent maintenant à la nouvelle.
- Un projet utilisant votre propre plugin .gfpd s'ouvrait avec « Plugin not installed » après un redémarrage.
- Le générateur de batterie semblait changer d'avis à chaque mesure : il garde maintenant un groove par phrase, la termine par un fill et lance la suivante sur un crash.
- Générateur de batterie : les patterns sur deux mesures (bossa nova, an dro) démarraient sur leur deuxième mesure après un décompte.
- Générateur de batterie : un .gfdrum chargé disparaissait au redémarrage, et un fichier portant le nom d'un pattern fourni le remplaçait partout.
- Générateur de batterie : tourner un bouton pendant la lecture déclenchait une rafale de coups.
- Générateur de batterie : le décompte Baguettes annonçait toujours 4 coups, quel que soit le pattern.
- Générateur de batterie : la mesure après un fill rejouait le groove par-dessus lui-même, doublant grosse caisse et charleston.
- Générateur de batterie : le curseur Swing ne faisait rien sur la plupart des styles, et Feeling humain était trop discret pour s'entendre (il double maintenant les écarts à droite et fait varier l'énergie).
- Générateur de batterie : après l'ouverture d'un projet, ses réglages ne changeaient plus rien tant que le slot n'était pas recréé.
- Les effets MIDI s'appliquaient dans un ordre différent à l'écran et sur un contrôleur ; les deux suivent maintenant le rack, de haut en bas.
- Un clavier réglé sur Aucune (MIDI seulement) ignorait les effets MIDI sur ses touches à l'écran.
- Les notes envoyées à un effet MIDI sonnaient une seconde fois sur le canal MIDI 1.
- Le Scale Lock de l'harmoniseur ignorait le câble CHORD IN et lisait le canal 1, quel que soit le clavier branché.
- Compresseur : les boutons Threshold et Ratio étaient rangés sous « Gate » ; le groupe s'appelle désormais « Compression ».
- La mesure de latence au casque filaire demandait d'utiliser le haut-parleur ; elle explique maintenant comment mesurer le casque.
- Un casque filaire apparaissait comme « Wired », en anglais, dans le bandeau des répétitions.
- L'import d'un fichier illisible indique maintenant les formats acceptés par l'appareil.
- L'écran d'alignement disait que le tempo se verrouille après une prise ; il dit maintenant ce qui est vraiment bloqué.
- Paquets Linux : la page d'accueil pointait vers une adresse morte, et mpv figurait dans les dépendances sans servir.
- Ouvrir un projet depuis le menu laissait Riff, l'Ampli et tous les autres modules audio bloqués en chargement et muets. Ils se chargent maintenant comme au démarrage.
- Générateur de batterie : Celtic Plinn et Celtic Reel étaient rangés dans Folk au lieu de Celtique.

## [3.5.0] - 2026-11-23

### Ajouté
- **Ampli** : un module d'ampli guitare avec pédale de saturation (overdrive ou distortion), trois réglages d'ampli et trois baffles. Chaque section s'active et se coupe depuis le panneau ou un footswitch CC.
- **Riff** : une guitare électrique modélisée corde par corde. Palm mute, position du médiator, micros, tonalité et sustain agissent sur les cordes qui sonnent et peuvent tous être associés à des CC ; un interrupteur Legato (sur un pad, ou le CC 68 maintenu) ou le legato Overlap (touches jouées en chevauchement) joue hammer-ons et pull-offs, et le palm mute a aussi un mapping on/off pour pad. La pédale de sustain fait sonner les cordes plus longtemps que des notes tenues, et Feedback (larsen) fait monter les cordes tenues vers une harmonique choisie.
- Ampli : chargement d'une **réponse impulsionnelle** (IR) de baffle depuis un fichier `.wav`, ou son retrait. Elle est enregistrée dans le projet. L'écran d'aide indique où en trouver de gratuites.
- Mappings CC : **Valeur neutre au relâchement**, pour les ribbons et touch strips qui retombent à 0 quand on lève le doigt (par exemple 64 pour ramener le pitch bend au centre). Touchez un mapping dans les préférences CC pour la régler.
- Aide, onglet Rack & Câbles : la liste des types de slots couvre désormais tous les modules, groupés comme dans la feuille d'ajout.

### Corrigé
- Jouer fort ne sature plus. Les soundfonts sont recalibrées au niveau des autres instruments (le bouton **Volume** va maintenant de 0 à 2, 1 par défaut ; votre réglage est converti), et toutes les plateformes ont un limiteur de sortie propre : Android n'en avait pas, et celui de Linux et macOS distordait les notes graves.
- Un effet en bypass (Wah, Reverb, Ampli...) se remettait à jouer après un redémarrage de l'appli, alors que son slot l'affichait toujours en bypass.
- Un paramètre de module piloté par un mapping CC fait maintenant bouger son potard sur le panneau ; tourner un autre potard ensuite ne l'annule plus.

### Architecture
- `gf_amp.c`/`.h` : le DSP de l'Ampli. Les saturations de la pédale et du préampli tournent à 2x via un rééchantillonneur IIR demi-bande polyphase, avec un antialiasing par antidérivée du premier ordre ; les réglages de tonalité sont la forme exacte du circuit selon Yeh et Smith, discrétisée par la transformée bilinéaire. `gf_amp_smoke_test` compare la formule à une résolution nodale du circuit et mesure la réjection des images (plus de 130 dB), le repliement en distorsion maximale (26 dB de moins que sans antialiasing), l'absence de clic aux bascules et le coût.
- `gf_convolver.c`/`.h` : convolution sans latence pour les IR de baffle (somme directe sur les 128 premiers échantillons, FFT partitionnée uniforme pour la suite, sur le `gf_fft` commun). L'Ampli prépare chaque IR hors du thread audio pour 44,1/48/88,2/96 kHz, la coupe à 100 ms, l'aligne sur le niveau du 2x12 intégré et la remplace avec un fondu. Nouveaux points d'entrée C `gfpa_dsp_load_ir` et `gfpa_dsp_clear_ir` (l'IR s'estompe avant d'être retirée). Vérifié par `gf_convolver_smoke_test`.
- `gf_riff.c`/`.h` : le DSP de Riff, une corde Karplus-Strong étendue / guide d'onde numérique par corde (retard interpolé de Lagrange, filtre de pertes calculé par note, passe-tout de raideur, deux plans de vibration, glissement de tension, peignes des micros et résonance de la bobine). `gf_riff_smoke_test` mesure la justesse dans le son à trois fréquences d'échantillonnage, les durées de résonance, l'inharmonicité, l'absence de clic aux bends et aux étouffements, l'attribution des cordes et le coût.
- `gfpa_riff.cpp` : Riff passe par un handle DSP GFPA pour ses réglages, dans un pool fixe de quatre guitares jamais libéré, si bien qu'un rendu concurrent de la suppression d'un slot joue du silence. Le MIDI lui parvient par une file sans verrou ; nouveaux points d'entrée C `gfpa_riff_*`. Android passe aux emplacements de bus 104-107 et à 12 sources. Vérifié par `gf_riff_pool_smoke_test`.
- `gf_limiter.c`/`.h` : limiteur maître sans latence à -1 dBFS (attaque instantanée, maintien de 40 ms, relâchement de 200 ms), commun aux sorties JACK, miniaudio et AAudio. Le maintien empêche le gain de bouger entre deux crêtes d'une note grave : sur une surcharge tenue à 41 Hz, la distorsion passe de -19 dB avec l'ancien limiteur à moins de -60 dB. Vérifié par `gf_limiter_smoke_test`.
- Nouvelle dépendance `url_launcher`, pour ouvrir les liens de l'écran d'aide.

## [3.3.0] - 2026-10-04

### Modifié
- **Auto-Wah** devient **Wah**. Les projets existants se chargent tels quels et restent en mode Auto.

### Corrigé
- Répètes : une piste pouvait se taire brièvement au démarrage de la lecture ou lors d'un déplacement du curseur. Le thread worker lisait la position avant d'attendre le verrou qui protège les tampons de pistes ; en entrant, il pouvait donc remplir pour une position que le transport avait déjà dépassée — ce qu'il prenait pour un saut et à quoi il répondait en jetant de l'audio déjà prêt à jouer. Présent depuis l'arrivée du moteur de répétition en 3.0.0.
- Android : l'application n'apparaît plus comme incompatible sur les appareils sans Bluetooth LE ou sans caméra. Les deux sont optionnels.

### Ajouté
- Wah : un mode **Manual**, où un nouveau contrôle **Pedal** balaie le filtre à la place du LFO. À assigner à une pédale d'expression ou à un potard CC dans les préférences CC ; **Mode** peut aussi être assigné à un bouton.
- Répètes : une prise enregistrée avec le clic sortant du haut-parleur du téléphone peut en être débarrassée après coup — **Enlever la fuite du haut-parleur**, dans le menu de la piste. Proposé uniquement quand une référence a été enregistrée à côté de la prise, c'est-à-dire quand l'écoute se faisait sur le haut-parleur. L'original est conservé à côté du résultat en `.raw.wav`, car l'opération retire l'essentiel de la fuite et non la totalité, et c'est au musicien de juger si c'est mieux.

### Architecture
- La FFT radix-2 sort de `gf_phase_vocoder.c` vers `gf_fft.c`/`.h`, pour qu'un effet qui a besoin d'un spectre sans vocodeur de phase puisse la partager. Déplacement pur : la sortie du smoke test du vocodeur est identique au bit près.
- `gf_fft_smoke_test` couvre la transformée seule — aller-retour, spectres connus, convention de signe, linéarité et théorème de convolution.
- `gf_aec.c`/`.h` : suppression hors ligne du haut-parleur du téléphone dans une prise de répétition, à partir de la copie exacte de ce qui a été joué. Mesure le retard par GCC-PHAT, puis parcourt la prise deux fois — une pour apprendre la pièce, une pour appliquer ce qu'elle a appris dès le premier échantillon. Soustraction linéaire seule, sans suppresseur résiduel, ni gate, ni contrôle de gain qui feraient pomper la performance. Exposé à Dart via `gf_aec_render` ; pas encore relié à une préférence.
- `gf_aec_smoke_test` le mesure contre une pièce synthétique : 33 dB de fuite supprimés, une fuite jusqu'à 13 dB sous la performance encore traitée, et les prises sans fuite laissées intactes. Sur une vraie prise de Fold 6, il retire 13,7 dB de fuite du clic.
- Le retard est mesuré par un vote sur six fenêtres réparties sur toute la prise plutôt que sur une seule au début. Le haut-parleur d'un téléphone se couple à son propre micro électriquement autant que par l'air, et ce chemin arrive instantanément — assez fort pendant un décompte pour l'emporter sur le vrai retard acoustique et envoyer l'annuleur chercher au mauvais endroit.
- Le pas d'adaptation est normalisé par l'énergie de référence réellement présente dans la portée du filtre, et non par une moyenne lissée du bloc courant. Un métronome, ce sont des impulsions séparées de silence numérique : quand un clic a traversé le filtre, la moyenne est retombée à zéro, le pas divise par rien, et le filtre diverge. C'est ce qui faisait revenir la première vraie prise en NaN là où un bruit synthétique continu passait.
- Le filtre refuse d'apprendre sur les blocs où le micro est bien plus fort que ce que jouait le haut-parleur. Ce sont les blocs où quelqu'un joue, et s'y adapter revient à expliquer une guitare avec un métronome. Mesuré sur une vraie prise avec un musicien 3 dB au-dessus de la fuite : 0 dB retiré avant, 9,8 dB après.
- `gf_aec_render` prend l'aller-retour que l'appareil a déjà mesuré pour cette sortie et n'utilise la corrélation que pour le confirmer. Trouver le retard dans l'audio seul exige que la fuite se détache de tout le reste, et un musicien à seulement 3 dB au-dessus suffit à la masquer — toute prise réellement jouée était donc refusée.
- Le moteur de répétition peut enregistrer une copie de ce qu'a joué le haut-parleur à côté d'une prise (`gf_reh_set_reference_path`), écrite par le thread worker depuis un ring rempli par le callback de sortie. Les deux fichiers perdent la même compensation de latence en tête, ce qui laisse entre eux un décalage égal au simple aller-retour acoustique plutôt qu'à une valeur négative qu'aucun annuleur d'écho ne peut modéliser.
- Android : un second tap du bus de sortie (`oboe_stream_set_output_tap`) rapporte le mix final *après* la source de monitoring, pour que la référence contienne le métronome et les prises des autres — le plus fort de ce que le micro réentend. Le tap du rack existant rapporte toujours le mix avant eux, inchangé.
- Le lecteur et l'écrivain WAV mono 16 bits sortent de `gf_timestretch.c` vers `gf_wav.c`/`.h` plutôt que d'être dupliqués. Déplacement pur lui aussi, sortie identique au bit près.

## [3.2.2] - 2026-09-29

### Ajouté
- Assignation CC du GF Keyboard : une nouvelle entrée **Select Patch** lie un pad ou un bouton à un patch précis. Choisissez-le par son nom dans une liste déroulante — qui suit la soundfont chargée dans le slot (ou le General MIDI) — puis appuyez sur le pad pour l'apprendre. Chaque pad peut porter un patch différent, et un pad déjà assigné peut changer de patch depuis sa liste sans réapprentissage.
- Les pads de gamme (Xen) de la fenêtre d'assignation CC gagnent la même liste déroulante pour changer la gamme rappelée sur place.

## [3.2.1] - 2026-09-27

### Ajouté
- Android : un avertissement apparaît dans les barres du Rack et des Répètes quand la sortie audio est passée sur un chemin lent, avec un bouton « Rétablir la faible latence » qui la récupère sans redémarrer l'app.

### Corrigé
- macOS : la compilation de `libdart_vst_host.dylib` échouait à la construction en raison de fichiers sources manquants (Autotune, tracker de pitch et harmoniseur) dans la configuration CMake native.

### Architecture
- Le chemin AAudio et ses verrous de dégradation sont lisibles depuis Dart (`oboe_stream_get_latency_status`) et réarmables à la demande (`oboe_stream_clear_latency_latches`) ; `g_exclusiveDenied` devient atomique.

## [3.2.0] - 2026-09-17

### Ajouté
- Android : **Sortie USB directe** optionnelle (Préférences › Sortie audio) pour jouer via un DAC USB qu'Android abandonne quand un micro USB est aussi branché. Désactivée par défaut, avec une explication intégrée.
- Android : Live Input se coupe quand le micro du téléphone ferait un larsen dans son haut-parleur, avec un bouton « Réactiver quand même ».
- Android : débrancher le micro choisi arrête l'entrée au lieu de basculer sur le micro du téléphone ; le rebrancher le resélectionne.

### Corrigé
- Le choix de périphérique de Live Input n'avait aucun effet ; le module affiche l'entrée choisie dans les Préférences et suit les branchements.
- Démo web : le clavier, les rythmes de batterie et le métronome étaient muets ; ils rejouent.

### Modifié
- Démo web : les modules qui nécessitent les applis (effets audio, vocodeur, looper audio, Live Input) sont affichés grisés avec un badge « Applis uniquement ».

### Architecture
- Android : le bus de sortie peut être cadencé par un streamer USB natif (`usb_direct_output_android.cpp`) au lieu d'AAudio ; lecture des descripteurs UAC1 et empaquetage PCM dans `native_audio/gf_uac.c`, couverts par `gf_uac_smoke_test`.

## [3.1.0] - 2026-09-14

### Ajouté
- Un mappage CC peut maintenant viser le pitch bend — un ruban ou un potentiomètre fait varier la hauteur au lieu de n'envoyer qu'un contrôleur.
- **Autotune** : un effet audio qui colle la voix sur les notes d'une tonalité et d'une gamme, de la retouche discrète au robot. Branchez-y Live Input et chantez.
- Réglages de l'Autotune : Strength, vitesse de Retune, Humanize, Flex-Tune, Transpose et Mix ; un câble de gamme venant de Xen ou de Jam Mode remplace sa propre tonalité et sa gamme.
- L'Autotune affiche la note chantée, son écart en cents et la note vers laquelle il la tire.

### Corrigé
- Sur un appareil à 44,1 kHz, le Scale Lock de l'Audio Harmonizer choisissait de mauvaises notes, et delay, wah, chorus, compresseur et EQ étaient faux de 9 %.

### Architecture
- Les backends audio publient leur fréquence d'échantillonnage réelle (`gfpa_set_sample_rate`) ; les effets GFPA la suivent, sans allocation.
- `gf_autotune` : correction de hauteur sur une ligne à retard synchronisée sur la période, quelques ms de latence. Smoke test : `scripts/run_smoke_tests.sh autotune`.
- Les effets GFPA peuvent publier des valeurs pour leur panneau (`gfpa_dsp_get_readout`) ; les paramètres `.gfpd` gagnent `display: value`.

## [3.0.1] - 2026-09-10

### Ajouté
- Une piste peut s'enregistrer directement depuis le rack — soundfont, plugin VST3, générateur de batterie — sans repasser par la pièce ni latence à compenser.
- Les répétitions et le rack cohabitent dans deux onglets : quittez un morceau pour retoucher un son et retrouvez-le toujours en lecture.
- La vue arrière du rack se referme d'une flèche ou d'un geste retour.
- Les répétitions choisissent leur micro et leur sortie, sans toucher à ceux du rack.

### Corrigé
- Un étalonnage lancé depuis les Paramètres atteint désormais un morceau déjà ouvert. Les prises enregistrées ensuite tombaient jusqu'à un quart de seconde à côté du temps alors que l'étalonnage, lui, était juste.
- Le clic ne reste plus au tempo du morceau précédent, ce qui taillait les prises à un tempo qui n'était pas le leur et les faisait rejouer trop vite.
- Réglage de tempo : les verrous s'affichent sous le tempo qu'ils concernent et non sous le décompte, qui reste modifiable ; un tempo donné par un enregistrement n'affiche plus de slider.
- Le compteur de mesures ne passe plus sur deux lignes au-delà de la dixième, ce qui déplaçait le bouton d'enregistrement sous un doigt déjà parti vers stop.

### Architecture
- Le moteur de répétition et la sonde de latence sont rendus sur le périphérique audio du rack, sur toutes les plateformes, au lieu d'un second périphérique à eux — une seule horloge partout.

## [3.0.0] - 2026-09-08

### Ajouté
- **Répétitions** : un nouvel onglet où un groupe travaille un morceau ensemble. Chacun enregistre sa partie sur un clic commun, depuis son téléphone.
- Les prises tombent sur le temps : l'application mesure l'aller-retour de votre appareil et recale chaque prise d'autant — séparément pour le haut-parleur, un casque filaire et chaque casque Bluetooth.
- Jouez sur un enregistrement : importez un MP3, FLAC ou WAV (plus M4A, AAC et le son d'une vidéo sur Android), tapez le tempo, et calez la grille sur la forme d'onde guidée par les traits de temps.
- Vitesse de travail : ralentissez un morceau jusqu'à 50 % pour bosser un passage, sans que la hauteur baisse.
- Une grille d'accords : écrivez la forme mesure par mesure, jusqu'à quatre accords par mesure, et la mesure en cours s'allume.
- Un classeur de partitions partagé : ajoutez un PDF ou la photo d'une page, et tout le groupe en reçoit une copie.
- Les parties se synchronisent d'appareil à appareil en Wi-Fi, chiffrées, sans serveur ni compte. Scannez un code une fois ; ensuite l'application retrouve les autres toute seule.
- Vous enregistrez vos parties et celles de personne d'autre, et vous pouvez les refaire ou les supprimer autant que vous voulez.
- Un décompte avant l'enregistrement et avant la lecture, réglable par morceau.
- Une pastille indique qui est connecté, et un avertissement empêche de partir avant que sa partie soit arrivée aux autres.
- Une page Répétitions dans le guide, avec la marche à suivre pour réunir tout le monde sur un même réseau quand la salle n'a pas de Wi-Fi.

## [2.18.0] - 2026-09-04

### Ajouté
- Harmonizer (MIDI FX) : deux voix d'harmonie supplémentaires le portent à quatre, et un sélecteur Voices règle combien en jouent — la même structure que l'Audio Harmonizer.
- Les deux harmonizers nomment l'intervalle de chaque voix : le nombre de demi-tons signé, avec l'intervalle écrit en toutes lettres en dessous (`+7 st` / `Quinte juste`), et le tout avec sa direction en touchant l'affichage.
- 12 styles pour le générateur de batterie, soit plus de la moitié de la bibliothèque existante en plus : techno et electro ; dub ; R&B ; maqsoum et baladi arabes ; karşılama turc en 9/8 et çiftetelli ; shesh-o-hasht persan en 6/8 ; teental et bhangra indiens ; taiko japonais et luogu chinois.
- Les patterns orientaux sont conçus pour aller avec les gammes du module Xen — maqsoum sur Rast, karşılama sur Hicaz, teental sur Yaman — et chaque fichier documente quel instrument General MIDI remplace le darbouka, le tabla, le dhol ou le taiko pour lequel il a été écrit.

### Modifié
- Les deux harmoniseurs : une prise **CHORD IN**. Reliez le CHORD OUT d'un clavier et l'accord joué écrit les intervalles des voix — les notes au-dessus de la plus grave deviennent les voix, donc do-mi-sol règle deux voix à +4 et +7, et la forme sous la main est la forme de l'harmonie. Il règle les commandes au lieu de les confisquer : les rangées affichent ce que l'accord a demandé, restent modifiables, et gardent leurs valeurs quand on relâche les touches.
- Audio Harmonizer : **Scale Lock**. Activé, l'intervalle de chaque voix se plie à la note la plus proche de la gamme verrouillée par le module Xen (ou par le mode Jam), au lieu de conserver un nombre de demi-tons fixe. Une tierce au-dessus vaut quatre demi-tons sur do majeur et trois sur ré mineur — sans cela l'harmonie est fausse dès que l'accord bouge. Désactivé par défaut : l'intervalle fixe est ce que le module faisait jusqu'ici.
- Vocodeur : le quatrième mode devient **Harmonie** et fait tourner le moteur de l'Audio Harmonizer sur un flux micro continu et non filtré. Chantez, tenez un accord, et il revient dans votre propre voix — les touches tenues transposent le micro en direct, et le banc de filtres est court-circuité : une porteuse qui *est* déjà la voix n'a rien à y gagner. Il remplace le rééchantillonneur en boucle qui capturait un instant de la voix et le rejouait à la hauteur de chaque touche, ce qui tenait la note mais perdait chaque mot et chaque inflexion. L'indice de mode 3 est inchangé : les projets enregistrés basculent sur le nouvel algorithme.
- Les deux harmonizers : l'intervalle d'une voix se règle sur une réglette de demi-tons plutôt qu'au potentiomètre. La position du curseur sur la règle est l'intervalle, les quatre réglettes partagent la même échelle — l'empilement des curseurs dessine l'accord — et les boutons pas-à-pas de part et d'autre tombent sur le demi-ton exact au lieu d'exiger un glissement de 150 px sur quatre octaves. Sur téléphone, l'affichage passe sous la réglette pour lui laisser toute la largeur de la ligne.
- Audio Harmonizer : une ligne par voix, portant ensemble son intervalle et son niveau. Ils occupaient auparavant deux groupes distincts — la hauteur de V1 était à quatre contrôles de son niveau — et le Dry/Wet débordait du bord droit du panneau.
- Les deux harmonizers : les voix au-delà du réglage Voices sont grisées. Quatre contrôles de voix allumés pour deux voix réellement audibles, c'était le panneau qui se contredisait.

### Corrigé
- L'écran rack pouvait déclencher une erreur de mise en page à l'ouverture d'un écran ayant son propre bouton d'action.
- Android : l'application pouvait rester définitivement muette alors que toutes les autres applications du téléphone jouaient normalement — plus aucune sortie casque avant un redémarrage, ce qui n'est pas une solution en pleine session. Le descripteur du flux de sortie était manipulé depuis trois endroits sans aucune coordination : Dart, le fil de récupération d'erreur AAudio et le changement de périphérique de sortie. Deux d'entre eux pouvaient fermer le même descripteur, ou l'un fermer celui que l'autre venait de remplacer ; une double fermeture corrompt le client AAudio du processus et toute ouverture ultérieure renvoie NO_SERVICE. L'ouverture, la fermeture et le redémarrage du flux sont désormais sérialisés.
- Android : l'interface se figeait plusieurs secondes au branchement ou débranchement du casque, ou lors d'un changement de volume. Tous passent par le changement de périphérique de sortie, qui redémarrait le flux audio **sur le fil appelant** — or l'ouverture d'un flux AAudio peut bloquer plusieurs secondes le temps que la plateforme reconstruise le routage. Le redémarrage s'effectue désormais hors du fil appelant.
- Android : une boîte de dialogue « Terminer l'action avec… » pouvait s'ouvrir par-dessus l'application pendant le jeu, après quoi une autre application musicale se mettait à jouer par-dessus la performance. GrooveForge ne revendiquait pas les touches de transport : une touche média — un dongle USB-C envoie un appui sans jamais envoyer le relâchement, et Android la répète alors vingt fois par seconde — retombait sur le système, qui la propose à toutes les applications média installées. GrooveForge tient désormais la media session tant qu'il est à l'écran et jette ces touches.
- Android : GrooveForge prend maintenant le focus audio, donc les autres lecteurs s'arrêtent au lieu de se mélanger aux retours — le vieux problème de l'application musicale qui démarre dès qu'on branche un jack. C'est aussi ce qui fait que les touches de transport ci-dessus arrivent jusqu'à GrooveForge : la plateforme les route en grande partie selon qui détient le focus.
- Android : brancher un DAC USB-C pouvait couper le son de toutes les applications du téléphone jusqu'au redémarrage — la touche média bloquée ci-dessus en était la cause, chaque répétition remuant le routage audio, et créer un patch audio pour un flux low-latency (MMAP) sur une sortie USB fait carrément planter le serveur audio de cet appareil (un bug d'ordre de verrous dans son compteur de dose sonore, livré en assertion fatale). Capturer les touches règle les deux, et les 4 ms du chemin rapide sont conservées ; en filet de sécurité, un flux qui meurt à répétition dans les deux secondes suivant son ouverture bascule sur le chemin mixeur plus lent au lieu de boucler indéfiniment.
- Android : un flux de sortie qui ne parvenait pas à se rouvrir restait mort jusqu'à la fin de la session, l'application muette tant qu'on ne la relançait pas. Un chien de garde réessaie désormais toutes les quelques secondes jusqu'au retour du flux.
- Android : la récupération d'un flux déconnecté fait une seule tentative, après avoir laissé le routage se stabiliser, au lieu de six tentatives espacées. Chaque tentative ouvre deux fois, en exclusif puis en partagé : réessayer transformait un changement de routage en une douzaine d'ouvertures en trois secondes, ce qui maintenait le service audio en NO_SERVICE et laissait le flux coupé bien plus longtemps que si l'on n'avait rien fait.
- Audio Harmonizer : grésillement important, surtout sur Android. Deux causes — les voix vers l'aigu étaient resynthétisées avec un recouvrement de trames insuffisant, imposant un trémolo à l'harmonie (4 dB à l'octave supérieure, 16 dB à deux octaves), et sur Android le DSP était compilé sans optimisation, manquant purement et simplement l'échéance du callback audio.
- Audio Harmonizer : chaque intervalle sortait à un niveau différent, l'octave inférieure dépassant d'environ 8 dB une tierce supérieure. Les voix conservent désormais un gain unitaire quel que soit l'intervalle.
- Audio Harmonizer : les voix vers l'aigu produisaient du repliement, l'aigu revenant en sifflement inharmonique à seulement 6 dB sous le signal. Un filtre passe-bas placé avant la transposition le ramène 20 dB plus bas.
- Audio Looper : un clip synchronisé au tempo changeait de niveau avec le tempo, environ 6 dB plus fort à mi-vitesse et 6 dB plus faible au double. Le niveau est désormais constant quel que soit l'étirement. Même cause que les niveaux par intervalle de l'harmonizer.
- Audio Harmonizer : trois ou quatre voix poussaient la sortie au-delà du niveau maximal et le périphérique audio l'écrêtait brutalement — un grésillement d'autant plus marqué que les voix étaient nombreuses. Les voix d'harmonie sont des copies transposées d'un même signal : leurs crêtes s'alignent et la somme approche la somme arithmétique des mix, soit 2,4x l'entrée avec les réglages par défaut, sans rien en aval pour atténuer. Le trajet wet est désormais plafonné à l'unité, et ajouter des voix redistribue le niveau au lieu de l'augmenter.
- Android : le flux audio tournait au tampon minimal, deux salves (4 ms sur un téléphone récent), sans jamais s'adapter. Le moindre vol de CPU coûtait un callback entier et produisait un clic. Le tampon grandit désormais d'une salve à la fois, uniquement en réponse à des sous-alimentations réellement survenues et jusqu'à un plafond de huit salves : un appareil qui ne bronche pas conserve la latence la plus basse possible.
- Android : les effets pouvaient déborder leurs tampons de travail sur tout appareil dont le callback audio délivre plus de 512 trames. Ils sont dimensionnés pour le plafond de 4096 trames auquel le callback se limite réellement.
- Générateur de batterie : les quatre patterns marqués `feel: swing_soft` (Afrobeat, Country, Second Line, Fanfare festive) jouaient parfaitement droit. Le parseur ne connaissait que `swing_light`, si bien que l'orthographe utilisée par tous les fichiers fournis et par le guide du format retombait sur l'absence de swing.
- Générateur de batterie : le fill de timbales du cha-cha n'avait pas sa timbale grave, que le fichier utilisait sans l'avoir déclarée. Un nouveau test vérifie sur tous les patterns fournis l'absence d'instrument non déclaré et la longueur des grilles de pas par rapport à la résolution — deux erreurs que le parseur ignore en silence.

### Architecture
- Le host suit désormais les notes tenues via un notifier appartenant au moteur audio, et non via celui de chaque canal. Charger un projet *remplace* les objets d'état par canal, ce qui orphelinait en silence tout listener attaché à leur création — le moteur continuait d'annoncer les notes sans que personne ne les entende, si bien que CHORD IN et Scale Lock ne faisaient rien sur un projet enregistré tout en marchant sur un rack neuf.
- Le câble `chordOut → chordIn` existait déjà pour le mode Jam et Xen ; l'harmonizer s'y enregistre comme un suiveur de plus, sans rien ajouter au système de patch.
- Android : le périphérique de capture micro journalise désormais la fréquence d'échantillonnage réellement accordée. Tout ce qui suit lit le tampon micro en supposant 48 kHz : un périphérique tournant à une autre fréquence le vide ou le remplit à un rythme constant — audible comme un son qui se coupe à intervalle régulier, sans rien dans les journaux pour l'expliquer.
- `gf_pitch` est un nouveau détecteur de hauteur monophonique partagé, nécessaire parce que le Scale Lock doit savoir quelle note est chantée avant de pouvoir aligner une harmonie sur une gamme — un harmonizer MIDI reçoit la note, un harmonizer audio non. Il utilise la différence normalisée à moyenne cumulée de YIN plutôt qu'une autocorrélation simple : la corrélation note une période doublée aussi bien que la vraie, et la moitié des hauteurs testées revenaient une ou deux octaves trop bas. Mesuré sur des voix de synthèse dont le fondamental est délibérément plus faible que les harmoniques, il situe chaque hauteur, du mi grave de guitare au mi5 de soprano, à moins de 3,3 cents.
- Le Scale Lock lit les mêmes `validPitchClasses` par canal que le piano virtuel et l'Harmonizer MIDI : il suit donc Xen ou le mode Jam sans plomberie séparée. La gamme suivie se choisit au câble : l'Audio Harmonizer reçoit la même prise **SCALE IN** que le clavier et le vocodeur, si bien que relier le SCALE OUT d'un module Xen désigne exactement le module qui s'applique — sans ambiguïté avec plusieurs modules Xen dans le rack. Le SCALE OUT du mode Jam se câble de la même façon. Un effet audio n'a pas de canal MIDI d'où déduire une gamme, et sans câble l'harmonizer reste chromatique : le Scale Lock ne fait alors rien. La gamme parvient au DSP sous forme de `scale_mask`, volontairement absent des paramètres du descripteur : c'est un état de l'hôte, et l'enregistrer rouvrirait un morceau verrouillé sur la gamme active au moment de la sauvegarde.
- Le mode Harmonie du vocodeur lit le micro via son propre curseur progressif, comme le module Live Input, au lieu de l'instantané « les N derniers échantillons » qu'utilisent les modes à banc de filtres. L'instantané convient à un modulateur mais pas à un vocodeur de phase : le callback de rendu réclame 96 trames quand le périphérique de capture en écrit 256, si bien que l'écrivain ne bouge pas à la plupart des appels et que les mêmes échantillons étaient relus deux ou trois fois avant un saut de 256. Mesuré sur une voix de synthèse au timing réel d'Android, cela produisait plus de bruit inharmonique que de signal (166 %, et 369 % avec un micro faible) contre 0,9 % désormais, avec un signal utile 87 fois plus fort.
- Le mode Harmonie évite aussi deux traitements que les modes à banc de filtres appliquent au micro, et un troisième à la sortie : le passe-haut partagé à ~380 Hz (adapté à un modulateur, mais qui retire le fondamental du chant), la porte de bruit échantillon par échantillon (qui met à zéro des échantillons isolés et crée donc un plat à chaque passage par zéro), et `soft_clip` (un waveshaper, ~7 % d'harmonique 3 sur une crête de 0,9, nécessaire aux modes porteurs forts mais pas à un moteur qui se plafonne déjà à l'unité). Il utilise à la place un bloqueur de continu à 8 Hz, une porte à suivi d'enveloppe et un simple écrêtage.
- Le moteur de traitement de l'harmonizer est déplacé dans `gf_harmony` — les vocodeurs de phase, la mise en réserve de latence qui permet à un vocodeur quantifié par trames de remplir des blocs audio entiers, l'étage de marge de crête et le redémarrage par voix. L'effet Audio Harmonizer et le mode Harmonie du vocodeur partagent désormais cette unique implémentation ; le test de fumée confirme que la sortie de l'effet est inchangée après le déplacement.
- Les noms de modes du vocodeur passent par `AppLocalizations` au lieu d'être des littéraux anglais dans le widget.
- `gf_harmonizer_smoke_test` fait passer de l'audio réel dans l'insert de l'harmonizer et vérifie la marge de crête, la continuité des blocs à toutes les tailles de salve qu'un appareil peut fournir, la régularité du gain sur toute la plage d'intervalles, et qu'une voix re-transposée à chaque bloc — la façon dont le mode Harmonie du vocodeur le pilote — ne hoquette pas. Lancé par `scripts/run_smoke_tests.sh`. Face à la 2.17.4, il échoue à trois de ses quatre contrôles — aucun n'était visible depuis la suite Dart.
- `gfpa_dsp.h` déclarait `bool` sans inclure `<stdbool.h>` : aucune unité de compilation C ne pouvait l'inclure. Corrigé ; le nouveau test de fumée est le premier consommateur C.
- Le vocodeur de phase raccourcit le pas que le facteur d'étirement impose — le pas d'analyse à l'étirement, le pas de synthèse à la compression — de sorte que les deux recouvrements restent à 4x ou mieux à tous les rapports. C'est le recouvrement de synthèse qui conditionne le gain de l'overlap-add, et qui causait le trémolo.
- Le verrouillage de phase applique une seule multiplication complexe par bin sur la région de chaque pic spectral ; la trigonométrie par trame dépend donc du nombre de pics et non de la taille de la FFT.
- Les voix de l'harmonizer accumulent deux quanta de production du vocodeur avant de démarrer, et coupent le surplus à cet instant : chaque callback audio reçoit un bloc entier pour un coût en latence indépendant de la taille de bloc du périphérique audio.
- Les voix au-delà du réglage Voices, ou dont le mix est à zéro, sont ignorées au lieu de faire tourner leur vocodeur dans le vide.
- La spécification UI des `.gfpd` gagne une disposition `lanes` (une ligne horizontale par groupe, empilées), un type de contrôle `interval` et `activeWhen: { param, atLeast }` pour griser un groupe. Ces trois ajouts sont génériques : tout futur plugin à voix ou bandes parallèles en bénéficie sans widget dédié.
- Le DSP natif est compilé en -O2 sur toutes les plateformes, y compris en debug. La configuration debug de Flutter compile le code natif sans optimisation ; mesuré sur un Galaxy Z Fold 6, quatre voix d'harmonie occupaient alors 101 à 219 % de l'échéance du callback audio, contre 8 à 16 % une fois optimisé.

## [2.17.4] - 2026-09-04

### Ajouté
- 43 gammes de plus, doublant le catalogue à 92. Dastgāh persan, heptatonique égal thaï, qenet éthiopiens, amadinda ougandais, chant byzantin et hardingfele arrivent en nouvelles familles ; maqam, raga, Extrême-Orient et gamelan s'étoffent.
- Les EDO microtonales des groupes actuels : 13, 15, 16, 17 et 22, plus le décatonique de Blackwood, le Lambda de Bohlen-Pierce, les alpha, beta et gamma non octaviantes de Wendy Carlos, et la série sous-harmonique.

### Modifié
- Panneau Xen : sur téléphone, le sélecteur de famille est un menu déroulant ; onze familles se repliaient sur cinq ou six rangées d'onglets et repoussaient les gammes hors de l'écran.
- Panneau Xen : le sélecteur de famille et la grille de gammes sont étiquetés, et l'instruction du geste est à côté des gammes au lieu d'être en dessous.

### Architecture
- CI Android : le workflow de release récupère désormais les sous-modules git. Sans eux, les sources de FluidSynth sont absentes et la configuration CMake du build NDK échoue.
- CI Android : Flutter figé en 3.41.6 pour correspondre au pubspec.lock versionné ; le pin 3.41.2 précédent résolvait d'autres paquets fournis par le SDK et cassait les builds verrouillés.
- Android : les APK par ABI utilisent désormais le schéma de version code de F-Droid (versionCode * 10 + indice d'ABI) au lieu de celui de Flutter. L'APK universel conserve son version code simple.

## [2.17.3] - 2026-09-03

### Modifié
- Guide : sections ajoutées pour la Thérémine et le Stylophone, le Générateur de batterie, les loopers et les MIDI FX.
- Guide : la barre d'onglets ne montre plus que les icônes. Les cinq libellés n'ont jamais tenu dans la fenêtre et étaient tronqués à trois lettres ; chaque icône porte désormais son libellé en infobulle.

### Corrigé
- Plus aucun son lorsqu'une autre application occupait le flux audio exclusif à faible latence. Le flux échouait à démarrer sans nouvelle tentative, et plus rien n'était rendu jusqu'au redémarrage de l'application ; il bascule désormais sur un flux partagé.
- Une gamme microtonale restaurée au démarrage calait bien les notes sur la gamme mais les jouait en tempérament égal, l'accordage n'étant jamais envoyé au synthé créé après la restauration du rack.
- Guide : le titre débordait de la fenêtre en français, et dans toute langue dont la traduction est plus longue que l'anglais.
- Les en-têtes de rack affichaient le dernier segment de l'identifiant pour chaque module .gfpd — « harmonizer », « reverb », « eq », « wah » — au lieu du nom déclaré par le descripteur.

### Architecture
- Android : FluidSynth est compilé depuis les sources via un sous-module git figé (osal=cpp11, sans GLib) au lieu d'embarquer ~90 Mo de bibliothèques précompilées. L'APK de release perd environ 26 Mio.
- Android : les builds par ABI (--split-per-abi) écrivaient les trois sorties sous le même nom de fichier ; elles s'écrasaient et chaque APK « split » contenait donc la même unique ABI. Le nom de fichier porte désormais l'ABI ; chaque APK pèse environ 30 Mio contre 70 Mio pour l'universel.

## [2.17.2] - 2026-09-03

### Modifié
- Rack par défaut : un clavier piloté par un module Xen, à la place du montage à deux claviers avec Jam Mode. Le Jam Mode reste disponible ; les projets existants ne sont pas touchés.
- Guide : section Xen et jacks d'accordage turquoise ajoutés, recommandation du double clavier retirée.
- Panneau Xen : les onglets de famille sont des libellés soulignés plutôt que des boutons, les rangées de familles et de toniques se replient au lieu de sortir de l'écran sur téléphone, et Expérimental et Mes gammes passent en fin de liste.

### Corrigé
- Le bouton on/off de Xen et son CC de bypass n'avaient aucun effet.
- Le panneau « quoi de neuf » du guide n'affichait rien pour une version sans section Ajouté, et se rabattait sur deux puces codées en dur non traduites.

### Architecture
- Effacer l'accordage d'un canal n'appelle plus le synthé quand il n'y a rien à effacer.

## [2.17.1] - 2026-09-01

### Ajouté
- Associer une gamme par pad matériel, depuis le bouton CC du module — plusieurs pads, plusieurs gammes, chacun sautant directement à la sienne. Le mode de mapping existait mais était masqué dans le dialogue d'assignation rapide.
- « Gamme suivante » avance dans la famille courante au lieu de tout le catalogue.

### Architecture
- Le dialogue d'assignation CC gère un mapping par valeur, défile, et s'adapte à la taille de l'écran.

## [2.17.0] - 2026-09-01

### Ajouté
- **Xen — un nouveau module d'effets MIDI pour le verrouillage de gamme et le réaccordage microtonal.** C'est la synthèse de deux choses que GrooveForge faisait déjà séparément : le Jam Mode verrouille un clavier sur une gamme, Microtone atteint les hauteurs entre les touches. Xen fait les deux depuis un seul module, sans avoir besoin d'un second clavier pour lui dire quelle est l'harmonie. Tenez une note, appuyez sur une gamme : la note tenue devient la tonique, le clavier se verrouille sur la gamme construite dessus, et — pour les gammes qui ne sont pas tempérées — les touches qu'elle utilise sont réaccordées pour sonner comme la tradition l'entend et non comme un piano l'approxime. Contrairement à la détection par note de basse du Jam Mode, qui redérive la fondamentale en continu depuis un clavier maître, une tonique fixée ne bouge plus jusqu'au geste suivant : c'est la différence entre accompagner l'harmonie d'un autre et choisir la sienne.
- **43 gammes réparties en sept familles**, chacune accompagnée de la provenance de ses valeurs d'accordage. Modes, pentatoniques et blues occidentaux ; maqamat arabes et makam Rast turc dans le système à 53 commas d'Arel-Ezgi-Uzdilek ; ragas de l'Inde du Nord en intonation juste ; gammes chinoises, japonaises et coréennes ; l'échelle quasi-juste du chanter de la cornemuse écossaise ; slendro et pelog javanais ; et les tempéraments historiques (juste, pythagoricien, mésotonique 1/4 de comma, Werckmeister III). Là où une tradition n'a pas d'accordage de référence unique — le gamelan avant tout — le module le dit, plutôt que de présenter une moyenne comme un standard.
- **Le réaccordage est polyphonique.** Le plugin Microtone existant plie la hauteur, et le pitch-bend MIDI est par canal : une seule note microtonale peut donc sonner à la fois. Xen réaccorde chaque touche indépendamment via le support du MIDI Tuning Standard de FluidSynth, si bien qu'un accord entier peut tenir un tempérament non égal : un accord de maqam Rast sort avec une tierce abaissée d'un quart de ton sur une fondamentale et une quinte intactes. Disponible sur bureau et Android ; les instruments VST3 n'ont pas d'équivalent et sont ignorés.
- **Snap et tune sont deux étages distincts**, activables séparément et dotés chacun de son jack en face arrière. Vouloir la disposition de touches d'un maqam sans ses quarts de ton — pour rester juste avec un groupe à hauteur fixe — ou son intonation sur tout le clavier chromatique sont deux vrais choix musicaux, pas des cas dégénérés. Deux câbles font que le patch montre lui-même lequel est en jeu : `scaleOut` violet pour le verrou, `tuningOut` turquoise pour l'accordage.
- **Une rangée de pads peut le piloter.** Le nouveau mode de mapping CC `direct` associe un pad matériel à une gamme précise : une grille de pads devient une grille de boutons de rappel — pad 1 pour le maqam Rast, pad 2 pour le raga Yaman, pad 3 pour le slendro — au lieu d'un seul bouton qui avance dans 43 gammes. `snap` et `tune` sont aussi mappables séparément : couper le verrouillage en plein solo tout en gardant l'intonation du maqam est un geste de jeu, pas un réglage. Les gammes sont stockées par nom, de sorte qu'un mapping continue de désigner la même gamme quand le catalogue s'agrandit.
- **Le piano virtuel montre le désaccordage.** Les touches réaccordées reçoivent une bande turquoise et leur valeur en cents ; les touches hors gamme sont grisées comme sous le Jam Mode. Sur la tonique Do, le maqam Rast utilise exactement les touches blanches de do majeur — sans les marqueurs, ses quarts de ton sont audibles mais invisibles, l'état le plus difficile à suivre quand on joue.
- **Gammes expérimentales et éditeur de gammes.** Le catalogue gagne une famille d'accordages construits — 24-EDO (le système de quarts de ton des guitares refrettées de King Gizzard), 19-EDO, 31-EDO, Bohlen-Pierce, harmoniques 8-16, et un amas de quarts de ton — et un onglet « Mes gammes » où le musicien construit les siennes. La liste de degrés de l'éditeur n'a pas de longueur fixe, ce qui rend les deux formes atteignables : un sous-ensemble qui tient dans une octave sur la disposition clavier familière, ou une division qui étale une octave sur dix-neuf ou vingt-quatre touches réelles.
- **Muter un degré, distinct de le retirer.** Un degré muté sonne toujours et garde son propre accordage ; c'est seulement le snap qui cesse de le considérer comme destination. C'est ainsi qu'on ajoute un quart de ton à une gamme blues comme couleur sur laquelle s'appuyer en solo, sans que toutes les notes voisines y soient tirées. Retirer le degré, à l'inverse, laisse la touche chromatique et hors gamme.
- **Import et export de gammes.** Scala `.scl` dans les deux sens — le format d'échange du monde microtonal, qui ouvre l'archive publique de plusieurs milliers d'accordages — plus le JSON propre à GrooveForge pour un aller-retour fidèle. Toutes les hauteurs survivent exactement à un aller-retour `.scl`, mais pas la disposition clavier : le format ne sait pas dire à quelle touche appartient un degré, donc une gamme qui entasse plusieurs degrés dans un demi-ton revient en disposition linéaire, au son identique et au doigté différent.
- Les gammes custom sont stockées à deux endroits volontairement : dans la bibliothèque de l'app pour être disponibles dans tous les projets, et intégralement dans le `.gf` qui en utilise une, pour qu'un projet ouvert sur une machine qui n'a jamais vu cette gamme la joue correctement.

### Architecture
- **Modèle de gammes et d'accordage** (`GFScale`, `GFScaleDegree`, `GFScaleLibrary` dans `grooveforge_plugin_api`). Une gamme est une liste de degrés portant chacun deux informations indépendantes : sur quelle touche du clavier le degré se pose, et de combien de cents cette touche doit sonner à côté du tempérament égal. C'est cette séparation qui permet à une seule structure de décrire une gamme majeure ordinaire, un maqam arabe à quarts de ton, un raga indien en intonation juste et un tempérament historique complet. Le slendro utilise une disposition linéaire distincte, un pas de 240 cents ne correspondant à aucune touche de piano.
- **Réaccordage microtonal dans le synthé natif** — `keyboard_set_key_tuning()` / `keyboard_clear_tuning()` dans `keyboard_synth.c`, avec `gf_native_set_key_tuning()` / `gf_native_clear_tuning()` comme équivalents Android et les liaisons FFI des deux côtés. Une table de 128 écarts en cents, appliquée par canal MIDI, qui réaccorde aussi les voix déjà en train de sonner — un changement de gamme sous un accord tenu s'entend donc immédiatement. `AudioEngine.applyChannelTuning()` / `reapplyChannelTunings()` l'installent, en ignorant les canaux qui ne peuvent pas être réaccordés ainsi (VST3, et les oscillateurs natifs stylophone/thérémine, dont la hauteur est calculée en Hz avant d'atteindre un synthé). Les accordages sont réinstallés après chaque chargement de SoundFont, car en charger un avec le flag de reset de FluidSynth efface les affectations d'accordage par canal — sans cela, un maqam repasserait silencieusement en tempérament égal sans rien pour l'expliquer.
- `RackState` conserve un `GFXenPlugin` vivant par slot Xen et ne publie au moteur que le *résultat* : classes de hauteur autorisées, écarts en cents et tonique, par canal. Toute la connaissance musicale reste dans `GFScale`. Le Jam Mode avait fait l'inverse — ses tables d'intervalles ont été recopiées dans `audio_engine.dart` sous un commentaire demandant aux lecteurs futurs de maintenir les deux copies à la main — et c'est cette duplication qu'on évite ici. Le verrou de Xen est prioritaire sur le verrouillage par canal et sur le Jam Mode, sa fondamentale venant d'un geste explicite du musicien plutôt que d'un détecteur d'accords.
- Xen mémorise, par canal MIDI, la hauteur sur laquelle chaque touche jouée a été snappée, et relâche les notes à cette hauteur plutôt qu'à celle reçue. Le snapping n'est pas une transposition fixe — la même touche pointe ailleurs après un changement de fondamentale — donc une note tenue pendant un changement de gamme serait sinon relâchée sur une hauteur que rien ne joue, et resterait bloquée indéfiniment.
- `SlotParamTarget` gagne une charge utile `directValue` pour `CcParamMode.direct`, stockée comme identifiant stable et non comme index, et conservée lors d'un échange de slots. Les mappings directs sont anti-rebondis par `(slot, paramètre, valeur)` et non par `(slot, paramètre)` : deux pads liés à deux gammes sont deux intentions, et le second appui ne doit pas être avalé comme un rebond du premier.
- `gf_tuning_smoke_test` (`native_audio/`, hôte uniquement) rend de la vraie sortie FluidSynth et mesure la hauteur obtenue, en vérifiant à la fois qu'une table à −50 cents décale une touche d'un quart de ton exactement, et qu'une table de maqam Rast appliquée à un seul canal abaisse la tierce d'un accord tenu sans toucher à sa fondamentale ni à sa quinte. Sans lui, une compilation de FluidSynth dépourvue du support d'accordage rejouerait toutes les gammes microtonales en tempérament égal, sans erreur nulle part. `scripts/run_smoke_tests.sh` le compile et le lance aux côtés du smoke test du phase vocoder, dans `native_audio/build-smoke/` pour ne pas toucher à l'arbre de build habituel. Volontairement absent de la CI : ces tests se lient au FluidSynth installé sur la machine hôte, donc un échec peut signaler une vraie régression comme une différence d'environnement, et leur sortie mérite d'être lue plutôt que réduite à un code de retour.
- Rien n'a eu besoin de changer pour écrire des fichiers `.scl`. `GFScaleDegree` stocke déjà séparément la touche d'un degré et son écart : leur somme est exactement la distance à la tonique que le format demande. Le seul piège que l'écriture doit respecter est qu'une valeur avec point est en cents alors qu'une valeur sans point est un rapport de fréquences — écrire `1200` au lieu de `1200.000000` serait relu comme le rapport 1200/1, dix octaves plus haut.
- Le contrôle « un degré reste près de sa touche » du catalogue ne s'applique plus qu'aux gammes appartenant à une tradition. C'est la bonne règle là où il y a une notation à respecter, et la mauvaise pour les familles expérimentale et custom, où décrocher une touche d'un demi-ton entier de sa hauteur nominale est tout l'intérêt.
- `GFScaleLibrary` gagne un registre à l'exécution : gammes livrées, enregistrées et importées se résolvent toutes par le même point de recherche — un projet enregistré nomme une gamme par son identifiant et n'a pas à savoir d'où elle vient.
- Les smoke tests hors ligne ne sont plus compilés dans les builds de release desktop. Ce sont des outils de développement construits par nom depuis `scripts/run_smoke_tests.sh`, mais les cibles CMake faisaient partie du build par défaut : chaque release Windows, Linux et macOS payait leur compilation — et une erreur dans une cible réservée aux tests pouvait casser un build de plateforme, ce qui est précisément arrivé : `gf_tuning_smoke_test` demandait `m` à l'éditeur de liens, une vraie bibliothèque sous Unix mais un `m.lib` inexistant sous MSVC. `EXCLUDE_FROM_ALL` rend désormais vrai le commentaire « host-side only » au-dessus de ces cibles, et libm n'est demandée que sous Unix.

### Corrigé
- **Une note jouée après une pause arrivait sans attaque, uniquement à l'écoute via un dongle DAC USB-C.** Ces dongles coupent l'alimentation de leur ampli casque après environ une seconde de silence numérique et la rétablissent avec une rampe de démarrage anti-pop, et le bus AAudio partagé leur envoyait exactement cela : le flux reste ouvert toute la session et se contente d'écrire des zéros entre les notes. Le haut-parleur du téléphone n'a pas cette logique, le backend Linux non plus, d'où un symptôme qui n'apparaissait que via un dongle. Le bus mélange désormais à sa sortie un signal de maintien inaudible, pour que le flux ne soit jamais numériquement silencieux. Le niveau comme la forme d'onde ont été établis par la mesure sur un Galaxy Z Fold 6 avec un dongle USB-C vers jack, et non devinés : du bruit large bande réveille le dongle à -40 dBFS et échoue à -90 dBFS, son déclencheur est donc un seuil de niveau et pas un détecteur de zéro ; et un signal carré à Nyquist fonctionne à -50 dBFS, il lit donc les échantillons entrants et pas la sortie analogique. Placer toute l'énergie à Nyquist (24 kHz à 48 kHz) est ce qui donne les deux propriétés à la fois : 40 dB de marge au-dessus de ce seuil, de quoi tenir face à des dongles qui s'endorment plus vite, tout en restant hors de la bande audible. Ajouté uniquement dans le buffer de sortie d'AAudio, en aval de tout le reste : les enregistrements de l'Audio Looper sont inchangés au bit près.
- **La vue de patch se repeignait en boucle tant qu'elle restait ouverte.** Ses câbles data virtuels sont redérivés dans une nouvelle liste à chaque build, et l'enregistrement de câble n'avait pas d'égalité de valeur : le `shouldRepaint` du painter renvoyait donc toujours vrai ; et comme peindre programme un `setState` pour repositionner les pastilles de déconnexion, chaque repaint provoquait le suivant. Présent depuis le premier tracé des câbles accord/gamme du Jam Mode.
- **Plantages possibles sur les appareils Android à pages mémoire de 16 Ko.** `androidx.datastore`, tiré par `shared_preferences`, embarque un `libdatastore_shared_counter.so` précompilé avec le NDK r20 — toujours vrai en datastore 1.3.0-alpha10, aucune montée de version n'y change donc rien. Toutes les autres bibliothèques natives de l'app sont compilées en NDK r27 ou r28 et alignées sur 16 Ko ; celle-ci était la seule que la console Play signalait. Elle n'est chargée que par `MultiProcessDataStore`, or `shared_preferences` utilise la fabrique mono-processus : la bibliothèque est maintenant exclue du bundle au lieu d'être livrée sans jamais servir.
- **Le contenu passait sous la barre de navigation gestuelle à partir d'Android 15.** Les applis ciblant le SDK 35+ sont affichées edge-to-edge par défaut et l'app ne gérait pas les insets de fenêtre : le bas de chaque écran défilant se retrouvait sous la barre, dont le dernier élément de la liste des préférences. Le corps de chaque écran est désormais enveloppé dans un `SafeArea`, haut exclu puisque l'AppBar couvre déjà la barre d'état. Aucun changement visible sur Android 14 et antérieurs, où ces insets valent zéro.

## [2.16.0] - 2026-08-31

### Corrigé
- **Latence de sortie Android (~0,5 s) sur le clavier à l'écran et les contrôleurs MIDI**. Le bus AAudio partagé demandait une *capacité* de buffer de 4096 frames, ne fixait jamais la *taille* du buffer, et laissait le flux étiqueté comme audio MEDIA. Les trois coûtent de la latence : la demande de capacité initialise un buffer de 2048 frames (~43 ms) sur le chemin MMAP et un AudioTrack de 4096 frames (~85 ms) sur le chemin legacy — où elle désactive aussi le dimensionnement par bursts qu'AAudio applique tout seul ; l'absence de taille de buffer empêche le flux de descendre au minimum que l'appareil peut tenir ; et l'usage MEDIA fait passer la sortie par la chaîne de post-traitement média du constructeur (Dolby Atmos et équivalents), un étage d'effets à latence fixe qui ajoute 100 à 200 ms sur beaucoup de téléphones, invisible pour les mesures de latence d'AAudio. Le bus laisse maintenant la capacité au système, cale le buffer sur deux bursts (~4–10 ms) et se déclare en audio GAME/MUSIC pour contourner la chaîne de post-traitement. L'envoi des notes passait déjà en FFI direct depuis la 2.12.6 : le délai restant venait entièrement du flux de sortie, pas du bus d'effets. Mesuré sur un Galaxy Z Fold 6 (Android 16) : le buffer de sortie passe de 2048 frames (43 ms) à 192 frames (4,0 ms), avec LOW_LATENCY et EXCLUSIVE (MMAP) tous deux accordés.

### Architecture
- Le bus AAudio Android journalise désormais la configuration réellement accordée par l'appareil — fréquence d'échantillonnage, taille de burst, taille de buffer en frames et en millisecondes, capacité, performance mode et sharing mode — et avertit explicitement quand LOW_LATENCY ou EXCLUSIVE (MMAP) est refusé, ou quand l'appareil rééchantillonne parce que sa fréquence native diffère de la fréquence de rendu. AAudio dégrade silencieusement tout en renvoyant un succès : `adb logcat -s OboeStreamAndroid` est donc le moyen le plus rapide de distinguer un buffer trop grand d'un fast path refusé. `oboe_stream_get_sample_rate()` et `oboe_stream_get_xrun_count()` exposent les mêmes informations aux appelants.
- Les instances FluidSynth sur Android sont créées à la fréquence d'échantillonnage réellement accordée par le flux AAudio au lieu d'un 48000 codé en dur, et le calcul de synchronisation à la mesure de l'audio looper lit cette même valeur. Sur un appareil dont la fréquence native n'est pas 48 kHz, cela supprime un étage de rééchantillonnage par bloc et la dérive de boucle qui allait avec.
- La compilation Windows ne casse plus sur MSVC 14.51 (Visual Studio 18), vers lequel le runner `windows-latest` de GitHub a basculé et qui transforme la dépréciation de longue date de `<experimental/coroutine>` en erreur bloquante STL1011. `windows/CMakeLists.txt` définit désormais `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` avant les règles de plugins générées, afin que la définition atteigne toutes les cibles. Deux plugins incluent encore cet en-tête et aucun ne dépend de nous : `permission_handler_windows`, et `universal_ble`, tiré transitivement par `flutter_midi_command` pour le MIDI BLE et donc impossible à mettre à jour isolément. Solution d'attente : Microsoft compte supprimer ces en-têtes, après quoi les plugins devront passer au `<coroutine>` C++20.

## [2.15.1] - 2026-05-21 — « Acouphène de Coccyx »

### Corrigé
- **Notes bloquées et doublées de Microtone**. Relâcher un cluster microtonal pouvait laisser une note sonner indéfiniment comme si une touche était toujours tenue, et presser deux touches rapidement pouvait produire deux notes chromatiques distinctes au lieu d'une seule hauteur microtonale. Les deux problèmes venaient d'une condition de course dans la planification des attaques et ré-attaques différées ; elles sont désormais déclenchées après le traitement complet de chaque bloc MIDI entrant, ce qui élimine la course.

## [2.15.0] - 2026-05-20

### Ajouté
- **Microtone MIDI FX**. Nouveau module MIDI FX qui fusionne les notes tenues simultanément en une seule hauteur microtonale via un modèle de ré-attaque : chaque changement de l'ensemble des touches tenues coupe la voix précédente et attaque une nouvelle voix sur la médiane du cluster, avec le pitch-bend déjà appliqué — le synthé joue toujours une note propre pré-accordée sur le microton, jamais un glissando sur une voix tenue. Presser C + E joue un D légèrement détoné ; presser C + C# joue une note un quart-de-ton plus haut. Presser une nouvelle touche ré-attaque immédiatement sur la nouvelle médiane ; retirer un doigt d'un cluster ré-attaque sur le cluster réduit (idéal pour les motifs rapides en retirant les doigts un à un), mais relâcher tout le cluster quasi simultanément est détecté comme un arrêt et produit un seul Note-Off sans note supplémentaire indésirable. Un réglage **Attack Delay** (0–80 ms) choisit comment la première note d'un cluster est déclenchée : à 0 ms elle se déclenche instantanément (latence nulle, brève attaque chromatique avant que le second doigt n'arrive), et à des valeurs plus élevées l'attaque est différée pour regrouper les touches pressées simultanément et jouer une seule note microtonale propre. Une frappe relâchée avant le délai se déclenche quand même (puis se relâche) pour ne jamais perdre de note. Rend n'importe quel clavier MIDI standard expressif pour la musique microtonale et xénharmonique, sans matériel spécial. Réglages : attack delay, mode de cluster (Outer Average / Mean of All), plage de pitch-bend (±2 / ±12 / ±24 demi-tons — doit correspondre au synthé en aval) et mode de vélocité (Average / Last Note). Inspiré de mTonal et de l'approche pitch-bend MTS-ESP utilisée par ODDSound et le KOMA Monoplex.

### Architecture
- Les événements pitch-bend émis par les modules MIDI FX (sortie tick et sortie processMidi) sont désormais routés de bout en bout à travers le clavier à l'écran, le stylophone, le thérémine et le ticker MIDI FX pour que le synthé en aval applique effectivement le recalage. Les boucles de dispatch de pression et de relâchement du clavier à l'écran transmettent aussi les événements Note-Off / Note-On émis *par* la chaîne FX (en plus de la polarité de la touche d'origine), de sorte qu'un MIDI FX émettant une séquence de ré-attaque atteint le synthé intact. Auparavant la couche de routage abandonnait silencieusement les événements qui ne correspondaient pas à la polarité de la touche d'origine.

## [2.14.0] - 2026-04-17

### Ajouté
- **Support MIDI FX pour le Stylophone et le Theremin**. Les deux instruments répondent désormais à tous les modules MIDI FX — arpégiateur, harmonizer, transposeur, chord expand, velocity curve et gate. Connectez un MIDI FX via un câble patch et il pilote l'oscillateur natif directement.
- **Mode chiptune du Stylophone**. Quatre nouveaux contrôles de synthèse : duty cycle (modulation de largeur d'impulsion) pour l'onde carrée, mélange de bruit blanc, bit crusher (2–16 bit) et sous-oscillateur à -1 ou -2 octaves.
- **Divisions d'arpégiateur plus rapides**. Trois nouveaux réglages de vitesse : 1/128, 1/64T et 1/128T — jusqu'à 4x plus rapide que le maximum précédent.
- **Arpège chiptune du Stylophone**. Un moteur d'arpège intégré de type hardware qui cycle à travers les notes d'un accord (majeur, mineur, dim, 7èmes, octave, quinte) à 50 Hz (PAL) ou 60 Hz (NTSC), ne modifiant que le registre de hauteur sans redéclencher l'enveloppe de note — produisant la texture classique d'« accord chatoyant » NES/SID qu'un arpégiateur MIDI standard ne peut reproduire. Inclut un mode « LIVE » où maintenir un accord sur un contrôleur MIDI ou un écran multitouch définit le pattern d'arpège dynamiquement.
- **Mappings CC du Stylophone**. Le bouton d'assignation CC apparaît désormais sur les slots Stylophone, avec des paramètres mappables : arpège chiptune on/off, cycle de type d'accord, bascule de vitesse PAL/NTSC, cycle de forme d'onde et bascule de vibrato.

### Architecture
- Le Stylophone et le Theremin utilisent un nouveau routage par mode de canal (même approche que le vocoder) pour que tous les chemins MIDI — tick FX, contrôleur MIDI hardware, clavier virtuel — atteignent automatiquement l'oscillateur natif.
- L'oscillateur C natif du Stylophone étendu avec duty cycle, générateur de bruit, quantiseur de bit-depth et DSP de sous-oscillateur.

## [2.13.1] - 2026-04-15

### Ajouté
- **Support Windows**. GrooveForge tourne désormais sous Windows avec hébergement complet de plugins VST3, sortie audio via WASAPI, et sauvegarde/restauration de projets. Les fenêtres d'éditeur des plugins ne sont pas encore disponibles — les plugins se contrôlent via l'interface de paramètres intégrée de GrooveForge.
- **Validation des câbles : blocage des effets partagés**. Glisser un câble qui alimenterait le même effet depuis deux chemins de signal divergents est désormais bloqué au moment du drop, avec un message nommant l'effet et suggérant la solution (dupliquer le slot d'effet). La modale d'aide documente la règle dans « Rack & Câbles ».

### Corrigé
- **Son grésillant quand deux chemins de signal partageaient un effet en aval**. Câbler par exemple kb1 → reverb ET kb2 → harmonizer → reverb ne corrompt plus l'état interne des filtres de la reverb et ne provoque plus de dépassements de callback sur aucune plateforme.
- **Crash au démarrage sous Linux avec de grands blocs JACK**. Les tampons internes des effets étaient sous-dimensionnés pour la taille de bloc réelle de JACK, provoquant une assertion de vérification de bornes sur les systèmes PipeWire qui délivrent des blocs de 2048 frames.
- **Barre de transport tronquée sur les téléphones Android étroits**. La barre de transport compacte se réduit désormais au lieu de déborder sur les écrans de moins de ~350 dp.

### Architecture
- Routage audio unifié : un seul plan builder alimente désormais les adaptateurs de routage desktop et Android, remplaçant ~500 lignes de parcours de graphe dupliqué par plateforme.
- Exécuteur de chaîne d'effets partagé entre les trois backends natifs (JACK, CoreAudio, WASAPI/Oboe).
- Redimensionnement des tampons temps-réel en croissance seule, éliminant une course entre les changements de taille de tampon PipeWire et le callback audio.

## [2.13.0] - 2026-04-13

### Ajouté
- **Slot source Live Input** (Linux, macOS, Android). Une nouvelle catégorie Sources audio ajoute un slot « Live Input » qui expose votre micro ou entrée ligne comme une source audio câblable, avec un sélecteur de périphérique, un gain de ±24 dB, un monitor-mute et un vumètre en temps réel. Câblez-le dans l'Audio Harmonizer pour chanter des harmonies à quatre voix en direct, dans n'importe quel autre effet, ou dans le Looper Audio pour enregistrer votre micro directement dans un clip.
- **Le Looper Audio enregistre désormais le signal post-effet**. Câbler Source → Effet → Looper (par exemple Live Input → Harmonizer → Looper) enregistre maintenant l'audio harmonisé / réverbéré plutôt que la source brute.

### Corrigé
- **Audio Harmonizer : CPU divisé par deux sur les entrées mono**. Chanter ou jouer une source mono via l'harmonizer ne sature plus le thread audio sur Android : l'effet ignore désormais le travail redondant du phase-vocoder lorsque les deux canaux stéréo portent le même signal.

## [2.12.7] - 2026-04-13

### Ajouté
- **Effet Harmoniseur Audio** (Linux, macOS, Android). Nouvel effet audio intégré qui ajoute jusqu'à quatre voix d'harmonie transposées à n'importe quelle source audio, avec intervalle, mix par voix et dry/wet master. Câblez-le après un clavier, un stylophone, un theremin ou un plugin VST3 et dessinez une harmonie.
- **Looper audio — lecture synchronisée au tempo** (Linux, macOS, Android). Les boucles enregistrées à un tempo suivent maintenant le transport sans changer de hauteur : une boucle de batterie enregistrée à 120 BPM jouée à 140 BPM reste en accord. Les clips joués à leur tempo d'enregistrement restent inchangés.
- **Mode NATURAL du vocoder réécrit**. La porteuse « Naturelle » ne sonne plus hachée sur les notes en dessous de la hauteur du chanteur. Elle boucle maintenant un nombre entier de périodes vocales capturées au micro, donc la couture est continue par construction et il n'y a plus de modulation sous-harmonique.

### Corrigé
- **Le Vocoder se mettait à jouer du piano après avoir changé son canal MIDI**. Déplacer un slot Vocoder vers un nouveau canal MIDI laissait le moteur audio pointé sur le canal précédent, donc les notes sur le nouveau canal tombaient vers le synthé piano par défaut. La carte de canal est maintenant mise à jour immédiatement à chaque changement.
- **Le looper audio enregistrait du silence quand un vocoder y était câblé** (Linux, macOS). Enregistrer un vocoder dans un slot de looper capturait du silence ou du bruit corrompu parce que le DSP vocoder était avancé deux fois par bloc audio. Le vocoder met maintenant en cache sa sortie par bloc pour que la sortie principale et le looper voient le même audio.

## [2.12.6] - 2026-04-12

### Corrigé
- **Android — les notes de clavier étaient laggy et les notes d'accord jouaient désynchronisées**. Les notes seules sur le clavier à l'écran ou MIDI matériel avaient un délai perceptible, et les accords se décalaient de plusieurs millisecondes par note. La dispatch de notes emprunte maintenant un chemin direct vers le synthé, faisant chuter la latence par note de ~9 ms à ~0,3 ms et atteignant la parité avec Linux/macOS.

## [2.12.5] - 2026-04-12

### Ajouté
- **Looper audio — le stylophone et le vocoder peuvent maintenant être enregistrés sur Android**. Les deux instruments atteignent enfin le bus audio partagé, donc les câbler vers un slot de looper ou un effet GFPA enregistre leur audio comme n'importe quelle autre source.
- **Looper audio — l'audio des plugins VST3 peut maintenant être enregistré sur macOS**, alignant le comportement sur Linux. Auparavant, un VST3 câblé vers un slot de looper ne capturait que du silence.
- **Looper audio — avertissement mémoire**. Le looper teinte maintenant son étiquette de mémoire par clip en ambre puis en rouge à mesure que l'utilisation totale du pool approche 256 Mo, et affiche un toast quand le plafond souple est franchi. L'enregistrement continue au-delà du plafond pour qu'une performance live ne soit jamais tronquée silencieusement.

### Corrigé
- **Looper audio — arrêter une boucle pouvait effacer l'enregistrement avant qu'il soit sauvegardé**. Appuyer sur Stop (au lieu de Pause pendant la lecture) effaçait silencieusement la longueur enregistrée, et l'autosave suivant supprimait ensuite le fichier audio sur disque comme orphelin. Les boucles arrêtées survivent maintenant à l'autosave et se rechargent correctement.
- **Looper audio — « Enregistrer sous » ne persistait pas l'audio enregistré**. Sauvegarder un projet sous un nouveau nom écrivait le fichier projet mais oubliait d'exporter les fichiers audio du looper, donc rouvrir ce projet jouait du silence. « Enregistrer sous » exporte maintenant l'audio à côté du projet.
- **Looper audio — l'utilisation mémoire affichait toujours 0 Ko sur Android**.

## [2.12.4] - 2026-04-12

### Ajouté
- **Looper audio — sélecteur de source**. Le slot du looper audio dispose maintenant d'un sélecteur « Source » compact au-dessus de la forme d'onde, pour choisir n'importe quelle source audio du rack sans avoir à basculer sur le panneau arrière et câbler manuellement.

### Corrigé
- **Build web cassé par une modification récente du looper**.

## [2.12.3] - 2026-04-12

### Ajouté
- **Looper audio — persistance WAV sur Android**. Les boucles enregistrées survivent maintenant à un redémarrage de l'application sur Android, alignant le comportement sur le desktop. Les clips sont sauvegardés à côté du fichier projet et restaurés à la réouverture.

### Corrigé
- **Looper audio — enregistrer un clavier sur Android produisait des clips silencieux**. Plusieurs chemins de code sautaient la carte de routage clavier lors de la reconstruction du graphe audio, donc les clips enregistraient la bonne durée mais ne capturaient que des zéros. Tous les chemins de reconstruction passent maintenant la carte de routage correctement.
- **Looper audio — l'aperçu de forme d'onde Android restait vide après enregistrement, et l'autosave plantait en exportant les fichiers WAV**.
- **Looper audio — couverture localisation française/anglaise complète**. Les placeholders de la forme d'onde, toutes les infobulles de la barre de transport et toutes les étiquettes de statut passent maintenant par le système de localisation.

## [2.12.2] - 2026-04-12

### Ajouté
- **Looper audio — Android n'enregistre plus que les instruments câblés**, alignant le comportement sur Linux. Avant, chaque clip actif enregistrait tout le mixage master, donc les overdubs recapturaient leur propre lecture et il n'y avait aucun moyen d'isoler un seul instrument. Les claviers, générateurs de batterie et le theremin sont supportés comme sources câblées sur Android ; le stylophone et le vocoder passent encore par le mixage master.

## [2.12.1] - 2026-04-12

### Ajouté
- **Looper audio — bouton d'assignation CC**. Le slot du looper audio expose maintenant son propre bouton d'assignation CC dans l'en-tête, avec « Bouton Loop » (cycle armer/enregistrer/jouer/overdub) et « Stop » comme cibles assignables.

### Corrigé
- **Les modules du rack restaient muets jusqu'à ce qu'on fasse défiler jusqu'à eux**. L'initialisation audio-critique — enregistrement de session, allocation DSP native, câblage du bus audio Android — ne s'exécutait avant que lorsqu'un slot devenait visible à l'écran, donc une action CC « démarrer » visant un module hors écran lançait le transport mais produisait du silence. Tous les types de modules s'initialisent maintenant dès le chargement du projet, indépendamment de la position de défilement : générateurs de batterie, looper MIDI, looper audio, effets audio GFPA, stylophone et theremin.

## [2.12.0] - 2026-04-11

### Ajouté
- **Looper Audio (PCM)**. Nouveau module de rack qui enregistre et boucle de l'audio stéréo en temps réel avec synchro mesure, overdub et reverse. Câblez n'importe quel instrument (ou plugin VST3) vers ses entrées audio, appuyez sur le bouton loop, et la boucle suit le transport. Seules les sources câblées sont enregistrées — pas de métronome ni de bleed indésirable. Le workflow à un seul bouton reflète le looper MIDI : idle → armer → enregistrer → jouer → overdub → jouer.
- **Enregistrement synchronisé à la mesure**. En mode synchro mesure, l'enregistrement démarre exactement au prochain temps fort et la boucle est complétée jusqu'au prochain temps fort à l'arrêt, pour que chaque boucle soit alignée sur des mesures complètes. Un mode libre est disponible par clip pour un enregistrement non quantifié.
- **Aperçu de forme d'onde** sur la carte du looper avec curseur de lecture et indicateur de progression d'enregistrement.
- **Les boucles sont sauvegardées avec le projet**. L'audio est enregistré en fichiers WAV annexes à côté du projet et restauré à la réouverture.
- **Assignation CC** pour le bouton loop et l'action stop.
- **Le vocoder peut maintenant être enregistré dans le looper ou traité par un effet GFPA** sur Linux/macOS.
- **Plus de contamination percussion sur les captures de clavier**. La percussion (canal 10) tourne maintenant sur son propre slot de synthé dédié, donc les clics de métronome ne contaminent plus le looper quand un clavier y est câblé.

## [2.11.0] - 2026-04-08

### Ajouté
- **Routage vers un périphérique audio USB sur Android**. La sortie des synthés (claviers, theremin, stylophone, vocoder) peut maintenant être dirigée vers un périphérique audio USB spécifique depuis le sélecteur de sortie. Quand le périphérique sélectionné est débranché en cours de session, la lecture bascule vers le périphérique par défaut et une notification s'affiche. Nécessite Android 9 ou supérieur.
- **Écran de débogage audio USB**. Nouvel écran dans les Préférences listant tous les périphériques audio que le système Android rapporte — utile pour diagnostiquer les problèmes de routage multi-USB sur du matériel inhabituel.
- **Macro d'échange de canaux**. Un CC matériel peut maintenant être assigné à l'échange des canaux MIDI de deux slots instruments, optionnellement avec toute leur chaîne de signal (câbles audio, références Jam Mode, mappings CC). Pratique pour alterner en direct entre un son de clavier et un son de pad sur le même contrôleur.
- **Mappings CC par projet**. Les assignations CC sont maintenant sauvegardées à l'intérieur du fichier projet au lieu d'être globales. Changer de projet change toute la configuration de la surface de contrôle.
- **Plusieurs assignations par numéro de CC**. Un seul potard peut maintenant contrôler plusieurs cibles à la fois, avec six types de cibles disponibles (CC GM, action système, paramètre de slot, échange de canaux, transport, global).
- **Packaging Linux**. Le workflow de release produit désormais des paquets `.rpm` (Fedora), Arch/Manjaro et Flatpak en plus des `.deb` et `.zip` existants.

### Corrigé
- **Le paquet Debian n'avait pas ses dépendances runtime**. Le `.deb` déclare maintenant correctement ses dépendances avec les noms de paquets Debian/Ubuntu.
- **Les mappings CC étaient perdus au redémarrage de l'application**. Les mappings n'étaient en fait jamais relus depuis le fichier projet au démarrage.
- **Les préférences CC plantaient à la sélection de la catégorie Looper**.
- **Android — le premier slot de clavier GF était muet après démarrage** à cause d'une course créant des instances de synthés en double pendant le chargement du projet.

## [2.10.0] - 2026-04-06

### Ajouté
- **Backend audio PipeWire / JACK sur Linux**. GrooveForge s'enregistre maintenant comme un vrai client JACK avec des ports stéréo nommés, se connecte automatiquement à la sortie système, et fonctionne à la fois sur PipeWire et JACK2 natif. La latence audio cible passe d'environ 50 ms à moins de 10 ms.
- **Routage audio inter-applications sur Linux**. L'audio de GrooveForge peut maintenant être câblé vers et depuis d'autres applications audio Linux (Ardour, Bitwig, Carla) à travers le graphe JACK standard, visible dans Helvum, qjackctl ou le patchbay de Carla.
- **Looper — curseur de volume par piste**. Chaque piste du looper a maintenant son propre contrôle de volume aux côtés de mute et solo.
- **Looper — assignation CC**. Le slot du looper a maintenant son propre bouton d'assignation CC avec mode apprentissage, supportant enregistrer/jouer, jouer/pause, stop, effacer et overdub comme cibles assignables. Les messages CC matériels câblés au looper sont routés sans câblage supplémentaire dans le rack.

### Corrigé
- **Clavier GF — l'instrument du second clavier n'était pas restauré au redémarrage**. Le second clavier revenait toujours en piano même quand le projet sauvegardé disait autre chose.
- **Le build Web / WASM était cassé** par le correctif du second clavier.

## [2.9.0] - 2026-03-25

### Ajouté
- **Générateur de pistes de batterie**. Nouveau module de rack qui génère des grooves de batterie synchronisés au transport avec humanisation (jitter de vélocité, microtiming, notes fantômes), swing, et fills et breaks structurés. Partage le même transport que le looper et le métronome.
- **Format de pattern `.gfdrum`**. Un format YAML lisible pour écrire des patterns de batterie avec grilles de pas, configuration de vélocité et timing par instrument, et support à la fois des patterns en boucle et des séquences mesure par mesure. Les utilisateurs peuvent écrire leurs propres patterns et les charger dans le générateur.
- **Dix patterns inclus** : Classic Rock, Jazz Swing, Bossa Nova, Tight Funk, Irish Jig, Breton An Dro, Reel Écossais, Batucada, Marche Militaire et Jazz Half-Time Shuffle. Les dix ont été retravaillés à partir de recherches musicologiques pour l'authenticité : kick hémiolique de Bonham sur Classic Rock, ride spang-a-lang authentique sur Jazz Swing, variation clave sur 4 mesures sur Bossa Nova, cinq variations sur Tight Funk (Funky Drummer, Cissy Strut, Sly Stone, kick syncopé, version légère), modèle de frappe bodhrán sur Irish Jig, double grosse caisse signature sur Breton An Dro, hi-hat en croches et backbeat sur Reel Écossais, ensemble 5 voix avec agogô, chamada tamborim et appel repique sur Batucada.
- **Générateur de batterie — synchronisation automatique de la signature rythmique**. Charger un pattern de batterie alors que le transport est arrêté règle maintenant la signature rythmique pour correspondre au pattern (6/8 pour Bossa Nova, 4/4 pour Rock, etc.) pour que le métronome et le compteur de mesures restent synchronisés avec le style.
- **Générateur de batterie — sauvegarde automatique des paramètres**. Swing, humanisation, soundfont, pattern, compte-à-rebours et fréquence des fills sont maintenant sauvegardés avec le projet.
- **Site de documentation GitHub Pages**. Page marketing et manuel statique publiés à la racine du site du projet, incluant un guide de prise en main, des présentations de modules, la documentation des MIDI FX et VST3, et des guides pour les formats `.gfdrum` et `.gfpd`. Miroir français sur `/fr/` avec un sélecteur de langue EN/FR complet.
- **Démo Flutter WASM** déplacée sous `/demo/`.

### Corrigé
- **Web / WASM — les notes de batterie sonnaient comme un piano**. Le pont audio navigateur ignorait la banque de batterie et utilisait toujours les samples mélodiques, donc le générateur de batterie et la percussion GM jouaient tous les deux des notes de piano. La batterie utilise maintenant une vraie TR-808 dans le navigateur.

## [2.8.1] - 2026-03-24

### Ajouté
- **Bypass des plugins MIDI FX** : bouton marche/arrêt dans l'en-tête de chaque slot MIDI FX. Désactivé, le plugin est entièrement ignoré — aucun événement ne le traverse, les arpégiateurs s'arrêtent.
- **Assignation CC MIDI pour le bypass** : icône télécommande MIDI à côté du bouton de bypass ; déplacer n'importe quel bouton/potard du contrôleur pour associer son CC. Le CC assigné s'affiche en puce ; supprimable depuis la même boîte de dialogue.

### Corrigé
- **Incohérence du bypass MIDI FX** : désactiver un plugin MIDI FX fonctionnait correctement pour les contrôleurs MIDI matériels, mais le clavier GF à l'écran et le Vocoder traversaient encore l'effet bypassé. Les deux chemins partagent désormais la même vérification de bypass.
- **MIDI FX non appliqués aux contrôleurs MIDI matériels** : les effets câblés en patch (Harmoniseur, Transposeur, …) étaient silencieusement ignorés pour les contrôleurs matériels ; seul le chemin `targetSlotIds` était vérifié.
- **Latence des accords avec contrôleur MIDI matériel** : trois causes racines éliminées — les événements Note ne déclenchent plus de reconstruction dans `CcMappingService` ; la détection d'accord est différée après les octets MIDI en attente ; l'appel audio est émis avant toute mise à jour `ValueNotifier` (auparavant une reconstruction des touches du piano s'intercalait entre chaque note d'un accord). Défilement automatique anti-rebond (60 ms) pour les rafales CC.
- **Latence des accords sur Android** : `playNote`/`stopNote`/`controlChange`/`pitchBend` s'exécutaient sur le thread principal Android, partagé avec le Choreographer vsync — un rendu de frame pouvait retarder une note d'accord de 10 à 20 ms. Tous les appels JNI audio temps réel s'exécutent désormais sur un thread dédié à priorité maximale (`GrooveForge-Audio`).
- **Gain Android** : gain maître FluidSynth par défaut abaissé de `5.0` à `3.0` (comme sur Linux) pour éviter la saturation ; le gain est désormais correctement appliqué à chaque nouvelle instance FluidSynth (auparavant le listener se déclenchait avant qu'aucun synthé n'existe, les nouvelles instances héritaient de la valeur par défaut interne).
- **Vue patch — câbles invisibles quand un connecteur est hors de l'écran** : passage à un défilement non-virtualisé pour que toutes les `GlobalKey` de jacks restent montées.
- **Vue patch — défilement automatique lors du glisser de câble** : approcher le bord supérieur ou inférieur fait défiler le rack ; les câbles se repeignent correctement pendant le défilement.
- **Vue patch — disposition des jacks sur téléphone** : les sections de jacks s'empilent verticalement (< 480 dp) au lieu de déborder horizontalement.
- **Barre de transport sur téléphones étroits** (< 500 dp) : mise en page compacte sur une seule ligne — cluster gauche (LED / lecture / BPM) et cluster droit (TAP / signature / métronome).
- **Barre de réglages audio** : les menus déroulants de périphériques ne débordent plus — placés dans des `Expanded` pour partager la largeur restante après les boutons rotatifs.

### Architecture
- **Chemin MIDI sans allocation par note** : cache de routage par canal (`_routingCache`) pré-classifiant les slots VST3, MIDI-only et synth ; caches `_looperTargets` / `_looperPlaybackTargets` remplaçant les scans `connectionsFrom()` ; `AudioGraph.hasMidiOutTo()` testant les connexions sans allouer de `List` ; `_cachedTransport` calculé une fois par changement de transport ; toutes les références de services stockées en champs dans `_RackScreenState`, éliminant les traversées `context.read<T>()` depuis le callback MIDI. En l'absence de slots MIDI FX, le pipeline FX est entièrement court-circuité sans aucune allocation.

## [2.8.0] - 2026-03-24

### Ajouté
- **Système de plugins MIDI FX** (`type: midi_fx` dans `.gfpd`) : chaîne de traitement MIDI 100 % Dart — `GFMidiNode` / `GFMidiGraph` / `GFMidiNodeRegistry` — en miroir du système de nœuds DSP audio. Les plugins se connectent aux slots instruments via des câbles MIDI OUT → MIDI FX MIDI IN dans le panneau arrière. Six types de nœuds intégrés : `transpose`, `harmonize`, `chord_expand`, `arpeggiate`, `velocity_curve`, `gate`.
- **Harmoniseur** (`com.grooveforge.harmonizer`) : ajoute jusqu'à deux voix d'harmonie au-dessus de chaque note. Intervalles configurables de 0 à 24 demi-tons ; le verrou de gamme ajuste les voix à la gamme Jam Mode active.
- **Chord Expand** (`com.grooveforge.chord`) : développe chaque note en un accord complet. 11 qualités (Majeur jusqu'à Dim7) ; trois modes d'écartement — Serré (dans une octave), Ouvert (style drop-2), Large (toutes les voix +1 octave) ; verrou de gamme.
- **Arpégiateur** (`com.grooveforge.arpeggiator`) : remplace les notes maintenues par une séquence rythmique. 6 motifs (Montant / Descendant / Aller-Retour × 2 / Dans l'ordre / Aléatoire), 9 divisions (1/4 → 1/32T), gate 10–100 %, 1–3 octaves. Horloge murale — joue indépendamment de l'état du transport.
- **Transposeur** (`com.grooveforge.transposer`) : décale toutes les notes de ±24 demi-tons. Le viewport du piano virtuel ne défile pas vers la hauteur transposée — seules les touches physiquement pressées déclenchent le défilement (logique `_pointerNote`).
- **Courbe de vélocité** (`com.grooveforge.velocity_curve`) : remappage des vélocités de note-on. Trois modes — Power (exposant 0,25–4,0 via un seul potentiomètre Amount ; centre = linéaire), Sigmoid (courbe en S centrée à la vélocité 64, raideur 4–20), Fixed (vélocité de sortie constante 1–127). Les note-offs et événements non-notes passent sans modification.
- **Gate** (`com.grooveforge.gate`) : filtre les notes hors d'une fenêtre de vélocité (Vel Min/Max 0–127) et/ou d'une plage de hauteur (Note Min/Max 0–127). Les note-ons supprimés sont mémorisés afin que les note-offs correspondants le soient aussi — pas de notes bloquées même si les paramètres changent pendant qu'une note est tenue.
- **Jack MIDI OUT sur le Vocoder** : le panneau arrière du Vocoder expose désormais un jack MIDI OUT permettant de câbler n'importe quel plugin MIDI FX dans la vue patch. Le piano virtuel du vocoder passait déjà par `_applyMidiChain()` — le jack était la seule pièce manquante.
- **UI de plugin responsive avec groupes** (Phase 10) : la clé optionnelle `groups:` dans le bloc `ui:` des `.gfpd` organise les contrôles en sections étiquetées. Sur les écrans ≥ 600 px tous les groupes s'affichent côte à côte ; sur téléphone chaque groupe se replie en `ExpansionTile`. Les 12 `.gfpd` intégrés (6 effets audio + 6 MIDI FX) mis à jour avec des regroupements logiques.

### Corrigé
- **Arpégiateur : trois divisions supplémentaires** — le sélecteur de Division propose désormais 9 options dont 1/64, 1/16T et 1/32T (à 120 BPM : respectivement 31 ms, 83 ms et 42 ms par pas).
- **Arpégiateur : le piano ne défile plus vers les notes de l'arp** — `didUpdateWidget` ne suit désormais que les touches physiquement pressées (`_pointerNote`) ; les pas traversant plusieurs octaves ne volent plus le viewport en pleine performance.
- **Arpégiateur : touches bloquées après un glissando** — deux causes racines corrigées : (1) le sentinel `_arpNoteOns` laissé non consommé après un `_fireStep` inline dans `_handleUserNoteOn`, causant l'identification erronée d'un note-on retour comme événement arp et l'abandon du note-off correspondant ; (2) `_onNotePressed` transmettait tous les événements de `_applyMidiChain` à `engine.playNote`, y compris les gate note-offs injectés par `tick()` qui ajoutaient des hauteurs obsolètes à `activeNotes`.
- **MIDI FX actifs même hors de l'écran** — tous les slots MIDI FX sont désormais initialisés de façon anticipée par `RackState` au chargement du projet, indépendamment du rendu des widgets. Auparavant un slot sorti de la liste lazy n'était jamais monté et les notes contournaient entièrement sa chaîne MIDI FX.
- **Tous les effets audio intégrés ont une mise en page responsive** — les six descripteurs `.gfpd` (Réverb, Delay, Wah, EQ, Compresseur, Chorus) déclarent désormais des sections `groups:`, activant la mise en page responsive sur tous les formats d'écran.

### Architecture
- `GFMidiDescriptorPlugin` implémente `GFMidiFxPlugin` via un `GFMidiGraph` interne, exactement comme `GFDescriptorPlugin` encapsule un `GFDspGraph`.
- `RackState._midiFxTicker` : `Timer.periodic` de 10 ms pilote les nœuds temporels (arpégiateur) sur tous les canaux instruments même en l'absence d'événements entrants — permet les arpèges soutenus en accord maintenu.
- `RackState._initMidiFxPlugin` : initialisation anticipée de chaque slot MIDI FX au chargement ; `midiFxInstanceForSlot` expose l'instance active à `_applyMidiChain`.
- `GateNode` étendu avec les paramètres `maxVelocity`, `minPitch`, `maxPitch` (rétrocompatible — les valeurs par défaut laissent le gate entièrement ouvert).

## [2.7.0] - 2026-03-22

### Ajouté
- **Effets DSP GFPA natifs** (Android, Linux, macOS) : six effets intégrés — Auto-Wah, Réverb à plaque, Délai Ping-Pong, Égaliseur 4 bandes, Compresseur, Chorus/Flanger — implémentés en C++ natif sans allocation sur le thread audio temps réel. Les chaînes multi-effets et le routage vers le Theremin/Stylophone sont pris en charge sur toutes les plateformes.
- **Format de descripteur `.gfpd`** : format YAML déclaratif pour créer des plugins GFPA sans écrire de code Dart — métadonnées, graphe DSP, paramètres automatisables et disposition de l’interface. Six effets propriétaires fournis sous forme de fichiers `.gfpd`.
- **Contrôles UI pour plugins GFPA** : GFSlider (fader), GFVuMeter (vumètre stéréo animé 20 segments avec indicateur de crête), GFToggleButton (bouton LED style pédale d’effet), GFOptionSelector (sélecteur segmenté pour paramètres discrets).
- **GF Keyboard sur macOS via FluidSynth** : remplace le fallback `flutter_midi_pro` précédent ; les effets GFPA et la lecture MIDI fonctionnent désormais de façon identique sur Linux et macOS.
- **`HOW_TO_CREATE_A_PLUGIN.md`** : guide complet de création de plugins `.gfpd`.
- **Reconstruction automatique des bibliothèques natives C/C++ sur macOS** : ajout de `scripts/build_native_macos.sh` et d'une phase Run Script Xcode en pré-build afin que `libaudio_input.dylib` et `libdart_vst_host.dylib` soient reconstruites automatiquement (de façon incrémentale via CMake) à chaque `flutter run` ou build Xcode du target Runner. Plus besoin d'un `cmake && make` manuel après modification des sources natives.

### Corrigé
- **Plantage de la sauvegarde automatique sur Linux** (ENOENT au renommage) : des changements de paramètres rapides déclenchaient des écritures concurrentes sur le même fichier `.tmp`. Résolu par un anti-rebond de 500 ms.
- **Clavier GF muet sans plugin VST3 dans le rack (Linux)** : le thread de rendu ALSA démarre désormais systématiquement lorsque l’hôte VST3 est pris en charge.
- **Son de « pédale de sustain constamment enfoncée » sur macOS** : FluidSynth 2.5.3 (Homebrew) ignorait `synth.reverb.active=0` ; ajout d’appels runtime `fluid_synth_reverb_on` / `fluid_synth_chorus_on` après la création du synth.
- **Deuxième clavier GF nettement moins fort que le premier** : les slots clavier créés à la demande héritent désormais du gain de l’application au lieu du gain par défaut de FluidSynth (0,2 → 3,0).
- **Dialogue de configuration du clavier** : la description de l’aftertouch/CC de pression et le menu déroulant s’empilent désormais verticalement au lieu d’être côte à côte.
- **Build CI macOS** : `libaudio_input.dylib` est recompilé depuis les sources et embarqué avec toutes les dépendances Homebrew de FluidSynth via `dylibbundler`.

### Modifié
- **Slot Virtual Piano supprimé** : le même comportement est disponible via le **GF Keyboard** avec la soundfont *Aucune (MIDI seulement)*. Les projets existants migrent automatiquement au chargement.

## [2.6.0] - 2026-03-19

### Ajouté
- **Support des effets VST3** : enum `Vst3PluginType` (instrument / effet / analyseur) stocké dans le modèle et persisté dans les fichiers `.gf`. Le panneau « Ajouter un plugin » propose désormais des tuiles séparées pour les instruments VST3 et les effets VST3.
- `Vst3EffectSlotUI` : corps de slot dédié aux effets — accent violet, chip de catégorie auto-détectée (Réverbération / Compresseur / EQ / Delay / Modulation / Distorsion / Dynamique), grille de boutons rotatifs avec recherche, détection de sous-groupes et pagination identiques à l'interface instrument.
- **Inserts FX** : chip collapsible « FX ▸ (N) » en bas de chaque slot instrument VST3. Liste les effets dont les entrées audio sont câblées sur les sorties de l'instrument. Le bouton + charge un effet comme slot de premier rang et câble automatiquement `audioOutL/R → audioInL/R` dans le graphe audio.
- Les panneaux arrière des effets VST3 exposent désormais `AUDIO IN L/R + AUDIO OUT L/R + SEND + RETURN` au lieu de `MIDI IN + audio`.
- Les slots effets VST3 n'affichent plus de badge canal MIDI, de piano virtuel ni de lueur d'activité de note.

### Corrigé
- **Routage audio GF Keyboard non restauré au chargement d'un projet** : au démarrage, `syncAudioRouting` était appelé alors que `VstHost` n'était pas encore initialisé (`_host == null`), la méthode retournait immédiatement sans câbler l'audio du clavier à travers les effets VST3 sauvegardés. Un second appel à `syncAudioRouting` est maintenant effectué dans `SplashScreen` après le chargement de tous les plugins VST3 et le démarrage du thread ALSA, ce qui rétablit correctement la table de routage complète.
- **Crash de l'éditeur VST3 sous XWayland (GLX BadAccess)** : les plugins VST3 basés sur JUCE (ex. Dragonfly Hall Reverb) faisaient planter toute l'application lors de l'ouverture de leur interface native sous une session Wayland. Le gestionnaire d'erreurs fatal par défaut de Xlib appelait `exit()` quand `glXMakeCurrent` retournait `BadAccess`, car le thread de rendu Flutter possédait déjà le contexte GLX. Un `XSetErrorHandler` non fatal est maintenant installé autour de `createView()` + `attached()` dans `dart_vst_host_editor_linux.cpp` ; en cas d'erreur GLX, l'ouverture est annulée proprement et une snackbar guide l'utilisateur à relancer avec `LIBGL_ALWAYS_SOFTWARE=1` ou en session X11 pure.
- **Section des paramètres VST3 repliée par défaut** : l'accordéon de paramètres dans les slots VST3 (instrument et effet) est maintenant fermé au chargement initial, réduisant l'encombrement visuel.

### Architecture
- **Routage audio Theremin / Stylophone → effets VST3** : les instruments intégrés (Theremin, Stylophone) peuvent désormais alimenter des effets VST3 via le graphe audio. Le routage repose sur trois couches coordonnées : (1) `native_audio/audio_input.c` expose les fonctions C `theremin_render_block()` / `stylophone_render_block()` et un drapeau de mode capture qui silence la sortie miniaudio directe vers ALSA quand une route est active ; (2) `dart_vst_host_alsa.cpp` ajoute un registre de rendu externe (`dvh_set_external_render` / `dvh_clear_external_render`) pour que la boucle ALSA appelle la fonction de rendu comme entrée stéréo du plugin à chaque bloc ; (3) `VstHostService.syncAudioRouting` détecte les connexions non-VST3 → VST3 dans l'`AudioGraph`, enregistre la fonction de rendu appropriée et bascule le mode capture en conséquence.
- **Routage audio GF Keyboard → effets VST3** : le sous-processus FluidSynth (`/usr/bin/fluidsynth -a alsa`) est remplacé sur Linux par libfluidsynth liée directement dans `libaudio_input.so`. FluidSynth fonctionne désormais en mode « pas de pilote audio » et est rendu manuellement via `keyboard_render_block()`. Un nouveau slot de rendu maître dans la boucle ALSA de dart_vst_host (`dvh_add_master_render` / `dvh_remove_master_render`) permet au clavier de sonner normalement via le thread ALSA sans route VST3, et de rediriger l'audio vers l'entrée de l'effet quand une connexion est établie. Toutes les commandes MIDI (note on/off, sélection de programme, pitch bend, CC, gain) sont désormais envoyées par FFI au lieu de pipes stdin.

## [2.5.8] - 2026-03-17

### Corrigé
- **Enregistrer sous (Android et web)** : l’option « Enregistrer sous… » du menu projet ne faisait rien sur Android et sur le web. Sur le web, `FilePicker.platform.saveFile` exige des `bytes` et renvoie `null` après avoir déclenché un téléchargement ; sur Android/iOS le plugin exige aussi des `bytes`. Le projet est désormais sérialisé en octets JSON et passé à `saveFile` sur toutes les plateformes. Sur le web, le résultat vide est considéré comme un succès (téléchargement démarré) ; sur mobile et desktop le plugin écrit le fichier et renvoie le chemin. L’interface affiche « Projet enregistré » dans tous les cas.

### Ajouté
- Pages HTML statiques pour les routes `/features` et `/privacy` dans `web/features/index.html` et `web/privacy/index.html`, restaurant ces pages sur GitHub Pages après que le déploiement Flutter web ait remplacé l'ancien site statique.

## [2.5.7] - 2026-03-17

### Corrigé
- **Cascade de reconstructions clavier dans le rack** : les notes sur n'importe quel canal MIDI déclenchaient une reconstruction complète de chaque slot clavier du rack (O(N×16) repeintures par appui de touche). Le `ListenableBuilder` extérieur dans `_RackSlotPiano` et `GrooveForgeKeyboardSlotUI` fusionnait inconditionnellement les notificateurs `activeNotes` et `lastChord` des 16 canaux, que le slot soit ou non un suiveur GFPA Jam. Remplacé par une architecture à trois couches : la couche 1 écoute uniquement la configuration, la couche 2 (nouveaux widgets `_PianoBody` / `_GfkFollowerBody`) souscrit à exactement un notificateur du canal maître pour les suiveurs, et la couche 3 (`ValueListenableBuilder<Set<int>>`) gère la mise en évidence des notes du canal propre. Les slots non-suiveurs ne souscrivent désormais à aucun notificateur inter-canaux, réduisant le travail de reconstruction à l'appui d'une touche de O(N) à O(1).

### Ajouté
- **Cible web** : GrooveForge peut désormais être compilé en application Flutter web et déployé sur GitHub Pages.
- **Audio web (GF Keyboard)** : lecture de soundfonts SF2 sur le web via un pont JavaScript SpessaSynth (`web/js/grooveforge_audio.js`). Le pont est chargé en tant que `<script type="module">` dans `web/index.html` et exposé sous `window.grooveForgeAudio`. Une nouvelle classe Dart `FlutterMidiProWeb` (utilisant les extension types de `dart:js_interop`) délègue tous les appels MIDI à ce pont.
- **Audio web (Stylophone et Theremin)** : synthèse par oscillateur sur le web via l'API Web Audio, exposée sous `window.grooveForgeOscillator`. La forme d'onde, le vibrato, le portamento et le comportement de l'amplitude correspondent à l'implémentation native en C.
- **Workflow GitHub Actions** (`.github/workflows/web_deploy.yml`) : compile automatiquement la version web Flutter et déploie sur GitHub Pages (branche `gh-pages`) à chaque push sur `main`.

### Architecture
- `lib/services/audio_input_ffi.dart` converti en ré-export conditionnel : les plateformes natives utilisent `audio_input_ffi_native.dart` (code FFI inchangé) ; le web utilise `audio_input_ffi_stub.dart` (pont JS interop, toutes les méthodes Vocoder sont des no-ops).
- La condition d'export conditionnel de `lib/services/vst_host_service.dart` est passée de `dart.library.io` à `dart.library.js_interop` — `dart:io` étant partiellement disponible sur Flutter web 3.x, l'ancienne condition sélectionnait incorrectement l'implémentation desktop (chargée en FFI) sur le web.
- L'import de `lib/services/rack_state.dart` est passé du fichier concret `vst_host_service_desktop.dart` au ré-export conditionnel `vst_host_service.dart`, garantissant l'utilisation du stub sans FFI sur le web.
- `lib/services/vst_host_service_stub.dart` enrichi d'un no-op `syncAudioRouting` pour correspondre à l'interface desktop.
- Gardes `kIsWeb` ajoutées dans `audio_engine.dart`, `midi_service.dart` et `project_service.dart` pour ignorer toutes les opérations `dart:io` fichiers/répertoires sur le web.
- `packages/flutter_midi_pro` : contrainte SDK relevée à `>=3.3.0` (extension types), dépendance `flutter_web_plugins` ajoutée, enregistrement du plugin web (`FlutterMidiProWeb`) ajouté dans `pubspec.yaml`. `loadSoundfontAsset` contourne les opérations sur fichiers temporaires sur le web et passe le chemin d'asset directement au pont JS.
- `packages/flutter_midi_pro/analysis_options.yaml` mis à jour pour exclure `flutter_midi_pro_web.dart` de l'analyse non-web (le fichier utilise des extension types `dart:js_interop` uniquement valides dans un contexte de compilation web).

## [2.5.6] - 2026-03-16

### Corrigé
- **Plantage sur macOS au démarrage** : Recompilation de la bibliothèque `libaudio_input.dylib` pour macOS afin d'inclure les symboles C FFI `VocoderPitchBend` et `VocoderControlChange`, empêchant un plantage `symbol not found` au lancement de l'application.
- **Plantage sur macOS lors de l'ajout de modules** : Correction du symbole `dvh_set_processing_order` manquant dans `libdart_vst_host.dylib` en incluant les fichiers sources natifs manquants dans la configuration de construction macOS et en recompilant la bibliothèque. Cela restaure la fonctionnalité de routage VST3 sur macOS.
- **Erreur de permission caméra sur macOS** : Correction d'une `MissingPluginException` pour `permission_handler` sur macOS en implémentant une requête de permission caméra native directement dans `ThereminCameraPlugin.swift` et en contournant le plugin défaillant sur cette plateforme.

## [2.5.5] - 2026-03-16

### Ajouté
- **Configuration du clavier du Vocoder** : le slot Vocoder expose désormais le même bouton ⊞ que le GF Keyboard et le Piano Virtuel — appuyez dessus pour régler indépendamment le nombre de touches visibles et la hauteur des touches, sans toucher aux préférences globales.
- **Mode Naturel du Vocoder repensé en autotune** : l'ancienne forme d'onde Naturelle passait par le banc de filtres du vocoder et sonnait robotique. Elle est remplacée par un décaleur de hauteur PSOLA (Pitch-Synchronous Overlap-Add) qui lit le signal brut du micro, détecte la hauteur source par ACF, et retime les grains à la fréquence MIDI cible — contournant complètement le banc de filtres pour préserver le timbre de la voix.

## [2.5.4] - 2026-03-15

### Ajouté
- **Thérémine et Stylophone** : deux nouveaux plugins d'instruments GFPA. Le Thérémine est un grand pad tactile (vertical = hauteur, horizontal = volume) avec un oscillateur C natif sinusoïdal — portamento (τ ≈ 42 ms), LFO vibrato à 6,5 Hz (0–100 %), note de base et plage ajustables. Le Stylophone est un clavier à lamelles chromatiques monophonique de 25 touches avec quatre formes d'onde (SQR/SAW/SIN/TRI), legato sans clic et décalage d'octave ±2.
- **Mode CAM du Thérémine** (Android / iOS / macOS) : la proximité de la main mesurée par l'autofocus contrôle la hauteur. Repli automatique sur l'analyse luminosité/contraste pour les caméras à focale fixe (pas d'erreur sur les webcams). Aperçu caméra semi-transparent affiché derrière l'orbe à ≈ 10 fps.
- **Bouton VIB du Stylophone** : active un LFO à 5,5 Hz de ±0,5 demi-ton pour l'effet « tape-wobble » vintage. L'état persiste.
- **Prise MIDI OUT** sur les deux instruments (vue arrière du rack) : branchez un câble vers un GF Keyboard, un VST3 ou un Looper. Le Thérémine envoie note-on/off à chaque changement de demi-ton ; le Stylophone à chaque touche pressée/relâchée.
- **Bouton MUTE** sur les deux instruments : coupe le synthétiseur intégré tout en laissant le MIDI OUT circuler — idéal pour les utiliser comme contrôleurs MIDI expressifs sans doubler le son.
- **Hauteur du pad du Thérémine** : quatre tailles (S/M/L/XL) via un nouveau contrôle HAUTEUR dans la barre latérale. Persiste dans le fichier projet.
- **Miroir de l'aperçu CAM** : l'aperçu s'affiche en miroir selfie ; la rotation tient compte de l'orientation de l'appareil (Android). Lag de l'EMA réduit de ~400 ms à ~67 ms.
- **Verrouillage du défilement sur le pad du Thérémine** : toucher le pad ne fait plus défiler le rack accidentellement.

## [2.5.3] - 2026-03-14

### Ajouté
- Modal de configuration du clavier par slot : appuyez sur l'icône de réglage (⊞) juste avant le badge de canal MIDI sur tout slot Clavier ou Piano Virtuel.
- Paramètres disponibles par slot : nombre de touches visibles (remplace le défaut global), hauteur des touches (Compact / Normal / Grand / Très grand), actions de geste vertical et horizontal, CC de destination de l'aftertouch.
- Les hauteurs de touches correspondent à des valeurs en pixels fixes (110 / 150 / 175 / 200 px), rendant le piano utilisable sur téléphone sans modifier la mise en page globale.
- La configuration par slot est sauvegardée dans le fichier projet `.gf` et entièrement rétrocompatible.
- Les labels des Préférences pour le nombre de touches, les gestes et l'aftertouch indiquent désormais qu'ils sont des valeurs par défaut modifiables par slot.

## [2.5.2] - 2026-03-14

### Corrigé
- **Contraste et lisibilité des textes** — tailles de police et opacités augmentées dans le rack Jam Mode, le rack MIDI Looper et la vue arrière (panneau de patch) pour améliorer la lisibilité sur fond sombre :
  - **Vue arrière** : libellés de section (MIDI / AUDIO / DATA) passés de 9 à 10 px et d'un gris quasi invisible à un bleu-gris lisible ; libellés de port (MIDI IN, AUDIO OUT L, etc.) passés de 8 à 10 px ; nom d'affichage et bouton [FACE] éclaircis.
  - **Looper** : badge d'état « IDLE » nettement plus visible (white24 → white54) ; icônes de transport inactives éclaircies ; libellés de piste 10 → 11 px ; cellules de grille d'accords, bascules M/R, puces de vitesse et puce Q toutes passées de 9 à 10 px avec des couleurs inactives plus contrastées ; icônes et texte du bouton épingle éclaircis.
  - **Jam Mode** : libellé ON/OFF du bouton LED 8 → 10 px ; libellés de section MASTER et TARGETS 8 → 10 px ; indication SCALE TYPE 7 → 9 px ; libellés DETECT/SYNC 7 → 9 px ; texte inactif des puces sync et BPM relevé de white30/white38 à white54/white60 ; puce BPM 9 → 11 px ; couleurs des espaces réservés des menus déroulants éclaircies ; bouton épingle éclairci.

## [2.5.1] - 2026-03-14

### Ajouté
- **Barre de réglages audio** — une bande escamotable sous la barre de transport expose les contrôles audio les plus utilisés directement à l'écran : potentiomètre de gain FluidSynth (Linux), potentiomètre de sensibilité micro, liste déroulante de sélection du micro, et liste déroulante de sortie audio (Android). Une icône chevron à gauche de la barre de transport affiche ou masque la bande (ainsi que d'éventuelles futures barres supplémentaires) avec une animation de glissement. Les réglages restent synchronisés avec l'écran des Préférences.
- **Gain FluidSynth configurable** — le gain de sortie du moteur FluidSynth intégré est désormais ajustable par l'utilisateur (plage 0–10) et persisté entre les sessions. La valeur par défaut sur Linux passe de 5,0 à 3,0 pour s'aligner sur les niveaux de sortie des plugins VST ; la valeur sauvegardée est appliquée au démarrage (via le flag `-g`) et en temps réel via la commande `gain` sur l'entrée standard de FluidSynth.
- **Assignations CC globales pour le Looper** — cinq nouveaux codes d'action système (1009-1013) peuvent être assignés à n'importe quel bouton ou potentiomètre CC matériel dans l'écran des préférences CC : Enregistrer/Arrêter, Lecture/Pause, Overdub, Stop et Tout effacer. L'action est transmise au slot Looper MIDI actif unique.
- **CC global de sourdine de canaux (1014)** — un nouveau code d'action système permet à un seul CC matériel de basculer l'état muet d'un ensemble de canaux MIDI simultanément. Dans la boîte de dialogue des préférences CC, sélectionner l'action "Couper / Rétablir les canaux" affiche une liste de cases à cocher (Ch 1–16) ; les canaux sélectionnés sont persistés avec l'assignation. Utile, par exemple, pour couper le canal du vocoder tout en maintenant un instrument d'accompagnement actif, sans débrancher les câbles.
- **Instance unique pour le Jam Mode et le Looper MIDI** — le panneau "Ajouter un plugin" vérifie désormais si un Jam Mode ou un Looper est déjà présent avant d'en insérer un nouveau. Si c'est le cas, le panneau se ferme et un SnackBar indique qu'une seule instance est autorisée. Cela évite les configurations incohérentes et simplifie l'assignation des CC.
- **Quantification à l'arrêt d'enregistrement (6.7)** — chaque piste du looper dispose maintenant d'un réglage de quantification individuel (désactivé / 1/4 / 1/8 / 1/16 / 1/32). Lorsqu'il est activé, tous les décalages en temps des événements enregistrés sont alignés sur la grille la plus proche au moment où l'utilisateur appuie sur stop. Un écart minimal d'un pas de grille entre chaque paire note-on / note-off est imposé pour éviter les notes de durée nulle. Le réglage est stocké dans `LoopTrack.quantize`, persisté dans les fichiers de projet `.gf`, et vaut `off` par défaut.
- **Chip de quantification dans la bande de transport** — un chip compact "Q:…" (ambre, cycle au tap) a été ajouté à la bande de transport à côté de CLEAR, au niveau du slot. Réglez-le avant d'enregistrer ; la grille s'applique à chaque passe d'enregistrement suivante (première prise et overdubs).

### Corrigé
- **En-têtes du Jam Mode et du Looper incorrectement mis en surbrillance / jamais mis en surbrillance** — les slots Jam Mode et Looper n'ont pas de canal MIDI (`midiChannel == 0`), les mappant à l'index de canal 0 — le même que tout instrument sur le canal MIDI 1. Appuyer sur une touche d'un Virtual Piano non connecté mettait à jour `channels[0].activeNotes`, faisant clignoter en bleu les deux racks sans câble de connexion, tandis qu'ils ne s'allumaient jamais pour leur propre activité. Corrigé en routant chaque type de plugin vers son propre listener réactif : le Looper s'allume quand `LooperSession.isPlayingActive` est vrai (envoi actif de MIDI aux slots connectés), le Jam Mode s'allume uniquement quand il est activé ET que le canal maître envoie un signal correspondant au réglage Détect (mode note de basse : au moins une touche maintenue ; mode accord : un accord reconnu), et les slots instruments continuent de s'allumer sur `channelState.activeNotes`.
- **Pitch bend / CC non transmis via câble VP → instrument (MIDI externe)** — les messages MIDI de pitch bend (0xE0), de changement de contrôle (0xB0) et de channel pressure (0xD0) reçus sur le canal d'un slot Virtual Piano sont maintenant transmis via son câble MIDI OUT à chaque slot aval connecté. Auparavant, seuls les Note On/Off étaient relayés ; les messages d'expression étaient silencieusement ignorés.
- **Pitch bend / CC non transmis via câble VP → instrument (piano à l'écran)** — les gestes de glissement sur le widget Virtual Piano (pitch bend, vibrato, tout CC) sont désormais aussi transmis via le câble MIDI OUT du VP aux slots connectés. Ces gestes appelaient auparavant directement `AudioEngine` sur le canal du VP, ignorant entièrement le câblage.
- **Pitch bend inopérant sur le Vocoder** — l'oscillateur porteur du Vocoder répond désormais au pitch bend MIDI. Une nouvelle fonction FFI C `VocoderPitchBend` met à jour un multiplicateur `g_pitchBendFactor` appliqué dans `renderOscillator()` pour les quatre modes de forme d'onde (Saw, Square, Choral, Natural/PSOLA). La plage est de ±2 demi-tons (convention VST).
- **Vibrato (CC#1 / molette de modulation) inopérant sur le Vocoder** — ajout d'un LFO à 5,5 Hz sur l'oscillateur porteur du vocoder, contrôlé par CC#1 (molette de modulation). Profondeur 0 = pas de vibrato ; profondeur 127 = ±1 demi-ton de modulation. Une nouvelle fonction FFI C `VocoderControlChange` et la variable `g_vibratoDepth` contrôlent la profondeur ; `g_effectivePitchFactor` combine désormais pitch bend et vibrato en un seul multiplicateur dans `renderOscillator`.
- **Pitch bend / CC non envoyés aux plugins VST3 via câble** — `VstHostService` expose désormais les méthodes `pitchBend()` et `controlChange()` afin que les messages d'expression arrivant via le câblage VP puissent être transmis aux instruments VST3 (effectif une fois le binding natif `dart_vst_host` ajouté).
- **Volume des soundfonts trop faible** — le gain par défaut de FluidSynth (0.2) produisait une amplitude d'environ 0.1, bien inférieure à la sortie typique des VST. Porté à 5.0 sur Linux (option CLI `-g 5`) et Android (`synth.gain` dans native-lib.cpp), alignant ainsi le volume des soundfonts sur le reste du graphe audio.
- **Raccourci Jam Mode "Épingler sous le transport"** — le bouton d'épinglage du slot Jam Mode fonctionne désormais comme prévu. Épingler un slot Jam Mode insère une bande compacte (nom du slot · LED ON/OFF · LCD de gamme en temps réel) directement sous la barre de transport pour un contrôle rapide sans faire défiler jusqu'au rack. L'état d'épinglage est persisté dans les fichiers `.gf`.
- **Raccourci looper "Épingler sous le transport"** — le bouton d'épinglage du slot looper fonctionne désormais comme prévu. Épingler un looper insère une bande de contrôle compacte (nom du slot · LOOP · STOP · CLEAR · chip Q · LCD d'état) directement sous la barre de transport afin que l'utilisateur puisse contrôler le looper depuis n'importe quel endroit sans faire défiler jusqu'à son slot dans le rack.

## [2.5.0] - 2026-03-13

### Ajouté
- **Looper MIDI (Phase 7.1–7.4)** — nouveau slot rack looper MIDI multi-piste (`LooperPluginInstance`) avec prises MIDI IN / MIDI OUT dans la vue de câblage. Enregistrez du MIDI depuis n'importe quelle source connectée, bouclez-le vers des slots d'instruments et superposez des couches supplémentaires en parallèle (overdub).
- **Service LooperEngine** — moteur de lecture précis à 10 ms avec quantisation de longueur de boucle à la mesure, synchro intelligente sur le temps fort, modificateurs de piste indépendants (mute / inversé / demi-vitesse / double vitesse), et détection d'accord par mesure via `ChordDetector`. Machine d'état : idle → armé → enregistrement → lecture → overdub.
- **Modèle LoopTrack** — chronologie d'événements MIDI sérialisable avec horodatages en temps-battement, modificateurs de vitesse, drapeau inversé, état muet et grille d'accords par mesure (`Map<int, String?>`).
- **Interface panneau avant du looper** — panneau de slot style matériel avec boutons transport REC / PLAY / OVERDUB (icône couches ambre) / STOP / CLEAR ; badge LCD d'état ; grille d'accords par piste (cellules de mesure défilables horizontalement) ; contrôles par piste mute (M), inversé (R) et vitesse (½× / 1× / 2×) ; bascule épingler sous le transport.
- **Overdub** — bouton OD dédié (ambre, icône couches) actif uniquement pendant la lecture d'une boucle. Appuyez pour démarrer une nouvelle couche d'overdub ; rappuyez pour arrêter le passage d'overdub et reprendre la lecture normale. Le bouton REC est désactivé pendant la lecture pour éviter l'écrasement accidentel de la première prise.
- **Persistance du looper** — les pistes enregistrées et les grilles d'accords sont sauvegardées dans les fichiers `.gf` sous `"looperSessions"` et restaurées à l'ouverture du projet/rechargement de la sauvegarde automatique.
- **Assignation CC matériel** — liez n'importe quel CC aux actions du looper (bascule enregistrement, bascule lecture, stop, effacer) par slot.
- **Feuille Ajouter un Plugin** — tuile « Looper MIDI » ajoutée (icône boucle verte).
- 20 nouvelles chaînes localisées pour l'interface du looper (EN + FR).

### Corrigé
- **Silence audio Linux après répétition du looper** — La sortie stdout/stderr de FluidSynth n'était jamais drainée, ce qui remplissait le buffer pipe OS (~64 Ko) après une utilisation prolongée du looper. Une fois plein, FluidSynth se bloquait sur ses propres écritures de sortie, cessait de lire depuis stdin, et toutes les commandes note-on/note-off étaient silencieusement perdues — produisant des notes bloquées tenues puis un silence total de toutes les sources (looper, clavier MIDI, piano à l'écran). Corrigé en drainant les deux flux immédiatement après `Process.start` et en ajoutant le drapeau `-q` (mode silencieux) pour réduire le volume de sortie de FluidSynth.
- **Looper n'enregistre pas depuis le clavier GFK à l'écran** — les pressions sur les touches du piano à l'écran pour `GrooveForgeKeyboardPlugin` (et autres slots non-VP, non-VST3) alimentent désormais aussi tout looper connecté via un câble MIDI OUT dans la vue de câblage. Auparavant, seuls les slots `VirtualPianoPlugin` acheminaient via les câbles ; GFK appelait FluidSynth directement et contournait le looper.
- **Looper n'enregistre pas depuis le MIDI externe (clavier matériel) sur le canal GFK** — `_routeMidiToVst3Plugins` dans `rack_screen.dart` recherche désormais aussi les slots GFK pour le canal MIDI entrant et appelle `_feedMidiToLoopers` en effet de bord, de sorte qu'un contrôleur matériel jouant sur un canal GFK est capturé par un looper connecté. FluidSynth joue toujours en parallèle.
- **Grille d'accords du looper non actualisée pendant l'enregistrement** — `LooperEngine._detectBeatCrossings` appelle désormais `notifyListeners()` lors d'un flush d'accord à une limite de mesure, permettant à la grille d'accords de `LooperSlotUI` de se mettre à jour en temps réel.
- **Boucles perdues au redémarrage de l'application** — les rappels de sauvegarde automatique (`rack.onChanged` et `audioGraph.addListener`) sont désormais enregistrés **après** le retour de `loadOrInitDefault` dans `splash_screen.dart`. Auparavant, `audioGraph.notifyListeners()` se déclenchait de manière synchrone pendant `audioGraph.loadFromJson` — avant l'appel de `looperEngine.loadFromJson` — déclenchant une sauvegarde automatique qui capturait un looper vide et écrasait les données de session persistées.
- **Événements de lecture manqués / notes sautées** — la lecture du looper utilise désormais `LooperSession.prevPlaybackBeat` (le temps de transport réel à la fin du tick précédent) pour définir la fenêtre d'événements. Auparavant, une estimation codée en dur `0.01 × bpm / 60` était utilisée, ce qui faisait sauter silencieusement des événements lorsque le timer Dart se déclenchait tard.
- **Notes bloquées et dégradation progressive des accords** — les notes tenues au-delà de la limite de boucle (sans note-off enregistrée) ne sonnent plus indéfiniment. `LoopTrack.activePlaybackNotes` suit les notes « actives » pendant la lecture ; au redémarrage de la boucle les note-offs sont envoyés avant la nouvelle itération ; à l'arrêt/pause/stop transport toutes les notes tenues sont silenciées. Élimine le vol de voix FluidSynth qui faisait perdre une note à chaque itération d'un accord de 3 notes.
- **Décalage d'un temps dans la détection d'accord** — à un temps fort (mesure N → N+1), `_detectBeatCrossings` enregistrait les notes de la mesure N dans le slot de la mesure N+1 car `_currentRelativeBar` retournait déjà le nouvel index. Le correctif calcule la mesure qui vient de se terminer via `(newAbsBar − 1) − recordingBarStart` et le transmet explicitement à `_flushBarChord`.
- **Accord non détecté en temps réel** — la détection d'accord se déclenche désormais immédiatement dans `feedMidiEvent` dès que ≥3 hauteurs distinctes sont entendues dans la mesure courante (« premier accord gagnant »). Le flush en fin de mesure est conservé comme solution de repli et n'écrase pas un accord déjà identifié en temps réel.
- **Mesure en cours de lecture non mise en évidence** — la grille d'accords met désormais en évidence la mesure active avec un halo vert pendant la lecture. `LooperEngine.currentPlaybackBarForTrack` calcule l'index de mesure 0-basé à partir de la phase de boucle (en tenant compte des modificateurs de vitesse). `_detectBeatCrossings` notifie les écouteurs à chaque temps fort même sans enregistrement actif.
- **Crash « Enregistrer sous… »** — `ProjectService` était enregistré en tant que `Provider` au lieu de `ChangeNotifierProvider`, provoquant une exception non gérée. Corrigé.
- **Isolation du ProjectService au démarrage** — le SplashScreen utilise désormais l'instance partagée via `context.read` au lieu d'en créer une locale, assurant la cohérence du chemin de sauvegarde automatique.

## [2.4.0] - 2026-03-12

### Ajouté
- **Graphe de signal audio** — modèle de graphe orienté (`AudioGraph`) connectant les slots du rack via des ports typés : MIDI IN/OUT (jaune), Audio IN/OUT G/D (rouge/blanc), Send/Return (orange), et ports de données accord/gamme (violet, pour le Jam Mode). Valide la compatibilité des ports, empêche les arêtes dupliquées et applique la détection de cycles par DFS.
- **Vue « dos du rack » de câblage** — bascule via l'icône câble dans la barre d'application. Le rack se retourne pour afficher le panneau arrière de chaque slot avec des jacks virtuels colorés. Les câbles MIDI/Audio sont dessinés sous forme de courbes de Bézier avec un affaissement naturel vers le bas ; les câbles de données (routage accord/gamme) sont en violet et restent synchronisés avec les menus déroulants du Jam Mode.
- **Interactions câble** — appui long sur un jack de sortie pour commencer à tirer un câble ; les jacks d'entrée compatibles clignotent ; relâcher sur une cible valide crée la connexion. Appuyer sur un câble permet de le déconnecter via un menu contextuel. Les dépôts incompatibles sont silencieusement ignorés.
- **VirtualPianoPlugin** — nouveau type de slot (via "Ajouter un plugin") avec un vrai canal MIDI, un clavier piano à l'écran, et des jacks MIDI IN / MIDI OUT / Scale IN dans la vue de câblage. Le MIDI OUT est aligné avec celui des autres slots. Les notes du clavier tactile sont transmises via les câbles MIDI dessinés aux slots connectés (VST3 ou FluidSynth). Le Scale OUT du Jam Mode peut être câblé au jack Scale IN pour verrouiller la gamme d'un instrument VST.
- **Persistance du graphe audio** — toutes les connexions câble MIDI/Audio sont sauvegardées et restaurées dans les fichiers `.gf` sous la clé `"audioGraph"`. Les connexions de données continuent d'être stockées par plugin dans `masterSlotId`/`targetSlotIds`.
- **Nettoyage de slot** — la suppression d'un slot déconnecte automatiquement tous ses câbles MIDI/Audio du graphe.
- 20 nouvelles chaînes localisées pour l'interface de câblage (EN + FR).
- **Onglet « Rack & Câbles » dans le guide utilisateur** — cinquième onglet dans le guide intégré couvrant le basculement de la vue de câblage, les types de jacks, le tracé et la déconnexion des câbles, la synchronisation câbles data/Jam Mode, et le slot Piano Virtuel.
- **Badge de déconnexion des câbles** — badge ✕ visible au milieu de chaque câble avec une zone de tap de 48 dp ; `HitTestBehavior.opaque` garantit une réception fiable des taps.
- **Feuille « Ajouter un plugin » défilable** — la feuille utilise désormais `isScrollControlled: true` et `SingleChildScrollView`, évitant le débordement sur les petits écrans.

### Corrigé
- **Verrouillage de gamme sur les taps individuels** — `VirtualPiano._onDown` applique désormais le snapping `_validTarget` avant d'appeler `onNotePressed`, de sorte qu'appuyer sur une touche invalide redirige vers la classe de hauteur valide la plus proche (même comportement que le glissando). Le même correctif s'applique aux transitions de notes en glissando dans `_onMove` : la note snappée est stockée dans `_pointerNote` et transmise au callback au lieu de la touche brute sous le doigt. Cela est particulièrement important pour le routage VP→VST3 par câble, qui contourne le snapping interne du moteur.
- **MIDI externe via Piano Virtuel** — les notes MIDI entrantes sur le canal d'un VP sont désormais transmises via ses connexions câble MIDI OUT (en respectant le verrouillage de gamme/Jam Mode), permettant à un contrôleur MIDI matériel de piloter un instrument VST3 via la chaîne de routage VP. Auparavant, le MIDI externe sur un canal VP était acheminé vers FluidSynth (son silencieux ou erroné) et n'atteignait jamais le VST en aval.

### Corrigé
- **Verrouillage de gamme sur les taps individuels** — `VirtualPiano._onDown` applique désormais le snapping `_validTarget` avant d'appeler `onNotePressed`, de sorte qu'appuyer sur une touche invalide redirige vers la classe de hauteur valide la plus proche (même comportement que le glissando). Le même correctif s'applique aux transitions de notes en glissando dans `_onMove` : la note snappée est stockée dans `_pointerNote` et transmise au callback au lieu de la touche brute sous le doigt.
- **MIDI externe via Piano Virtuel** — les notes MIDI entrantes sur le canal d'un VP sont désormais transmises via ses connexions câble MIDI OUT (en respectant le verrouillage de gamme/Jam Mode), permettant à un contrôleur MIDI matériel de piloter un instrument VST3 via la chaîne de routage VP. Auparavant, le MIDI externe sur un canal VP était acheminé vers FluidSynth (son silencieux ou erroné) et n'atteignait jamais le VST en aval.
- **Hauteur des VST3 décalée d'environ 1,5 demi-tons sous Linux** — l'état audio ALSA avait une fréquence d'échantillonnage par défaut codée en dur à 44100 Hz alors que les plug-ins VST3 étaient repris à 48000 Hz, provoquant une lecture audio à la mauvaise vitesse. `dvh_start_alsa_thread` lit désormais `sr` et `maxBlock` depuis la configuration de l'hôte afin qu'ALSA s'ouvre à la même fréquence que celle utilisée par les plug-ins.

### Architecture
- Enum `AudioPortId` avec helpers de couleur, direction, famille et compatibilité.
- Modèle `AudioGraphConnection` avec ID composite canonique (sans dépendance UUID).
- `PatchDragController` ChangeNotifier pour l'état de glisser-déposer en cours.
- `RackState` reçoit désormais `AudioGraph` en paramètre constructeur (`ChangeNotifierProxyProvider3`).
- Les méthodes de `ProjectService` reçoivent un paramètre `AudioGraph` ; la sauvegarde automatique est également déclenchée lors des mutations du graphe.
- `PatchCableOverlay` utilise des zones de tap `Positioned` par point-milieu calculées via `addPostFrameCallback` après chaque peinture ; aucun intercepteur de gestes plein écran.
- `DragCableOverlay` est un `StatefulWidget` avec un `ListenableBuilder` interne qui déclenche les repeints lors des déplacements du pointeur sans `Consumer` parent.
- **Exécution native du graphe audio** — la boucle ALSA/CoreAudio de `dart_vst_host` gagne `dvh_set_processing_order` (ordre topologique) et `dvh_route_audio` / `dvh_clear_routes` (routage de signal). Quand un câble audio VST3 est tracé dans la vue de câblage, la sortie du plugin source est injectée directement dans l'entrée audio du plugin destination ; la source n'est plus mixée dans le bus maître. Les plugins sans câble audio sortant continuent de se mixer directement dans la sortie maître. La synchronisation côté Dart via `VstHostService.syncAudioRouting` est déclenchée dès que l'`AudioGraph` change ou qu'un slot est ajouté/supprimé.
- `GraphImpl::process()` dans `dart_vst_graph` utilise désormais le tri topologique de Kahn pour traiter les nœuds dans l'ordre de dépendance (sources avant effets), remplaçant le parcours naïf par ordre d'index.
- `dvh_graph_add_plugin` ajouté à l'API C de `dart_vst_graph` — enveloppe un `DVH_Plugin` déjà chargé comme nœud non-propriétaire afin que les gestionnaires de plugins externes puissent participer au graphe sans transférer la responsabilité du cycle de vie.

## [2.3.0] - 2026-03-11

### Ajouté
- **Moteur de transport global** : un nouveau service `TransportEngine` suit le BPM (20–300), la signature rythmique, l'état lecture/arrêt et le swing. Les changements sont propagés en temps réel à tous les plugins VST3 chargés via `dvh_set_transport` → `ProcessContext`, de sorte que les effets synchronisés sur le tempo (LFO, délais, arpégiateurs) se calent instantanément sur le BPM de l'application.
- **Barre de transport** dans la barre d'applications de `RackScreen` : champ BPM modifiable (appui pour saisir), **boutons `−` / `+` de nudge** (appui ±1 BPM ; maintien pour répétition rapide — 400 ms de délai initial puis intervalles de 80 ms), **molette de défilement sur l'affichage BPM** (défilement haut/bas ±1 BPM), bouton **Tap Tempo** (moyenne des 4 derniers taps, rejet des valeurs aberrantes), bouton **▶ / ■ Lecture/Arrêt**, **sélecteur de signature rythmique**, **LED de pulsation rythmique** (clignote en ambre à chaque temps, en rouge sur le premier temps avec animation de fondu), et **bascule métronome audible** (icône 🎵 ; clic de percussion GM via FluidSynth / flutter_midi_pro canal 9 — baguette de côté sur le premier temps, bloc de bois aigu sur les autres temps).
- **État du transport sauvegardé/restauré** dans les fichiers projet `.gf` : BPM, signature rythmique, swing et `metronomeEnabled` sont préservés par projet. La clé `transport` absente dans les anciens fichiers prend les valeurs par défaut `120 BPM / 4/4 / métronome désactivé`.
- **Verrouillage BPM du Mode Jam** — entièrement fonctionnel de bout en bout : le réglage de synchronisation `Désactivé / 1 temps / ½ mesure / 1 mesure` de chaque slot Mode Jam bloque désormais les changements de racine de gamme aux frontières de fenêtre rythmique (mesure par horloge murale, dérivée du BPM en direct). L'ombrage du piano et le recalage des notes utilisent le même ensemble de classes de hauteurs verrouillées — ce que vous voyez mis en surbrillance correspond exactement à ce que vous entendez.
- **Persistance de la gamme pour la basse marchante** : lorsque le canal maître n'a pas de notes actives (basse relâchée entre les pas), la dernière gamme de basse connue est mise en cache dans `_lastBassScalePcs` afin que les canaux suiveurs continuent à se recaler correctement entre les transitions de notes.
- **`bpmLockBeats` câblé de bout en bout** : le réglage de verrouillage circule depuis l'interface Mode Jam → `plugin.state` → `RackState._syncJamFollowerMapToEngine` → `GFpaJamEntry.bpmLockBeats` → `AudioEngine._shouldUpdateLockedScale()`.
- **Clés réservées pour la compatibilité future** : `"audioGraph": { "connections": [] }` et `"loopTracks": []` ajoutés aux nouveaux fichiers `.gf` créés (vides — évite les changements de format quand les Phases 5 et 7 arriveront).

### Corrigé
- **Verrouillage de gamme par accord du Mode Jam** : le recalage et l'ombrage du piano utilisent désormais toujours la même fonction `_getScaleInfo(accord, typeGamme)`. Auparavant, un code régressif routait le recalage via `GFJamModePlugin.processMidi` (qui utilisait `chord.scalePitchClasses` — sortie brute du détecteur d'accords) tandis que l'ombrage utilisait la matrice qualité d'accord × type de gamme. Pour Jazz, Pentatonique, Blues, Classique et tous les types non-Standard, les deux divergeaient — les notes jouées ne correspondaient plus aux touches mises en surbrillance. Le recalage passe maintenant directement par `_snapKeyToGfpaJam`, qui appelle `_getScaleInfo` de façon identique à la logique d'ombrage.
- **Verrouillage de l'entrée MIDI du Mode Jam** : les notes d'un clavier MIDI externe sur un canal suiveur sont désormais correctement recalées. Le routage défaillant via le registre de plugins introduit par un refactoring précédent est supprimé ; tous les chemins passent par `_snapKeyToGfpaJam`.
- **Sens de l'algorithme de recalage restauré** : les trois chemins de recalage (verrouillage de gamme, jam GFPA, piano virtuel) utilisent à nouveau la préférence originale vers le bas en cas d'égalité (le voisin le plus bas l'emporte à distance égale), rétablissant le comportement d'avant la régression.

### Architecture
- `TransportEngine` exécute désormais un minuteur `Timer.periodic(10 ms)` en cours de lecture ; il avance `positionInBeats` / `positionInSamples` par temps écoulé en microsecondes, déclenche `onBeat(isDownbeat)` à chaque frontière de temps, incrémente `ValueNotifier<int> beatCount` (pour la pulsation de l'interface) et appelle `_syncToHost()` à chaque tick pour que les plugins VST3 lisent toujours une position précise.
- Le callback `TransportEngine.onBeat` est câblé par `RackState` pour appeler `AudioEngine.playMetronomeClick(isDownbeat)` quand `metronomeEnabled` est vrai.
- `AudioEngine.bpmProvider` / `isPlayingProvider` — callbacks légers par référence de fonction injectés par `RackState` ; le moteur audio lit l'état du transport en direct sans dépendance directe sur `TransportEngine`.
- `AudioEngine._bpmLockedScalePcs` — cache par canal suiveur de l'ensemble de classes de hauteurs verrouillées en cours, partagé entre la propagation de l'ombrage du piano (`_performChordUpdate`) et le recaleur de notes (`_snapKeyToGfpaJam`).
- `AudioEngine._lastScaleLockTime` — horodatage horloge murale par canal suiveur ; `_shouldUpdateLockedScale()` compare le temps écoulé avec `bpmLockBeats × 60 / bpm` ms pour autoriser les mises à jour.

---

## [2.2.1] - 2026-03-11

### Ajouté
- **Plugin VST3 GrooveForge Keyboard** : Bundle `.vst3` distribuable (Linux) fonctionnant dans tout DAW compatible VST3 (Ardour, Reaper, etc.) sans nécessiter l'application GrooveForge. MIDI entrée → FluidSynth → sortie audio stéréo. Paramètres : Gain, Bank, Program.
- **Plugin VST3 GrooveForge Vocoder** : Bundle `.vst3` distribuable (Linux) implémentant le schéma vocoder par sidechain standard dans les DAW professionnels. Routez n'importe quelle piste audio comme signal porteur via le bus sidechain du DAW ; jouez des notes MIDI pour contrôler la hauteur. Paramètres : Waveform, Noise Mix, Bandwidth, Gate Threshold, Env Release, Input Gain.
- **`vocoder_dsp.h/c`** : Bibliothèque DSP vocoder à base de contexte extraite de `audio_input.c` — sans dépendance à un backend audio, utilisable depuis le plugin GFPA et le bundle VST3.
- **Compatibilité DAW Flatpak** : Les deux bundles se chargent correctement dans les versions Flatpak sandbox d'Ardour/Reaper. Obtenu en liant statiquement FluidSynth (compilé depuis les sources avec tous les backends audio désactivés), en inlinant les fonctions mathématiques avec `-ffast-math`, et en corrigeant tous les RPATHs `$ORIGIN` via `scripts/bundle_deps.sh`.
- **`scripts/bundle_deps.sh`** : Script shell qui regroupe récursivement les dépendances de bibliothèques partagées dans un bundle `.vst3` et corrige tous les RPATHs en `$ORIGIN` pour un déploiement autonome.
- **Documentation de build VST3** : `packages/flutter_vst3/vsts/README.md` complet couvrant les propriétés des plugins, les instructions de build, les notes de compatibilité Flatpak, un tableau comparatif GFPA vs VST3, et un guide de dépannage.

### Architecture
- Plugins VST3 en C++ pur utilisant le SDK VST3 de Steinberg (MIT depuis la v3.8) — aucun runtime Dart ou Flutter requis dans le DAW.
- `grooveforge_keyboard.vst3` : unité de compilation unique (`factory.cpp` inclut `processor.cpp` + `controller.cpp`), FluidSynth lié statiquement via CMake `FetchContent` (v2.4.0 compilé depuis les sources), points d'entrée Linux `ModuleEntry`/`ModuleExit` via `linuxmain.cpp`.
- `grooveforge_vocoder.vst3` : même modèle mono-TU, bibliothèque statique `vocoder_dsp` compilée avec `-fPIC -ffast-math`, zéro dépendance externe à l'exécution.
- Les cibles `make keyboard` / `make vocoder` / `make grooveforge` effectuent une vraie copie `cp -rL` vers `~/.vst3/` (pas de liens symboliques — requis pour la compatibilité sandbox Flatpak).

---

## [2.2.0] - 2026-03-09

### Ajouté
- **GrooveForge Plugin API (GFPA)** : Système de plugins extensible en Dart pur, indépendant de la plateforme (Linux, macOS, Windows, Android, iOS). Définit des interfaces typées : `GFInstrumentPlugin` (MIDI entrée → audio sortie), `GFEffectPlugin` (audio entrée → audio sortie), `GFMidiFxPlugin` (MIDI entrée → MIDI sortie). Livré en tant que package autonome `packages/grooveforge_plugin_api/` sans dépendance Flutter, permettant des plugins tiers.
- **`packages/grooveforge_plugin_ui/`** : Package Flutter compagnon exposant des helpers d'interface réutilisables — `RotaryKnob`, `GFParameterKnob`, `GFParameterGrid` — pour le développement rapide d'interfaces de plugins.
- **Vocodeur comme slot GFPA autonome** : Le vocodeur est désormais son propre slot de rack avec un canal MIDI dédié, un piano et des contrôles. Plusieurs vocodeurs peuvent coexister indépendamment dans le même projet.
- **Plugin GFPA Mode Jam** : Une implémentation complète de `GFMidiFxPlugin` avec une refonte complète de l'interface inspirée du Roland RC-20.
  - Rangée de flux de signal : liste déroulante MAÎTRE → LCD ambre (nom de gamme en direct + étiquette de type) → chips CIBLES.
  - Le LCD sert également de sélecteur de type de gamme ; affiche le crochet `[TYPE]` uniquement pour les familles où le nom n'encode pas déjà le type (Standard, Jazz, Classique, Asiatique, Oriental).
  - Bouton d'activation/désactivation LED lumineux avec indicateur ON/OFF.
  - **Cibles multiples** : un slot Mode Jam peut contrôler simultanément n'importe quel nombre de slots clavier et vocodeur.
  - **Mode détection par note basse** : utilise la note active la plus basse sur le canal maître comme racine de gamme — idéal pour les lignes de basse marchante.
  - **Verrouillage de synchronisation BPM** (Désactivé / 1 temps / ½ mesure / 1 mesure) : la racine de gamme ne change qu'aux limites de temps (s'active pleinement à l'arrivée du transport Phase 4).
  - Disposition responsive : panneau deux rangées sur grands écrans (≥480 px) ; colonne empilée sur petits écrans (<480 px).
  - Réglages des bordures de touches et de l'atténuation des fausses notes déplacés des Préférences vers le slot Mode Jam.
- **Modèle de projet par défaut** : les nouveaux projets démarrent avec deux slots clavier et un slot Mode Jam préconfiguré (maître = canal 2, cible = canal 1, inactif par défaut).
- **Modèle `GFpaPluginInstance`** : sérialise/désérialise en `"type": "gfpa"` dans les fichiers `.gf` ; prend en charge plusieurs `targetSlotIds` (compatible avec l'ancien `targetSlotId` chaîne unique).
- **Registre de plugins GFPA** (`GFPluginRegistry`) : registre singleton pour tous les plugins intégrés et futurs plugins tiers.

### Modifié
- L'affichage du nom de gamme dans le rack Jam montre désormais la forme complète `"Do Mineur Blues"` (note fondamentale + nom de gamme) ; le crochet `[TYPE]` n'est affiché que lorsque la famille de gammes n'encode pas déjà le type.
- Le clavier virtuel n'expose plus d'option vocodeur dans son menu déroulant soundfont (le vocodeur est son propre type de slot).
- Le nouveau projet par défaut ne définit plus les rôles maître/esclave sur les slots clavier (concept de rôle remplacé par le slot GFPA Mode Jam).

### Supprimé
- **`JamSessionWidget` hérité** et préférence globale `ScaleLockMode` — tout le routage jam est désormais géré par le slot plugin GFPA Mode Jam.
- **Champs `GrooveForgeKeyboardPlugin.jamEnabled/jamMasterSlotId`** — nettoyage du code mort après migration GFPA.
- **`_buildMasterDropdown` / `_buildSlavesSection`** — remplacés par `GFpaJamModeSlotUI`.
- **Option vocodeur dans le menu soundfont du clavier** — le vocodeur est un type de slot dédié.

### Corrigé
- **Routage MIDI du vocodeur** : suppression du routage omni-mode erroné qui déclenchait le canal vocodeur pour toutes les entrées MIDI quel que soit le slot ciblé.
- **Blocage au démarrage** : ajout d'un verrou `_isConnecting` dans `MidiService` pour éviter les appels concurrents à `connectToDevice` lors de la course entre le timer de 2 secondes et `_tryAutoConnect` sur Linux.
- **Étiquettes de notes sur les touches blanches** : les étiquettes de noms de notes (ex. `C4`, `F#6`) s'affichent désormais correctement sur les touches blanches ainsi que sur les touches noires.
- **Gamme appliquée immédiatement lors du changement** : changer le type de gamme dans un slot Mode Jam se propage désormais à tous les canaux cibles sans nécessiter un cycle arrêt/redémarrage.
- **Vocodeur ciblable par le Mode Jam** : les slots vocodeur peuvent désormais être ajoutés comme cibles du Mode Jam, recevant le verrouillage de gamme de la même façon que les slots clavier.
- **Rembourrage en bas du rack** : ajout d'une marge en bas pour que le FAB ne chevauche plus le dernier slot du rack.

---

## [2.1.0] - 2026-03-08

### Ajouté
- **Hébergement de plugins VST3 externes** (Linux, macOS, Windows) : chargez n'importe quel bundle `.vst3` dans un slot de rack via la tuile « Parcourir VST3 » dans le panneau Ajouter un plugin.
- **Boutons de paramètres** : chaque slot VST3 affiche des chips de catégories (une par groupe de paramètres). Appuyer sur une chip ouvre une grille modale de widgets `RotaryKnob` avec recherche, filtre de sous-groupe et pagination (24 par page).
- **Fenêtre d'éditeur de plugin native** (Linux) : ouvre l'interface graphique propre au plugin VST3 dans une fenêtre X11 flottante. L'éditeur peut être ouvert, fermé et rouvert sans gel ni plantage.
- **Thread de sortie audio ALSA** : `dart_vst_host_alsa.cpp` — thread de lecture ALSA à faible latence consommant la sortie audio VST3 en temps réel.
- **Support VST3 mono-composant** : le contrôleur est interrogé depuis le composant lorsque `getControllerPtr()` retourne null (Aeolus, Guitarix).
- **Support multi-bus de sortie** : tous les bus de sortie audio sont configurés dynamiquement au resume (Surge XT Scene B, etc.).
- **Rechargement au démarrage** : les instances de plugins VST3 d'un projet `.gf` sont rechargées dans `VstHostService` au démarrage via l'écran de démarrage.
- **Persistance des paramètres** : les valeurs des paramètres VST3 sont stockées dans `Vst3PluginInstance.parameters` et sauvegardées dans le projet `.gf`.

### Architecture
- `packages/flutter_vst3/` vendorisé à la racine du projet (BSD-3-Clause, compatible MIT) ; `.git` imbriqué supprimé pour permettre la validation dans le dépôt.
- `dart_vst_host` converti en plugin Flutter FFI (`ffiPlugin: true`) avec des CMakeLists spécifiques par plateforme pour Linux (ALSA + X11), Windows (Win32) et macOS (Cocoa/CoreAudio).
- Import conditionnel par plateforme : `vst_host_service.dart` exporte l'implémentation desktop sur Linux/macOS/Windows et un stub sans opération sur mobile.

### Corrigé
- Plugins basés sur JUCE (Surge XT, DISTRHO) : `setComponentState()` appelé après l'init pour construire la référence interne du processeur.
- Fermeture de l'éditeur via le bouton X : `removed()` appelé sur le thread d'événements pour éviter le deadlock avec le thread GUI de JUCE.
- Réouverture après fermeture : attente des `g_cleanupFutures` pour s'assurer que `removed()` se termine avant un nouvel appel à `createView()`.

---

## [2.0.0] - 2026-03-08

### Ajouté
- **Rack de Plugins** : Le système de canaux fixes est remplacé par un rack de plugins dynamique et réorganisable. Chaque slot est une voie de synthèse indépendante avec son propre canal MIDI, sa soundfont/patch et son rôle en Mode Jam.
- **Plugin GrooveForge Keyboard** : Le synthé/vocodeur intégré est désormais une instance de plugin à part entière, avec une configuration par slot (soundfont, banque, patch, réglages du vocodeur) et une sauvegarde/restauration complète.
- **Glisser-Déposer pour Réordonner** : Les slots du rack peuvent être réordonnés librement en faisant glisser la poignée sur la gauche de chaque en-tête de slot.
- **Ajout / Suppression de Plugins** : Un bouton flottant ouvre un panneau pour ajouter de nouveaux slots GrooveForge Keyboard (ou des plugins VST3 sur ordinateur — Phase 2). Les slots peuvent être supprimés avec confirmation.
- **Rôles Maître / Esclave dans les En-têtes** : Chaque slot possède désormais un badge Maître/Esclave directement dans son en-tête. Un appui bascule le rôle ; le moteur du Mode Jam est mis à jour automatiquement.
- **Badge de Canal MIDI** : Chaque slot affiche son canal MIDI et permet de le modifier via un sélecteur, en évitant les conflits avec les autres slots.
- **Fichiers de Projet (format .gf)** : Les projets sont désormais sauvegardés et chargés sous forme de fichiers JSON `.gf`. Le menu de la barre d'application propose les actions Ouvrir, Enregistrer sous et Nouveau Projet.
- **Sauvegarde Automatique** : Chaque modification du rack est automatiquement persistée dans `autosave.gf` dans le répertoire documents de l'application, restaurant la session au prochain lancement.
- **Configuration par Défaut au Premier Lancement** : Au premier lancement, le rack est préconfiguré avec un slot Esclave sur le canal MIDI 1 et un slot Maître sur le canal MIDI 2.
- **Mode Jam Simplifié** : La barre du Mode Jam n'affiche plus les menus déroulants maître/esclave (gérés par slot dans le rack) ; elle se concentre désormais sur les contrôles démarrage/arrêt JAM et le type de gamme.

### Supprimé
- **Modale des Canaux Visibles** : Le dialogue "Filtrer les Canaux Visibles" est supprimé. Le rack est la liste des canaux — chaque slot est visible.
- **SynthesizerScreen** et **ChannelCard** : Remplacés par `RackScreen` et `RackSlotWidget`.

### Architecture
- Nouveau modèle abstrait `PluginInstance` avec `GrooveForgeKeyboardPlugin` et `Vst3PluginInstance` (stub Phase 2 pour ordinateur).
- Nouveau `RackState` ChangeNotifier qui gère la liste de plugins et synchronise le maître/esclave Jam avec `AudioEngine`.
- Nouveau `ProjectService` pour la gestion des fichiers `.gf` (JSON sauvegarde/chargement/autosave).

## [1.7.1] - 2026-03-07
### Ajouté
- **Avertissement de Larsen du Vocodeur** : Implémentation d'une modale de sécurité qui avertit les utilisateurs des risques de larsen lors de l'utilisation du vocodeur avec les micros et haut-parleurs internes. L'avertissement s'affiche une seule fois et peut être masqué définitivement.

### Corrigé
- **Régression de l'Entrée Audio Android** : Correction d'un problème critique où les micros internes et externes ne fonctionnaient plus sur Android en raison de permissions manquantes et d'une mauvaise gestion des identifiants d'appareils dans la couche native.

## [1.7.0] - 2026-03-07
### Ajouté
- **Vocodeur à Hauteur Absolue (Mode Natural)** : Refonte complète du mode haute fidélité utilisant la synthèse par grains **PSOLA (Pitch Synchronous Overlap and Add)**. Il capture désormais un cycle de votre voix pour déclencher des grains à durée fixe à la **fréquence MIDI exacte**. Cela préserve vos formants naturels et le caractère de vos voyelles, éliminant l'effet "accéléré" et garantissant un verrouillage parfait de la hauteur même si vous chantez faux.
- **Correction de la Persistence Audio (Linux)** : Résolution d'un problème où le périphérique d'entrée préféré n'était pas correctement initialisé au démarrage. Tous les réglages du vocodeur (Forme d'onde, Mixage de bruit, Gain, etc.) sont désormais correctement persistants et appliqués avant l'ouverture du flux audio.
- **Amélioration du Volume du Vocodeur** : Intégration d'une normalisation basée sur la valeur RMS dans le moteur PSOLA pour garantir que le mode Natural corresponde au volume ressenti des autres vocodeurs.
- **Noise Gate du Vocodeur** : Ajout d'un contrôle "GATE" dédié sur le panneau du vocodeur pour éliminer les bruits de fond et les larsens lors des passages silencieux.
- **Aperçu Zoomé des Boutons** : Ajout d'un aperçu agrandi du bouton qui s'affiche lors de l'interaction (maintien de 200ms ou glissement immédiat).
- **Bascule du Défilement Automatique** : Ajout d'une préférence utilisateur pour activer ou désactiver le défilement automatique de la liste des canaux lors de la lecture de notes MIDI (désactivé par défaut).
- **Sélection du périphérique de sortie audio** : Ajout d'un sélecteur de périphérique de sortie dans les Préférences, en complément du sélecteur de micro existant, pour router la sortie du vocodeur vers un haut-parleur ou casque spécifique.
- **Atténuation de la gigue AAudio** : Intégration d'un observateur de santé en arrière-plan qui surveille la stabilité du flux audio et déclenche un redémarrage silencieux du moteur si des problèmes persistants sont détectés.
- **Optimisation de la boucle interne DSP** : Réduction significative de la charge de traitement par échantillon en refactorisant la logique de synthèse audio centrale, améliorant les performances en temps réel sur les appareils mobiles.
- **Stabilité du moteur et Découplage Audio** : Amélioration massive de la stabilité globale de l'application et de la qualité sonore en découplant le cycle de vie audio de bas niveau du thread Flutter UI. Cela élimine le « son haché » et les ralentissements de l'interface qui apparaissaient après une utilisation prolongée.

### Modifié
- **Renommage du mode Vocodeur** : Le mode "Neutre" est désormais **"Natural"** pour mieux refléter son caractère vocal haute fidélité.
- **Réactivité des Boutons Rotatifs** : Amélioration du dimensionnement et de la disposition des boutons pour les écrans étroits/mobiles afin d'améliorer la précision tactile.
- **Disposition Adaptive du Vocodeur** : Optimisation avec bascule intelligente entre icônes et étiquettes pour conserver l'accessibilité sur petits écrans.
- **Redémarrage automatique du micro lors d'un changement d'appareil** : Changer le périphérique d'entrée ou de sortie dans les Préférences redémarre désormais automatiquement le moteur de capture audio sans nécessiter de clic sur « Actualiser le micro ».

### Corrigé
- **Verrouillage MIDI Absolu** : Correction du problème où le vocodeur suivait les imprécisions de hauteur du chanteur au lieu des notes du clavier.
- **Latence du Vocodeur Optimisée** : Performance en temps réel atteinte en découplant la capture du microphone du flux de lecture principal via un tampon circulaire sans verrou. Supprime le délai important (400ms+) causé par la synchronisation duplex d'Android.
- **Précision du Squelch** : Passage du noise gate en mode bypass lorsque des notes sont actives pour éviter l'occlusion sonore au début des phrases vocales.
- **Énumération des périphériques audio USB** : Passage aux requêtes Android `GET_DEVICES_ALL` avec filtrage par capacité, garantissant que les micros USB et les casques filaires sont toujours listés même en partageant un hub USB-C.
- **Périphérique en double dans la liste d'entrée** : Les casques USB bidirectionnels (avec micro et haut-parleur) n'apparaissent plus deux fois dans le sélecteur de micro — seul le côté source/mic est affiché.
- **Identifiant d'appareil obsolète après reconnexion** : Sélectionner un micro ou casque USB puis débrancher/rebrancher le hub (qui réattribue les identifiants) n'affiche plus « Déconnecté » — la sélection se réinitialise automatiquement au périphérique système par défaut.
- **Retour automatique sur déconnexion** : L'application écoute désormais les événements `AudioDeviceCallback` d'Android. Lorsqu'un périphérique d'entrée ou de sortie sélectionné est retiré, la sélection se réinitialise automatiquement au périphérique système par défaut.
- **Boucle de redémarrage du moteur audio** : Ajout d'un verrou de réentrée (`_isRestartingCapture`) avec un délai de refroidissement de 500 ms sur `restartCapture()` pour empêcher les événements de récupération Oboe de Fluidsynth de déclencher une boucle de redémarrage infinie.

## [1.6.1] - 2026-03-06
### Ajouté
- **Guide de l'utilisateur repensé** : Onglets réorganisés (Fonctionnalités, Connectivité MIDI, Soundfonts, Conseils musicaux).
- **Documentation du Vocodeur** : Ajout d'instructions détaillées sur l'utilisation des nouvelles fonctionnalités du vocodeur.
- **Conseils d'improvisation musicale** : Ajout d'une nouvelle section avec des notions théoriques pour aider les débutants à improviser avec les gammes.
- **Accueil automatique** : Le guide s'affiche désormais automatiquement au premier lancement ou après une mise à jour majeure.

## [1.6.0] - 2026-03-05
### Ajouté
- **Refonte du Vocodeur** : Vocodeur polyphonique à 32 bandes avec sélection de la forme d'onde porteuse (incluant le nouveau mode 'Neutre').
- **Entrée Audio Native** : Capture audio haute performance via miniaudio + FFI.
- **Contrôle UI Rotatif** : Nouveau widget personnalisé `RotaryKnob` pour une expérience plus tactile.
- **Contrôles Avancés du Vocodeur** : Ajout des paramètres de Bande Passante et d'injection de Sibilance.
- **Gestion de Session Audio** : Intégration avec `audio_session` pour un meilleur support du Bluetooth et du routage.
- **Indicateurs de Niveau Améliorés** : Retour visuel en temps réel pour les niveaux d'entrée et de sortie du vocodeur.

### Modifié
- **Optimisations de Performance** : Profil audio à faible latence et relâchement de notes optimisé.

## [1.5.2] - 2026-03-04
### Corrigé
- **Stabilisation du Relâchement d'Accord** : Optimisation de la logique de relâchement d'accord en mode Jam avec une fenêtre de stabilisation anti-rebond de 50ms, évitant le "scintillement" de l'identité de l'accord lors du levé naturel des doigts.

## [1.5.1] - 2026-03-04
### Ajouté
- **Connexion Instantanée d'appareils MIDI** : Lorsqu'un nouvel appareil MIDI est branché sur l'écran principal du synthétiseur, une invite automatique s'affiche permettant une connexion instantanée.
- **Reconnexion Automatique Améliorée** : Les appareils MIDI se reconnectent désormais de manière fiable même s'ils sont débranchés et rebranchés pendant l'exécution de l'application.

## [1.5.0] - 2026-03-04
### Ajouté
- **Internationalisation (i18n)** : Ajout d'un support complet pour la localisation de l'application.
- **Langue Française** : Traduction de l'intégralité de l'interface utilisateur et ajout d'un changelog en français (`CHANGELOG.fr.md`).
- **Préférences de Langue** : Les utilisateurs peuvent désormais changer dynamiquement la langue de l'application depuis l'écran des Préférences (Système, Anglais, Français).

## [1.4.5] - 2026-03-04
### Ajouté
- **Bascule des Bordures en Mode Jam** : Ajout d'une préférence utilisateur pour activer ou désactiver la visibilité des bordures autour des groupes de touches associées à la gamme en Mode Jam.
- **Mise en évidence des fausses notes en mode Jam** : Appuyer sur une touche physique hors gamme en mode Jam colore désormais la mauvaise touche initialement enfoncée en rouge et met en évidence la note cible correctement mappée en bleu, avec une préférence utilisateur pour désactiver optionnellement la coloration rouge.

## [1.4.4] - 2026-03-03
### Ajouté
- **Zones de clic en Mode Jam** : Les touches du piano virtuel en Mode Jam sont désormais regroupées avec les touches valides sur lesquelles elles se fixent, formant des zones cliquables unifiées entourées de bordures colorées subtiles.

## [1.4.3] - 2026-03-02
### Corrigé
- **Artéfacts du Piano Virtuel** : Correction d'un bug où l'ombrage du piano virtuel ne se mettait pas à jour immédiatement lors du démarrage ou de l'arrêt du Mode Jam.
- **Interférence de défilement** : Empêchement du défilement vertical de l'écran principal lors de l'exécution de gestes sur les touches du piano virtuel.

## [1.4.2] - 2026-03-02
### Ajouté
- **Synchronisation réactive du Mode Jam** : Les étiquettes de gamme et les visuels du piano virtuel (touches grisées) se mettent désormais à jour en temps réel lorsque la gamme maître change ou lorsque les configurations des canaux esclaves sont modifiées.

### Modifié
- **Évolutivité du Piano Virtuel** : Les canaux esclaves grisent désormais visuellement les touches qui n'appartiennent pas à la gamme actuelle du canal maître.
- **Performances de l'interface utilisateur améliorées** : Correction des problèmes d'imbrication complexe des widgets dans `ChannelCard` pour garantir des constructions de l'interface utilisateur propres et réactives.

### Corrigé
- **Comportement des Glissandos** : Les notes en dehors de la gamme actuelle continuent de sonner si elles font partie d'un glissando en cours au lieu d'être arrêtées brusquement.
- **Artéfacts du Piano Virtuel** : Résolution des artéfacts de transparence du clavier en utilisant des couleurs unies pour les touches désactivées.

## [1.4.1] - 2026-02-28
### Ajouté
- **Gestes expressifs configurables** : Les utilisateurs peuvent désormais affecter indépendamment des actions (Aucune, Pitch Bend, Vibrato, Glissando) aux gestes verticaux et horizontaux sur les touches.
- **Préférences de gestes unifiées** : Configuration de haut niveau dans l'écran des Préférences avec de nouveaux menus déroulants spécifiques aux axes.
- **Optimisation des permissions Android** : Découplage du Bluetooth de la Localisation pour Android 12+. L'accès à la localisation n'est plus requis sur les appareils modernes.
- **Amélioration de la réactivité de l'interface utilisateur** : Refonte de l'écran des Préférences avec une disposition adaptative pour éviter l'écrasement du texte sur les appareils mobiles étroits.

### Modifié
- **Optimisation des performances** : La détection d'accords en mode Jam est désormais asynchrone, ce qui réduit considérablement la latence de l'interface utilisateur lors du suivi intensif des performances.

### Corrigé
- Résolution d'un crash d'exécution `Provider` au démarrage de l'application.
- Correction d'un avertissement de linting mineur dans la logique de `VirtualPiano`.

## [1.4.0] - 2026-02-28
### Ajouté
- **Gestes expressifs** : Introduction du Pitch Bend vertical et du Vibrato horizontal sur le piano virtuel.
- **Verrouillage du défilement par les gestes** : Suppression automatique du défilement de la liste de pianos pendant l'exécution de gestes expressifs pour éviter les mouvements accidentels.
- **Accords Jam indépendants** : Chaque canal détecte et affiche désormais son propre accord indépendamment en mode Jam.
- **Visibilité dynamique des esclaves** : Les noms d'accords des canaux esclaves se masquent désormais automatiquement lorsqu'ils ne jouent pas activement.

### Modifié
- Affinage des badges d'accords en mode Jam en supprimant le préfixe "JAM:" pour une esthétique plus épurée.
- Les noms de gammes sur tous les canaux font correctement référence au contexte d'accord du Maître pour un retour de performance synchronisé.

## [1.3.6] - 2026-02-28
### Ajouté
- Nouvelle section "À propos" dans l'écran des Préférences.
- Intégration du visualiseur de Changelog pour voir l'historique des modifications directement dans l'application.

## [1.3.5] - 2026-02-28
### Ajouté
- Optimisation de l'espace vertical pour les touches du piano virtuel. Réduction du remplissage et des marges sur l'écran principal et les cartes de canaux pour améliorer la jouabilité sur les appareils mobiles/tablettes.

## [1.3.4] - 2026-02-28
### Modifié
- Le "Glissando" du piano virtuel (Glisser pour Jouer) est désormais activé par défaut pour les nouvelles installations et les réinitialisations de préférences.

## [1.3.3] - 2026-02-28
### Ajouté
- Style "en boîte" unifié pour le Maître Jam, les Esclaves et les contrôles de Gamme dans les dispositions horizontales et verticales.
- Disposition de la barre latérale Jam centrée verticalement avec un encombrement plus compact (95px de largeur).
- Nouvelles icônes interactives pour les listes déroulantes pour signaler clairement la cliquabilité.

### Corrigé
- Erreur d'assertion Flutter lorsque `itemHeight` était défini trop bas dans les listes déroulantes Jam.
- La barre latérale verticale se centre désormais correctement verticalement sur le bord gauche.

## [1.3.2] - 2026-02-27

### Ajouté
- **Interface utilisateur Jam en mode double:** Refonte du widget de session Jam avec une isolation de disposition stricte. Le paysage mobile dispose désormais d'une barre latérale verticale premium et étiquetée, tandis que les affichages portrait/étroits utilisent une barre horizontale ultra-compacte et correctement ordonnée.
- **Étiquettes subtiles:** Ajout de minuscules étiquettes à contraste élevé aux modes d'interface utilisateur Jam horizontaux et verticaux pour une meilleure clarté lors des performances.

### Corrigé
- **Cadrage de l'écran de démarrage:** Modification de la mise à l'échelle de l'image de l'écran de démarrage pour empêcher le cadrage sur les affichages portrait.
- **Restauration de la barre Jam:** Restauration de l'ordre hérité des widgets (Jam, Master, Slaves, Scale) et du dimensionnement compact des conteneurs dans l'en-tête horizontal.
- **Redondance des étiquettes:** Suppression des étiquettes en double dans la barre latérale verticale pour une esthétique plus épurée.

## [1.3.1] - 2026-02-27

### Ajouté
- **Guide d'utilisation interactif:** Un guide complet à plusieurs onglets intégré à l'application remplaçant l'ancienne modale d'aide CC. Il couvre la connectivité, les soundfonts, le mapping CC et le mode Jam.
- **Actions système exhaustives:** Les 8 actions CC MIDI de niveau système (1001-1008) sont désormais entièrement implémentées et documentées, y compris les balayages Patch/Bank absolus.

### Modifié
- **Renommage des actions système:** "Basculer le verrouillage de la gamme" (1007) a été renommé en "Démarrer/Arrêter le mode Jam" pour mieux refléter son rôle principal lors des performances.
- **Descriptions des actions améliorées:** Les descriptions dans le service de mapping CC et le Guide sont désormais plus descriptives et précises.

## [1.3.0] - 2026-02-27

### Ajouté
- **Noms de gammes musicaux:** De vrais noms descriptifs (par exemple, Dorien, Mixolydien, Gamme altérée) sont désormais affichés dans l'interface utilisateur au lieu d'étiquettes génériques.
- **Mode Jam intelligent:** Refonte majeure du moteur du mode Jam pour prendre en charge le verrouillage des gammes multi-canaux et le calcul dynamique du mode en fonction de l'accord du Maître.
- **Propagation de l'interface utilisateur améliorée:** Les noms descriptifs des gammes sont désormais propagés à tous les composants de l'interface utilisateur, offrant un meilleur retour musical lors des performances.

### Modifié
- **Mode de verrouillage par défaut:** Le "Mode Jam" est désormais la préférence de verrouillage de gamme par défaut.

### Corrigé
- **Stabilisation du relâchement d'accord:** Implémentation d'une logique de préservation des pics avec une période de grâce de 30 ms pour empêcher le "scintillement" de l'identité de l'accord lors des transitions de relâchement.
## [1.2.1] - 2026-02-27

### Ajouté
- **Réinitialiser les préférences:** Ajout d'une fonctionnalité "Réinitialiser toutes les préférences" dans l'écran des Préférences avec une boîte de dialogue de confirmation pour restaurer les paramètres d'usine.
- **Interface utilisateur Soundfont améliorée:** La soundfont par défaut s'affiche désormais comme "Soundfont par défaut", apparaît en premier dans les listes et est protégée contre la suppression.

### Corrigé
- **Stabilité Linux:** Résolution d'un plantage et d'entrées de soundfont dupliquées causés par des erreurs logiques dans l'état de chargement de la soundfont.
- **Pipeline audio macOS:** Refonte complète du moteur audio macOS pour utiliser un seul `AVAudioEngine` partagé avec 16 bus de mixage, offrant de meilleures performances et corrigeant les problèmes de "pas de son".
- **Soundfonts personnalisées macOS:** Suppression d'une boucle de copie de fichiers redondante qui provoquait `PathNotFoundException` et ajout d'un repli automatique de banque (MSB 0) pour corriger l'erreur de chargement `-10851`.
- **Améliorations audio:** Augmentation du volume audio par défaut sur macOS de 15 dB pour une meilleure parité avec les autres plates-formes.
- **Migration de chemin:** Implémentation d'une couche de migration robuste pour déplacer automatiquement les anciens chemins de soundfonts vers le nouveau stockage interne sécurisé.


## [1.2.0] - 2026-02-26

### Ajouté
- Implémentation d'une icône d'application personnalisée pour toutes les plates-formes.
- Ajout d'un écran de démarrage natif (Android, iOS) pour une expérience de démarrage fluide.
- Création d'un écran de démarrage Flutter dynamique en plein écran qui affiche la progression de l'initialisation (chargement des préférences, démarrage des backends, etc.).

## [1.1.0] - 2026-02-26

### Ajouté
- Intégration d'une Soundfont General MIDI par défaut et légère (`TimGM6mb.sf2`) pour que l'application produise des sons prêts à l'emploi sur toutes les plates-formes sans nécessiter de téléchargement manuel.
- Ajout d'une barre de défilement horizontale au piano virtuel.
- Ajout d'une préférence pour personnaliser le nombre par défaut de touches de piano visibles à l'écran.

### Modifié
- Le piano virtuel s'initialise désormais centré sur le Do central (C4) au lieu de tout à gauche.
- Réarchitecture du défilement automatique du piano virtuel pour suivre les notes actives de manière robuste.
- La vue synthétiseur s'adapte gracieusement aux rapports d'aspect ultra-larges/courts (par exemple, les téléphones portables en paysage) en affichant un canal unique verticalement.

## [1.0.1] - 2026-02-26

### Modifié
- Remplacement du mode de configuration du canal par des listes déroulantes interactives pour la Soundfont, le Patch et la Bank directement sur la `ChannelCard`.
- Rendu adaptatif de la disposition de la liste déroulante en fonction de la largeur de l'écran.

## [1.0.0] - 2026-02-26

### Ajouté
- Version initiale du projet.
- Capacité de base à analyser le MIDI.
- Compatibilité Bluetooth LE.
- Piano virtuel interactif via la souris/le toucher.
- Analyse et identification des accords en temps réel.
- Écran des préférences de l'utilisateur pour sélectionner les périphériques MIDI de sortie ou les Soundfonts internes.
- Analyse automatique des canaux et architecture des composants de l'interface utilisateur `ChannelCard`.
- Fonctionnalité d'accords de verrouillage de gamme pour contraindre les touches jouées.
