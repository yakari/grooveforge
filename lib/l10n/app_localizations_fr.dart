// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'GrooveForge Synth';

  @override
  String get loadingText => 'Initialisation du moteur de synthèse...';

  @override
  String get preferencesTitle => 'Préférences';

  @override
  String get midiConnectionSection => 'Connexion MIDI';

  @override
  String get connectMidiDevice => 'Connecter un appareil MIDI';

  @override
  String get notConnected => 'Non connecté';

  @override
  String get selectMidiDeviceDialogTitle => 'Sélectionner un appareil MIDI';

  @override
  String get midiNewDeviceDetected => 'Nouvel appareil MIDI détecté';

  @override
  String midiConnectNewDevicePrompt(String deviceName) {
    return 'Connecter à $deviceName ?';
  }

  @override
  String get midiBluetoothScanning =>
      'Recherche d\'appareils MIDI Bluetooth...';

  @override
  String get midiBluetoothOff =>
      'Le Bluetooth est désactivé. Activez-le pour trouver les appareils MIDI sans fil.';

  @override
  String get midiBluetoothPermissionDenied =>
      'GrooveForge a besoin de l\'autorisation Appareils à proximité pour trouver les appareils MIDI Bluetooth.';

  @override
  String get midiBluetoothOpenSettings => 'Ouvrir les réglages';

  @override
  String get midiBluetoothRetry => 'Réessayer';

  @override
  String get midiNoDevicesFound =>
      'Aucun appareil MIDI trouvé. Branchez un contrôleur USB ou allumez un contrôleur MIDI Bluetooth.';

  @override
  String get midiDeviceConnected => 'Connecté';

  @override
  String midiConnectFailed(String deviceName) {
    return 'Impossible de se connecter à $deviceName.';
  }

  @override
  String get actionConnect => 'Connecter';

  @override
  String get actionIgnore => 'Ignorer';

  @override
  String get soundfontsSection => 'Soundfonts';

  @override
  String get loadSoundfont => 'Charger une Soundfont (.sf2)';

  @override
  String get noSoundfontsLoaded => 'Aucune soundfont chargée.';

  @override
  String get defaultSoundfont => 'Soundfont par défaut';

  @override
  String get routingControlSection => 'Routage et Contrôle';

  @override
  String get ccMappingPreferences => 'Préférences de mapping CC';

  @override
  String get ccMappingPreferencesSubtitle =>
      'Associez les potards matériels aux effets GM et actions système';

  @override
  String get keyGesturesSection => 'Gestes sur les touches';

  @override
  String get verticalInteraction => 'Interaction verticale (défaut)';

  @override
  String get verticalInteractionSubtitle =>
      'Glissez vers le haut/bas sur une touche — modifiable par slot';

  @override
  String get horizontalInteraction => 'Interaction horizontale (défaut)';

  @override
  String get horizontalInteractionSubtitle =>
      'Glissez à gauche/droite sur une touche — modifiable par slot';

  @override
  String get actionSave => 'SAUVEGARDER';

  @override
  String get actionDone => 'Terminé';

  @override
  String chNumber(int channel) {
    return 'CH $channel';
  }

  @override
  String get patchLoadSoundfont => 'Charger une soundfont via les préférences';

  @override
  String get patchDefaultSoundfont => 'Soundfont par défaut';

  @override
  String get patchSoundfontNoneMidiOnly => 'Aucune (MIDI seulement)';

  @override
  String get rackSlotKeyboardMidiOnlyShort => 'MIDI seul';

  @override
  String patchUnknownProgram(int program) {
    return 'Programme inconnu $program';
  }

  @override
  String patchBank(int bank) {
    return 'Banque $bank';
  }

  @override
  String get ccTitle => 'Préférences de Mapping CC';

  @override
  String get ccActiveMappings => 'Mappings Actifs';

  @override
  String get ccAddMapping => 'Ajouter un Mapping';

  @override
  String get ccWaitingForEvents => 'En attente d\'événements MIDI...';

  @override
  String ccLastEventCC(int cc, int val) {
    return 'Dernier Événement : CC $cc (Valeur : $val)';
  }

  @override
  String ccLastEventNote(String type, int note, int velocity) {
    return 'Dernier Événement : Note $type $note (Vélocité : $velocity)';
  }

  @override
  String ccReceivedOnChannel(int channel) {
    return 'Reçu sur le Canal $channel';
  }

  @override
  String get ccInstructions =>
      'Bougez un fader ou jouez une note sur votre contrôleur MIDI pour identifier instantanément ses données internes ici.';

  @override
  String get ccNoMappings =>
      'Aucun mapping personnalisé défini.\nCliquez ci-dessous pour en ajouter un.';

  @override
  String ccUnknownSequence(int cc) {
    return 'CC $cc';
  }

  @override
  String get ccRoutingAllChannels => 'Tous les Canaux';

  @override
  String get ccRoutingSameAsIncoming => 'Même que le signal entrant';

  @override
  String ccRoutingChannel(int channel) {
    return 'Canal $channel';
  }

  @override
  String ccMappingHardwareToTarget(int incoming, String targetName) {
    return 'CC Matériel $incoming ➔ Mappé vers $targetName';
  }

  @override
  String ccMappingRouting(String channelStr) {
    return 'Routage : $channelStr';
  }

  @override
  String get ccNewMappingTitle => 'Nouveau Mapping CC';

  @override
  String get ccIncomingLabel => 'CC Matériel Entrant (ex: 20)';

  @override
  String get ccTargetEffectLabel => 'Effet GM Cible';

  @override
  String get ccTargetChannelLabel => 'Canal Cible';

  @override
  String get ccSaveBinding => 'Sauvegarder l\'Assignation';

  @override
  String get ccMuteChannelsLabel => 'Canaux à couper/rétablir';

  @override
  String ccMuteChannelsSummary(String channels) {
    return 'Canaux : $channels';
  }

  @override
  String get ccMuteNoChannels => 'Aucun canal sélectionné';

  @override
  String ccTargetEffectFormat(String name, int cc) {
    return '$name (CC $cc)';
  }

  @override
  String get actionNone => 'Aucun';

  @override
  String get actionPitchBend => 'Pitch Bend';

  @override
  String get actionVibrato => 'Vibrato';

  @override
  String get actionGlissando => 'Glissando';

  @override
  String get virtualPianoDisplaySection => 'Affichage du Clavier Virtuel';

  @override
  String get visibleKeysTitle => 'Nombre de touches (défaut)';

  @override
  String get visibleKeysSubtitle =>
      'Touches blanches affichées sans override par slot';

  @override
  String get pianoVelocityTitle => 'Vélocité des touches';

  @override
  String get pianoVelocitySubtitle =>
      'La force des notes jouées sur le clavier à l\'écran. Au toucher : plus on appuie près du bord avant de la touche, plus c\'est fort.';

  @override
  String get pianoVelocityTouch => 'Au toucher';

  @override
  String get pianoVelocitySoft => 'Doux';

  @override
  String get pianoVelocityMedium => 'Moyen';

  @override
  String get pianoVelocityLoud => 'Fort';

  @override
  String get keys25 => '25 touches (15 blanches)';

  @override
  String get keys37 => '37 touches (22 blanches)';

  @override
  String get keys49 => '49 touches (29 blanches)';

  @override
  String get keys88 => '88 touches (52 blanches)';

  @override
  String get notationFormatTitle => 'Format de Notation Musicale';

  @override
  String get notationFormatSubtitle => 'Comment les accords sont affichés';

  @override
  String get notationStandard => 'Standard (C, D, E)';

  @override
  String get notationSolfege => 'Solfège (Do, Ré, Mi)';

  @override
  String get prefAboutMadeWith => 'Fait avec Flutter à Paris';

  @override
  String get splashStartingEngine => 'Démarrage du moteur audio...';

  @override
  String get splashLoadingPreferences => 'Chargement des préférences...';

  @override
  String get splashStartingFluidSynth => 'Démarrage de FluidSynth...';

  @override
  String get splashRestoringState => 'Restauration de l\'état...';

  @override
  String get splashCheckingSoundfonts => 'Vérification des soundfonts...';

  @override
  String get splashExtractingSoundfont =>
      'Extraction de la soundfont par défaut...';

  @override
  String get splashReady => 'Prêt';

  @override
  String get synthTooltipUserGuide => 'Guide d\'Utilisateur';

  @override
  String get synthTooltipSettings => 'Paramètres & Configuration';

  @override
  String get actionCancel => 'Annuler';

  @override
  String get aftertouchEffectTitle => 'Effet Aftertouch (défaut)';

  @override
  String get aftertouchEffectSubtitle =>
      'Router la pression du clavier vers ce CC — modifiable par slot';

  @override
  String get aboutSection => 'À propos';

  @override
  String get versionTitle => 'Version';

  @override
  String get viewChangelogTitle => 'Voir le Changelog';

  @override
  String get viewChangelogSubtitle => 'Historique des modifications';

  @override
  String get changelogDialogTitle => 'Changelog';

  @override
  String get closeButton => 'Fermer';

  @override
  String get errorLoadingChangelog => 'Erreur lors du chargement du changelog.';

  @override
  String get resetPreferencesButton => 'Réinitialiser toutes les préférences';

  @override
  String get resetPreferencesDialogTitle => 'Tout réinitialiser ?';

  @override
  String get resetPreferencesDialogBody =>
      'Cela effacera tous vos réglages, soundfonts chargées et assignations personnalisées. Action irréversible.';

  @override
  String get cancelButton => 'Annuler';

  @override
  String get confirmButton => 'OK';

  @override
  String get selectFile => 'Sélectionner un fichier';

  @override
  String get selectDirectory => 'Sélectionner un dossier';

  @override
  String get filePickerAllowedTypes => 'Types autorisés';

  @override
  String get resetEverythingButton => 'Tout réinitialiser';

  @override
  String get languageTitle => 'Langue';

  @override
  String get languageSubtitle => 'Langue de l\'interface';

  @override
  String get languageSystem => 'Système (défaut)';

  @override
  String get languageEnglish => 'Anglais';

  @override
  String get languageFrench => 'Français';

  @override
  String get guideTitle => 'Guide de l\'utilisateur';

  @override
  String get guideTabMidi => 'Contrôleurs MIDI';

  @override
  String get guideTabPatch => 'Câbles';

  @override
  String get guidePatchGroupInstruments => 'Instruments';

  @override
  String get guidePatchGroupRhythm => 'Batterie et loopers';

  @override
  String get guidePatchGroupCustom => 'Vos propres plugins';

  @override
  String get guidePatchSlotKeyboard => 'Clavier';

  @override
  String get guidePatchSlotKeyboardDesc =>
      'Joue un piano ou n\'importe quel son d\'une soundfont (.sf2). Réglez-le sur Aucune (MIDI seulement) pour qu\'il serve seulement à envoyer des notes aux autres modules. Une touche jouée près de son bord avant sonne plus fort que près du fond ; Préférences > Vélocité des touches permet de fixer une seule force.';

  @override
  String get guidePatchSlotVocoder => 'Vocodeur';

  @override
  String get guidePatchSlotVocoderDesc =>
      'Votre voix au micro devient un synthé qui joue les notes tenues.';

  @override
  String get guidePatchSlotJam => 'Mode Jam';

  @override
  String get guidePatchSlotJamDesc =>
      'Garde un clavier dans la gamme des accords joués sur un autre clavier.';

  @override
  String get guidePatchSlotVst3 => 'Plugin VST3';

  @override
  String get guidePatchSlotVst3Desc =>
      'Charge un instrument ou un effet VST3 installé sur votre ordinateur.';

  @override
  String get guidePatchSlotVst3DesktopOnly =>
      'Les plugins VST3 ne fonctionnent que sur Linux, macOS et Windows, pas sur Android ni dans la démo web.';

  @override
  String get guidePatchTitle => 'La vue de câblage';

  @override
  String get guidePatchIntro =>
      'Touchez l\'icône de câble au bout de la barre du looper, sous le transport, pour voir l\'arrière de chaque module. La flèche de retour, ou l\'icône du rack à côté des câbles, vous ramène à l\'avant. Les entrées sont à gauche de chaque module, les sorties à droite. Touchez la poignée d\'un module pour le replier : ses prises rapetissent sur une ou deux lignes, câbles toujours branchés. Pour ranger les câbles à côté des modules plutôt que de les laisser pendre, activez l\'option dans les Préférences. Touchez le nom d\'un module pour mettre ses câbles en évidence. Maintenez la poignée d\'un module pour le déplacer, câbles compris.';

  @override
  String get guidePatchDrawTitle => 'Tirer un câble';

  @override
  String get guidePatchDrawBody =>
      'Appuyez longuement sur une prise libre et glissez. Les prises qui acceptent le câble s\'allument. Relâchez sur l\'une d\'elles pour brancher, ailleurs pour annuler. Une sortie ne se branche que sur une entrée de la même couleur. Une prise qui a déjà un câble affiche un + sous son nom : appuyez longuement sur le + pour en tirer un câble de plus. Plus rapide, et aussi sur un module plié : touchez la prise, retouchez-la en gardant le doigt appuyé, et glissez. Sur ordinateur, Maj + clic sur la prise.';

  @override
  String get guidePatchDisconnectTitle => 'Déplacer ou retirer un câble';

  @override
  String get guidePatchDisconnectBody =>
      'Touchez un câble n\'importe où : il s\'illumine et une barre apparaît au-dessus de votre doigt. Son bouton de débranchement retire le câble. Touchez le nom de l\'un des deux bouts pour le brancher sur un autre module, choisi dans une liste.\nOu maintenez une prise où le câble est branché, entrée ou sortie : le câble vient au bout du doigt, toujours branché à l\'autre bout. Lâchez-le sur une autre prise pour le déplacer, ailleurs pour le retirer. Si plusieurs câbles partent d\'une même prise, le dernier branché sort en premier. Supprimer un module retire aussi ses câbles.';

  @override
  String get guidePatchDataTitle => 'Câbles d\'harmonie';

  @override
  String get guidePatchDataBody =>
      'Le Mode Jam et Xen n\'ont que des prises MIDI. Le MIDI OUT d\'un clavier vers leur MIDI IN leur donne ses accords : le Mode Jam en tire sa gamme, Xen sa tonique. Leur MIDI OUT vers le MIDI IN d\'un clavier verrouille ce clavier sur la gamme. Depuis Xen, il réaccorde aussi le clavier, toujours les deux : SNAP et TUNE dans le panneau de Xen coupent l\'un ou l\'autre pour tous ses claviers. L\'Harmoniseur et l\'Autotune acceptent aussi ces câbles sur leur MIDI IN.\nCes câbles sont violets, turquoise pour Xen, et ne portent aucune note. Pendant que vous tirez un câble, les prises qui n\'en feraient rien restent sombres. Les câbles et les menus des panneaux sont toujours d\'accord.';

  @override
  String get guidePatchSharedEffectTitle => 'Un effet, un signal';

  @override
  String get guidePatchSharedEffectBody =>
      'Un effet garde en mémoire le son qui le traverse (la queue d\'une reverb, la ligne d\'un delay) : il ne peut donc traiter qu\'un seul signal. Deux claviers branchés directement dans la même reverb, ça marche : ils sont d\'abord mélangés. Un clavier directement dans une reverb et un autre qui passe par un harmoniseur avant la même reverb, ce sont deux signaux différents, et GrooveForge refuse le câble.';

  @override
  String get guidePatchSharedEffectWorkaround =>
      'Si un câble est refusé pour cette raison, ajoutez un deuxième exemplaire de l\'effet et branchez-y l\'autre signal.';

  @override
  String get guidePatchTip => 'Les câbles sont enregistrés avec le projet.';

  @override
  String get guideXenTitle => 'Xen : gammes et accordages';

  @override
  String get guideXenBody =>
      'Xen garde chaque note jouée dans une gamme. Tenez une touche et touchez une gamme : la touche tenue devient la tonique, jusqu\'à ce que vous recommenciez. Choisir une gamme allume aussi Xen.\nSNAP déplace les notes hors de la gamme vers la plus proche qui va bien ; le piano les grise. TUNE joue l\'accordage propre de la gamme, pour celles dont les notes tombent entre les touches du piano : ces touches portent une bande turquoise et leur écart en cents. SNAP et TUNE s\'activent séparément.\nLe menu Famille propose les modes occidentaux, les maqamat arabes et turcs, les ragas indiens, des gammes chinoises, japonaises et coréennes, des accordages de gamelan, les tempéraments historiques et bien d\'autres. Mes gammes contient celles que vous créez ou importez depuis des fichiers Scala (.scl).';

  @override
  String get guideJamModeTitle => 'Mode Jam';

  @override
  String get guideJamModeBody =>
      'Le Mode Jam sert à deux claviers : l\'un joue les accords, l\'autre improvise. Dans son panneau, Suivre désigne le clavier dont les accords fixent la gamme, et l\'onglet Modules liste les claviers qui le suivent. Chaque note qu\'ils jouent est ramenée dans cette gamme. Choisissez Grille d\'accords du morceau sous Suivre pour suivre les accords écrits dans la grille du morceau, sans que personne ne les joue. Vous pouvez aussi tirer les liens dans la vue de câblage : le MIDI OUT du clavier d\'accords vers le MIDI IN du Mode Jam, le MIDI OUT du Mode Jam vers le MIDI IN de chaque clavier qui suit.';

  @override
  String get guideVocoderTitle => 'Vocodeur';

  @override
  String get guideVocoderBody =>
      'Touchez + et choisissez Vocodeur : il arrive câblé à un Live Input (votre micro) et à votre premier clavier. Chantez ou parlez dans le micro en tenant des notes sur ce clavier : votre voix façonne un synthé qui les joue, micro-intervalles de Xen compris. N\'importe quel son peut parler à la place, une boucle ou une guitare. Essayez les ondes porteuses (Dent de scie, Carrée, Choral), ou Harmonie, qui retire le synthé et transpose votre propre voix sur les touches tenues.';

  @override
  String get guideThereminTitle => 'Thérémine et Stiletto';

  @override
  String get guideThereminBody =>
      'Le Thérémine se joue sur son pavé : glissez de haut en bas pour la hauteur, de gauche à droite pour le volume. Avec l\'entrée Caméra (Android, iOS et macOS), la caméra frontale mesure la distance de votre main : plus près, plus aigu ; assez loin, silence. Son règle la note la plus grave, le nombre d\'octaves du pavé et le vibrato.\nLe Stiletto est un clavier métallique qu\'on joue en touchant ou en glissant avec le stylet. Il joue une note à la fois et glisse d\'une touche à l\'autre sans clic ; montez ou descendez le doigt pour le vibrato. Étendue affiche une ou deux octaves : une seule donne des touches plus larges sur téléphone. Son choisit la forme d\'onde ; Effets 8 bits ajoute du bruit, un sous-oscillateur, une résolution réduite et un arpège très rapide, comme sur les vieilles consoles.';

  @override
  String get guideDrumGeneratorTitle => 'Générateur de batterie';

  @override
  String get guideDrumGeneratorBody =>
      'Joue un pattern de batterie au tempo du transport, de la bossa nova au metal. Swing retarde les contretemps. Feeling humain va d\'une grille stricte à un batteur qui respire. Le décompte joue quelques coups avant le pattern, et Fill tous les ajoute un fill toutes les quelques mesures.\nLa grille du morceau (bouton des blocs dans la barre de transport, ou Grille du morceau sur cette carte) découpe un morceau entier en blocs (intro, couplet, refrain, pont, break, fin). Touchez + pour en ajouter un, touchez un bloc pour le modifier, gardez le doigt appuyé pour le déplacer. Sans bloc Fin, la grille tourne en boucle ; avec, la batterie termine le morceau et arrête le transport.\nJoue sur envoie les coups à un autre instrument, la batterie d\'un Chip par exemple : il pose un câble depuis la sortie MIDI du module, que vous pouvez aussi brancher à la main, sur plusieurs instruments. Sans câble, la batterie joue sur sa propre soundfont.\nLes patterns sont des fichiers .gfdrum : vous pouvez ajouter les vôtres.';

  @override
  String get guideBassGeneratorTitle => 'Générateur de basse';

  @override
  String get guideBassGeneratorBody =>
      'Joue tout seul une ligne de basse sur les accords écrits dans la grille du morceau (touchez un bloc de la grille pour les écrire). Choisissez l\'instrument sur lequel il joue dans Joue sur, un Riff sur son octave grave par exemple (le menu pose un câble depuis sa sortie MIDI, que vous pouvez aussi brancher à la main, sur plusieurs instruments), puis un style : fondamentale, fondamentale et quinte, octaves, walking (une ligne jazz qui mène à chaque accord, jamais tout à fait la même) ou arpège (quatre motifs). Suivre la grosse caisse le fait jouer avec la grosse caisse du générateur de batterie. Il se tait là où aucun accord n\'est écrit, et ses notes ne sont pas enregistrées par le Looper MIDI.';

  @override
  String get guideLoopersTitle => 'Loopers';

  @override
  String get guideLoopersBody =>
      'Le Looper MIDI enregistre les notes jouées et les répète en boucle. Il n\'a pas besoin de câbles : il écoute tous les instruments du rack, après leurs MIDI FX, et donne à chaque instrument joué sa propre piste, rejouée sur cet instrument. Retournez le rack pour voir ce qu\'il écoute. Avec une grille du morceau (bouton des blocs dans la barre de transport), choisissez une section à côté de Rec : le looper enregistre en entier le prochain bloc de cette section et le rejoue dans chaque bloc de cette section. Sous les boutons, le looper indique combien de temps il attend ; pour avancer, touchez cette section dans la barre de song form sous la barre de transport. Stop coupe les boucles ; un deuxième appui arrête le transport, que suivent la batterie et la basse. Le Looper Audio enregistre le son, et permet aussi l\'overdub et la lecture à l\'envers.\nLes deux attendent la mesure suivante pour enregistrer et arrondissent la boucle à des mesures entières, pour que les boucles restent calées entre elles.\nLe Looper Audio enregistre ce qui arrive sur son AUDIO IN : branchez-y d\'abord un instrument ou une Entrée live.';

  @override
  String get guideMidiFxTitle => 'MIDI FX';

  @override
  String get guideMidiFxBody =>
      'Les MIDI FX modifient les notes entre le clavier et son son. Chord Expand transforme une note en accord. Harmoniseur MIDI ajoute des notes d\'harmonie au-dessus ou en dessous de chaque note. Arpégiateur joue les notes tenues l\'une après l\'autre, en rythme. Transposeur décale tout, jusqu\'à deux octaves. Courbe de vélocité change le volume des notes douces et fortes. Gate ne laisse passer que les notes dans une plage de vélocité ou de hauteur. Microtone fond les notes tenues en une seule hauteur microtonale.\nCâblez le MIDI OUT d\'un clavier dans le MIDI IN d\'un FX. Pour enchaîner des FX, câblez le MIDI OUT de l\'un dans le MIDI IN du suivant. Laissé libre, le MIDI OUT du dernier FX renvoie les notes au clavier : la vue de câblage le montre en pointillés. Câblé vers un autre instrument, Riff par exemple, c\'est lui qui joue le résultat, et le clavier joue vos notes telles quelles. Pour entendre le résultat sur les deux, câblez-le aussi vers le MIDI IN du clavier : aucune note ne fait le tour de cette boucle. Deux FX câblés au même clavier jouent en parallèle.';

  @override
  String get guideMidiTitle => 'Brancher un contrôleur';

  @override
  String get guideMidiBody =>
      'GrooveForge fonctionne avec les claviers et pads MIDI USB (avec un adaptateur OTG sur un téléphone) et avec les appareils MIDI Bluetooth.';

  @override
  String get guideMidiBestPracticeTitle => 'Un clavier ou deux ?';

  @override
  String get guideMidiBestPracticeBody =>
      'Un seul clavier suffit : un nouveau projet associe un GrooveForge Keyboard à un module Xen. Xen démarre éteint et s\'allume dès que vous choisissez une gamme : tenez une note et appuyez sur un bouton de gamme.\nUn deuxième clavier, ou un contrôleur coupé en deux, sert au Mode Jam : une main joue les accords qui fixent la gamme, l\'autre improvise dessus.';

  @override
  String get guideSoundfontsTitle => 'Sons (soundfonts)';

  @override
  String get guideSoundfontsBody =>
      'Le clavier joue ses sons depuis des fichiers soundfont (.sf2). Pour en ajouter une, ouvrez les Préférences, puis sous Soundfonts touchez Charger une Soundfont (.sf2). Elle apparaît ensuite dans le menu de son de chaque clavier. Une bonne soundfont peut peser plusieurs centaines de Mo.';

  @override
  String get guideTipsTitle => 'Improviser';

  @override
  String get guideTipsBody =>
      'Vous débutez en improvisation ? Quelques idées :\n• Dans une gamme, toutes les touches vont avec la musique. Il n\'y a pas de fausses notes, seulement des notes surprenantes.\n• Commencez ou terminez vos phrases sur la tonique : on a l\'impression de rentrer à la maison.\n• Le rythme d\'abord. Une idée simple jouée en place vaut mieux qu\'une course rapide.\n• Laissez de l\'espace. Des phrases courtes séparées de silences sonnent plus musical qu\'un flot de notes.';

  @override
  String guideWelcomeHeader(String version) {
    return 'Bienvenue dans GrooveForge v$version';
  }

  @override
  String get guideWelcomeIntro =>
      'Des recettes courtes pour démarrer. Chacune renvoie à une vidéo du geste sur le site.';

  @override
  String get guideChangelogExpand => 'Les nouveautés de cette version';

  @override
  String get guideMidiHardwareStep1 =>
      'Branchez le contrôleur, ou allumez le contrôleur Bluetooth.';

  @override
  String get guideMidiHardwareStep2 =>
      'Ouvrez les Préférences avec l\'icône d\'engrenage. Sous Connexion MIDI, touchez Connecter un appareil MIDI et choisissez-le.';

  @override
  String get guideMidiCcMappings => 'Associer boutons et pads';

  @override
  String get guideMidiCcMappingsBody =>
      'Pour les réglages d\'un module : ouvrez sa carte Contrôleur MIDI (sous Réglages fins, ou l\'onglet Contrôleur MIDI sur téléphone ; le bouton CC de son en-tête en mode compact), touchez Apprendre à côté d\'un réglage, puis tournez un bouton ou frappez un pad.\nPour les actions qui concernent toute l\'app (looper, transport, échange de canaux et autres) : ouvrez les Préférences, puis Préférences de mapping CC, puis Ajouter un Mapping.';

  @override
  String get guideMidiTipSplit =>
      'Beaucoup de contrôleurs peuvent couper leurs touches en deux zones sur des canaux MIDI différents, par exemple la basse à la main gauche et la mélodie à la droite.';

  @override
  String get guideAndroidUsbLimitation =>
      'Android ne garde qu\'un seul appareil audio USB à la fois. Si brancher un micro USB coupe votre casque ou votre carte son USB, activez Sortie USB directe dans les Préférences, sous Sortie Audio.';

  @override
  String get micSelectionTitle => 'Entrée Audio';

  @override
  String get micSelectionDevice => 'Microphone';

  @override
  String get micSelectionLevel => 'Niveau d\'entrée';

  @override
  String get micSelectionDefault => 'Système (défaut)';

  @override
  String get audioOutputTitle => 'Sortie Audio';

  @override
  String get audioOutputDevice => 'Appareil de sortie';

  @override
  String get audioOutputDefault => 'Système (défaut)';

  @override
  String get usbDirectOutputTitle => 'Sortie USB directe';

  @override
  String get usbDirectOutputSubtitle =>
      'Pour un micro USB et une carte son USB (DAC) utilisés ensemble : Android n\'en garde qu\'un. Touchez ? pour en savoir plus.';

  @override
  String get usbDirectOutputUnknownDevice => 'DAC USB';

  @override
  String get usbDirectOutputStatusNoDevice =>
      'En attente : aucun DAC USB compatible n\'est branché.';

  @override
  String get usbDirectOutputStatusAndroidRoutes =>
      'Pas nécessaire pour l\'instant : Android joue déjà via votre périphérique USB.';

  @override
  String usbDirectOutputStatusPermission(String device) {
    return 'Android demande l\'accès à $device : touchez Autoriser.';
  }

  @override
  String usbDirectOutputStatusDenied(String device) {
    return 'Accès USB à $device refusé. Rebranchez-le, ou désactivez puis réactivez cette option, pour qu\'on vous le redemande.';
  }

  @override
  String usbDirectOutputStatusActive(String device, int rate, int bits) {
    return 'Lecture via $device ($rate Hz, $bits bits). Réglez le volume dans GrooveForge ou sur votre enceinte : les touches de volume du téléphone n\'agissent pas sur cette sortie.';
  }

  @override
  String usbDirectOutputStatusUnsupported(String device) {
    return '$device ne peut pas être utilisé : seuls les DAC USB simples (USB Audio Class 1) sont pris en charge.';
  }

  @override
  String usbDirectOutputStatusError(String device) {
    return '$device s\'est arrêté. Débranchez-le puis rebranchez-le pour réessayer.';
  }

  @override
  String get usbDirectOutputHelpTooltip => 'Comment ça marche ?';

  @override
  String get usbDirectOutputHelpProblemTitle => 'Le problème';

  @override
  String get usbDirectOutputHelpProblemBody =>
      'Android ne sait utiliser qu\'un seul périphérique audio USB à la fois. Branchez un micro USB (un récepteur de micro sans fil, par exemple) et une carte son USB (comme la prise casque d\'un hub USB-C) : Android garde celui qu\'il a détecté en dernier et ignore l\'autre sans prévenir. Le son sort alors du haut-parleur du téléphone au lieu de votre casque ou de vos enceintes.';

  @override
  String get usbDirectOutputHelpSolutionTitle => 'Ce que fait cette option';

  @override
  String get usbDirectOutputHelpSolutionBody =>
      'GrooveForge envoie son son directement à la carte son qu\'Android ignore, par l\'USB, sans passer par le système audio d\'Android. Votre micro continue de fonctionner normalement.';

  @override
  String get usbDirectOutputHelpWhenTitle => 'Quand elle s\'active';

  @override
  String get usbDirectOutputHelpWhenBody =>
      'Seulement quand c\'est utile : une carte son USB compatible est branchée et Android ne joue pas déjà via un périphérique USB. Le reste du temps, rien ne change : vous pouvez la laisser activée.';

  @override
  String get usbDirectOutputHelpStepsTitle => 'Mode d\'emploi';

  @override
  String get usbDirectOutputHelpStep1 => 'Activez l\'option.';

  @override
  String get usbDirectOutputHelpStep2 =>
      'Branchez votre carte son et votre micro USB.';

  @override
  String get usbDirectOutputHelpStep3 =>
      'Quand Android demande l\'accès à la carte son, touchez Autoriser.';

  @override
  String get usbDirectOutputHelpStep4 =>
      'La ligne sous l\'interrupteur indique « Lecture via… » : c\'est prêt.';

  @override
  String get usbDirectOutputHelpTipsTitle => 'Bon à savoir';

  @override
  String get usbDirectOutputHelpTipVolume =>
      'Les touches de volume du téléphone ne changent pas cette sortie. Utilisez le gain de GrooveForge et le volume de votre enceinte.';

  @override
  String get usbDirectOutputHelpTipCompat =>
      'Fonctionne avec les cartes son USB simples (USB Audio Class 1), ce qui couvre la plupart des hubs USB-C et adaptateurs jack. Les interfaces USB haut de gamme sont indiquées comme non prises en charge.';

  @override
  String get usbDirectOutputHelpTipOtherApps =>
      'Seul GrooveForge passe par la carte son de cette façon. Les notifications et les autres applis utilisent toujours le téléphone.';

  @override
  String get usbDirectOutputHelpTipGiveBack =>
      'Après avoir désactivé l\'option, débranchez puis rebranchez la carte son pour qu\'Android puisse la réutiliser.';

  @override
  String get usbDirectOutputHelpTipCharger =>
      'Branchez le chargeur sur le hub avant de brancher le hub au téléphone. Ajouter l\'alimentation en cours de jeu fait reconnecter tous les périphériques USB : le son se coupe, et certains téléphones peuvent même redémarrer.';

  @override
  String get usbDirectOutputHelpClose => 'Compris';

  @override
  String get audioSettingsBarGain => 'Volume';

  @override
  String get audioSettingsBarMicDevice => 'Entrée';

  @override
  String get audioSettingsBarOutputDevice => 'Sortie';

  @override
  String get audioSettingsBarToggleTooltip =>
      'Afficher/masquer la barre de réglages audio';

  @override
  String get synthAutoScrollTitle => 'Auto-scroll vers le canal actif';

  @override
  String get synthAutoScrollSubtitle =>
      'Défiler automatiquement la liste lors de la réception MIDI';

  @override
  String get prefsCollapseRackOnDragTitle =>
      'Replier le rack pendant un déplacement';

  @override
  String get prefsCollapseRackOnDragSubtitle =>
      'Tous les modules se replient tant que vous en tenez un, pour voir tout le rack d\'un coup ; en vue de câblage, ils gardent leurs prises';

  @override
  String get prefsPatchCablesInLanesTitle => 'Câbles rangés en couloirs';

  @override
  String get prefsPatchCablesInLanesSubtitle =>
      'Les câbles longent les modules dans des couloirs parallèles, comme un schéma de câblage, au lieu de pendre entre les prises';

  @override
  String get rackTitle => 'Rack';

  @override
  String get rackTitleCables => 'Câblages';

  @override
  String get rackAddPlugin => 'Ajouter un plugin';

  @override
  String get rackAddGrooveForgeKeyboard => 'GrooveForge Keyboard';

  @override
  String get rackAddGrooveForgeKeyboardSubtitle =>
      'Synthé soundfont ou MIDI seul (Aucune) pour le câblage';

  @override
  String get rackAddVocoder => 'Vocodeur';

  @override
  String get rackAddVocoderSubtitle =>
      'Votre voix joue un synthé ; câblé au micro et à un clavier';

  @override
  String get rackAddJamMode => 'Mode Jam';

  @override
  String get rackAddJamModeSubtitle =>
      'Verrouille la gamme d\'un clavier sur l\'harmonie d\'un autre';

  @override
  String get rackAddVst3 => 'Parcourir les plugins VST3…';

  @override
  String get rackAddVst3Subtitle => 'Charger un fichier .vst3 depuis le disque';

  @override
  String get rackRemovePlugin => 'Supprimer le plugin';

  @override
  String get rackRenameModule => 'Renommer';

  @override
  String get rackRenameTitle => 'Renommer le module';

  @override
  String get rackRenameReset => 'Nom par défaut';

  @override
  String get rackModuleOnOff => 'Marche / arrêt';

  @override
  String get rackHandleSemantics =>
      'Poignée du module : touchez pour replier ou déplier, maintenez pour déplacer';

  @override
  String get rackRemovePluginConfirm =>
      'Supprimer ce slot ? Les réglages non sauvegardés seront perdus.';

  @override
  String get rackRemove => 'Supprimer';

  @override
  String get rackPluginUnavailableOnMobile =>
      'Ce plugin VST3 n\'est pas disponible sur mobile.';

  @override
  String get rackMidiChannel => 'CANAL MIDI';

  @override
  String rackChannelShort(int channel) {
    return 'CH $channel';
  }

  @override
  String rackChannelInUse(int channel) {
    return 'CH $channel (utilisé)';
  }

  @override
  String rackPluginNotInstalled(String pluginId) {
    return 'Plugin non installé : $pluginId';
  }

  @override
  String get rackInvalidMidiChannel => 'Canal MIDI invalide';

  @override
  String get rackMenuProject => 'Projets';

  @override
  String get rackOpenProject => 'Ouvrir un projet';

  @override
  String get rackSaveProject => 'Enregistrer';

  @override
  String get rackSaveProjectAs => 'Enregistrer sous…';

  @override
  String get rackNewProject => 'Nouveau projet';

  @override
  String get rackNewProjectConfirm =>
      'Créer un nouveau projet ? Les changements non sauvegardés seront perdus.';

  @override
  String get rackNewProjectButton => 'Nouveau projet';

  @override
  String get rackProjectSaved => 'Projet enregistré.';

  @override
  String get rackProjectSaveFailed => 'Le projet n\'a pas pu être enregistré.';

  @override
  String fileReplaceTitle(String name) {
    return 'Remplacer « $name » ?';
  }

  @override
  String get fileReplaceBody =>
      'Un fichier porte déjà ce nom. Le remplacer écrase son contenu.';

  @override
  String get fileReplaceButton => 'Remplacer';

  @override
  String get rackSaveProjectBody =>
      'Le projet enregistré est remplacé par le rack tel qu\'il est maintenant.';

  @override
  String get rackProjectNotAProject =>
      'Ce fichier n\'est pas un projet GrooveForge.';

  @override
  String get rackProjectOpened => 'Projet ouvert.';

  @override
  String get rackAutosaveRestored => 'Session restaurée.';

  @override
  String get splashRestoringRack => 'Restauration du rack...';

  @override
  String get splashCheckingPermissions => 'Vérification des autorisations...';

  @override
  String splashLoadingPlugin(String name) {
    return 'Chargement de $name…';
  }

  @override
  String get prefsVersionLoading => 'Chargement...';

  @override
  String get vst3LoadFailed =>
      'Échec du chargement du plugin VST3. Assurez-vous d\'avoir sélectionné le dossier .vst3.';

  @override
  String get vst3EditorOpenFailed =>
      'Impossible d\'ouvrir l\'éditeur du plugin. Si le plugin utilise OpenGL, lancez GrooveForge avec LIBGL_ALWAYS_SOFTWARE=1 ou en session X11 pure (désactivez WAYLAND_DISPLAY).';

  @override
  String get vst3EditorOpenFailedGeneric =>
      'Impossible d\'ouvrir la fenêtre du plugin.';

  @override
  String get vst3NotLoaded => 'Plugin pas encore chargé.';

  @override
  String get vst3NotABundle =>
      'Le dossier sélectionné n\'est pas un bundle .vst3. Sélectionnez un dossier se terminant par .vst3.';

  @override
  String get vst3BrowseTitle => 'Parcourir un dossier .vst3…';

  @override
  String get vst3BrowseSubtitle =>
      'Sélectionner un répertoire bundle .vst3 depuis votre système de fichiers.';

  @override
  String get vst3PickInstalledTitle => 'Choisir parmi les plugins installés';

  @override
  String get vst3PickInstalledSubtitle =>
      'Choisissez parmi les plugins trouvés dans les chemins système par défaut.';

  @override
  String get vst3ScanTitle => 'Scanner les plugins VST3';

  @override
  String get vst3ScanSubtitle =>
      'Rechercher les plugins .vst3 installés dans les chemins système par défaut.';

  @override
  String get vst3Scanning => 'Analyse en cours…';

  @override
  String vst3ScanFound(int count) {
    return '$count plugin(s) trouvé(s).';
  }

  @override
  String get vst3ScanNoneFound =>
      'Aucun plugin .vst3 trouvé dans les chemins par défaut.';

  @override
  String vst3ScanError(String error) {
    return 'Échec de l\'analyse : $error';
  }

  @override
  String get transportBpm => 'BPM';

  @override
  String get transportTapTempo => 'Tap';

  @override
  String get transportPlay => 'Lecture';

  @override
  String get transportStop => 'Stop';

  @override
  String get transportTimeSignature => 'Métrique';

  @override
  String get transportMetronome => 'Métronome';

  @override
  String get transportTimeSigCustom => 'Personnalisé';

  @override
  String get transportTimeSigNumerator => 'Temps / mesure';

  @override
  String get transportTimeSigDenominator => 'Unité de temps';

  @override
  String get disconnectCable => 'Déconnecter';

  @override
  String get patchCableEndTooltip => 'Brancher ce bout sur une autre prise';

  @override
  String get patchCableMoveStartTitle => 'Prendre le signal de';

  @override
  String get patchCableMoveEndTitle => 'Envoyer le signal vers';

  @override
  String get patchCableJackCurrent => 'branché ici';

  @override
  String get patchCableJackTaken => 'déjà relié';

  @override
  String get patchCableJackLoop => 'ferait une boucle';

  @override
  String get patchCableNoOtherJack =>
      'Aucune autre prise du rack n\'accepte ce câble.';

  @override
  String get cableColour => 'Couleur du câble';

  @override
  String get connectionCycleError =>
      'Cycle détecté : cette connexion créerait une boucle de rétroaction';

  @override
  String connectionSharedEffectError(String effectName) {
    return '$effectName est déjà câblé depuis un autre chemin de signal. Dupliquez le slot d\'effet pour que chaque chemin ait sa propre instance.';
  }

  @override
  String connectionEffectFanInError(String effectName) {
    return 'Sur Android, un effet ne prend qu\'une source, et $effectName en a déjà une. Ajoutez un autre effet pour cette source.';
  }

  @override
  String get portMidiIn => 'MIDI IN';

  @override
  String get portMidiOut => 'MIDI OUT';

  @override
  String get portAudioIn => 'AUDIO IN';

  @override
  String get portAudioOut => 'AUDIO OUT';

  @override
  String get portShortMidi => 'MIDI';

  @override
  String get portShortAudio => 'AUDIO';

  @override
  String get looperSlotName => 'Looper MIDI';

  @override
  String get looperTabGrid => 'Grille';

  @override
  String get looperTabSettings => 'Réglages';

  @override
  String get looperFreezeGenerator => 'générateur';

  @override
  String get looperFreezeFrozen => 'figé';

  @override
  String looperFreezeHead(String name) {
    return '$name : figer en notes, ou régler';
  }

  @override
  String looperFreezeHeadFrozen(String name) {
    return '$name, figé : options';
  }

  @override
  String looperFreezeBand(String name, String style) {
    return '$name · $style';
  }

  @override
  String get looperFreezeBandHint =>
      'Jouée par le générateur au fil du morceau. Touchez pour la figer en notes.';

  @override
  String looperFreezeBandKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count clips figés gardés de côté, muets',
      one: '1 clip figé gardé de côté, muet',
    );
    return '$_temp0';
  }

  @override
  String looperFreezeFrozenTitle(String name) {
    return '$name · figé';
  }

  @override
  String get looperFreezeFrozenSubtitle =>
      'Le générateur ne joue plus sur cette ligne';

  @override
  String get looperFreezePreview => 'Ce qui sera écrit';

  @override
  String get looperFreezeFrozenPreview => 'Les clips figés';

  @override
  String get looperFreezeKeptPreview => 'Les clips gardés de côté';

  @override
  String looperFreezeBars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mes.',
      one: '1 mes.',
    );
    return '$_temp0';
  }

  @override
  String get looperFreezeText =>
      'Écrit ce que joue le générateur dans un clip par part, que vous pourrez modifier. Le générateur cesse de jouer sur cette ligne.';

  @override
  String looperFreezeTextDetached(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count blocs jouent autre chose (un autre fill) : ils deviennent des blocs détachés.',
      one:
          'Un bloc joue autre chose (un autre fill) : il devient un bloc détaché.',
    );
    return '$_temp0';
  }

  @override
  String get looperFreezeKeptText =>
      'Le générateur joue de nouveau. Vos clips figés sont gardés, muets : rejouez-les tels quels, ou figez à nouveau ce que joue le générateur, ce qui les remplace.';

  @override
  String get looperFreezeFrozenText =>
      'Ce sont maintenant des notes ordinaires : corrigez un fill dans la grille de batterie ou déplacez une note de basse dans le piano roll. « Revenir au générateur » le fait rejouer et garde ces clips de côté, muets.';

  @override
  String get looperFreezeNoForm =>
      'Pour figer, il faut une forme de morceau : chaque part du morceau reçoit son clip.';

  @override
  String get looperFreezeNothing =>
      'Rien à figer pour l’instant : chargez d’abord un style sur le générateur.';

  @override
  String get looperFreezeGo => 'Figer en notes';

  @override
  String get looperFreezeAgain => 'Figer à nouveau';

  @override
  String looperFreezeReplayKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rejouer les $count clips gardés',
      one: 'Rejouer le clip gardé',
    );
    return '$_temp0';
  }

  @override
  String get looperFreezeDeleteKept => 'Supprimer les clips gardés';

  @override
  String get looperFreezeBack => 'Revenir au générateur';

  @override
  String get looperFreezeSettings => 'Régler le style dans le rack';

  @override
  String get looperFreezeHowTo => 'Figer, comment ça marche ?';

  @override
  String looperFreezeClips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count clips',
      one: '1 clip',
    );
    return '$_temp0';
  }

  @override
  String looperFreezeDetachedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count blocs détachés',
      one: '1 bloc détaché pour son fill',
    );
    return '$_temp0';
  }

  @override
  String looperFreezeDone(String name, String what) {
    return '$name figé : $what';
  }

  @override
  String get looperFreezeUndo => 'Annuler';

  @override
  String get freezeHelpTitle => 'Figer en notes';

  @override
  String get freezeHelpSubtitle =>
      'Transformer ce que joue un générateur en notes à modifier';

  @override
  String get freezeHelpBandName => 'Drum Generator';

  @override
  String get freezeHelpImproviseTitle => 'Un générateur improvise';

  @override
  String get freezeHelpImproviseBody =>
      'Le Drum Generator et le Bass Generator inventent leur partie pendant que le morceau joue. Ils suivent le style choisi pour chaque part et changent un peu à chaque mesure, comme un musicien qui improvise.\n\nC’est pratique, mais on ne peut pas corriger une note : elle n’existe pas encore.';

  @override
  String get freezeHelpWriteTitle => 'Figer, c’est écrire ce qu’il joue';

  @override
  String get freezeHelpWriteBody =>
      '« Figer en notes » écrit ce que joue le générateur dans un clip par part : Intro, Couplet, Refrain… Ces notes ne bougent plus. Comme sur une partition, vous pouvez les modifier une à une.\n\nPar exemple pour corriger un fill, déplacer une note de basse ou garder une version que vous aimez.';

  @override
  String get freezeHelpChangesTitle => 'Ce qui change ensuite';

  @override
  String get freezeHelpChangesBody =>
      '• Le générateur se tait sur cette ligne : elle joue ses clips. Jamais les deux à la fois.\n• Les petites variations d’une mesure à l’autre disparaissent : chaque refrain joue le même clip.\n• Un refrain qui finissait sur un autre fill devient un bloc détaché : il garde son fill à lui.';

  @override
  String get freezeHelpBackTitle => 'Vous pouvez toujours revenir';

  @override
  String get freezeHelpBackBody =>
      'Juste après, « Annuler » efface tout.\n\nPlus tard, « Revenir au générateur » le fait rejouer. Vos clips sont gardés de côté, muets, au cas où : vous pourrez les rejouer ou les supprimer.';

  @override
  String get freezeHelpLinked => 'lié';

  @override
  String get freezeHelpOwnFill => 'détaché · son fill';

  @override
  String get freezeHelpKeptAside => 'Vos clips, gardés de côté et muets :';

  @override
  String get freezeHelpPrevious => 'Précédent';

  @override
  String get freezeHelpNext => 'Suivant';

  @override
  String get freezeHelpDone => 'Compris';

  @override
  String freezeHelpCard(int index, int count) {
    return 'Carte $index sur $count';
  }

  @override
  String get midiImportButton => 'Importer un fichier MIDI';

  @override
  String get midiImportPickTitle => 'Choisir un fichier MIDI';

  @override
  String get midiImportUnreadable =>
      'Ce fichier ne se lit pas comme un fichier MIDI';

  @override
  String get midiImportNoNotes => 'Ce fichier MIDI ne contient aucune note';

  @override
  String midiImportTitle(String name) {
    return 'Importer $name';
  }

  @override
  String midiImportSummary(String bpm, String meter, int bars) {
    return '$bpm BPM · $meter · $bars mesures';
  }

  @override
  String get midiImportTempoChanges =>
      'Le fichier change de tempo : le premier est gardé pour tout le morceau.';

  @override
  String get midiImportMeterChanges =>
      'Le fichier change de mesure : la première est gardée.';

  @override
  String get midiImportBlocks => 'Blocs';

  @override
  String midiImportBlockBars(int count) {
    return '$count mesures';
  }

  @override
  String get midiImportForm => 'Forme du morceau';

  @override
  String get midiImportFormHint =>
      'Les blocs qui jouent les mêmes notes partagent une part.';

  @override
  String get midiImportWhere => 'Destination';

  @override
  String get midiImportReplaceForm => 'Remplacer la forme';

  @override
  String get midiImportReplaceFormHint =>
      'Les parts et le tempo du fichier remplacent ceux du projet.';

  @override
  String get midiImportFree => 'Colonne Libre';

  @override
  String get midiImportFreeHint =>
      'Un clip du morceau entier par piste, au tempo du projet.';

  @override
  String get midiImportTracks => 'Pistes';

  @override
  String midiImportTrackUnnamed(int number) {
    return 'Piste $number';
  }

  @override
  String midiImportTrackInfo(int count, int channel) {
    return '$count notes · canal $channel';
  }

  @override
  String get midiImportDrums => 'Batterie';

  @override
  String midiImportToSoundfont(String name) {
    return 'Nouveau clavier · $name';
  }

  @override
  String midiImportToExisting(String name) {
    return '$name (dans le rack)';
  }

  @override
  String get midiImportSkip => 'Ne pas importer';

  @override
  String midiImportNoChannels(int count) {
    return 'Le rack n\'a plus que $count canaux MIDI libres : retire des pistes.';
  }

  @override
  String get midiImportHow => 'Comment le jouer ?';

  @override
  String get midiImportHowGm => 'Sons General MIDI';

  @override
  String get midiImportHowChip => 'Chiptune';

  @override
  String get midiImportMachines => 'La machine qui joue le morceau';

  @override
  String get chipMachinePlumbers => 'La console des plombiers';

  @override
  String get chipMachinePlumbersSub =>
      'Années 80 : mélodies carrées, basse en triangle, batterie au bruit';

  @override
  String get chipMachineBricks => 'La portable des briques qui tombent';

  @override
  String get chipMachineBricksSub =>
      'Le même esprit dans la poche, avec une onde pour des basses plus rondes';

  @override
  String get chipMachineRival => 'La rivale des plombiers';

  @override
  String get chipMachineRivalSub =>
      'Trois carrés purs et un bruit : un son net, sans fioritures';

  @override
  String get chipMachineTapes => 'Les ordinateurs à cassettes';

  @override
  String get chipMachineTapesSub =>
      'Le jeu chargeait en sifflant ; trois carrés et des basses qui grésillent, la batterie sur l\'un d\'eux';

  @override
  String get chipMachineSinging => 'L\'ordinateur qui chante';

  @override
  String get chipMachineSingingSub =>
      'Le chouchou des compositeurs : filtre résonant, sons épais, trois voix en tout';

  @override
  String get chipMachineHedgehogs => 'La console des hérissons';

  @override
  String get chipMachineHedgehogsSub =>
      'Années 90 : basses qui claquent, cuivres et guitares FM, batterie sur la puce carrée';

  @override
  String get chipMachineFloppy => 'La carte son des jeux sur disquette';

  @override
  String get chipMachineFloppySub =>
      'Les jeux de PC des années 90 : orgues, cloches et nappes FM';

  @override
  String get chipMachineFree => 'Libre';

  @override
  String get chipMachineFreeSub =>
      'Votre mélange : la puce et le son de chaque piste, sans limite de voix';

  @override
  String midiImportVoiceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voix',
      one: '1 voix',
    );
    return '$_temp0';
  }

  @override
  String get midiImportNoLimit => 'sans limite';

  @override
  String get midiImportChangeMachine => 'Changer';

  @override
  String get midiImportVoicesTitle => 'Les voix de la machine';

  @override
  String midiImportVoicesUsed(int used, int total) {
    return '$used sur $total';
  }

  @override
  String midiImportVoiceName(String channel, int number) {
    return '$channel $number';
  }

  @override
  String midiImportVoiceSpan(String channel, int first, int last) {
    return '$channel $first à $last';
  }

  @override
  String get midiImportRoleMelody => 'mélodie';

  @override
  String get midiImportRoleHarmony => 'harmonie';

  @override
  String get midiImportRoleBass => 'basse';

  @override
  String get midiImportRoleDrums => 'batterie';

  @override
  String get midiImportNoTrack => 'Aucune piste';

  @override
  String midiImportPickTrack(String voice) {
    return '$voice : choisir sa piste';
  }

  @override
  String get midiImportChords => 'Accords';

  @override
  String get midiImportChordArpeggio => 'en arpège';

  @override
  String get midiImportChordTop => 'note du haut';

  @override
  String midiImportChordVoices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voix',
      one: '1 voix',
    );
    return '$_temp0';
  }

  @override
  String get midiImportSound => 'Son';

  @override
  String midiImportLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pas de place · $count pistes',
      one: 'Pas de place · 1 piste',
    );
    return '$_temp0';
  }

  @override
  String get midiImportLeftOutHint =>
      'Elles ne seront pas importées. Pour en garder une, échangez-la avec la piste d\'une voix.';

  @override
  String get midiImportSwap => 'Échanger';

  @override
  String midiImportSwapWith(String track, String voice) {
    return 'À la place de $track sur $voice';
  }

  @override
  String get midiImportAllPlaced =>
      'Toutes les pistes ont une voix. Un autre son garde la machine ; une autre puce pour une piste passe en Libre.';

  @override
  String midiImportFreeFrom(String machine) {
    return 'Mélange personnel, parti de $machine.';
  }

  @override
  String get midiImportBackToMachine => 'Revenir à la machine';

  @override
  String get midiImportChip => 'Puce';

  @override
  String get midiImportGo => 'Importer';

  @override
  String midiImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pistes importées',
      one: '1 piste importée',
    );
    return '$_temp0';
  }

  @override
  String get looperGridFree => 'Libre';

  @override
  String looperGridTimes(int count) {
    return '×$count';
  }

  @override
  String looperGridRecordCell(String instrument, String part) {
    return 'Enregistrer $instrument dans $part';
  }

  @override
  String looperGridOpenClip(String instrument, String part, int layers) {
    String _temp0 = intl.Intl.pluralLogic(
      layers,
      locale: localeName,
      other: '$layers couches',
      one: '1 couche',
    );
    return '$instrument · $part, $_temp0 : ouvrir le clip';
  }

  @override
  String get looperGridRec => 'REC';

  @override
  String looperGridInBars(int bars) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: 'dans $bars mes.',
      one: 'dans 1 mes.',
      zero: 'maintenant',
    );
    return '$_temp0';
  }

  @override
  String looperGridBarOf(int bar, int bars) {
    return 'mes. $bar/$bars';
  }

  @override
  String get looperGridWaiting => 'en attente';

  @override
  String get looperGridRecordingFree => 'en cours';

  @override
  String get looperGridStopPass => 'Toucher pour arrêter';

  @override
  String get looperGridHint =>
      'Touchez un clip pour l\'ouvrir dans le piano roll. Touchez une case vide pour enregistrer cet instrument au prochain passage de sa partie (dans Libre, dès la mesure suivante et jusqu\'à ce que vous la touchiez à nouveau) ; appuyez longuement dessus pour écrire les notes vous-même.';

  @override
  String get looperGridNoInstrument =>
      'Ajoutez un instrument au rack pour l\'enregistrer ici.';

  @override
  String get looperGridInstrumentGone => 'Instrument supprimé';

  @override
  String get looperClipLayers => 'Couches';

  @override
  String looperClipLayer(int index) {
    return 'Couche $index';
  }

  @override
  String looperClipNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
      zero: 'aucune note',
    );
    return '$_temp0';
  }

  @override
  String get looperClipLayerMute => 'Rendre cette couche muette';

  @override
  String get looperClipLayerUnmute => 'Réentendre cette couche';

  @override
  String get looperClipEraseLayer => 'Effacer cette couche';

  @override
  String get looperClipAddLayer => 'Enregistrer une couche';

  @override
  String get looperClipErase => 'Effacer le clip';

  @override
  String get looperClipPlaysOn => 'Joue sur';

  @override
  String looperGridChannel(int channel) {
    return 'canal $channel';
  }

  @override
  String get pianoRollPlay => 'Jouer le morceau depuis cette partie';

  @override
  String get pianoRollStop => 'Arrêter';

  @override
  String get pianoRollGrid => 'Grille de magnétisme des notes';

  @override
  String get pianoRollErase => 'Effacer la note choisie';

  @override
  String get pianoRollClipSettings => 'Réglages du clip';

  @override
  String get pianoRollHelpTooltip => 'Comment écrire des notes';

  @override
  String get pianoRollHelp =>
      'Touchez un endroit vide pour ajouter une note. Faites glisser une note pour la déplacer, son bord droit, ou la poignée blanche de la dernière note touchée, pour l\'allonger ou la raccourcir, et touchez-la deux fois de suite pour l\'effacer. Faites glisser une barre de la ligne du bas pour changer la force d\'une note. Faites glisser le vide pour vous déplacer ; pincez (ou Ctrl et la molette) pour zoomer.';

  @override
  String get pianoRollFree =>
      'Clip libre : joue tout du long, quelle que soit la partie';

  @override
  String pianoRollLinked(int count, String part) {
    return 'Change les $count blocs $part';
  }

  @override
  String pianoRollOneBlock(String part) {
    return 'Joue dans le seul bloc $part';
  }

  @override
  String get pianoRollLayerTarget => 'reçoit les notes dessinées';

  @override
  String get looperGridWriteCell => 'Appui long pour écrire les notes';

  @override
  String looperGridDetached(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count blocs détachés',
      one: '1 bloc détaché',
    );
    return '$_temp0';
  }

  @override
  String get looperTabSong => 'Morceau';

  @override
  String looperSongBlockName(String part, int number) {
    return '$part $number';
  }

  @override
  String looperSongBars(int first, int last) {
    return 'mes. $first–$last';
  }

  @override
  String looperSongLinked(String others) {
    return 'Lié : modifier ce bloc change aussi $others.';
  }

  @override
  String looperSongAnd(String first, String last) {
    return '$first et $last';
  }

  @override
  String looperSongDetachedSentence(String part) {
    return 'Détaché : ce bloc a son propre clip, les autres blocs $part ne bougent pas.';
  }

  @override
  String get looperSongDetachedTag => 'détaché';

  @override
  String get looperSongOwn => 'unique';

  @override
  String get looperSongOnlyHere => 'Ce clip ne joue qu\'ici.';

  @override
  String get looperSongEmpty => 'Rien ne joue ici pour l\'instant.';

  @override
  String get looperSongEdit => 'Modifier les notes';

  @override
  String looperSongEditAll(int count, String part) {
    return 'les $count blocs $part en même temps';
  }

  @override
  String looperSongEditOnly(String block) {
    return 'seulement $block';
  }

  @override
  String get looperSongWrite => 'Écrire les notes';

  @override
  String get looperSongDetach => 'Détacher ce bloc';

  @override
  String looperSongReattach(String part) {
    return 'Revenir au clip $part';
  }

  @override
  String looperSongReattachConfirm(String part) {
    return 'Les notes propres à ce bloc seront effacées, et il rejouera le clip $part, comme les autres blocs $part.';
  }

  @override
  String get looperSongPick =>
      'Touchez un bloc pour voir ce qu\'il joue, et quels autres blocs une modification toucherait.';

  @override
  String get looperSongNoForm =>
      'La vue Morceau dispose les clips le long de la forme du morceau. Créez-en une pour la voir.';

  @override
  String pianoRollLinkedSome(int count, int total, String part) {
    return 'Change $count des $total blocs $part';
  }

  @override
  String pianoRollDetached(String block, String part) {
    return 'Seulement dans $block : les autres blocs $part ne bougent pas';
  }

  @override
  String get gmDrum35 => 'Grosse caisse acoustique';

  @override
  String get gmDrum36 => 'Grosse caisse';

  @override
  String get gmDrum37 => 'Cross stick';

  @override
  String get gmDrum38 => 'Caisse claire';

  @override
  String get gmDrum39 => 'Clap';

  @override
  String get gmDrum40 => 'Caisse claire électrique';

  @override
  String get gmDrum41 => 'Tom basse grave';

  @override
  String get gmDrum42 => 'Charleston fermé';

  @override
  String get gmDrum43 => 'Tom basse aigu';

  @override
  String get gmDrum44 => 'Charleston au pied';

  @override
  String get gmDrum45 => 'Tom grave';

  @override
  String get gmDrum46 => 'Charleston ouvert';

  @override
  String get gmDrum47 => 'Tom médium grave';

  @override
  String get gmDrum48 => 'Tom médium aigu';

  @override
  String get gmDrum49 => 'Crash';

  @override
  String get gmDrum50 => 'Tom aigu';

  @override
  String get gmDrum51 => 'Ride';

  @override
  String get gmDrum52 => 'China';

  @override
  String get gmDrum53 => 'Cloche de ride';

  @override
  String get gmDrum54 => 'Tambourin';

  @override
  String get gmDrum55 => 'Splash';

  @override
  String get gmDrum56 => 'Cloche';

  @override
  String get gmDrum57 => 'Crash 2';

  @override
  String get gmDrum58 => 'Vibraslap';

  @override
  String get gmDrum59 => 'Ride 2';

  @override
  String get gmDrum60 => 'Bongo aigu';

  @override
  String get gmDrum61 => 'Bongo grave';

  @override
  String get gmDrum62 => 'Conga aiguë étouffée';

  @override
  String get gmDrum63 => 'Conga aiguë ouverte';

  @override
  String get gmDrum64 => 'Conga grave';

  @override
  String get gmDrum65 => 'Timbale aiguë';

  @override
  String get gmDrum66 => 'Timbale grave';

  @override
  String get gmDrum67 => 'Agogo aigu';

  @override
  String get gmDrum68 => 'Agogo grave';

  @override
  String get gmDrum69 => 'Cabasa';

  @override
  String get gmDrum70 => 'Maracas';

  @override
  String get gmDrum71 => 'Sifflet court';

  @override
  String get gmDrum72 => 'Sifflet long';

  @override
  String get gmDrum73 => 'Guiro court';

  @override
  String get gmDrum74 => 'Guiro long';

  @override
  String get gmDrum75 => 'Claves';

  @override
  String get gmDrum76 => 'Wood block aigu';

  @override
  String get gmDrum77 => 'Wood block grave';

  @override
  String get gmDrum78 => 'Cuica étouffée';

  @override
  String get gmDrum79 => 'Cuica ouverte';

  @override
  String get gmDrum80 => 'Triangle étouffé';

  @override
  String get gmDrum81 => 'Triangle ouvert';

  @override
  String drumGridUnknown(int note) {
    return 'Note $note';
  }

  @override
  String drumGridBar(int bar, int count) {
    return 'Mesure $bar / $count';
  }

  @override
  String drumGridBars(int first, int last, int count) {
    return 'Mesures $first–$last / $count';
  }

  @override
  String drumGridVelocity(String drum) {
    return 'Vélocité · $drum';
  }

  @override
  String get pianoRollModeNotes => 'Piano roll';

  @override
  String get pianoRollModeDrums => 'Grille de batterie';

  @override
  String get drumGridHelp =>
      'Touchez un pas pour y poser un coup fort. Touchez-le encore pour un coup moyen, encore pour un coup doux, et une dernière fois pour l\'enlever. Le clic droit enlève un coup.\n\nTouchez le nom d\'un fût pour l\'entendre et voir ses vélocités dans la bande du bas ; touchez ou glissez dans la bande pour les régler.\n\nLes boutons de mesure, en haut, choisissent les mesures affichées.';

  @override
  String get looperShortLabel => 'Looper / Séq.';

  @override
  String get looperViewRack => 'Afficher le rack';

  @override
  String get looperViewLooper => 'Afficher le looper';

  @override
  String get looperViewCables => 'Afficher les câblages';

  @override
  String get looperPlayStripPlay => 'Jouer';

  @override
  String get looperPlayStripOpen => 'Ouvrir le clavier';

  @override
  String get looperPlayStripClose => 'Replier le clavier';

  @override
  String get looperPlayStripPick => 'Choisir l\'instrument joué';

  @override
  String get looperPlayStripNoInstrument =>
      'Ajoutez un instrument au rack pour le jouer ici';

  @override
  String get addLooper => 'Looper MIDI';

  @override
  String get addLooperSubtitle =>
      'Enregistrez et bouclez des séquences MIDI avec synchro de mesure';

  @override
  String get rackAddAudioLooper => 'Looper Audio';

  @override
  String get rackAddAudioLooperSubtitle =>
      'Enregistrez et bouclez de l\'audio en temps réel (PCM) avec synchro, overdub et reverse';

  @override
  String get rackAddSourcesSectionLabel => 'Sources audio';

  @override
  String get rackAddLiveInputSource => 'Live Input';

  @override
  String get rackAddLiveInputSourceSubtitle =>
      'Envoyez un micro ou une entrée ligne vers n\'importe quel effet (harmonizer, vocodeur, reverb…)';

  @override
  String get liveInputNoDevice => 'Aucun périphérique d\'entrée détecté';

  @override
  String get liveInputDeviceHint => 'Se change dans Préférences › Entrée Audio';

  @override
  String get liveInputDisconnected =>
      'Micro débranché : entrée arrêtée. Rebranchez-le ou choisissez une autre entrée dans les Préférences.';

  @override
  String get liveInputFeedbackMuted =>
      'Coupé : le micro du téléphone ferait un larsen dans son haut-parleur.';

  @override
  String get liveInputFeedbackUnmute => 'Réactiver quand même';

  @override
  String get audioDeviceDisconnected => 'Déconnecté';

  @override
  String get micDisconnectedToast =>
      'Micro débranché : entrée arrêtée au lieu de basculer sur le micro du téléphone';

  @override
  String get liveInputGainLabel => 'Gain';

  @override
  String get liveInputMonitorMute =>
      'Couper le monitoring local (les effets reçoivent toujours le signal)';

  @override
  String get audioLooperWaveformRecording => 'Enregistrement…';

  @override
  String get audioLooperWaveformCableInstrument =>
      'Choisissez une source, puis appuyez sur Enregistrer.';

  @override
  String get audioLooperWaveformEmpty => 'Aucun audio enregistré';

  @override
  String get audioLooperTooltipStop => 'Stop';

  @override
  String get audioLooperTooltipReverse => 'À l\'envers';

  @override
  String get audioLooperTooltipBarSyncOn => 'Synchro mesure : ON';

  @override
  String get audioLooperTooltipBarSyncOff => 'Synchro mesure : OFF';

  @override
  String get audioLooperTooltipClear => 'Effacer';

  @override
  String get audioLooperTooltipRecord => 'Enregistrer';

  @override
  String get audioLooperTooltipPlay => 'Lecture';

  @override
  String get audioLooperTooltipCancel => 'Annuler';

  @override
  String get audioLooperTooltipStopRecordingAndPlay =>
      'Arrêter l\'enregistrement & lire';

  @override
  String get audioLooperTooltipPaddingToBar => 'Complément jusqu\'à la mesure…';

  @override
  String get audioLooperTooltipOverdub => 'Overdub';

  @override
  String get audioLooperTooltipStopOverdub => 'Arrêter l\'overdub';

  @override
  String get audioLooperStatusIdle => 'VIDE';

  @override
  String get audioLooperStatusArmed => 'ARMÉ';

  @override
  String get audioLooperStatusRecording => 'REC';

  @override
  String get audioLooperStatusPlaying => 'LECTURE';

  @override
  String get audioLooperStatusOverdubbing => 'OVERDUB';

  @override
  String get audioLooperStatusStopping => 'FIN DE MESURE';

  @override
  String get audioLooperSourceLabel => 'Source';

  @override
  String get audioLooperSourceTooltip =>
      'Choisissez quel instrument alimente ce looper';

  @override
  String get audioLooperSourceNone => 'Aucune';

  @override
  String get audioLooperSourceUnknown => 'Source inconnue';

  @override
  String audioLooperSourceMultiple(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Multiples ($count sources)',
      two: 'Multiples (2 sources)',
    );
    return '$_temp0';
  }

  @override
  String audioLooperMemoryCapWarning(String usedMb, int capMb) {
    return 'Mémoire du looper audio : $usedMb Mo / $capMb Mo — pensez à effacer les clips inutiles';
  }

  @override
  String get addJamModeAlreadyExists =>
      'Un Jam Mode est déjà dans le rack. Un seul est autorisé.';

  @override
  String get looperRecord => 'Enregistrer';

  @override
  String get looperPlay => 'Lecture';

  @override
  String get looperStop => 'Stop';

  @override
  String get looperClear => 'Effacer';

  @override
  String get looperOverdub => 'Overdub';

  @override
  String get looperArmed => 'Armé — en attente du transport';

  @override
  String get looperWaitingForBar => 'En attente de la mesure';

  @override
  String get looperWaitingForOverdub => 'En attente de l\'overdub';

  @override
  String looperTrack(int n) {
    return 'Piste $n';
  }

  @override
  String get jamModePinBelow => 'Épingler sous le transport';

  @override
  String get jamModeOn => 'ON';

  @override
  String get jamModeOff => 'OFF';

  @override
  String get jamModeScaleTypeStandard => 'Standard';

  @override
  String get jamModeScaleTypePentatonic => 'Pentatonique';

  @override
  String get jamModeScaleTypeBlues => 'Blues';

  @override
  String get jamModeScaleTypeRock => 'Rock';

  @override
  String get jamModeScaleTypeJazz => 'Jazz';

  @override
  String get jamModeScaleTypeDorian => 'Dorien';

  @override
  String get jamModeScaleTypeMixolydian => 'Mixolydien';

  @override
  String get jamModeScaleTypeHarmonicMinor => 'Mineure harm.';

  @override
  String get jamModeScaleTypeMelodicMinor => 'Mineure mél.';

  @override
  String get jamModeScaleTypeClassical => 'Classique';

  @override
  String get jamModeScaleTypeAsiatic => 'Asiatique';

  @override
  String get jamModeScaleTypeOriental => 'Orientale';

  @override
  String get jamModeScaleTypeWholeTone => 'Par tons';

  @override
  String get jamModeScaleTypeDiminished => 'Diminuée';

  @override
  String get jamModeNoMaster => '— PAS DE MASTER —';

  @override
  String jamModeScaleTypeTooltip(String scale) {
    return 'Touchez pour changer le type de gamme\nActuel : $scale';
  }

  @override
  String get jamModeScaleTypeLabel => 'TYPE DE GAMME';

  @override
  String get jamModeMasterLabel => 'MASTER';

  @override
  String get jamModePickHint => '— choisir —';

  @override
  String get jamModeNone => '— aucun —';

  @override
  String get jamModeSongMaster => 'Grille d\'accords du morceau';

  @override
  String get jamModeTargetsLabel => 'CIBLES';

  @override
  String get jamModeAddTarget => 'Ajouter';

  @override
  String get jamModeDetectLabel => 'DÉTECTION';

  @override
  String get jamModeDetectTooltip =>
      '♪ Accord — déduit la gamme de toutes les notes jouées ensemble sur le canal MASTER.\n♩ Basse — n\'utilise que la note la plus grave (idéal pour une walking bass).';

  @override
  String get jamModeSyncLabel => 'SYNC';

  @override
  String get jamModeSyncTooltip =>
      'Quand appliquer les changements de gamme détectés sur le canal MASTER.\n\nOff — tout de suite, à chaque nouvelle note ou accord\n1 temps — au temps suivant\n½ mesure — tous les 2 temps\n1 mesure — tous les 4 temps';

  @override
  String get jamModeDetectChord => 'Accord';

  @override
  String get jamModeDetectBass => 'Basse';

  @override
  String get jamModeSyncOff => 'Off';

  @override
  String get jamModeSyncBeat => '1 temps';

  @override
  String get jamModeSyncHalfBar => '½ mesure';

  @override
  String get jamModeSyncBar => '1 mesure';

  @override
  String get jamModeShowBordersTooltip => 'Encadrer les touches de la gamme';

  @override
  String get jamModeDimWrongNotesTooltip => 'Griser les notes hors gamme';

  @override
  String get looperHalfSpeed => '½×';

  @override
  String get looperNormalSpeed => '1×';

  @override
  String get looperDoubleSpeed => '2×';

  @override
  String get looperReverse => 'À l\'envers';

  @override
  String get looperMute => 'Muet';

  @override
  String looperBar(int n) {
    return 'Mesure $n';
  }

  @override
  String get looperCcAssign => 'Assigner CC';

  @override
  String get looperCcAssignTitle => 'Assigner un CC matériel au looper';

  @override
  String get looperCcRemove => 'Supprimer l\'assignation CC';

  @override
  String get looperCcLearn => 'Bougez un potard ou fader…';

  @override
  String get looperActionLoop => 'Boucle';

  @override
  String get looperActionStop => 'Stop';

  @override
  String get looperCcConflictTitle => 'CC déjà assigné';

  @override
  String looperCcConflictBody(int cc, String target) {
    return 'CC $cc est déjà assigné à $target. Écraser ?';
  }

  @override
  String get looperCcConflictOverwrite => 'Écraser';

  @override
  String get looperStatusIdle => 'ARRÊT';

  @override
  String looperCcTargetAction(int code) {
    return 'Action $code';
  }

  @override
  String looperCcTargetSlotParam(String param, String slot) {
    return '$param sur $slot';
  }

  @override
  String looperCcTargetCategory(String category, String action) {
    return '$category : $action';
  }

  @override
  String get looperVolume => 'Volume';

  @override
  String get looperQuantize => 'Quantification';

  @override
  String get kbConfigTitle => 'Config. clavier';

  @override
  String kbConfigDefault(String value) {
    return 'Défaut ($value)';
  }

  @override
  String get kbConfigKeysToShow => 'Touches à afficher';

  @override
  String get kbConfigKeysToShowSubtitle =>
      'Nombre de touches visibles (remplace le défaut)';

  @override
  String kbConfigKeysDefault(int count) {
    return 'Défaut ($count touches)';
  }

  @override
  String kbConfigKeysCount(int count) {
    return '$count touches';
  }

  @override
  String get kbConfigKeyHeight => 'Hauteur des touches';

  @override
  String get kbConfigKeyHeightSubtitle =>
      'Des touches plus hautes facilitent le jeu sur téléphone';

  @override
  String get kbConfigScrollbarGap => 'Marge sous les touches';

  @override
  String get kbConfigScrollbarGapSubtitle =>
      'Évite de toucher la barre de défilement en jouant bas sur une touche';

  @override
  String get scrollbarGapNone => 'Aucune';

  @override
  String get scrollbarGapSmall => 'Petite';

  @override
  String get scrollbarGapNormal => 'Normale';

  @override
  String get scrollbarGapLarge => 'Grande';

  @override
  String get kbConfigVertGesture => 'Geste vertical';

  @override
  String get kbConfigVertGestureSubtitle =>
      'Glissez vers le haut/bas sur une touche';

  @override
  String get kbConfigHorizGesture => 'Geste horizontal';

  @override
  String get kbConfigHorizGestureSubtitle =>
      'Glissez à gauche/droite sur les touches';

  @override
  String get kbConfigAftertouch => 'CC Aftertouch';

  @override
  String get kbConfigAftertouchSubtitle =>
      'La pression verticale est routée vers ce CC';

  @override
  String get kbConfigResetDefaults => 'Réinitialiser';

  @override
  String get keyHeightSmall => 'Petit';

  @override
  String get keyHeightNormal => 'Normal';

  @override
  String get keyHeightLarge => 'Grand';

  @override
  String get keyHeightExtraLarge => 'Très grand';

  @override
  String get rackAddStylophone => 'Stiletto';

  @override
  String get rackAddStyloPhoneSubtitle =>
      'Synthé de poche à stylet et clavier métallique (GFPA)';

  @override
  String get rackAddTheremin => 'Thérémine';

  @override
  String get rackAddThereminSubtitle =>
      'Pad tactile — hauteur verticale, volume horizontal (GFPA)';

  @override
  String get thereminPadCard => 'Pad';

  @override
  String get thereminSoundCard => 'Son';

  @override
  String get thereminInputCard => 'Entrée';

  @override
  String get thereminLowestOctave => 'Départ';

  @override
  String get thereminRangeLabel => 'Étendue';

  @override
  String get thereminVibratoLabel => 'Vibrato';

  @override
  String get thereminInputTouch => 'Tactile';

  @override
  String get thereminInputCamera => 'Caméra';

  @override
  String get thereminInputTouchCaption =>
      'Glissez vers le haut pour monter, vers la droite pour jouer plus fort.';

  @override
  String get thereminInputCameraCaption =>
      'La caméra avant suit votre main : plus elle est proche, plus c\'est aigu, à plein volume.';

  @override
  String get thereminMuteSound => 'Couper le son';

  @override
  String get thereminMuteSoundCaption =>
      'Seules les notes sortent, par MIDI OUT, vers les instruments câblés.';

  @override
  String get thereminPadHeightLabel => 'Hauteur du pad';

  @override
  String thereminNoteReadout(String note, int hz) {
    return '$note · $hz Hz';
  }

  @override
  String get thereminModePad => 'PAD';

  @override
  String get thereminModeCam => 'CAM';

  @override
  String get thereminCamHint =>
      'Rapprochez ou éloignez votre main de la caméra pour jouer';

  @override
  String get thereminCamErrUnsupported =>
      'Le mode caméra n\'est pas disponible sur cette plateforme.';

  @override
  String get thereminCamErrNoPermission =>
      'Permission caméra refusée. Repassez en mode PAD pour réessayer.';

  @override
  String get thereminCamErrNoCamera =>
      'Aucune caméra compatible trouvée sur cet appareil.';

  @override
  String get thereminCamErrFixedFocus =>
      'Cette caméra a une mise au point fixe — le suivi de la main n\'est pas disponible.';

  @override
  String get thereminCamErrConfigError =>
      'Erreur de configuration caméra. Veuillez passer en mode PAD.';

  @override
  String get styloWaveformSquare => 'SQR';

  @override
  String get styloWaveformSawtooth => 'SAW';

  @override
  String get styloWaveformSine => 'SIN';

  @override
  String get styloWaveformTriangle => 'TRI';

  @override
  String get chiptuneDuty => 'DUTY';

  @override
  String get chiptuneNoise => 'NOISE';

  @override
  String get chiptuneCrush => 'CRUSH';

  @override
  String get chiptuneSub => 'SUB';

  @override
  String get chiptuneOff => 'OFF';

  @override
  String get chiptuneArp => 'ARP';

  @override
  String get chiptuneChord => 'ACCORD';

  @override
  String get thereminVibrato => 'VIB';

  @override
  String get thereminPadHeight => 'HAUTEUR';

  @override
  String get thereminPadHigh => '▲ Aigu';

  @override
  String get thereminPadLow => '▼ Grave';

  @override
  String get thereminPadVolume => 'Vol ▶';

  @override
  String get thereminBaseNote => 'BASE';

  @override
  String get thereminRange => 'ÉTENDUE';

  @override
  String octaveCountShort(int count) {
    return '${count}oct';
  }

  @override
  String get stylophoneArpOctave => 'OCT';

  @override
  String get stylophoneArpFifth => 'QUINTE';

  @override
  String get stylophoneArpLive => 'LIVE';

  @override
  String stylophoneBitDepth(int bits) {
    return '${bits}bit';
  }

  @override
  String stylophoneOctaveShift(String shift) {
    return 'OCT $shift';
  }

  @override
  String get stylophoneVibrato => 'VIB';

  @override
  String get midiMuteOwnSound => 'MUTE';

  @override
  String get vst3BrowseInstrumentTitle => 'Parcourir un instrument VST3…';

  @override
  String get vst3BrowseInstrumentSubtitle =>
      'Charger un synthétiseur ou un échantillonneur (.vst3)';

  @override
  String get vst3BrowseEffectTitle => 'Parcourir un effet VST3…';

  @override
  String get vst3BrowseEffectSubtitle =>
      'Charger un plugin d\'effet audio (.vst3)';

  @override
  String get vst3PickInstalledInstrumentTitle =>
      'Choisir un instrument installé';

  @override
  String get vst3PickInstalledEffectTitle => 'Choisir un effet installé';

  @override
  String get vst3EffectTypeReverb => 'Réverbération';

  @override
  String get vst3EffectTypeCompressor => 'Compresseur';

  @override
  String get vst3EffectTypeEq => 'EQ';

  @override
  String get vst3EffectTypeDelay => 'Delay';

  @override
  String get vst3EffectTypeModulation => 'Modulation';

  @override
  String get vst3EffectTypeDistortion => 'Distorsion';

  @override
  String get vst3EffectTypeDynamics => 'Dynamique';

  @override
  String get vst3EffectTypeFx => 'FX';

  @override
  String get vst3FxInserts => 'FX';

  @override
  String get vst3FxAddEffect => 'Ajouter un effet';

  @override
  String get vst3FxNoEffects => 'Aucun effet — connecter via la vue patch';

  @override
  String get vst3ParamsDefaultGroup => 'Paramètres';

  @override
  String vst3ParamsGroupNumber(int id) {
    return 'Groupe $id';
  }

  @override
  String get vst3ParamsHeader => 'PARAMÈTRES';

  @override
  String vst3ParamsAllGroups(int count) {
    return 'Tous les groupes ($count)';
  }

  @override
  String get vst3ParamsSearchHint => 'Rechercher un paramètre…';

  @override
  String get vst3ParamsNoMatch => 'Aucun paramètre ne correspond.';

  @override
  String get vst3NoParamsTitle => 'Aucun paramètre automatisable.';

  @override
  String vst3NoParamsBody(String pluginName) {
    return '$pluginName ne partage pas ses réglages avec GrooveForge. Ouvrez sa propre fenêtre pour le régler.';
  }

  @override
  String get vst3ShowPluginUi => 'Ouvrir la fenêtre du plugin';

  @override
  String get vst3ClosePluginUi => 'Fermer la fenêtre du plugin';

  @override
  String get rackAddEffectsSectionLabel => 'Effets intégrés';

  @override
  String get rackAddNativeOnlyBadge => 'Applis uniquement';

  @override
  String get rackAddNativeOnlyTooltip =>
      'Disponible dans les applis GrooveForge pour Android, Linux, macOS et Windows, pas dans cette démo web.';

  @override
  String get rackAddVstSectionLabel => 'Plugins VST3';

  @override
  String get rackAddReverb => 'Réverb à plaque';

  @override
  String get rackAddReverbSubtitle => 'Réverbération stéréo riche';

  @override
  String get rackAddDelay => 'Delay Ping-Pong';

  @override
  String get rackAddDelaySubtitle => 'Delay stéréo synchronisable sur le BPM';

  @override
  String get rackAddWah => 'Wah';

  @override
  String get rackAddWahSubtitle =>
      'Filtre wah : balayage LFO avec sync BPM, ou joué à la pédale / au potard CC';

  @override
  String get rackAddEq => 'EQ 4 bandes';

  @override
  String get rackAddEqSubtitle => 'Shelf grave, 2 bandes en cloche, shelf aigu';

  @override
  String get rackAddCompressor => 'Compresseur';

  @override
  String get rackAddCompressorSubtitle => 'Compresseur RMS à genou doux';

  @override
  String get rackAddChorus => 'Chorus / Flanger';

  @override
  String get rackAddChorusSubtitle => 'Chorus stéréo synchronisable sur le BPM';

  @override
  String get rackAddAudioHarmonizer => 'Harmoniseur audio';

  @override
  String get rackAddAudioHarmonizerSubtitle =>
      'Copies transposées de n\'importe quel son, voix comprise : chantez une note, entendez un accord';

  @override
  String get harmonizerVoiceCount => 'Nombre de voix';

  @override
  String get harmonizerSingleNoteMute => 'Note seule muette';

  @override
  String get harmonizerSingleNoteMuteCaption =>
      'Avec un clavier sur MIDI IN, une touche seule ne laisse que l\'entrée ; l\'accord suivant ramène les voix.';

  @override
  String get guideHarmonizerTitle => 'Harmoniseurs audio et MIDI';

  @override
  String get guideHarmonizerBody =>
      'Deux modules ajoutent de l\'harmonie. L\'Harmoniseur audio (effets intégrés) transpose des copies d\'un son : il marche sur tout, voix comprise. L\'Harmoniseur MIDI (MIDI FX intégrés) ajoute des notes avant que l\'instrument les reçoive : elles sortent avec le son propre de l\'instrument, sans artefact de transposition, mais seulement sur un instrument joué par des notes.\nL\'Harmoniseur audio ajoute jusqu\'à quatre voix à un son, chacune à un intervalle fixe au-dessus ou en dessous. Placez-le après n\'importe quelle source audio : Live Input pour une voix ou une guitare, la soundfont d\'un clavier, Riff, l\'Ampli.\nRéglez les intervalles à la main, ou câblez le MIDI OUT d\'un clavier dans son MIDI IN (ou choisissez-le dans Accords de) : jouez un accord et les voix en prennent la forme, mesurée depuis sa note la plus grave. Une touche seule ne change rien, pour jouer une mélodie sur le dernier accord. Activez Note seule muette et une touche seule ne laisse que l\'entrée, jusqu\'à l\'accord suivant. Verrou gamme garde les voix dans la gamme d\'un module Xen ou Mode Jam.\nL\'Harmoniseur MIDI ajoute jusqu\'à quatre notes au-dessus ou en dessous de chaque touche jouée, et prend ses intervalles sur les accords d\'un clavier de la même façon. Il n\'a pas besoin de verrou de gamme : votre clavier joue ses notes et les garde dans sa propre gamme.';

  @override
  String get rackAddAutotune => 'Autotune';

  @override
  String get rackAddRiff => 'Riff';

  @override
  String get rackAddRiffSubtitle =>
      'Guitare électrique modélisée corde par corde ; à câbler dans l\'Ampli';

  @override
  String get rackAddAmp => 'Ampli';

  @override
  String get rackAddAmpSubtitle =>
      'Ampli guitare : pédale de saturation, réglages de l\'ampli et baffle';

  @override
  String get ampIrNone => 'IR de baffle : aucune';

  @override
  String ampIrLoaded(String name) {
    return 'IR de baffle : $name';
  }

  @override
  String get ampIrLoad => 'Charger une IR';

  @override
  String get ampIrRemove => 'Retirer l\'IR';

  @override
  String get ampIrPickTitle =>
      'Choisir une réponse impulsionnelle de baffle (.wav)';

  @override
  String get ampIrNotWav => 'Ce fichier n\'est pas un WAV.';

  @override
  String get ampIrUnsupported =>
      'Ce WAV est dans un format compressé. Exportez-le en WAV PCM ou flottant.';

  @override
  String get ampIrEmpty => 'Ce fichier ne contient aucun son.';

  @override
  String get ampIrUnreadable => 'Impossible de lire ce fichier.';

  @override
  String get ampIrRejected => 'L\'ampli n\'a pas pu utiliser cette IR.';

  @override
  String get guideRiffTitle => 'Riff, la guitare modélisée';

  @override
  String get guideRiffBody =>
      'Riff est une guitare modélisée corde par corde : une électrique ou, avec Guitare sur Folk ou Classique, une acoustique à cordes acier ou nylon, qui sonne juste sans ampli. Caisse règle combien on entend sa caisse en bois. Elle n\'a pas de touches : reliez le MIDI OUT d\'un clavier à son MIDI IN, ou jouez-la depuis un contrôleur sur son canal MIDI.\nLes notes proches vont sur des cordes différentes et sonnent ensemble. Avec Legato, une note proche de la précédente se joue en hammer-on ou en pull-off sur la même corde, tant que la touche précédente est encore enfoncée ; relâchez-la d\'abord et la note suivante est grattée. Overlap fait de même, mais seulement quand vous enfoncez une touche avant de lâcher la précédente. Le bouton Médiator règle combien on entend le médiator sur les notes attaquées (son clic, son frottement sur la corde) ; les notes liées n\'en ont pas, c\'est ce qui les distingue, même à travers un ampli saturé. Étouffer transforme chaque note en note étouffée par la main gauche, le « tchk » de la guitare rythmique funk (à mettre sur un pad) ; avec Fantômes au-dessus de 0, les touches jouées moins fort que cette vélocité donnent des notes étouffées, les autres sonnent. Frise fait frapper les cordes sur les frettes, comme une guitare réglée trop bas : un peu ne fait friser que les notes jouées fort, plus fait friser toutes les notes. Doigts règle les bruits de la main gauche : le couinement des doigts qui glissent sur les cordes filées quand la main se déplace, et le petit bruit d\'un doigt qu\'on lève. Avec Glissés auto, la main couine de temps en temps quand vous lâchez toutes les touches après une note tenue ; associez Glissé à un ruban tactile ou un slider et le couinement suit votre doigt, en montant ou en descendant, plus fort quand il va plus vite. Bruits seuls coupe le son des cordes et garde leurs bruits : donnez une soundfont de guitare à un clavier et branchez son MIDI OUT sur Riff, réglé sur un autre canal, et la guitare samplée reçoit la frise et les doigts (baissez Médiator : les samples ont déjà le leur). Enregistrés joue les glissés, les bruits de doigts et les attaques de médiator de la banque Yamaha FG460s (Préférences, Bibliothèque de sons) au lieu des bruits synthétisés ; au ruban, le glissé enregistré suit la vitesse du doigt.\nLa molette de pitch fait des bends, la molette de modulation du vibrato, la pédale de sustain laisse sonner les cordes. Feedback fait monter les cordes tenues vers une harmonique, comme devant un ampli.\nPalm mute, Pos. médiator, Timbre et les sélecteurs de guitare et de micros agissent sur les cordes qui sonnent déjà : associez-les à une pédale ou un bouton avec Learn et jouez-en comme les mains d\'un guitariste. Pour du crunch ou de la saturation, branchez Riff dans l\'Ampli.';

  @override
  String get guideAmpTitle => 'Ampli et IR de baffle';

  @override
  String get guideAmpBody =>
      'L\'Ampli a trois sections à activer ou couper, à la main ou au footswitch : une pédale Drive (Overdrive ou Distorsion), l\'ampli lui-même (Gain, Graves, Médiums, Aigus) et le baffle.\nC\'est le baffle qui fait l\'essentiel du son d\'une guitare. En plus des trois baffles intégrés, l\'Ampli peut jouer une réponse impulsionnelle (IR), l\'enregistrement d\'un vrai baffle : touchez Charger une IR sous l\'Ampli et choisissez un fichier .wav. Il est enregistré dans votre projet ; la croix à côté de son nom le retire.';

  @override
  String get guideAmpIrSourcesTitle => 'Où trouver des IR de baffle gratuites';

  @override
  String get guideAmpIrSourcesNote =>
      'Chaque pack a sa propre licence : libre pour jouer, mais en général pas pour le partager. Téléchargez-les vous-même sur ces sites.';

  @override
  String get guideIrSourceTone3000 =>
      'TONE3000 : une bibliothèque communautaire avec des milliers d\'IR gratuites';

  @override
  String get guideIrSourceKalthallen =>
      'Kalthallen Cabs : des packs gratuits et payants de baffles classiques';

  @override
  String get guideIrSourceCelestion =>
      'Celestion : une IR gratuite du fabricant de haut-parleurs';

  @override
  String get rackAddAutotuneSubtitle =>
      'Colle votre voix sur les notes d\'une gamme, de discret à robot';

  @override
  String get autotuneListening => 'Chantez quelque chose…';

  @override
  String autotuneCents(String cents) {
    return '$cents ¢';
  }

  @override
  String get autotuneDisplayTooltip =>
      'À gauche : la note que vous chantez et son écart. À droite : la note vers laquelle elle est corrigée.';

  @override
  String get autotuneScalePatched => 'Suit la gamme branchée';

  @override
  String get scaleSourceFrom => 'Gamme venant de';

  @override
  String get scaleSourceThisPanel => 'Ce panneau';

  @override
  String get scaleSourceHint =>
      'Un module Xen ou Jam du rack peut piloter la gamme.';

  @override
  String get rackAddLoadGfpd => 'Charger un fichier .gfpd…';

  @override
  String get rackAddLoadGfpdSubtitle =>
      'Importer un descripteur de plugin GrooveForge personnalisé';

  @override
  String get rackAddGfpdInvalid =>
      'Ce fichier n\'est pas un module .gfpd valide.';

  @override
  String get rackAddGfpdReadError => 'Ce fichier n\'a pas pu être lu.';

  @override
  String get rackAddGfpdReserved =>
      'L\'id de ce module commence par com.grooveforge., réservé aux modules fournis avec l\'application. Donnez-lui un id à vous.';

  @override
  String rackAddGfpdUpdated(String name) {
    return '$name mis à jour. Ses emplacements dans le rack utilisent maintenant la nouvelle version.';
  }

  @override
  String get rackAddCustomPluginSubtitle =>
      'Votre module, depuis un fichier .gfpd';

  @override
  String get rackAddCustomPluginRemove => 'Retirer de ce menu';

  @override
  String rackAddPluginNotFound(String pluginId) {
    return 'Plugin introuvable : $pluginId';
  }

  @override
  String get rackAddNoFreeMidiChannel =>
      'Les 16 canaux MIDI sont déjà tous utilisés.';

  @override
  String get rackAddVst3Loading => 'Chargement du plugin VST3…';

  @override
  String get rackAddMidiFxSectionLabel => 'Effets MIDI intégrés';

  @override
  String get rackAddHarmonizer => 'Harmoniseur MIDI';

  @override
  String get rackAddHarmonizerSubtitle =>
      'Ajoute des notes d\'harmonie à ce que vous jouez : l\'instrument les joue avec son propre son';

  @override
  String get rackAddChordExpand => 'Chord Expand';

  @override
  String get rackAddChordExpandSubtitle =>
      'Développe chaque note en un accord complet (effet MIDI)';

  @override
  String get rackAddArpeggiator => 'Arpégiateur';

  @override
  String get rackAddArpeggiatorSubtitle =>
      'Arpège les notes maintenues en séquence rythmique (effet MIDI)';

  @override
  String get rackAddTransposer => 'Transposeur';

  @override
  String get rackAddTransposerSubtitle =>
      'Décale toutes les notes de ±24 demi-tons (effet MIDI)';

  @override
  String get rackAddVelocityCurve => 'Courbe de vélocité';

  @override
  String get rackAddVelocityCurveSubtitle =>
      'Remappage de vélocité via courbe en puissance, sigmoïde ou valeur fixe (effet MIDI)';

  @override
  String get rackAddGate => 'Gate';

  @override
  String get rackAddGateSubtitle =>
      'Filtre les notes par plage de vélocité et de hauteur (effet MIDI)';

  @override
  String get rackAddMicrotone => 'Microtone';

  @override
  String get rackAddMicrotoneSubtitle =>
      'Fusionne les notes tenues en une hauteur microtonale via pitch-bend (effet MIDI)';

  @override
  String get rackAddXen => 'Xen';

  @override
  String get rackAddXenSubtitle =>
      'Verrouille le clavier sur une gamme et le réaccorde — maqam, raga, gamelan, tempéraments anciens (effet MIDI)';

  @override
  String get xenAbout =>
      'Tenez une note, appuyez sur une gamme : cette note devient la tonique et le clavier se verrouille sur la gamme construite autour d\'elle. Les gammes qui ne sont pas tempérées — un maqam arabe, un raga indien, un chanter de cornemuse — réaccordent aussi les touches qu\'elles utilisent, pour que les intervalles sonnent comme la tradition les entend et non comme un piano les approxime. Contrairement au module Microtone, qui plie la hauteur d\'une note à la fois, Xen réaccorde chaque touche indépendamment : un accord entier peut garder sa propre intonation.';

  @override
  String get xenSnap => 'Verrouiller sur la gamme';

  @override
  String get xenTune => 'Réaccorder';

  @override
  String get xenRoot => 'Tonique';

  @override
  String get xenFamily => 'Famille';

  @override
  String get xenScale => 'Gamme';

  @override
  String get xenLatch => 'Fixer la note tenue';

  @override
  String get xenTargets => 'Modules';

  @override
  String get xenHint =>
      'Tenez une note sur un clavier piloté, puis appuyez sur une gamme : la note en devient la tonique.';

  @override
  String xenHolding(String note) {
    return '$note tenu : la gamme choisie partira de $note.';
  }

  @override
  String get xenNoSlots => 'aucun module';

  @override
  String get xenNoTargets =>
      'Aucun module piloté : ajoutez un clavier ou un effet qui suit la gamme.';

  @override
  String get xenSnapCaption =>
      'Une note hors de la gamme glisse vers la plus proche.';

  @override
  String get xenTuneCaption =>
      'Les modules pilotés jouent les micro-intervalles (¢) de la gamme.';

  @override
  String get xenRootCaption => 'Ou tenez une note et appuyez sur une gamme.';

  @override
  String get xenAddTarget => 'Ajouter un module';

  @override
  String get xenNewScale => 'Nouvelle gamme';

  @override
  String get xenMicrotonalTooltip => 'Réaccorde les touches qu\'elle utilise';

  @override
  String get xenTemperedTooltip =>
      'Tempérée — disposition des touches seulement';

  @override
  String get xenFamilyWestern => 'Occidental';

  @override
  String get xenFamilyMaqam => 'Maqam';

  @override
  String get xenFamilyRaga => 'Raga';

  @override
  String get xenFamilyFarEast => 'Extrême-Orient';

  @override
  String get xenFamilyPersian => 'Persan';

  @override
  String get xenFamilySoutheastAsia => 'Asie du SE';

  @override
  String get xenFamilyAfrica => 'Afrique';

  @override
  String get xenFamilyEurope => 'Europe';

  @override
  String get xenFamilyGamelan => 'Gamelan';

  @override
  String get xenFamilyTemperament => 'Tempéraments';

  @override
  String get xenFamilyExperimental => 'Expérimental';

  @override
  String get xenFamilyCustom => 'Mes gammes';

  @override
  String get xenEditorTitle => 'Éditeur de gamme';

  @override
  String get xenEditorName => 'Nom';

  @override
  String get xenEditorLayout => 'Disposition';

  @override
  String get xenEditorLayoutKeyboard => 'Clavier';

  @override
  String get xenEditorLayoutLinear => 'Linéaire';

  @override
  String get xenEditorLayoutKeyboardHint =>
      'Chaque degré garde sa touche ; le motif se répète à chaque octave.';

  @override
  String xenEditorLayoutLinearHint(int count) {
    return 'Les degrés occupent des touches successives ; une période couvre $count touches.';
  }

  @override
  String get xenEditorPeriod => 'Période (cents)';

  @override
  String get xenEditorKey => 'Touche';

  @override
  String get xenEditorOffset => 'Écart';

  @override
  String xenEditorSounds(String cents) {
    return 'sonne à $cents ¢';
  }

  @override
  String get xenEditorAddDegree => 'Ajouter un degré';

  @override
  String get xenEditorRemoveDegree => 'Retirer';

  @override
  String get xenEditorMute =>
      'Muter — jouable et accordé, mais le snap l\'ignore';

  @override
  String get xenEditorSeed => 'Partir de';

  @override
  String get xenEditorSeedNone => 'Vide';

  @override
  String get xenEditorSave => 'Enregistrer';

  @override
  String get xenEditorCancel => 'Annuler';

  @override
  String get xenEditorImport => 'Importer';

  @override
  String get xenEditorExport => 'Exporter';

  @override
  String get xenEditorExportJson => 'Gamme GrooveForge (.json)';

  @override
  String get xenEditorExportScala => 'Accordage Scala (.scl)';

  @override
  String xenEditorDegreeCount(int count, int active) {
    return '$count degrés, $active actifs';
  }

  @override
  String get xenEditorNoDegrees =>
      'Aucun degré — ajoutez-en un, ou partez d\'une gamme existante.';

  @override
  String get xenEditorDuplicateKeys =>
      'Deux degrés partagent une touche ; la gamme utilisera la disposition linéaire.';

  @override
  String xenEditorImportFailed(String reason) {
    return 'Lecture impossible : $reason';
  }

  @override
  String get scalaErrorNotScalaFile =>
      'Ce n\'est pas un fichier Scala : une ligne de description et un nombre de notes sont attendus.';

  @override
  String scalaErrorBadNoteCount(String found) {
    return 'Nombre de notes attendu à la ligne 2, trouvé « $found ».';
  }

  @override
  String scalaErrorMissingNotes(int declared, int actual) {
    return 'Le fichier annonce $declared notes mais en contient $actual.';
  }

  @override
  String scalaErrorBadPitch(int line, String found) {
    return 'La ligne $line n\'est pas une hauteur : « $found ».';
  }

  @override
  String get scalaErrorNonPositivePeriod =>
      'L\'intervalle de répétition doit être supérieur à zéro.';

  @override
  String get scalaErrorDegreeBelowTonic =>
      'Les degrés sous la tonique ne sont pas pris en charge.';

  @override
  String get xenEditorNotGrooveForgeScale =>
      'ce n\'est pas une gamme GrooveForge';

  @override
  String xenEditorImported(String name) {
    return '« $name » importée';
  }

  @override
  String xenEditorExported(String path) {
    return 'Exporté vers $path';
  }

  @override
  String get xenEditorDelete => 'Supprimer la gamme';

  @override
  String get xenEditorUnnamed => 'Gamme sans titre';

  @override
  String get xenScaleMajor => 'Majeure';

  @override
  String get xenScaleNaturalMinor => 'Mineure naturelle';

  @override
  String get xenScaleHarmonicMinor => 'Mineure harmonique';

  @override
  String get xenScaleMelodicMinor => 'Mineure mélodique';

  @override
  String get xenScaleMajorPentatonic => 'Pentatonique majeure';

  @override
  String get xenScaleMinorPentatonic => 'Pentatonique mineure';

  @override
  String get xenScaleBlues => 'Blues';

  @override
  String get xenScaleRock => 'Rock';

  @override
  String get xenScaleDorian => 'Dorien';

  @override
  String get xenScalePhrygian => 'Phrygien';

  @override
  String get xenScaleLydian => 'Lydien';

  @override
  String get xenScaleMixolydian => 'Mixolydien';

  @override
  String get xenScaleLocrian => 'Locrien';

  @override
  String get xenScalePhrygianDominant => 'Phrygien dominant';

  @override
  String get xenScaleWholeTone => 'Par tons';

  @override
  String get xenScaleDiminished => 'Diminuée';

  @override
  String get xenScaleJustIntonation => 'Intonation juste';

  @override
  String get xenScalePythagorean => 'Pythagoricienne';

  @override
  String get xenScaleMeantone => 'Mésotonique 1/4 de comma';

  @override
  String get xenScaleWerckmeisterIII => 'Werckmeister III';

  @override
  String get xenScaleRastTurkish => 'Rast (turc)';

  @override
  String get xenScaleUssakTurkish => 'Uşşak (turc)';

  @override
  String get xenScaleHuseyniTurkish => 'Hüseyni (turc)';

  @override
  String get xenScaleHighlandPipe => 'Cornemuse des Highlands';

  @override
  String get xenScaleByzantineSoftChromatic => 'Byzantin (chromatique doux)';

  @override
  String get xenScaleByzantineHardChromatic => 'Byzantin (chromatique dur)';

  @override
  String get xenScaleThai7Equal => 'Thaï (7 pas égaux)';

  @override
  String get xenScaleAmadinda => 'Amadinda (5 pas égaux)';

  @override
  String get xenScaleEdo24 => '24-EDO (quarts de ton)';

  @override
  String get xenScaleHarmonicSeries => 'Série harmonique 8-16';

  @override
  String get xenScaleQuarterToneCluster => 'Cluster en quarts de ton';

  @override
  String get xenScaleSubharmonicSeries => 'Série sous-harmonique 16-8';

  @override
  String get xenProvenance12Tet => '12-TET';

  @override
  String get xenProvenanceArabicQuarterTones =>
      'Convention arabe en quarts de ton (demi-bémols à −50 cents)';

  @override
  String get xenProvenanceEqualTemperedMaqam =>
      'Maqam au tempérament égal — sans quarts de ton';

  @override
  String get xenProvenanceTurkishRast =>
      'Arel-Ezgi-Uzdilek, 53 commas de Holder de 22,641 cents';

  @override
  String get xenProvenanceTurkishUssak =>
      'Arel-Ezgi-Uzdilek : 8, 5, 9, 9, 4, 9, 9 commas de Holder';

  @override
  String get xenProvenanceTurkishHuseyni =>
      'Arel-Ezgi-Uzdilek : 8, 5, 9, 9, 8, 5, 9 commas de Holder';

  @override
  String get xenProvenancePersian =>
      'Notation en quarts de ton ; la taille du koron varie selon l\'interprète';

  @override
  String get xenProvenanceShruti =>
      'Intonation juste d\'après les rapports des shrutis (forme ascendante)';

  @override
  String get xenProvenanceDarbari =>
      'Rapports des shrutis ; le komal ga oscille en jeu';

  @override
  String get xenProvenanceMelakarta15 =>
      'Melakarta carnatique n° 15, intonation juste';

  @override
  String get xenProvenanceSanfen =>
      'Cycle de quintes sanfen sunyi (pythagoricien)';

  @override
  String get xenProvenanceKoto => 'Accord du koto, noté au tempérament égal';

  @override
  String get xenProvenanceInSen =>
      'Gamme japonaise in, notée au tempérament égal';

  @override
  String get xenProvenanceYo => 'Gamme japonaise yo, notée au tempérament égal';

  @override
  String get xenProvenanceJeongak =>
      'Jeongak coréen, cycle de quintes pythagoricien';

  @override
  String get xenProvenanceGagaku => 'Mode du gagaku, noté au tempérament égal';

  @override
  String get xenProvenanceThai =>
      'Division idéalisée en 7 parts égales, 171,4 cents par pas';

  @override
  String get xenProvenanceQenet => 'Qenet éthiopien ; non tempéré en jeu';

  @override
  String get xenProvenanceQenetNeutral =>
      'Qenet éthiopien ; degrés neutres placés en quarts de ton';

  @override
  String get xenProvenanceAmadinda =>
      'Accord du xylophone ganda, division idéalisée en 5 parts égales';

  @override
  String get xenProvenanceHighlandPipe =>
      'Chalumeau à la gamme presque juste (9/8, 5/4, 4/3, 3/2, 27/16, 16/9)';

  @override
  String get xenProvenanceHardingfele =>
      'Intonation moyenne du violon norvégien ; varie selon les régions';

  @override
  String get xenProvenanceByzantineSoft =>
      'Théorie byzantine en 72 divisions, genre chromatique doux';

  @override
  String get xenProvenanceByzantineHard =>
      'Théorie byzantine en 72 divisions, genre chromatique dur';

  @override
  String get xenProvenanceSlendro =>
      'Division idéalisée en 5 parts égales ; les vrais gamelans varient beaucoup';

  @override
  String get xenProvenancePelog =>
      'Pelog javanais moyen ; chaque gamelan est différent';

  @override
  String get xenProvenancePelogBarang =>
      'Pelog barang javanais moyen ; chaque gamelan est différent';

  @override
  String get xenProvenanceSelisir =>
      'Selisir balinais moyen ; chaque gamelan est différent';

  @override
  String get xenProvenanceJustIntonation =>
      'Rapports en limite 5 : 16/15, 9/8, 6/5, 5/4, 4/3, 45/32, 3/2, 8/5, 5/3, 9/5, 15/8';

  @override
  String get xenProvenancePythagorean =>
      'Chaîne de quintes pures 3/2, de mi♭ à sol♯ ; quinte du loup entre sol♯ et mi♭';

  @override
  String get xenProvenanceMeantone =>
      'Quintes réduites d\'un quart de comma syntonique (696,578 cents)';

  @override
  String get xenProvenanceWerckmeister =>
      'Werckmeister 1691, quatre quintes réduites d\'un quart de comma pythagoricien';

  @override
  String get xenProvenanceEdo24 =>
      '24 divisions égales de l\'octave, espacées de 50 cents';

  @override
  String get xenProvenanceEdo19 =>
      '19 divisions égales de l\'octave, espacées de 63,16 cents';

  @override
  String get xenProvenanceEdo31 =>
      '31 divisions égales de l\'octave, espacées de 38,71 cents';

  @override
  String get xenProvenanceBohlenPierce =>
      '13 divisions égales de la tritave 3:1 — pas d\'octave';

  @override
  String get xenProvenanceHarmonicSeries =>
      'Harmoniques 8 à 16 : 9/8, 5/4, 11/8, 3/2, 13/8, 7/4, 15/8';

  @override
  String get xenProvenanceQuarterToneCluster =>
      'Quatre touches à 0, 50, 100 et 150 cents, puis l\'octave reprend';

  @override
  String get xenProvenanceEdo17 =>
      '17 divisions égales de l\'octave, espacées de 70,59 cents';

  @override
  String get xenProvenanceEdo22 =>
      '22 divisions égales de l\'octave, espacées de 54,55 cents';

  @override
  String get xenProvenanceEdo15 =>
      '15 divisions égales de l\'octave, espacées de 80 cents';

  @override
  String get xenProvenanceEdo13 =>
      '13 divisions égales de l\'octave, espacées de 92,31 cents';

  @override
  String get xenProvenanceEdo16 =>
      '16 divisions égales de l\'octave, espacées de 75 cents';

  @override
  String get xenProvenanceBlackwood =>
      'Dix notes du 15-EDO, en pas alternés de 80 et 160 cents';

  @override
  String get xenProvenanceCarlosAlpha =>
      'Wendy Carlos : pas de 78,0 cents, sans octave';

  @override
  String get xenProvenanceCarlosBeta =>
      'Wendy Carlos : pas de 63,8 cents, sans octave';

  @override
  String get xenProvenanceCarlosGamma =>
      'Wendy Carlos : pas de 35,1 cents, sans octave';

  @override
  String get xenProvenanceBohlenPierceLambda =>
      'Degrés 0, 1, 3, 4, 6, 7, 9, 10, 12 du Bohlen-Pierce à 13 notes';

  @override
  String get xenProvenanceSubharmonicSeries =>
      'Sous-harmoniques 16 à 8 : 16/15, 8/7, 16/13, 4/3, 16/11, 8/5, 16/9';

  @override
  String get xenProvenanceImportedScala => 'Importée depuis Scala (.scl)';

  @override
  String get xenProvenanceMadeInGrooveForge => 'Créée dans GrooveForge';

  @override
  String get midiFxBypass => 'Bypass';

  @override
  String get midiFxCcAssign => 'Assigner CC au bypass';

  @override
  String get midiFxCcAssignTitle => 'Assigner un CC matériel au bypass';

  @override
  String get midiFxCcWaiting =>
      'Bougez un bouton ou un potentiomètre sur votre contrôleur MIDI...';

  @override
  String midiFxCcAssigned(int cc) {
    return 'CC $cc assigné au bypass';
  }

  @override
  String get midiFxCcRemove => 'Supprimer l\'assignation CC';

  @override
  String get drumGeneratorAddTitle => 'Générateur de batterie';

  @override
  String get drumGeneratorAddSubtitle =>
      'Grooves de bossa nova au métal, avec le feeling humain';

  @override
  String get bassGeneratorAddTitle => 'Générateur de basse';

  @override
  String get bassGeneratorAddSubtitle =>
      'Joue une ligne de basse sur les accords du morceau';

  @override
  String get bassActiveLabel => 'Actif';

  @override
  String get bassPlaysOnLabel => 'Joue sur';

  @override
  String get bassPickInstrument => 'Choisir un instrument';

  @override
  String get bassStyleRoot => 'Fondamentale';

  @override
  String get bassStyleRootFifth => 'Fondamentale et quinte';

  @override
  String get bassStyleOctaves => 'Octaves';

  @override
  String get bassStyleWalking => 'Walking';

  @override
  String get bassStyleArpeggio => 'Arpège';

  @override
  String get bassArpPatternLabel => 'Motif';

  @override
  String get bassArpUpDown => 'Montée et descente (1-3-5-7)';

  @override
  String get bassArpAlberti => 'Alberti (1-5-3-5)';

  @override
  String get bassArpRolling => 'Roulé (1-5-8-5)';

  @override
  String get bassArpRising => 'Ouvert (1-5-8-10)';

  @override
  String get bassWalkColorLabel => 'Couleur';

  @override
  String get bassWalkSimple => 'Simple (notes de l\'accord et de la gamme)';

  @override
  String get bassWalkJazz => 'Jazz (approches chromatiques)';

  @override
  String get bassOctaveLabel => 'Octave';

  @override
  String get bassOctaveDown => 'Plus grave';

  @override
  String get bassOctaveUp => 'Plus aigu';

  @override
  String get bassFollowKickLabel => 'Suivre la grosse caisse';

  @override
  String get bassFollowKickTooltip =>
      'Joue quand la grosse caisse du générateur de batterie joue, comme un bassiste calé sur le batteur. Sans batterie, le style garde son propre rythme.';

  @override
  String get bassVelocityLabel => 'Vélocité';

  @override
  String get bassStatusReady =>
      'Prêt : joue les accords du morceau quand le transport tourne.';

  @override
  String bassStatusPlaying(String chord) {
    return 'Joue $chord';
  }

  @override
  String get bassWarnNoInstrument =>
      'Choisissez l\'instrument sur lequel la basse joue, ou branchez sa sortie MIDI sur un instrument.';

  @override
  String get bassWarnNoSongForm =>
      'Activez la grille du morceau et écrivez ses accords : la basse les suit.';

  @override
  String get bassWarnNoChords =>
      'Pas encore d\'accords : touchez un bloc de la grille du morceau pour les écrire.';

  @override
  String get drumGeneratorStyleLabel => 'Style';

  @override
  String get drumGeneratorSwingLabel => 'Swing';

  @override
  String get drumGeneratorSwingPattern => 'Pattern';

  @override
  String get drumGeneratorHumanizeLabel => 'Feeling humain';

  @override
  String get drumGeneratorIntroLabel => 'Décompte';

  @override
  String get drumGeneratorFillLabel => 'Fills';

  @override
  String get drumGeneratorSoundfontLabel => 'Police de son';

  @override
  String get drumGeneratorLoadPattern => 'Charger un .gfdrum…';

  @override
  String get drumGeneratorLoadFailed =>
      'Ce fichier n\'est pas un motif .gfdrum valide.';

  @override
  String get drumGeneratorFormatGuide => 'Guide du format';

  @override
  String get drumGeneratorIntroNone => 'Aucun';

  @override
  String get drumGeneratorIntroCountIn1 => '1 mesure';

  @override
  String get drumGeneratorIntroCountIn2 => '2 mesures';

  @override
  String get drumGeneratorFillOff => 'Non';

  @override
  String get drumGeneratorFillEvery4 => 'Toutes les 4 mesures';

  @override
  String get drumGeneratorFillEvery8 => 'Toutes les 8 mesures';

  @override
  String get drumGeneratorFillEvery16 => 'Toutes les 16 mesures';

  @override
  String get drumGeneratorFillRandom => 'Aléatoire';

  @override
  String get drumGeneratorBreakLabel => 'Breaks';

  @override
  String get drumGeneratorBreakNone => 'Aucun';

  @override
  String get drumGeneratorBreakRare => 'Rares';

  @override
  String get drumGeneratorBreakOccasional => 'Parfois';

  @override
  String get drumGeneratorBreakFrequent => 'Souvent';

  @override
  String get drumGeneratorCrashAfterFill => 'Crash après le fill';

  @override
  String get drumGeneratorDynamicBuild => 'Montée dynamique';

  @override
  String get drumGeneratorPlay => 'Jouer';

  @override
  String get drumGeneratorIntroChopsticksShort => 'Baguettes';

  @override
  String get drumGeneratorBreaksLocked =>
      'La grille du morceau place les breaks : ce réglage revient quand elle est désactivée.';

  @override
  String get drumGeneratorCustomPatternCaption =>
      'Un motif à vous, écrit dans un fichier .gfdrum : le point d\'interrogation explique le format.';

  @override
  String get drumGeneratorCardDrums => 'Batterie';

  @override
  String get drumGeneratorCardStructure => 'Structure';

  @override
  String get drumGeneratorCardSound => 'Son';

  @override
  String get songFormStripTooltip =>
      'Touchez un bloc pour y aller : à l\'arrêt, Play démarre le morceau à ce bloc ; en lecture, le morceau y saute à la mesure suivante';

  @override
  String get songFormTitle => 'Grille du morceau';

  @override
  String get transportSongFormTooltip =>
      'Grille du morceau : couplets, refrains et autres blocs du morceau, suivis par la batterie et le looper';

  @override
  String get songFormPanelHint =>
      'La forme du morceau, commune à tout le projet : les générateurs de batterie la jouent, et le Looper MIDI joue la boucle de chaque section dans ses blocs.';

  @override
  String get songFormOff => 'Désactivée';

  @override
  String get songFormOffHint =>
      'Sans grille, le batteur joue en phrases et termine chacune par un fill.';

  @override
  String get songFormTemplates => 'Modèles';

  @override
  String get songFormTemplatesHint => 'Remplace la grille actuelle';

  @override
  String get songFormTemplatePop => 'Pop : couplet, refrain, pont, fin';

  @override
  String get songFormTemplateRock => 'Rock : intro, couplet, refrain, fin';

  @override
  String get songFormTemplateBlues => 'Blues : trois grilles de 12, fin';

  @override
  String get songFormTemplateJam => 'Jam : un couplet qui tourne en boucle';

  @override
  String get songFormKindIntro => 'Intro';

  @override
  String get songFormKindVerse => 'Couplet';

  @override
  String get songFormKindChorus => 'Refrain';

  @override
  String get songFormKindBridge => 'Pont';

  @override
  String get songFormKindBreak => 'Break';

  @override
  String get songFormKindEnding => 'Fin';

  @override
  String get songFormAddBlock => 'Ajouter un bloc';

  @override
  String get songFormTagFill => 'FILL';

  @override
  String get songFormTagStop => 'STOP';

  @override
  String get songFormEventFill => 'FILL';

  @override
  String get songFormEventCrash => 'CRASH';

  @override
  String get songFormEventBreak => 'BREAK';

  @override
  String get songFormEventEnd => 'FIN';

  @override
  String songFormBlockTitle(int index, String kind) {
    return 'Bloc $index : $kind';
  }

  @override
  String get songFormType => 'Type';

  @override
  String get songFormPart => 'Part';

  @override
  String get songFormNewPart => 'Nouvelle part';

  @override
  String get songFormRenamePart => 'Renommer la part';

  @override
  String get songFormRenamePartHint =>
      'Tous les blocs de cette part sont renommés. Ses clips et ses accords suivent.';

  @override
  String get songFormPartNameTaken => 'Une autre part porte déjà ce nom';

  @override
  String get songFormRenameOk => 'Renommer';

  @override
  String get songFormBars => 'Mesures';

  @override
  String get songFormFillAtEnd => 'Fill à la fin';

  @override
  String get songFormVariation => 'Groove';

  @override
  String songFormVariationAuto(String name) {
    return 'Auto ($name)';
  }

  @override
  String get songFormStopTransport => 'Arrêter le transport';

  @override
  String get songFormStopTransportHint =>
      'Arrête aussi le looper et les autres modules.';

  @override
  String get songFormHintIntro =>
      'Joue le groove le plus léger du style, sans crash au départ. Le décompte, s\'il y en a un, passe avant.';

  @override
  String get songFormHintBreak =>
      'Le groupe s\'arrête : le break du style, ou un coup sur le 1 puis le silence. Avec un fill à la fin, la dernière mesure sert de levée.';

  @override
  String get songFormHintEnding =>
      'Joue la fin du style, puis la batterie s\'arrête. Toujours le dernier bloc.';

  @override
  String get songFormMoveEarlier => 'Avant';

  @override
  String get songFormMoveLater => 'Après';

  @override
  String get songFormDuplicate => 'Dupliquer';

  @override
  String get songFormDelete => 'Supprimer';

  @override
  String get songFormClose => 'Fermer';

  @override
  String get songFormDragHint =>
      'Un appui long sur un bloc permet de le déplacer.';

  @override
  String songFormChordsTitle(String kind) {
    return 'Accords de tous les blocs $kind';
  }

  @override
  String get songFormChordsDetect => 'Détecter depuis la boucle';

  @override
  String get songFormChordsDetectTooltip =>
      'Lit les accords de la boucle de cette section dans le Looper MIDI. Vérifiez-les : les mêmes notes peuvent porter plusieurs noms d\'accord.';

  @override
  String songFormChordsNoLoop(String kind) {
    return 'Enregistrez une boucle $kind dans le Looper MIDI pour détecter ses accords.';
  }

  @override
  String get songFormChordsHint =>
      'Touchez une mesure pour écrire ses accords, gardez le doigt appuyé pour la supprimer. Une grille plus courte que son bloc se répète. Le générateur de basse et le Mode Jam suivent ces accords.';

  @override
  String get songFormChordsReplaceTitle => 'Remplacer les accords ?';

  @override
  String songFormChordsReplaceBody(String kind) {
    return 'Les accords écrits pour $kind seront remplacés par ceux lus dans la boucle.';
  }

  @override
  String get songFormChordsReplace => 'Remplacer';

  @override
  String get songFormLoops => 'Sans bloc Fin, la grille tourne en boucle.';

  @override
  String get songFormStops => 'La grille s\'arrête après le bloc Fin.';

  @override
  String get songFormEmpty => 'Ajoutez un premier bloc avec +.';

  @override
  String songFormBarCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mes.',
      one: '1 mes.',
    );
    return '$_temp0';
  }

  @override
  String songFormSummary(int blocks, int bars, String duration, int bpm) {
    String _temp0 = intl.Intl.pluralLogic(
      blocks,
      locale: localeName,
      other: '$blocks blocs',
      one: '1 bloc',
    );
    String _temp1 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars mesures',
      one: '1 mesure',
    );
    return '$_temp0 · $_temp1 · $duration à $bpm BPM';
  }

  @override
  String songFormPlaying(int index, int count, String kind, int bar, int bars) {
    return 'Bloc $index/$count · $kind · mesure $bar/$bars';
  }

  @override
  String get drumGeneratorDefaultSoundfont => 'Police de son par défaut';

  @override
  String get drumGeneratorFormatGuideTitle => 'Format de pattern (.gfdrum)';

  @override
  String get drumGeneratorFormatGuideContent =>
      'Un fichier .gfdrum est un fichier texte YAML qui décrit un motif de batterie.\n\nNotation de la grille :\nX = coup fort (~100)\nx = coup moyen (~75)\no = coup doux (~55)\ng = note fantôme (~28)\n. = silence\nLes espaces et les | d\'une grille sont ignorés. Une grille peut couvrir deux mesures ; grid: triplet découpe chaque temps en trois.\n\nSwing : feel (straight, swing_light, swing_hard) et swing_unit (8 = croches, 16 = doubles croches)\nKit : kit (standard, room, power, electronic, tr808, jazz, brush, orchestra)\nChamps de vélocité : base_velocity, velocity_range\nChamps de timing : timing_jitter, rush (en temps ; négatif = en avance sur le temps)\nSections : groove, fill, break, crash, intro, ending\nTypes de section : loop (une variation par phrase), sequence (mesures dans l\'ordre)\nLes variations du groove peuvent avoir un role (intro, verse, chorus, bridge) pour la grille du morceau.\n\nLe format complet est décrit sur le site, rubrique .gfdrum.';

  @override
  String get drumGeneratorNoPatternsFound => 'Aucun pattern chargé';

  @override
  String get drumGeneratorFamilyRock => 'Rock';

  @override
  String get drumGeneratorFamilyJazz => 'Jazz';

  @override
  String get drumGeneratorFamilyFunk => 'Funk';

  @override
  String get drumGeneratorFamilyLatin => 'Latin';

  @override
  String get drumGeneratorFamilyCeltic => 'Celtique';

  @override
  String get drumGeneratorFamilyPop => 'Pop';

  @override
  String get drumGeneratorFamilyElectronic => 'Électronique';

  @override
  String get drumGeneratorFamilyWorld => 'Musique du monde';

  @override
  String get drumGeneratorFamilyMetal => 'Metal';

  @override
  String get drumGeneratorFamilyCountry => 'Country';

  @override
  String get drumGeneratorFamilyFolk => 'Folk';

  @override
  String get drumGeneratorFamilyMarch => 'Marche';

  @override
  String get drumGeneratorFamilyReggae => 'Reggae';

  @override
  String get drumGeneratorFamilyRnb => 'R&B';

  @override
  String get drumGeneratorFamilyArabic => 'Arabe';

  @override
  String get drumGeneratorFamilyTurkish => 'Turc';

  @override
  String get drumGeneratorFamilyPersian => 'Persan';

  @override
  String get drumGeneratorFamilyIndian => 'Indien';

  @override
  String get drumGeneratorFamilyFarEast => 'Extrême-Orient';

  @override
  String get drumGeneratorCustomPattern => 'Pattern personnalisé';

  @override
  String get drumGeneratorNoSoundfonts =>
      'Aucune soundfont — ajoutez-en une dans Préférences';

  @override
  String get audioDeviceDisconnectedInput =>
      'Périphérique d\'entrée audio déconnecté — utilisation du défaut';

  @override
  String get audioDeviceDisconnectedOutput =>
      'Périphérique de sortie audio déconnecté — utilisation du défaut';

  @override
  String get usbAudioDebugTitle => 'Périphériques audio USB';

  @override
  String get usbAudioDebugSubtitle =>
      'Informations détaillées pour l\'investigation multi-USB';

  @override
  String get usbAudioDebugNoDevices => 'Aucun périphérique audio trouvé';

  @override
  String get usbAudioDebugRefresh => 'Actualiser';

  @override
  String get usbAudioDebugDeviceId => 'ID du périphérique';

  @override
  String get usbAudioDebugDirection => 'Direction';

  @override
  String get usbAudioDebugInput => 'Entrée';

  @override
  String get usbAudioDebugOutput => 'Sortie';

  @override
  String get usbAudioDebugInputOutput => 'Entrée + Sortie';

  @override
  String get usbAudioDebugSampleRates => 'Fréquences d\'échantillonnage';

  @override
  String get usbAudioDebugChannelCounts => 'Nombre de canaux';

  @override
  String get usbAudioDebugEncodings => 'Encodages';

  @override
  String get usbAudioDebugAddress => 'Adresse';

  @override
  String get usbAudioDebugAny => 'Quelconque';

  @override
  String get usbAudioDebugPlatformOnly =>
      'Android uniquement — non disponible sur cette plateforme';

  @override
  String get ccCategoryTargetLabel => 'Catégorie de cible';

  @override
  String get ccCategoryGmCc => 'CC standard GM';

  @override
  String get ccCategoryInstruments => 'Instruments';

  @override
  String get ccCategoryAudioEffects => 'Effets audio';

  @override
  String get ccCategoryMidiFx => 'Effets MIDI';

  @override
  String get ccCategoryLooper => 'Looper';

  @override
  String get ccCategoryTransport => 'Transport';

  @override
  String get ccCategoryGlobal => 'Global';

  @override
  String get ccCategoryChannelSwap => 'Échange de canaux';

  @override
  String get ccTransportPlayStop => 'Lecture / Stop';

  @override
  String get ccTransportTapTempo => 'Tap Tempo';

  @override
  String get ccTransportMetronomeToggle => 'Activer/Désactiver métronome';

  @override
  String get ccGlobalSystemVolume => 'Volume système';

  @override
  String get ccGlobalSystemVolumeHint =>
      'CC 0-127 → Volume média du système (0-100%)';

  @override
  String get ccSlotPickerLabel => 'Slot';

  @override
  String get ccParamPickerLabel => 'Paramètre';

  @override
  String get ccDirectValueLabel => 'Valeur à rappeler';

  @override
  String get ccAssignAddValue => 'Assigner une valeur…';

  @override
  String get ccAssignNoValues => 'Rien d\'assigné';

  @override
  String get ccAssignMoveKnobOrButton => 'Bougez un bouton CC ou appuyez…';

  @override
  String ccAssignTitle(String slot) {
    return 'Assignation CC — $slot';
  }

  @override
  String get ccAssignNoParams =>
      'Aucun réglage de ce module ne se pilote par CC.';

  @override
  String get ccAssignLearn => 'Learn';

  @override
  String get ccAssignMoveKnob => 'Tournez un bouton CC…';

  @override
  String get ccParamModeAbsolute => 'absolu';

  @override
  String get ccParamModeToggle => 'bascule';

  @override
  String get ccParamModeCycle => 'cycle';

  @override
  String get ccParamModeHold => 'maintien';

  @override
  String get ccParamModeDirect => 'direct';

  @override
  String ccSlotChannelShort(int channel) {
    return 'Ch $channel';
  }

  @override
  String get ccActionPickerLabel => 'Action';

  @override
  String get ccNoSlotsOfType => 'Aucun slot de ce type dans le rack.';

  @override
  String get ccSwapInstrumentA => 'Instrument A';

  @override
  String get ccSwapInstrumentB => 'Instrument B';

  @override
  String get ccSwapCablesLabel =>
      'Échanger les câbles (chaînes d\'effets, liens Jam Mode)';

  @override
  String get ccSwapNeedTwoSlots =>
      'Il faut au moins 2 slots instruments dans le rack.';

  @override
  String ccSwapDisplayLabel(String slotA, String slotB) {
    return 'Échange : $slotA ↔ $slotB';
  }

  @override
  String get ccSwapCablesYes => 'avec câbles';

  @override
  String get ccSwapCablesNo => 'canaux uniquement';

  @override
  String toastSwapped(String slotA, String slotB) {
    return 'Échangé : $slotA ↔ $slotB';
  }

  @override
  String toastBypassOn(String slotName) {
    return '$slotName — désactivé';
  }

  @override
  String toastBypassOff(String slotName) {
    return '$slotName — actif';
  }

  @override
  String toastSystemVolume(int percent) {
    return 'Volume système : $percent%';
  }

  @override
  String get toastOutputDeviceDisconnected =>
      'Sortie audio déconnectée — retour à la sortie par défaut';

  @override
  String toastSoundfontLoaded(String fileName) {
    return 'Chargée : $fileName';
  }

  @override
  String toastSoundfontLoadError(String error) {
    return 'Impossible de charger la soundfont : $error';
  }

  @override
  String get toastSoundfontUnloaded => 'Soundfont retirée';

  @override
  String toastScaleLockOn(int channel) {
    return 'Verrouillage de gamme activé — canal $channel';
  }

  @override
  String toastScaleLockOff(int channel) {
    return 'Verrouillage de gamme désactivé — canal $channel';
  }

  @override
  String toastScaleTypeChanged(String scaleName, int channel) {
    return 'Gamme : $scaleName — canal $channel';
  }

  @override
  String toastPatchSweep(int program, int channel) {
    return 'Programme $program — canal $channel';
  }

  @override
  String toastBankSweep(int bank, int channel) {
    return 'Banque $bank — canal $channel';
  }

  @override
  String get toastPreferencesReset =>
      'Toutes les préférences ont été réinitialisées';

  @override
  String get intervalNameUnison => 'Unisson';

  @override
  String get intervalNameMinor2 => 'Seconde mineure';

  @override
  String get intervalNameMajor2 => 'Seconde majeure';

  @override
  String get intervalNameMinor3 => 'Tierce mineure';

  @override
  String get intervalNameMajor3 => 'Tierce majeure';

  @override
  String get intervalNamePerfect4 => 'Quarte juste';

  @override
  String get intervalNameTritone => 'Triton';

  @override
  String get intervalNamePerfect5 => 'Quinte juste';

  @override
  String get intervalNameMinor6 => 'Sixte mineure';

  @override
  String get intervalNameMajor6 => 'Sixte majeure';

  @override
  String get intervalNameMinor7 => 'Septième mineure';

  @override
  String get intervalNameMajor7 => 'Septième majeure';

  @override
  String get intervalNameOctave => 'Octave';

  @override
  String intervalNameOctaves(int count) {
    return '$count octaves';
  }

  @override
  String intervalNameCompound(String base, int octaves) {
    return '$base +$octaves oct';
  }

  @override
  String intervalSemitones(String semitones) {
    return '$semitones st';
  }

  @override
  String intervalTooltipAbove(String name, int semitones) {
    return '$name, $semitones demi-tons au-dessus de la note jouée';
  }

  @override
  String intervalTooltipBelow(String name, int semitones) {
    return '$name, $semitones demi-tons en dessous de la note jouée';
  }

  @override
  String get intervalTooltipUnison =>
      'Unisson — la même hauteur que la note jouée';

  @override
  String get vocoderWaveSaw => 'Dent de scie';

  @override
  String get vocoderWaveSquare => 'Carrée';

  @override
  String get vocoderWaveChoral => 'Choral';

  @override
  String get vocoderWaveHarmony => 'Harmonie';

  @override
  String get vocoderKnobNoise => 'BRUIT';

  @override
  String get vocoderKnobSpeed => 'VITESSE';

  @override
  String get vocoderKnobBandwidth => 'BANDE';

  @override
  String get vocoderKnobGate => 'GATE';

  @override
  String get vocoderMeterMic => 'MIC';

  @override
  String get vocoderMeterOut => 'OUT';

  @override
  String get latencyProbeTitle => 'Latence d\'overdub';

  @override
  String get latencyProbeSubtitle =>
      'Mesure le retard entre ce que l\'app joue et ce que le micro entend';

  @override
  String get latencyProbeExplain =>
      'Joue six brefs balayages dans le haut-parleur et les cherche sur le micro. Utilisez le haut-parleur : un micro n\'entend pas un casque, et la mesure signalera à juste titre n\'avoir rien trouvé.';

  @override
  String get latencyProbeStart => 'Mesurer';

  @override
  String get latencyProbeMeasuring => 'Mesure en cours…';

  @override
  String get latencyProbeRoundTrip => 'Aller-retour';

  @override
  String get latencyProbeJitter => 'Gigue';

  @override
  String get latencyProbeConfidence => 'Confiance';

  @override
  String get latencyProbeShots => 'Balayages exploitables';

  @override
  String get latencyProbeDrift => 'Dérive d\'horloge';

  @override
  String get latencyProbeSkew => 'Écart de compteurs';

  @override
  String latencyProbeDriftOverTake(String ms) {
    return 'Une prise de 4 minutes dériverait de $ms ms';
  }

  @override
  String latencyProbeShotsValue(int found, int total) {
    return '$found sur $total';
  }

  @override
  String latencyProbeMs(String value) {
    return '$value ms';
  }

  @override
  String latencyProbeFramesSuffix(int frames) {
    return '$frames échantillons';
  }

  @override
  String latencyProbePpm(String value) {
    return '$value ppm';
  }

  @override
  String get latencyProbeFailed => 'Aucune mesure exploitable';

  @override
  String get latencyProbeSilentInput =>
      'Le micro n\'a rien entendu. Vérifiez l\'autorisation du micro, et jouez sur le haut-parleur plutôt qu\'au casque.';

  @override
  String get latencyProbeNeedsAudio =>
      'La capture audio n\'est pas active. Ouvrez d\'abord une entrée live ou le vocodeur.';

  @override
  String get latencyProbeHint =>
      'Gardez la pièce silencieuse et orientez le haut-parleur vers le micro.';

  @override
  String get rehearsalsBackToRack => 'Retour au rack';

  @override
  String get rehearsalsTabLabel => 'Répéter';

  @override
  String get rehearsalsTitle => 'Répétitions';

  @override
  String get rehearsalsEmpty => 'Aucune répétition';

  @override
  String get rehearsalsEmptyHint =>
      'Lancez un morceau, réglez le tempo et enregistrez votre partie. Le reste du groupe pourra rejoindre plus tard.';

  @override
  String get rehearsalsNew => 'Lancer un morceau';

  @override
  String get rehearsalCreateTitle => 'Nouvelle répétition';

  @override
  String get rehearsalFieldTitle => 'Morceau';

  @override
  String get rehearsalFieldTitleHint => 'Les Feuilles mortes';

  @override
  String get rehearsalFieldYourName => 'Votre nom';

  @override
  String get rehearsalFieldInstrument => 'Votre instrument';

  @override
  String get rehearsalFieldTempo => 'Tempo';

  @override
  String get rehearsalFieldTimeSignature => 'Métrique';

  @override
  String get rehearsalFieldCountIn => 'Décompte';

  @override
  String rehearsalCountInBars(int bars) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars mesures',
      one: '$bars mesure',
    );
    return '$_temp0';
  }

  @override
  String get rehearsalCountInNone => 'Aucun';

  @override
  String get rehearsalCreate => 'Créer';

  @override
  String get rehearsalCancel => 'Annuler';

  @override
  String rehearsalPartsProgress(int done, int total) {
    return '$done parties sur $total enregistrées';
  }

  @override
  String rehearsalBpmValue(String bpm) {
    return '$bpm BPM';
  }

  @override
  String rehearsalMeter(int num, int den) {
    return '$num/$den';
  }

  @override
  String get rehearsalDelete => 'Supprimer';

  @override
  String rehearsalDeleteConfirm(String title) {
    return 'Supprimer « $title » et tous ses enregistrements ?';
  }

  @override
  String get rehearsalAddPart => 'Ajouter une partie';

  @override
  String get rehearsalNotRecorded => 'Pas encore enregistrée';

  @override
  String rehearsalTakeLength(String seconds) {
    return '$seconds s';
  }

  @override
  String get rehearsalMetronome => 'Métronome';

  @override
  String get rehearsalPlay => 'Lecture';

  @override
  String get rehearsalStop => 'Stop';

  @override
  String get rehearsalRecord => 'Enregistrer';

  @override
  String get rehearsalRerecord => 'Réenregistrer';

  @override
  String get rehearsalCountingIn => 'Décompte';

  @override
  String rehearsalBarBeat(int bar, int beat) {
    return 'Mesure $bar  ·  temps $beat';
  }

  @override
  String get rehearsalMute => 'Muet';

  @override
  String get rehearsalGridFrozen =>
      'Une fois une partie enregistrée, le tempo ne se règle plus ici : chaque prise est calée dessus. Vous pouvez encore déplacer le premier temps.';

  @override
  String get rehearsalNoCompensation =>
      'La latence n\'a pas été mesurée sur cet appareil : une nouvelle prise risque de se retrouver derrière le temps.';

  @override
  String get instrumentVocals => 'Chant';

  @override
  String get instrumentGuitar => 'Guitare acoustique';

  @override
  String get instrumentElectricGuitar => 'Guitare électrique';

  @override
  String get instrumentBassGuitar => 'Basse';

  @override
  String get instrumentDrums => 'Batterie';

  @override
  String get instrumentKeyboard => 'Clavier';

  @override
  String get instrumentSynth => 'Synthé';

  @override
  String get instrumentViolin => 'Violon';

  @override
  String get instrumentSaxophone => 'Saxophone';

  @override
  String get instrumentTrumpet => 'Trompette';

  @override
  String get instrumentPercussion => 'Percussions';

  @override
  String get instrumentOther => 'Autre';

  @override
  String get masterImport => 'Jouer sur un enregistrement';

  @override
  String get masterImporting => 'Importation…';

  @override
  String masterImportFailed(String formats) {
    return 'Ce fichier n\'a pas pu être lu. Formats acceptés : $formats.';
  }

  @override
  String get masterTitle => 'Enregistrement';

  @override
  String get masterRemove => 'Retirer l\'enregistrement';

  @override
  String masterRemoveConfirm(String name) {
    return 'Retirer « $name » de cette répétition ?';
  }

  @override
  String get masterAlign => 'Placer le premier temps fort';

  @override
  String get masterAlignTitle => 'Caler la grille';

  @override
  String get masterAlignHint =>
      'Lancez l\'enregistrement et tapez en rythme pour régler le tempo, puis faites glisser le repère sur le premier temps fort.';

  @override
  String get masterTapTempo => 'Tapez le tempo';

  @override
  String get masterTapMore => 'Continuez à taper…';

  @override
  String masterDownbeatAt(String time) {
    return 'Premier temps fort à $time';
  }

  @override
  String get masterNudgeBack => '10 ms plus tôt';

  @override
  String get masterNudgeForward => '10 ms plus tard';

  @override
  String get masterCheck => 'Écouter deux mesures';

  @override
  String get masterDone => 'Terminé';

  @override
  String get masterVideoAudioOnly =>
      'Les vidéos sont importées pour leur audio uniquement.';

  @override
  String get masterMetronomeOff =>
      'Le clic est coupé : c\'est l\'enregistrement qui donne le tempo.';

  @override
  String get nearbyTitle => 'À proximité';

  @override
  String get nearbyShare => 'Partager cette répétition';

  @override
  String get nearbyHint =>
      'Faites scanner ce code aux autres, ou envoyez-leur le lien ci-dessous.';

  @override
  String get nearbyStop => 'Arrêter le partage';

  @override
  String get nearbyStart => 'Partager';

  @override
  String get nearbyNoNetwork =>
      'Cet appareil n\'est sur aucun réseau. Rejoignez le même Wi-Fi que les autres, ou activez un partage de connexion.';

  @override
  String get nearbyWaiting => 'En attente de quelqu\'un…';

  @override
  String nearbyPeers(int count) {
    return '$count connectés';
  }

  @override
  String get nearbyJoin => 'Rejoindre une répétition';

  @override
  String get nearbyScan => 'Scanner le code';

  @override
  String get nearbyConnecting => 'Connexion…';

  @override
  String get nearbySyncing => 'Synchronisation…';

  @override
  String get nearbySynced => 'À jour';

  @override
  String nearbySyncedWith(int takes) {
    return '$takes parties reçues';
  }

  @override
  String nearbyFailed(String reason) {
    return 'Synchronisation impossible : $reason';
  }

  @override
  String get nearbyWrongCode => 'Ce code ne correspond pas à cette répétition.';

  @override
  String get nearbyScanUnsupported =>
      'Cet appareil n\'a pas de scanner. Saisissez le code affiché sur l\'autre appareil.';

  @override
  String nearbyHostAddress(String host, int port) {
    return '$host · port $port';
  }

  @override
  String get syncStepHandshake => 'Prise de contact';

  @override
  String get syncStepManifest => 'Comparaison';

  @override
  String get syncStepSending => 'Envoi';

  @override
  String get syncStepReceiving => 'Réception';

  @override
  String get syncStepDone => 'Terminé';

  @override
  String get nearbyLink => 'Lien';

  @override
  String get nearbyCopyLink => 'Copier le lien';

  @override
  String get nearbyCopied => 'Copié';

  @override
  String get nearbyLinkHint =>
      'Pas de caméra sur l\'autre appareil ? Copiez ce lien et envoyez-le-lui — il le colle dans Rejoindre.';

  @override
  String get nearbyPasteLink => 'Collez le lien de l\'autre appareil';

  @override
  String get nearbyPasteFromClipboard => 'Coller';

  @override
  String get nearbyLooksLikeCode =>
      'C\'est le code court, qui ne suffit pas à lui seul. Copiez le lien complet depuis l\'autre appareil.';

  @override
  String get nearbyNotALink =>
      'Ce n\'est pas un lien de répétition GrooveForge.';

  @override
  String get nearbyScanTitle => 'Visez le code avec la caméra';

  @override
  String get nearbyScanHint =>
      'Maintenez-la bien en face du code affiché sur l\'autre appareil.';

  @override
  String get nearbyScanPermission =>
      'GrooveForge a besoin de la caméra pour lire le code. Vous pouvez aussi coller le lien.';

  @override
  String get nearbyScanOr => 'ou';

  @override
  String get nearbyScanOpen => 'Scanner un code';

  @override
  String get joinIdentityTitle => 'Qui êtes-vous ?';

  @override
  String get joinIdentityHint => 'Les autres verront ce nom sur votre partie.';

  @override
  String get joinIdentityConfirm => 'Rejoindre';

  @override
  String get rehearsalDeleteTake => 'Supprimer cet enregistrement';

  @override
  String rehearsalTakeDropped(int ms) {
    return 'Cette prise a perdu $ms ms d\'audio et ne sera pas calée sur le clic. Réenregistrez-la.';
  }

  @override
  String get rehearsalCleanTake => 'Enlever la fuite du haut-parleur';

  @override
  String get rehearsalCleaning => 'Suppression du haut-parleur…';

  @override
  String get rehearsalCleanDone =>
      'Fuite du haut-parleur enlevée. L\'original est conservé à côté.';

  @override
  String get rehearsalCleanFailed =>
      'Impossible d\'enlever le haut-parleur de cette prise.';

  @override
  String rehearsalDeleteTakeConfirm(String instrument) {
    return 'Supprimer votre enregistrement de $instrument ? Les autres le perdront aussi à la prochaine synchronisation.';
  }

  @override
  String rehearsalOthersPart(String name) {
    return 'Partie de $name';
  }

  @override
  String get rehearsalYourPart => 'Votre partie';

  @override
  String get liveConnected =>
      'Connecté — les parties arrivent au fur et à mesure';

  @override
  String get liveRefresh => 'Synchroniser maintenant';

  @override
  String get rehearsalRemovePart => 'Supprimer cette partie';

  @override
  String rehearsalRemovePartConfirm(String instrument) {
    return 'Supprimer votre partie de $instrument ? Elle disparaît pour tout le monde, avec ce qui y a été enregistré.';
  }

  @override
  String get rehearsalRecordFromRack => 'Enregistrer depuis le rack';

  @override
  String get rehearsalInputRack => 'Rack';

  @override
  String get rehearsalPartActions => 'Plus';

  @override
  String get rehearsalMemberHere => 'Présent';

  @override
  String get rehearsalMemberAway => 'Non connecté';

  @override
  String get rehearsalsJoin => 'Rejoindre un morceau';

  @override
  String get guideTabRehearsals => 'Répétitions';

  @override
  String get guideRehearsalIntroTitle => 'Répéter ensemble';

  @override
  String get guideRehearsalIntroBody =>
      'Répéter, dans le menu Projet du rack, sert à un groupe qui apprend un morceau. Chacun enregistre sa partie sur un clic commun, sur son propre appareil, et chaque appareil finit par avoir toutes les parties.\n\nRien n\'est envoyé sur Internet. Les appareils se parlent directement, donc une répétition marche même dans une salle sans connexion.';

  @override
  String get guideRehearsalStartTitle => 'Démarrer un morceau';

  @override
  String get guideRehearsalStartBody =>
      'Démarrez un morceau, nommez-le et indiquez ce que vous jouez. Réglez le tempo et la mesure, ou tapez le tempo si vous préférez le sentir plutôt que le compter.\n\nPour jouer sur un enregistrement, importez-le comme piste maître : MP3, FLAC et WAV partout, et sur Android aussi M4A, AAC et le son d\'une vidéo. Tapez ensuite le tempo et glissez le repère sur le premier temps, pour que les mesures tombent sur la musique. Le clic se coupe alors : c\'est l\'enregistrement qui donne le tempo.';

  @override
  String get guideRehearsalRecordTitle => 'Enregistrer sa partie';

  @override
  String get guideRehearsalRecordBody =>
      'Ajoutez une partie pour votre instrument et appuyez sur enregistrer. Un décompte joue d\'abord, deux mesures par défaut, et l\'enregistrement commence sur le premier temps.\n\nChaque appareil met un instant à jouer le son et un autre à l\'enregistrer, ce qui mettrait votre prise en retard sur les autres. L\'app mesure ce retard sur votre appareil et recale votre prise d\'autant : ce que vous jouez sur le temps tombe sur le temps. Mesurez-le une fois avec Calibrer dans le morceau, ou depuis les Préférences, et de nouveau quand vous changez de casque ou passez sur une enceinte Bluetooth : le retard dépend du matériel, pas du morceau.\n\nVous enregistrez vos parties, pas celles des autres. Les vôtres peuvent être refaites ou supprimées autant de fois que vous voulez.';

  @override
  String get guideRehearsalMonitoringNote =>
      'Enregistrez au casque, ou avec un micro externe éloigné du haut-parleur. Avec le haut-parleur intégré, le micro entend le clic et les parties déjà enregistrées, et tout se retrouve dans votre prise.';

  @override
  String get guideRehearsalShareTitle => 'Réunir le groupe';

  @override
  String get guideRehearsalShareBody =>
      'La première fois, une personne ouvre le morceau et touche l\'icône de partage ; les autres ouvrent Répéter et touchent Rejoindre un morceau : sur un téléphone ils scannent le code, sur un ordinateur ils collent le lien. Ensuite, les appareils se connaissent : il suffit d\'ouvrir le même morceau, et ils se retrouvent en quelques secondes.\n\nUn point à côté de chaque partie indique si son musicien est connecté. Ce que vous enregistrez arrive chez tout le monde dès que vous arrêtez, et ce que vous avez manqué arrive la prochaine fois que vous êtes réunis.';

  @override
  String get guideRehearsalHotspotTitle => 'Quand il n\'y a pas de Wi-Fi';

  @override
  String get guideRehearsalHotspotBody =>
      'Tout le monde doit être sur le même réseau. Les téléphones en données mobiles ne se voient pas, et les salles de répétition ont rarement un Wi-Fi utilisable : une personne crée donc le réseau.\n\n1. Un téléphone active son partage de connexion, dans les réglages du téléphone (en général sous Connexions ou Réseau).\n2. Les autres rejoignent ce réseau depuis leurs réglages Wi-Fi, comme n\'importe quel réseau.\n3. Tout le monde ouvre le morceau. Les appareils se retrouvent en quelques secondes.\n\nCe n\'est pas forcément la même personne à chaque fois : si l\'hôte habituel est absent, quelqu\'un d\'autre active le sien et les autres s\'y connectent. Il n\'y a rien à rescanner.';

  @override
  String get guideRehearsalHotspotNote =>
      'Le partage des parties ne consomme aucune donnée mobile : rien ne sort de la pièce. Certains téléphones demandent d\'activer les données mobiles avant de partager la connexion, mais la répétition elle-même n\'en consomme pas.';

  @override
  String get rehearsalTakePending => 'Pas encore transmise';

  @override
  String get rehearsalSyncIncomplete =>
      'Restez connectés : tout le monde n\'a pas encore les dernières prises.';

  @override
  String get rehearsalTakeAwaitingAudio => 'En attente de l\'audio';

  @override
  String get rehearsalTempoTitle => 'Tempo';

  @override
  String get rehearsalTuneTempo => 'Tempo du morceau';

  @override
  String get rehearsalTuneTempoHint =>
      'Partagé avec le groupe. Les enregistrements sont recalculés en conséquence.';

  @override
  String get rehearsalPracticeSpeed => 'Vitesse de travail';

  @override
  String get rehearsalPracticeSpeedHint =>
      'Sur cet appareil uniquement. Ralentissez un passage sans changer la hauteur.';

  @override
  String rehearsalPracticeSpeedValue(int percent) {
    return '$percent %';
  }

  @override
  String get rehearsalRendering => 'Ajustement des enregistrements…';

  @override
  String get rehearsalMeterFrozen =>
      'Mesure verrouillée : une partie est déjà enregistrée dessus.';

  @override
  String get rehearsalCalibrate => 'Calibrer';

  @override
  String get rehearsalCalibrateTitle => 'Mesurer cet appareil';

  @override
  String get rehearsalCalibrateBody =>
      'Votre appareil met un instant à sortir le son, et un autre à le capter. Ce retard mettrait chaque prise derrière le temps : on le mesure une fois, puis on le retranche de ce que vous enregistrez.\n\nLa mesure joue quelques brefs balayages et les guette au retour dans le micro — encore faut-il qu\'elle puisse les entendre :\n\n•  Utilisez le haut-parleur, pas un casque. Au casque, le micro n\'entend rien et la mesure échoue.\n•  Montez le volume.\n•  Gardez le silence pendant les quelques secondes nécessaires.\n\nRefaites la mesure après être passé sur une enceinte ou un casque Bluetooth : le retard appartient au matériel, pas au morceau, et le Bluetooth en ajoute beaucoup.';

  @override
  String get rehearsalCalibrateStart => 'Mesurer maintenant';

  @override
  String get rehearsalRemoveMember => 'Retirer ce musicien';

  @override
  String rehearsalRemoveMemberConfirm(String name, int count) {
    return 'Retirer $name de ce morceau ? Ses $count enregistrement(s) partent aussi, sur tous les appareils.';
  }

  @override
  String get rehearsalRemoveMemberHere =>
      'Pour un appareil définitivement parti. Ses parties partent aussi.';

  @override
  String get rehearsalDocuments => 'Partitions';

  @override
  String get rehearsalDocumentsEmpty => 'Aucune partition';

  @override
  String get rehearsalDocumentsEmptyHint =>
      'Ajoutez une partition, une grille ou une photo. Tout le monde en reçoit une copie.';

  @override
  String get rehearsalDocumentAdd => 'Ajouter une partition';

  @override
  String get rehearsalDocumentRemove => 'Retirer';

  @override
  String rehearsalDocumentRemoveConfirm(String name) {
    return 'Retirer « $name » de ce morceau ? Elle disparaît de tous les appareils.';
  }

  @override
  String rehearsalDocumentAddedBy(String name) {
    return 'Ajouté par $name';
  }

  @override
  String rehearsalDocumentSize(int kb) {
    return '$kb ko';
  }

  @override
  String get rehearsalDocumentWaiting => 'En attente du fichier';

  @override
  String get rehearsalDocumentNoViewer =>
      'Aucune application de cet appareil ne peut ouvrir ce fichier.';

  @override
  String get rehearsalChordGrid => 'Accords';

  @override
  String get rehearsalChordGridEmpty => 'Écrire les accords';

  @override
  String get rehearsalChordAddBar => 'Ajouter une mesure';

  @override
  String get rehearsalChordRemoveBar => 'Supprimer cette mesure';

  @override
  String rehearsalChordBar(int bar) {
    return 'Mesure $bar';
  }

  @override
  String get rehearsalChordSlots => 'Accords par mesure';

  @override
  String get rehearsalChordHint => 'Am7, C#m7, Gm7b5, C6/9, Am(M7)/B…';

  @override
  String get rehearsalChordInvalid => 'Accord illisible';

  @override
  String get rehearsalChordExpand => 'Afficher toute la grille';

  @override
  String get rehearsalChordCollapse => 'Réduire à une ligne';

  @override
  String get rehearsalChordClear => 'Effacer';

  @override
  String get rehearsalChordSave => 'Enregistrer';

  @override
  String rehearsalChordBarCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mesures',
      one: '1 mesure',
    );
    return '$_temp0';
  }

  @override
  String rehearsalRouteUncalibrated(String device) {
    return '$device n\'a pas été mesuré. Une prise enregistrée dessus se retrouvera nettement derrière le temps.';
  }

  @override
  String get rehearsalRouteBluetoothHint =>
      'Le Bluetooth ajoute un retard important, qui varie d\'un casque à l\'autre.\n\nLe micro ne peut pas entendre votre casque à travers l\'air : pendant la mesure, plaquez un écouteur contre le micro du téléphone. Il entendra ainsi les balayages revenir par le casque et mesurera le vrai retard, Bluetooth compris.';

  @override
  String get rehearsalRouteWiredHint =>
      'Un casque filaire est branché : les balayages sortent dans le casque, pas dans le haut-parleur.\n\nPendant la mesure, plaquez un écouteur contre le micro du téléphone et gardez le silence. Si votre casque a son propre micro, plaquez l\'écouteur contre celui-ci.';

  @override
  String get audioRouteWired => 'Votre casque filaire';

  @override
  String get masterZoomIn => 'Zoom avant';

  @override
  String get masterZoomOut => 'Zoom arrière';

  @override
  String get masterZoomReset => 'Tout l\'enregistrement';

  @override
  String get masterSkipSilence => 'Passer le silence';

  @override
  String get masterBpmFiner => 'Ralentir de 0,1';

  @override
  String get masterBpmFaster => 'Accélérer de 0,1';

  @override
  String masterZoomLevel(int zoom) {
    return '×$zoom';
  }

  @override
  String get masterBeatLinesHint =>
      'Les traits rouges sont les temps. Zoomez et ajustez le tempo jusqu\'à ce qu\'ils tombent sur le son.';

  @override
  String get rehearsalTempoFromMaster =>
      'Donné par l\'enregistrement — se règle sur l\'écran de calage de la grille.';

  @override
  String rackAddOnlyOne(String name) {
    return '$name est déjà dans le rack : un seul à la fois pour l\'instant, car il n\'a qu\'un synthé.';
  }

  @override
  String get rackAddOnlyOneTheremin =>
      'Le Thérémine est déjà dans le rack : il n\'y en a qu\'un, car il peut se jouer à la caméra.';

  @override
  String get rackDuplicateModule => 'Dupliquer';

  @override
  String rackDuplicateCopyName(String name) {
    return '$name (copie)';
  }

  @override
  String get rackFlipToBack => 'Retourner le rack : prises et câbles';

  @override
  String get rackFlipToFront => 'Retourner le rack : réglages';

  @override
  String get audioOutputPathTitle => 'Chemin de sortie audio';

  @override
  String audioOutputPathFast(String ms) {
    return 'Faible latence (buffer de $ms ms).';
  }

  @override
  String audioOutputPathFastShared(String ms) {
    return 'Faible latence, endpoint partagé (buffer de $ms ms). Quelques millisecondes de plus qu\'en exclusif ; rien à faire.';
  }

  @override
  String get audioOutputPathSlow =>
      'Chemin lent : Android a refusé la faible latence pour ce flux. Changer de périphérique de sortie peut la rétablir.';

  @override
  String get audioOutputPathLatched =>
      'Chemin lent, verrouillé pour cette session : GrooveForge a abandonné la faible latence après une défaillance du service audio du téléphone. Le jeu accusera un retard — de l\'ordre d\'un quart de seconde — tant que vous ne l\'aurez pas rétablie ci-dessous.';

  @override
  String get audioOutputPathUsbDirect =>
      'La sortie USB directe pilote le son, la latence d\'Android ne s\'applique donc pas.';

  @override
  String get audioOutputPathNoStream =>
      'Aucun flux audio ouvert pour l\'instant.';

  @override
  String get audioOutputPathRestore => 'Rétablir la faible latence';

  @override
  String get audioOutputPathRestoring => 'Réouverture du flux audio…';

  @override
  String get audioOutputPathRestoreFailed =>
      'La faible latence est toujours refusée. Redémarrer GrooveForge la réinitialise ; si elle retombe aussitôt, c\'est le service audio de ce téléphone qui échoue sur le chemin rapide.';

  @override
  String get audioOutputPathIndicatorTooltip =>
      'Le son est en retard — touchez pour en savoir plus';

  @override
  String get audioOutputPathRestartHint =>
      'Fermer complètement GrooveForge réinitialise aussi ce verrou, et c\'est le geste le plus rapide si vous êtes sur scène.';

  @override
  String get ccReleaseValueTitle => 'Valeur neutre au relâchement';

  @override
  String get ccReleaseValueHelp =>
      'Pour les ribbons et touch strips qui retombent à 0 quand on lève le doigt. À laisser désactivé pour les potentiomètres, faders, molettes, pédales et pads. Si votre contrôleur a un mode hold ou latch, utilisez-le pour garder la dernière valeur.';

  @override
  String ccReleaseValueLabel(int value) {
    return 'Valeur : $value';
  }

  @override
  String ccReleaseValueSummary(int value) {
    return 'revient à $value au relâchement';
  }

  @override
  String ccReleaseValueDialogTitle(int cc) {
    return 'CC $cc : relâchement';
  }

  @override
  String get ccGmBankSelect => 'Sélection de banque (MSB)';

  @override
  String get ccGmModWheel => 'Molette de modulation (vibrato)';

  @override
  String get ccGmBreath => 'Contrôleur de souffle';

  @override
  String get ccGmFootPedal => 'Pédale';

  @override
  String get ccGmPortamentoTime => 'Temps de portamento';

  @override
  String get ccGmMainVolume => 'Volume principal';

  @override
  String get ccGmPan => 'Panoramique (stéréo)';

  @override
  String get ccGmExpression => 'Expression';

  @override
  String get ccGmSustainPedal => 'Pédale de sustain';

  @override
  String get ccGmPortamento => 'Portamento';

  @override
  String get ccGmResonance => 'Résonance (filtre)';

  @override
  String get ccGmCutoff => 'Fréquence de coupure (filtre)';

  @override
  String get ccGmReverbSend => 'Envoi réverb';

  @override
  String get ccGmChorusSend => 'Envoi chorus';

  @override
  String get ccSysNextSoundfont => '[Système] Soundfont suivante';

  @override
  String get ccSysPrevSoundfont => '[Système] Soundfont précédente';

  @override
  String get ccSysNextPatch => '[Système] Programme/patch suivant';

  @override
  String get ccSysPrevPatch => '[Système] Programme/patch précédent';

  @override
  String get ccSysPatchSweep => '[Système] Balayage absolu des patchs';

  @override
  String get ccSysBankSweep => '[Système] Balayage absolu banque/son';

  @override
  String get ccSysJamMode => '[Système] Lancer/arrêter le Jam Mode';

  @override
  String get ccSysCycleScale => '[Système] Type de gamme suivant';

  @override
  String get ccSysMidiLooperLoop => '[Looper MIDI] Bouton loop';

  @override
  String get ccSysMidiLooperStop => '[Looper MIDI] Stop';

  @override
  String get ccSysAudioLooperLoop => '[Looper Audio] Bouton loop';

  @override
  String get ccSysAudioLooperStop => '[Looper Audio] Stop';

  @override
  String get ccSysMuteChannels => '[Système] Couper / rétablir les canaux';

  @override
  String get ccParamMix => 'Mix';

  @override
  String get ccParamWaveform => 'Forme d\'onde';

  @override
  String get ccParamVolume => 'Volume';

  @override
  String get ccParamToggleOnOff => 'Activer/désactiver';

  @override
  String get ccParamStop => 'Stop';

  @override
  String get ccParamLevel => 'Niveau';

  @override
  String get ccParamBypass => 'Bypass';

  @override
  String get ccParamVibratoDepth => 'Profondeur du vibrato';

  @override
  String get ccParamVibrato => 'Vibrato';

  @override
  String get ccParamTuneOnOff => 'Accordage on/off';

  @override
  String get ccParamTone => 'Tone';

  @override
  String get ccParamTime => 'Temps';

  @override
  String get ccParamThreshold => 'Seuil';

  @override
  String get ccParamSwing => 'Swing';

  @override
  String get ccParamSustain => 'Sustain';

  @override
  String get ccParamStrength => 'Force';

  @override
  String get ccParamStartStop => 'Lecture / arrêt';

  @override
  String get ccParamSnapOnOff => 'Snap on/off';

  @override
  String get ccParamSemitones => 'Demi-tons';

  @override
  String get ccParamSelectPatch => 'Choisir le patch';

  @override
  String get ccParamScaleType => 'Type de gamme';

  @override
  String get ccParamRetune => 'Retune';

  @override
  String get ccParamRecallScale => 'Rappeler une gamme';

  @override
  String get ccParamRecallRoot => 'Rappeler la tonique';

  @override
  String get ccParamRate => 'Vitesse';

  @override
  String get ccParamRangeOctaves => 'Étendue (octaves)';

  @override
  String get ccParamPrevSoundfont => 'Soundfont précédente';

  @override
  String get ccParamPrevPattern => 'Pattern précédent';

  @override
  String get ccParamPrevPatch => 'Patch précédent';

  @override
  String get ccParamPickupType => 'Type de micro';

  @override
  String get ccParamPickup => 'Micro';

  @override
  String get ccParamPickPosition => 'Position du médiator';

  @override
  String get ccParamPedalSustain => 'Sustain à la pédale';

  @override
  String get ccParamPedal => 'Pédale';

  @override
  String get ccParamPattern => 'Pattern';

  @override
  String get ccParamPatchKnob => 'Patch (potard)';

  @override
  String get ccParamPalmMuteOnOff => 'Palm mute on/off';

  @override
  String get ccParamPalmMute => 'Palm mute';

  @override
  String get ccParamPickNoise => 'Bruit de médiator';

  @override
  String get ccParamFretMute => 'Étouffement main gauche on/off';

  @override
  String get ccParamGhostVelocity => 'Vélocité des notes fantômes';

  @override
  String get ccParamLegatoHold => 'Legato (maintenu)';

  @override
  String get ccParamFretMuteHold => 'Étouffement main gauche (maintenu)';

  @override
  String get ccParamPalmMuteHold => 'Palm mute (maintenu)';

  @override
  String get ccParamFretMuteSlider => 'Étouffement main gauche (slider)';

  @override
  String get ccParamFretBuzz => 'Frise des cordes';

  @override
  String get ccParamFingerNoise => 'Bruits de doigts';

  @override
  String get ccParamFingerSlide => 'Glissé des doigts';

  @override
  String get ccParamSlideAuto => 'Glissés auto on/off';

  @override
  String get ccParamGuitar => 'Guitare';

  @override
  String get ccParamBody => 'Caisse';

  @override
  String get ccParamNoisesOnly => 'Bruits seuls on/off';

  @override
  String get ccParamNoiseSamples => 'Bruits enregistrés on/off';

  @override
  String get ccParamHd => 'Cordes HD on/off';

  @override
  String get ccParamOverlapLegato => 'Legato par chevauchement on/off';

  @override
  String get ccParamNoiseMix => 'Dose de bruit';

  @override
  String get ccParamNextSoundfont => 'Soundfont suivante';

  @override
  String get ccParamNextScaleInFamily => 'Gamme suivante (même famille)';

  @override
  String get ccParamNextPattern => 'Pattern suivant';

  @override
  String get ccParamNextPatch => 'Patch suivant';

  @override
  String get ccParamMute => 'Muet';

  @override
  String get ccParamMode => 'Mode';

  @override
  String get ccParamMidiLoopButton =>
      'Bouton loop (enregistrement/lecture/overdub)';

  @override
  String get ccParamAudioLoopButton =>
      'Bouton loop (armement/enregistrement/lecture/overdub)';

  @override
  String get ccParamLegatoOnOff => 'Legato on/off (hammer-on / pull-off)';

  @override
  String get ccParamLatchRoot => 'Tonique prise des notes tenues';

  @override
  String get ccParamInputGain => 'Gain d\'entrée';

  @override
  String get ccParamHumanFeel => 'Feeling humain';

  @override
  String get ccParamGateThreshold => 'Seuil du gate';

  @override
  String get ccParamGain => 'Gain';

  @override
  String get ccParamFeedback => 'Larsen';

  @override
  String get ccParamFeedbackHarmonic => 'Harmonique du larsen';

  @override
  String get ccParamEnvRelease => 'Release de l\'enveloppe';

  @override
  String get ccParamDriveType => 'Type de drive';

  @override
  String get ccParamDriveOnOff => 'Drive on/off';

  @override
  String get ccParamDrive => 'Drive';

  @override
  String get ccParamDivision => 'Division';

  @override
  String get ccParamDetectionMode => 'Mode de détection';

  @override
  String get ccParamDepth => 'Profondeur';

  @override
  String get ccParamChordType => 'Type d\'accord';

  @override
  String get ccParamChipArpOnOff => 'Arpège chiptune on/off';

  @override
  String get ccParamChipArpChord => 'Accord de l\'arpège chiptune';

  @override
  String get ccParamCenter => 'Centre';

  @override
  String get ccParamCabOnOff => 'Baffle on/off';

  @override
  String get ccParamBpmSync => 'Synchro BPM';

  @override
  String get ccParamBaseNote => 'Note de base';

  @override
  String get ccParamBandwidth => 'Largeur de bande';

  @override
  String get ccParamAttack => 'Attaque';

  @override
  String get ccParamArpRate => 'Vitesse d\'arpège (PAL/NTSC)';

  @override
  String get ccParamAmpOnOff => 'Ampli on/off';

  @override
  String get ccParamAmount => 'Intensité';

  @override
  String get guideTabStart => 'Pour commencer';

  @override
  String get guideTabModules => 'Modules';

  @override
  String get guideRulesTitle => 'Comment le son circule entre les modules';

  @override
  String get guideRulesIntro =>
      'Touchez l\'icône de câble au bout de la barre du looper, sous le transport, pour voir l\'arrière des modules. C\'est là que vous les reliez par des câbles.';

  @override
  String get guideRuleInstrument =>
      'Un instrument joue tout seul dans les haut-parleurs. Pas besoin de câble pour l\'entendre.';

  @override
  String get guideRuleColours =>
      'Les câbles jaunes transportent les notes (MIDI), d\'un clavier vers un instrument. Les câbles rouges transportent le son, ses deux canaux à la fois.';

  @override
  String get guideRuleEffect =>
      'Pour placer un effet après un instrument, reliez l\'AUDIO OUT de l\'instrument à l\'AUDIO IN de l\'effet. Ce qui sort de l\'effet part dans les haut-parleurs.';

  @override
  String get guideRuleDraw =>
      'Pour tirer un câble, appuyez longuement sur une prise et glissez jusqu\'à une autre. Les prises compatibles s\'allument pendant que vous glissez.';

  @override
  String get guideWatchClip => 'Voir la vidéo';

  @override
  String get guideRecipeScaleTitle => 'Jouer dans une gamme';

  @override
  String get guideRecipeScaleSteps =>
      'Chaque nouveau projet contient un clavier et un module Xen.\nTenez une touche et touchez une gamme, par exemple Blues. Xen s\'allume, et la touche tenue devient la tonique.\nOuvrez Famille pour d\'autres traditions : maqamat, ragas, gammes japonaises et bien d\'autres.';

  @override
  String get guideRecipeScaleResult =>
      'Les touches grises sont hors de la gamme : si vous en jouez une, vous entendez la note la plus proche qui va bien.';

  @override
  String get guideRecipeEffectTitle => 'Ajouter un effet au clavier';

  @override
  String get guideRecipeEffectSteps =>
      'Touchez + et choisissez un effet, par exemple Reverb.\nTouchez l\'icône de câble au bout de la barre du looper.\nAppuyez longuement sur la prise rouge AUDIO OUT du clavier et glissez-la sur l\'AUDIO IN de l\'effet.\nTouchez la flèche de retour et jouez.';

  @override
  String get guideRecipeEffectResult =>
      'Vous entendez le clavier à travers l\'effet. Tournez ses boutons pour changer le son.';

  @override
  String get guideRecipeRemoveTitle => 'Retirer un câble ou un module';

  @override
  String get guideRecipeRemoveSteps =>
      'Un câble : dans la vue de câblage, touchez le petit ✕ au milieu du câble, puis Déconnecter.\nUn module : touchez la corbeille en haut du module, puis Supprimer. Ses câbles partent avec lui.';

  @override
  String get guideRecipeRemoveResult => '';

  @override
  String get guideRecipeGuitarTitle => 'Jouer de la guitare au clavier';

  @override
  String get guideRecipeGuitarSteps =>
      'Touchez + et choisissez Riff.\nDans la vue de câblage, glissez la prise jaune MIDI OUT du clavier sur le MIDI IN de Riff.\nJouez : vous entendez le piano et la guitare ensemble.\nPour n\'entendre que la guitare, réglez le menu de son du clavier sur Aucune (MIDI seulement).';

  @override
  String get guideRecipeGuitarResult =>
      'Riff n\'a pas de touches : c\'est le clavier qui lui envoie les notes.';

  @override
  String get guideRecipeAmpTitle => 'Brancher la guitare dans l\'ampli';

  @override
  String get guideRecipeAmpSteps =>
      'Touchez + et choisissez Ampli.\nDans la vue de câblage, glissez l\'AUDIO OUT de Riff sur l\'AUDIO IN de l\'Ampli.\nJouez, et tournez le bouton Drive de l\'Ampli.';

  @override
  String get guideRecipeAmpResult =>
      'La guitare claire devient crunch ou saturée.';

  @override
  String get guideRecipeControllerTitle => 'Brancher un contrôleur MIDI';

  @override
  String get guideRecipeControllerSteps =>
      'Branchez-le en USB (avec un adaptateur OTG sur un téléphone), ou allumez un contrôleur MIDI Bluetooth.\nOuvrez les Préférences avec l\'icône d\'engrenage.\nSous Connexion MIDI, touchez Connecter un appareil MIDI et choisissez-le.';

  @override
  String get guideRecipeControllerResult =>
      'Il joue le module dont le badge CANAL MIDI (le numéro seul sur un téléphone) correspond au canal qu\'il envoie, en général le 1.';

  @override
  String get guideRecipeLearnTitle => 'Associer un bouton';

  @override
  String get guideRecipeLearnSteps =>
      'Touchez l\'icône de curseurs en haut d\'un module.\nTouchez Learn à côté d\'un réglage, par exemple Palm mute.\nTournez un bouton ou frappez un pad de votre contrôleur.';

  @override
  String get guideRecipeLearnResult =>
      'Le réglage suit maintenant votre matériel. L\'association est enregistrée avec le projet.';

  @override
  String get guideRecipeDrumsTitle => 'Lancer une batterie';

  @override
  String get guideRecipeDrumsSteps =>
      'Touchez + et choisissez Générateur de batterie.\nChoisissez un pattern dans le menu.\nActivez Actif et appuyez sur lecture en haut.';

  @override
  String get guideRecipeDrumsResult =>
      'Le rythme suit le tempo de la barre de transport.';

  @override
  String get guideRecipeLoopTitle => 'Enregistrer une boucle';

  @override
  String get guideRecipeLoopSteps =>
      'Touchez + et choisissez Looper Audio.\nDans la vue de câblage, reliez l\'AUDIO OUT du clavier à l\'AUDIO IN du looper.\nAppuyez sur le bouton d\'enregistrement du looper. L\'enregistrement commence au premier temps de la mesure suivante.\nJouez, puis appuyez de nouveau : l\'enregistrement s\'arrête à la fin de la mesure et la boucle démarre. Appuyez encore pour ajouter une couche.';

  @override
  String get guideRecipeLoopResult =>
      'Si le tempo était arrêté, il démarre et vous laisse une mesure pour vous préparer.';

  @override
  String get guideRecipeProjectsTitle => 'Sauvegarder et ouvrir un projet';

  @override
  String get guideRecipeProjectsSteps =>
      'Touchez l\'icône de dossier en haut.\nEnregistrer sous… écrit vos modules, câbles et réglages dans un fichier .gf. Enregistrer les réécrit dans le fichier du projet ouvert, après un avertissement.\nNouveau projet repart d\'un clavier et de Xen. Ce qui n\'est pas enregistré est perdu.\nOuvrir un projet charge un fichier enregistré.';

  @override
  String get guideRecipeProjectsResult =>
      'L\'app garde aussi votre session en cours d\'un lancement à l\'autre, sauf dans la démo web. Une erreur ? Annuler, en haut, revient d\'un changement en arrière (Ctrl+Z sur ordinateur) ; Historique, dans le menu du dossier, liste chaque changement avec son heure : touchez-en un pour ramener le projet à ce moment.';

  @override
  String get guideModulesIntro =>
      'Tout ce que le bouton + en bas du rack peut ajouter. Maintenez la poignée à gauche d\'un module pour le déplacer ; touchez-la pour replier le module sur son en-tête (il continue de jouer), et touchez son nom pour le renommer. Dupliquer, dans son en-tête ou son menu ⋮, ajoute juste en dessous une copie aux mêmes réglages, sans câbles. Pour voir plus de modules à l\'écran, activez le Mode compact dans les Préférences (activé par défaut sur un téléphone) : contrôles plus petits, explications derrière le ? de chaque en-tête, et réglages du contrôleur MIDI derrière son bouton CC.';

  @override
  String get guideVocoderNote =>
      'Utilisez un casque ou des enceintes filaires : le Bluetooth ajoute trop de retard pour chanter en direct.';

  @override
  String get guideJackLegendTitle => 'Couleurs des prises et des câbles';

  @override
  String get guideJackMidi => 'notes et commandes (MIDI)';

  @override
  String get guideJackAudioL => 'son, gauche';

  @override
  String get guideJackAudioR => 'son, droite';

  @override
  String get guideJackData =>
      'un câble MIDI qui porte des accords ou une gamme';

  @override
  String get guideJackTune =>
      'un câble MIDI qui porte une gamme Xen et son accordage';

  @override
  String get guideJackLegendData => 'Câbles d\'harmonie';

  @override
  String get guideMidiHardwareStep3 =>
      'Il joue le module dont le badge CANAL MIDI (le numéro seul sur un téléphone) correspond au canal qu\'il envoie, en général le 1. Touchez le badge d\'un module pour changer son canal.';

  @override
  String get gfpaAmpAmp => 'Ampli';

  @override
  String get gfpaAmpBass => 'Graves';

  @override
  String get gfpaAmpCaptionCab =>
      'Un, deux ou quatre haut-parleurs de 12 pouces, ou IR : la réponse d\'un vrai baffle, chargée depuis un fichier.';

  @override
  String get gfpaAmpCab => 'Baffle';

  @override
  String get gfpaAmpDrive => 'Drive';

  @override
  String get gfpaAmpGain => 'Gain';

  @override
  String get gfpaAmpMiddle => 'Médiums';

  @override
  String get gfpaAmpModel => 'Modèle';

  @override
  String get gfpaAmpPreamp => 'Préampli';

  @override
  String get gfpaAmpOverdrive => 'Overdrive';

  @override
  String get gfpaAmpSpeakers => 'Haut-parleurs';

  @override
  String get gfpaAmpTreble => 'Aigus';

  @override
  String get gfpaArpeggiatorCaptionGate =>
      'La durée est le temps que tient chaque note dans son pas : courte pour du staccato, pleine pour du legato.';

  @override
  String get gfpaArpeggiatorDivision => 'Division';

  @override
  String get gfpaArpeggiatorDnUp => 'Bas-haut';

  @override
  String get gfpaArpeggiatorDown => 'Bas';

  @override
  String get gfpaArpeggiatorGate => 'Durée';

  @override
  String get gfpaArpeggiatorOctaves => 'Octaves';

  @override
  String get gfpaArpeggiatorPattern => 'Motif';

  @override
  String get gfpaArpeggiatorPlayed => 'Ordre joué';

  @override
  String get gfpaArpeggiatorRange => 'Étendue';

  @override
  String get gfpaArpeggiatorRhythm => 'Rythme';

  @override
  String get gfpaArpeggiatorUp => 'Haut';

  @override
  String get gfpaArpeggiatorUpDown => 'Haut-bas';

  @override
  String get gfpaAudioHarmonizerCaptionScaleLock =>
      'Plie chaque voix sur la gamme du module Xen ou Jam suivi : une tierce reste une tierce, quel que soit l\'accord.';

  @override
  String get gfpaAudioHarmonizerDryWet => 'Dry/Wet';

  @override
  String get gfpaAutotuneBlues => 'Blues';

  @override
  String get gfpaAutotuneCaptionTune =>
      'Retune à 0 ms, c\'est le robot, dès 50 ms un chanteur juste ; Humaniser épargne le vibrato des notes tenues, Flex les glissés loin de la gamme.';

  @override
  String get gfpaAutotuneChromatic => 'Chromatique';

  @override
  String get gfpaAutotuneHarmonicMinor => 'Mineure harmonique';

  @override
  String get gfpaAutotuneHumanize => 'Humaniser';

  @override
  String get gfpaAutotuneKey => 'Tonalité';

  @override
  String get gfpaAutotuneMajor => 'Majeure';

  @override
  String get gfpaAutotuneMajorPenta => 'Penta majeure';

  @override
  String get gfpaAutotuneMinor => 'Mineure';

  @override
  String get gfpaAutotuneMinorPenta => 'Penta mineure';

  @override
  String get gfpaAutotuneNotes => 'Notes';

  @override
  String get gfpaAutotuneRetune => 'Retune';

  @override
  String get gfpaAutotuneStrength => 'Force';

  @override
  String get gfpaAutotuneTranspose => 'Transposition';

  @override
  String get gfpaAutotuneTune => 'Correction';

  @override
  String get gfpaAutotuneVoice => 'Voix';

  @override
  String get gfpaChordCaptionClose =>
      'Toutes les notes ajoutées dans l\'octave au-dessus de celle jouée.';

  @override
  String get gfpaChordCaptionOpen =>
      'Une note ajoutée sur deux montée d\'une octave, comme un voicing drop 2.';

  @override
  String get gfpaChordCaptionWide =>
      'Toutes les notes ajoutées montées d\'une octave, celle jouée restant en place.';

  @override
  String get gfpaChordChord => 'Accord';

  @override
  String get gfpaChordChordType => 'Type d\'accord';

  @override
  String get gfpaChordClose => 'Serré';

  @override
  String get gfpaChordOpen => 'Ouvert';

  @override
  String get gfpaChordSpread => 'Écart';

  @override
  String get gfpaChordVoicing => 'Voicing';

  @override
  String get gfpaChordWide => 'Large';

  @override
  String get gfpaChorusCaption =>
      'Un délai court et un LFO profond font un flanger ; un délai plus long et un LFO léger, un chorus.';

  @override
  String get gfpaCompressorCompression => 'Compression';

  @override
  String get gfpaCompressorEnvelope => 'Enveloppe';

  @override
  String get gfpaCompressorMakeup => 'Gain';

  @override
  String get gfpaCompressorRatio => 'Ratio';

  @override
  String get gfpaCompressorRelease => 'Relâchement';

  @override
  String get gfpaCompressorThresh => 'Seuil';

  @override
  String get gfpaDelayTime => 'Temps';

  @override
  String get gfpaEqCaptionQ =>
      'Un Q élevé resserre la bande sur quelques notes ; un Q bas l\'élargit.';

  @override
  String get gfpaEqFlat => 'À plat';

  @override
  String get gfpaEqFrequencies => 'Fréquences';

  @override
  String get gfpaEqGains => 'Gains';

  @override
  String get gfpaEqHM => 'HM';

  @override
  String get gfpaEqHMHz => 'HM Hz';

  @override
  String get gfpaEqHMQ => 'HM Q';

  @override
  String get gfpaEqHiHz => 'Aigu Hz';

  @override
  String get gfpaEqHigh => 'Aigus';

  @override
  String get gfpaEqHighGain => 'Aigu';

  @override
  String get gfpaEqHighMid => 'Haut-médiums';

  @override
  String get gfpaEqLM => 'BM';

  @override
  String get gfpaEqLMHz => 'BM Hz';

  @override
  String get gfpaEqLMQ => 'BM Q';

  @override
  String get gfpaEqLow => 'Graves';

  @override
  String get gfpaEqLowGain => 'Grave';

  @override
  String get gfpaEqLowHz => 'Grave Hz';

  @override
  String get gfpaEqLowMid => 'Bas-médiums';

  @override
  String get gfpaEqWidthQ => 'Largeur (Q)';

  @override
  String get gfpaGateCaption =>
      'Seules les notes dans les deux plages passent : une vélocité min plus haute coupe les notes fantômes, une plage de notes resserrée partage le clavier.';

  @override
  String get gfpaGateMaxNote => 'Note max';

  @override
  String get gfpaGateMaxVel => 'Vél. max';

  @override
  String get gfpaGateMinNote => 'Note min';

  @override
  String get gfpaGateMinVel => 'Vél. min';

  @override
  String get gfpaGatePitch => 'Hauteur';

  @override
  String get gfpaLabelAttack => 'Attaque';

  @override
  String get gfpaLabelDelay => 'Délai';

  @override
  String get gfpaLabelDepth => 'Profondeur';

  @override
  String get gfpaLabelFeedback => 'Feedback';

  @override
  String get gfpaLabelLevel => 'Niveau';

  @override
  String get gfpaLabelMix => 'Mix';

  @override
  String get gfpaLabelMode => 'Mode';

  @override
  String get gfpaLabelOutput => 'Sortie';

  @override
  String get gfpaLabelRate => 'Vitesse';

  @override
  String get gfpaLabelScale => 'Gamme';

  @override
  String get gfpaLabelScaleLock => 'Verrou gamme';

  @override
  String get gfpaLabelSetup => 'Réglages';

  @override
  String get gfpaLabelTone => 'Timbre';

  @override
  String get gfpaLabelType => 'Type';

  @override
  String get gfpaLabelVelocity => 'Vélocité';

  @override
  String get gfpaLabelVoices => 'Voix';

  @override
  String get gfpaHarmonizerFollowing => 'Suivi';

  @override
  String get gfpaMicrotoneAverage => 'Moyenne';

  @override
  String get gfpaMicrotoneBendRange => 'Plage de bend';

  @override
  String get gfpaMicrotoneCaptionBend =>
      'La plage de bend doit être celle du synthé, sinon la note sera fausse.';

  @override
  String get gfpaMicrotoneCaptionCluster =>
      'Les touches tenues ensemble jouent une seule note entre elles : Do et Mi donnent un Ré, Do et Do# un quart de ton. Le délai regroupe les touches d\'un même appui.';

  @override
  String get gfpaMicrotoneCluster => 'Cluster';

  @override
  String get gfpaMicrotoneLastNote => 'Dernière note';

  @override
  String get gfpaMicrotoneMean => 'Moyenne';

  @override
  String get gfpaMicrotoneOuterAvg => 'Moy. extrêmes';

  @override
  String get gfpaReverbDamp => 'Amorti';

  @override
  String get gfpaReverbRoom => 'Pièce';

  @override
  String get gfpaReverbRoomSize => 'Taille';

  @override
  String get gfpaReverbWidth => 'Largeur';

  @override
  String get gfpaRiff2Oct => '2 oct';

  @override
  String get gfpaRiffBend => 'Bend';

  @override
  String get gfpaRiffBridge => 'Chevalet';

  @override
  String get gfpaRiffHarmonic => 'Harmonique';

  @override
  String get gfpaRiffHumbucker => 'Humbucker';

  @override
  String get gfpaRiffLegato => 'Legato';

  @override
  String get gfpaRiffMiddle => 'Milieu';

  @override
  String get gfpaRiffNeck => 'Manche';

  @override
  String get gfpaRiffNeckPlusBridge => 'Man.+Chev.';

  @override
  String get gfpaRiffOctPlus5th => 'Oct+5te';

  @override
  String get gfpaPanelFineTuning => 'Réglages fins';

  @override
  String get gfpaRiffPlay => 'Jouer';

  @override
  String get gfpaRiffHands => 'Mains';

  @override
  String get gfpaRiffSimulated => 'Simulées';

  @override
  String get gfpaRiffRecordedStrings => 'Enregistrées';

  @override
  String get gfpaRiffSynthesized => 'Synthétisés';

  @override
  String get gfpaRiffPosition => 'Position';

  @override
  String get gfpaRiffVolumes => 'Volumes';

  @override
  String get gfpaRiffSlidingHand => 'Main qui glisse';

  @override
  String get gfpaRiffSource => 'Source';

  @override
  String get gfpaRiffRinging => 'Tenue';

  @override
  String get gfpaRiffHowl => 'Larsen';

  @override
  String get gfpaRiffOff => 'Off';

  @override
  String get gfpaRiffCaptionStringsElectric =>
      'L\'électrique n\'a pas d\'enregistrements : ses cordes sont toujours simulées.';

  @override
  String get gfpaRiffCaptionStringsRecorded =>
      'Des notes enregistrées sur une vraie guitare, très réalistes, jouées par les mains de Riff : bends, glissés, hammer-ons et étouffements suivent. Demande le pack de sons, dans Préférences › Bibliothèque de sons.';

  @override
  String get gfpaRiffCaptionStringsSimulated =>
      'Riff simule chaque corde. Passez en « Enregistrées » pour le son d\'une vraie guitare.';

  @override
  String get gfpaRiffCaptionBody =>
      'Du chevalet seul (un capteur sous le sillet) à une caisse pleine et ronde (un micro tout près).';

  @override
  String get gfpaRiffCaptionGhosts =>
      'Fantômes : les notes jouées moins fort que ce seuil deviennent des notes étouffées. Off = jamais.';

  @override
  String get gfpaRiffCaptionVolumes => 'Le volume de chaque bruit, 0 = aucun.';

  @override
  String get gfpaRiffCaptionSlidingHand =>
      'La position de la main le long du manche, à piloter au ruban ou au slider : quand elle bouge, les cordes filées couinent. Son volume suit Doigts.';

  @override
  String get gfpaRiffCaptionSlideAuto =>
      'La main couine aussi toute seule quand on lâche une note tenue sur une corde filée.';

  @override
  String get gfpaRiffCaptionNoisesRecorded =>
      'Glissés, doigts et attaques enregistrés sur une vraie guitare. La frise et le cliquetis restent synthétisés : ils suivent le mouvement de la corde. Demande le pack Yamaha FG460s.';

  @override
  String get gfpaRiffCaptionNoisesSynthesized =>
      'Riff synthétise tous les bruits. Passez en « Enregistrés » pour les glissés et les doigts d\'une vraie guitare.';

  @override
  String get gfpaRiffCaptionNoisesOnly =>
      'Les cordes jouent en silence, seuls leurs bruits sortent : pour habiller une guitare en soundfont jouée au même clavier.';

  @override
  String get gfpaRiffCaptionRinging =>
      'Sustain : de 2 s à 20 s sur le mi grave. Pédale sus. : combien de fois plus longtemps les cordes sonnent pédale enfoncée.';

  @override
  String get gfpaRiffNoises => 'Bruits';

  @override
  String get gfpaRiffPickNoise => 'Médiator';

  @override
  String get gfpaRiffFretMute => 'Étouffer';

  @override
  String get gfpaRiffGhosts => 'Fantômes';

  @override
  String get gfpaRiffBuzz => 'Frise';

  @override
  String get gfpaRiffFingers => 'Doigts';

  @override
  String get gfpaRiffSlideAuto => 'Glissés auto';

  @override
  String get gfpaRiffGuitar => 'Guitare';

  @override
  String get gfpaRiffElectric => 'Électrique';

  @override
  String get gfpaRiffFolk => 'Folk';

  @override
  String get gfpaRiffClassical => 'Classique';

  @override
  String get gfpaRiffBody => 'Caisse';

  @override
  String get gfpaRiffNoisesOnly => 'Bruits seuls';

  @override
  String get gfpaRiffNoiseSamples => 'Enregistrés';

  @override
  String get gfpaRiffOverlap => 'Overlap';

  @override
  String get gfpaRiffPalmMute => 'Palm mute';

  @override
  String get gfpaRiffPedalSus => 'Pédale sus.';

  @override
  String get gfpaRiffPickPos => 'Pos. médiator';

  @override
  String get gfpaRiffPickup => 'Micro';

  @override
  String get gfpaRiffPickups => 'Micros';

  @override
  String get gfpaRiffRoot => 'Fondam.';

  @override
  String get gfpaRiffSingleCoil => 'Simple';

  @override
  String get gfpaRiffStrings => 'Cordes';

  @override
  String get gfpaRiffSustain => 'Sustain';

  @override
  String get gfpaTransposerPitchShift => 'Transposition';

  @override
  String get gfpaTransposerSemitones => 'Demi-tons';

  @override
  String get gfpaVelocityCurveAmount => 'Dosage';

  @override
  String get gfpaVelocityCurveCaptionFixed =>
      'Toutes les notes jouent à la même vélocité, de la plus douce à 0 à la plus forte à 100 %.';

  @override
  String get gfpaVelocityCurveCaptionPower =>
      'Sous le milieu, un toucher léger joue plus fort ; au-dessus, il faut appuyer plus fort. Au milieu, rien ne change.';

  @override
  String get gfpaVelocityCurveCaptionSigmoid =>
      'Les notes douces plus douces, les fortes plus fortes ; le Dosage règle la netteté du passage de l\'une à l\'autre.';

  @override
  String get gfpaVelocityCurveCurveType => 'Type de courbe';

  @override
  String get gfpaVelocityCurveFixed => 'Fixe';

  @override
  String get gfpaVelocityCurveIntensity => 'Intensité';

  @override
  String get gfpaVelocityCurvePower => 'Puissance';

  @override
  String get gfpaVelocityCurveSigmoid => 'Sigmoïde';

  @override
  String get gfpaWahAuto => 'Auto';

  @override
  String get gfpaWahCaptionManual =>
      'La Pédale ouvre et ferme le filtre à la main. En Auto, c\'est le LFO qui le balaie.';

  @override
  String get gfpaWahCenter => 'Centre';

  @override
  String get gfpaWahFilter => 'Filtre';

  @override
  String get gfpaWahManual => 'Manuel';

  @override
  String get gfpaWahPedal => 'Pédale';

  @override
  String get gfpaWahReso => 'Réso';

  @override
  String get gfpaWahSaw => 'Scie';

  @override
  String get gfpaWahSine => 'Sinus';

  @override
  String get gfpaWahSweep => 'Balayage';

  @override
  String get gfpaWahWave => 'Onde';

  @override
  String get scaleNameIonian => 'Ionien';

  @override
  String get scaleNameDorian => 'Dorien';

  @override
  String get scaleNamePhrygian => 'Phrygien';

  @override
  String get scaleNameLydian => 'Lydien';

  @override
  String get scaleNameMixolydian => 'Mixolydien';

  @override
  String get scaleNameAeolian => 'Éolien';

  @override
  String get scaleNameLocrian => 'Locrien';

  @override
  String get scaleNameLocrianSharp2 => 'Locrien #2';

  @override
  String get scaleNameLydianDominant => 'Lydien dominant';

  @override
  String get scaleNamePhrygianDominant => 'Phrygien dominant';

  @override
  String get scaleNameAltered => 'Gamme altérée';

  @override
  String get scaleNameMajor => 'Majeure';

  @override
  String get scaleNameNaturalMajor => 'Majeure naturelle';

  @override
  String get scaleNameHarmonicMinor => 'Mineure harmonique';

  @override
  String get scaleNameMelodicMinor => 'Mineure mélodique';

  @override
  String get scaleNameMajorPentatonic => 'Pentatonique majeure';

  @override
  String get scaleNameMinorPentatonic => 'Pentatonique mineure';

  @override
  String get scaleNameMajorBlues => 'Blues majeur';

  @override
  String get scaleNameMinorBlues => 'Blues mineur';

  @override
  String get scaleNameRockHexatonic => 'Hexatonique rock';

  @override
  String get scaleNameWholeTone => 'Par tons';

  @override
  String get scaleNameDiminished => 'Diminuée';

  @override
  String get scaleNameStandard => 'Standard';

  @override
  String get looperQuantizeOff => 'non';

  @override
  String get gfpdSilentEffect =>
      'Pas de son : le graphe de ce module n\'a pas pu être construit, il laisse donc l\'audio inchangé. Vérifiez ses types de nœuds et ses connexions dans le guide des modules.';

  @override
  String get soundLibraryTitle => 'Bibliothèque de sons';

  @override
  String soundLibraryDetails(int megabytes, String author, String license) {
    return '$megabytes Mo · $author · $license';
  }

  @override
  String get soundLibrarySource => 'Source d\'origine';

  @override
  String get soundLibraryDownload => 'Télécharger';

  @override
  String get soundLibraryInstalled => 'Installée';

  @override
  String get soundLibraryNotNow => 'Plus tard';

  @override
  String get riffHdNeedsNylonPack =>
      'HD joue les notes enregistrées sur une vraie guitare classique espagnole. Téléchargez le pack pour l\'utiliser ; en attendant, Riff garde ses cordes modélisées.';

  @override
  String get riffHdNeedsPack =>
      'HD joue les notes enregistrées sur une vraie guitare Yamaha FG460s. Téléchargez le pack pour l\'utiliser ; en attendant, Riff garde ses cordes modélisées.';

  @override
  String get soundLibraryNetworkError =>
      'Le téléchargement a échoué. Vérifiez la connexion et réessayez.';

  @override
  String get soundLibraryCorrupted =>
      'Le fichier téléchargé était abîmé et a été supprimé. Réessayez.';

  @override
  String get creditsTitle => 'Crédits';

  @override
  String get creditsSubtitle =>
      'Les sons et logiciels sur lesquels repose GrooveForge';

  @override
  String get donateTitle => 'Soutenir GrooveForge';

  @override
  String get donateSubtitle =>
      'GrooveForge est gratuit. S\'il vous est utile, vous pouvez participer sur Liberapay.';

  @override
  String get donateButton => 'Faire un don';

  @override
  String get websiteTitle => 'Site de GrooveForge';

  @override
  String get websiteSubtitle =>
      'Le guide en vidéo, les modules et toutes les fonctionnalités en détail';

  @override
  String get tipButton => 'Pourboire';

  @override
  String get tipDialogTitle => 'Laisser un pourboire';

  @override
  String get tipDialogBody =>
      'Entièrement facultatif : un pourboire ne débloque rien, et tout GrooveForge reste gratuit. C\'est juste un merci, qui aide à payer les téléphones de test et le matériel audio.';

  @override
  String get tipSmall => 'Quelques médiators';

  @override
  String get tipMedium => 'Un jeu de cordes';

  @override
  String get tipLarge => 'Un câble jack';

  @override
  String get tipThanks => 'Merci ! Ça me touche vraiment.';

  @override
  String get tipPending => 'Paiement en attente. Merci d\'avance !';

  @override
  String get tipFailed => 'Google Play n\'a pas pu finaliser le paiement.';

  @override
  String get creditsAllLicenses => 'Toutes les licences';

  @override
  String get creditsModified => 'modifié';

  @override
  String get creditsUnmodified => 'non modifié';

  @override
  String get creditsRoleDefaultSoundfont => 'soundfont par défaut';

  @override
  String get creditsRoleDownloadable => 'bibliothèque de sons';

  @override
  String get creditsRoleFluidSynth => 'lecture des soundfonts';

  @override
  String get creditsRoleVst3 => 'hébergement des plugins VST3';

  @override
  String get creditsRoleMidiPro => 'MIDI et soundfonts sur mobile';

  @override
  String get creditsRoleFlutterVst3 => 'hôte VST3 et moteurs audio';

  @override
  String get looperRecordFilterLabel => 'Rec';

  @override
  String get looperRecordAll => 'Tous les instruments';

  @override
  String looperRecordOnly(String name) {
    return 'Seulement $name';
  }

  @override
  String get looperRecordFilterTooltip =>
      'Les instruments que prend le prochain enregistrement';

  @override
  String looperInstrumentOnChannel(String name, int channel) {
    return '$name · canal $channel';
  }

  @override
  String get looperTrackPlaysOnTooltip =>
      'Instrument sur lequel joue cette piste : touchez pour la déplacer';

  @override
  String get looperNoInstrument => 'Aucun instrument';

  @override
  String get looperBackRecordsTitle => 'Écoute';

  @override
  String get looperBackNoInstrument =>
      'Aucun instrument dans le rack. Ajoutez un clavier ou un autre instrument pour l\'enregistrer.';

  @override
  String get looperBackTracksTitle => 'Pistes';

  @override
  String get looperBackNoTracks =>
      'Aucune piste. Appuyez sur Enregistrer et jouez : chaque instrument joué a sa propre piste.';

  @override
  String looperBackTrackLine(int n, String name) {
    return 'Piste $n → $name';
  }

  @override
  String looperBackViaFx(String fx) {
    return 'via $fx';
  }

  @override
  String looperBackOrphan(int n) {
    return 'Piste $n : son instrument a été supprimé. Touchez son clip dans la grille pour en choisir un autre.';
  }

  @override
  String get looperBackMuted => 'muette';

  @override
  String get looperBackStateTitle => 'État';

  @override
  String get looperStateIdle => 'À l\'arrêt.';

  @override
  String get looperStateIdleWithTracks =>
      'À l\'arrêt. Appuyez sur Jouer pour relancer les pistes.';

  @override
  String get looperStateArmed =>
      'Armé : l\'enregistrement démarre avec le transport.';

  @override
  String get looperStateWaitingToRecord =>
      'L\'enregistrement démarre à la prochaine mesure.';

  @override
  String get looperStateRecording =>
      'Enregistre tous les instruments que vous jouez.';

  @override
  String looperStateRecordingOnly(String name) {
    return 'N\'enregistre que $name.';
  }

  @override
  String get looperStateWaitingForBar =>
      'La lecture démarre à la prochaine mesure.';

  @override
  String get looperStatePlaying => 'Lecture.';

  @override
  String get looperStateWaitingForOverdub =>
      'L\'overdub démarre à la fin de la boucle.';

  @override
  String get looperStateOverdubbing =>
      'Overdub : chaque instrument joué ajoute une piste.';

  @override
  String get looperWarnNothingHeard =>
      'Rien entendu pour l\'instant : jouez d\'un instrument pour l\'enregistrer.';

  @override
  String get looperSectionLabel => 'Section';

  @override
  String get looperSectionFree => 'Boucle libre';

  @override
  String get looperSectionNext => 'Bloc suivant';

  @override
  String get looperSectionTooltip =>
      'Ce que le prochain enregistrement crée : une boucle libre que vous démarrez et arrêtez vous-même, ou une section de la structure du morceau, enregistrée en entier et rejouée dans chaque bloc de cette section.';

  @override
  String looperLcdWaitSection(String section) {
    return 'ATT. $section';
  }

  @override
  String looperLcdRecSection(String section) {
    return 'REC $section';
  }

  @override
  String get looperTrackFree => 'Boucle libre : joue tout le temps';

  @override
  String looperStateWaitingForSection(String section, int bars) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars mesures',
      one: '1 mesure',
      zero: 'un instant',
    );
    return 'Prochain bloc $section dans $_temp0 : il sera enregistré en entier.';
  }

  @override
  String looperStateRecordingSection(String section, int bar, int bars) {
    return 'Enregistrement $section : mesure $bar sur $bars.';
  }

  @override
  String get looperWarnNoBlockAhead =>
      'Il ne reste plus de bloc de cette section avant la fin du morceau.';

  @override
  String looperBackSection(String section) {
    return 'dans $section';
  }

  @override
  String get looperLoopCard => 'Boucle';

  @override
  String get looperRecordCard => 'Enregistrement';

  @override
  String get looperPedalCard => 'Pédale MIDI';

  @override
  String get looperPedalPlay => 'Jouer';

  @override
  String get looperPedalCancel => 'Annuler';

  @override
  String get looperPedalPlayLoop => 'Jouer la boucle';

  @override
  String get looperPedalOverdub => 'Superposer';

  @override
  String get looperPedalEndLayer => 'Fin de la couche';

  @override
  String get looperPedalEndNow => 'Finir maintenant';

  @override
  String get looperClearAll => 'Tout effacer';

  @override
  String looperClearConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Effacer $count pistes ?',
      one: 'Effacer 1 piste ?',
    );
    return '$_temp0';
  }

  @override
  String looperLcdBar(int bar, int bars) {
    return 'Mesure $bar / $bars';
  }

  @override
  String get looperInstrumentsLabel => 'Instruments';

  @override
  String get looperQuantizeLabel => 'Caler les notes sur';

  @override
  String get looperQuantizeNone => 'Non';

  @override
  String get looperTransportCaption =>
      'Stop coupe les boucles ; un deuxième appui arrête le transport, que suivent la batterie et la basse.';

  @override
  String looperSectionWait(int bars, int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars mesures',
      one: '1 mesure',
    );
    return 'Commence dans $_temp0 · $seconds s';
  }

  @override
  String get looperSectionWaitNow => 'Commence tout de suite';

  @override
  String get looperStopTransport => 'Arrêter le transport';

  @override
  String get looperQuantizeCaption =>
      'Les notes enregistrées se calent sur cette grille à la fin de la prise.';

  @override
  String get looperGroupFree => 'joue tout le temps';

  @override
  String looperGroupSection(String section) {
    return 'joue à chaque $section';
  }

  @override
  String looperChannelCaption(int channel) {
    return 'canal $channel';
  }

  @override
  String looperRecSection(String section) {
    return 'Rec $section';
  }

  @override
  String get looperSectionNextShort => 'suivant';

  @override
  String get looperTrackUnfold => 'Afficher les réglages de la piste';

  @override
  String get looperTrackFold => 'Masquer les réglages de la piste';

  @override
  String get looperTrackDelete => 'Supprimer la piste';

  @override
  String get looperCcNone => 'aucun';

  @override
  String get looperCcLearnButton => 'Apprendre';

  @override
  String get looperCcChange => 'Changer';

  @override
  String get looperPedalCaption =>
      'Un bouton ou une pédale de votre contrôleur MIDI pilote le looper sans lâcher l\'instrument.';

  @override
  String get audioLooperSettingsCard => 'Réglages';

  @override
  String get audioLooperBarSync => 'Caler sur la mesure';

  @override
  String get audioLooperBarSyncCaption =>
      'La prise démarre et finit sur une barre de mesure : la boucle reste en place.';

  @override
  String get audioLooperPedalPadding => 'Fin de la mesure…';

  @override
  String get audioLooperClearConfirm => 'Effacer la prise ?';

  @override
  String get audioLooperVolume => 'Volume';

  @override
  String audioLooperLength(String seconds, String size) {
    return '$seconds s · $size';
  }

  @override
  String ccCardPads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pads',
      one: '1 pad',
      zero: 'aucun pad',
    );
    return '$_temp0';
  }

  @override
  String get ccCardSetUp => 'Régler';

  @override
  String get vocoderSoundCard => 'Son';

  @override
  String get vocoderMicCard => 'Entrée';

  @override
  String get vocoderModeLabel => 'Mode';

  @override
  String get vocoderModeSawCaption =>
      'Le robot classique : un son brillant, riche en harmoniques, que votre voix sculpte.';

  @override
  String get vocoderModeSquareCaption =>
      'Plus creux et plus rond, façon synthé rétro.';

  @override
  String get vocoderModeChoralCaption =>
      'Un petit chœur de voix synthétiques : plus doux, presque humain.';

  @override
  String get vocoderModeHarmonyCaption =>
      'Plus de synthé : votre propre voix, transposée sur chaque note tenue. Les réglages du son robot ne s\'appliquent pas.';

  @override
  String get vocoderSharpness => 'Netteté';

  @override
  String get vocoderResponse => 'Réactivité';

  @override
  String get vocoderBreath => 'Souffle';

  @override
  String get vocoderSoundCaption =>
      'Netteté : robotique à fond. Réactivité : suit chaque syllabe. Souffle : consonnes plus nettes.';

  @override
  String get vocoderSensitivity => 'Sensibilité';

  @override
  String get vocoderGate => 'Gate';

  @override
  String get vocoderMicCaption =>
      'Sensibilité : le gain appliqué à la voix. Gate : en dessous de ce niveau, la voix se tait, pour couper le souffle entre deux phrases.';

  @override
  String get vocoderLevelMic => 'Entrée';

  @override
  String get vocoderLevelOut => 'Sortie';

  @override
  String get vocoderLevelIdle =>
      'Chantez ou parlez dans le micro en tenant des notes au clavier.';

  @override
  String get vocoderLevelShaping =>
      'Votre voix sculpte le synthé sur les notes tenues.';

  @override
  String get vocoderLevelHarmony =>
      'Votre voix est transposée sur les notes tenues.';

  @override
  String get vocoderOff => 'Coupé';

  @override
  String get vocoderNextMode => 'Mode suivant';

  @override
  String get vocoderNoAudioInput =>
      'Rien n\'arrive encore sur son entrée : câblez-y un Live Input (votre micro). Tout son convient aussi, une boucle ou une guitare.';

  @override
  String get vocoderNoKeyboard =>
      'Aucun clavier ne le joue encore : câblez le MIDI OUT d\'un clavier sur son MIDI IN.';

  @override
  String get ccCardTitle => 'Contrôleur MIDI';

  @override
  String get ccCardCaption =>
      'Un bouton, une molette ou une pédale de votre contrôleur MIDI règle ces paramètres pendant que vous jouez.';

  @override
  String get jamCcCard => 'Contrôleur MIDI';

  @override
  String get jamCcCaption =>
      'Un bouton de votre contrôleur active le module, passe d\'un type de gamme ou d\'une détection à l\'autre, sans lâcher le jeu.';

  @override
  String get jamFollowLabel => 'Suivre';

  @override
  String get jamFollowNone => 'Rien';

  @override
  String get jamNoSource => 'Aucune source';

  @override
  String jamFollowsChords(String type, String name) {
    return '$type · suit les accords joués sur $name.';
  }

  @override
  String jamFollowsSong(String type) {
    return '$type · suit la grille du morceau, accord par accord.';
  }

  @override
  String get jamFollowsNothing =>
      'Choisissez ce que la gamme suit : un clavier, ou la grille du morceau.';

  @override
  String get jamModulesCaption => 'Ces modules jouent dans la gamme affichée.';

  @override
  String get jamNoTargets =>
      'Aucun module ne suit la gamme : ajoutez un clavier, ou un effet qui suit une gamme.';

  @override
  String get jamListenCard => 'Écoute';

  @override
  String get jamDetectLabel => 'Lire la gamme dans';

  @override
  String get jamDetectChord => 'L\'accord';

  @override
  String get jamDetectBass => 'La note de basse';

  @override
  String get jamDetectChordCaption =>
      'Toutes les notes jouées ensemble sur la source donnent la gamme.';

  @override
  String get jamDetectBassCaption =>
      'Seule la note la plus grave compte : idéal pour une walking bass.';

  @override
  String get jamSyncLabel => 'Changer de gamme';

  @override
  String get jamSyncNow => 'Tout de suite';

  @override
  String get jamSyncBeat => 'Au temps';

  @override
  String get jamSyncHalfBar => '½ mesure';

  @override
  String get jamSyncBar => 'À la mesure';

  @override
  String get jamSyncNowCaption =>
      'La gamme change dès qu\'un nouvel accord est joué.';

  @override
  String get jamSyncLaterCaption =>
      'Un accord joué en avance attend ce moment pour changer la gamme.';

  @override
  String get jamDisplayCard => 'Affichage';

  @override
  String get jamBorders => 'Encadrer la gamme';

  @override
  String get jamBordersCaption =>
      'Les touches de la gamme sont encadrées sur les claviers.';

  @override
  String get jamDim => 'Griser les fausses notes';

  @override
  String get jamDimCaption => 'Les touches hors de la gamme s\'assombrissent.';

  @override
  String get jamPinCaption => 'La gamme reste visible en haut de l\'écran.';

  @override
  String get guideJackLegendXen => 'Câbles Xen';

  @override
  String connectionHarmonyError(String source, String target) {
    return '$target ne sait rien faire de ce qu\'envoie $source.';
  }

  @override
  String patchReturnPathExplained(String fx, String instrument) {
    return 'Ce qui sort de $fx revient à $instrument, qui le joue. Branchez le MIDI OUT de $fx sur un module pour l\'y envoyer à la place, ou sur $instrument et un autre pour l\'entendre sur les deux.';
  }

  @override
  String get harmonizerChordSourceLabel => 'Accords de';

  @override
  String get harmonizerChordSourceNone => 'Aucun : voix à la main';

  @override
  String get stilettoKeyboardCard => 'Clavier';

  @override
  String get stilettoSoundCard => 'Son';

  @override
  String get stiletto8BitCard => 'Effets 8 bits';

  @override
  String get stilettoRail => 'STYLET';

  @override
  String get stilettoVibratoSwitch => 'VIBRATO';

  @override
  String get stilettoSpan => 'Étendue';

  @override
  String get stilettoOctaveDown => 'Octave plus grave';

  @override
  String get stilettoOctaveUp => 'Octave plus aiguë';

  @override
  String get stilettoHint =>
      'Appuyez et glissez d’une touche à l’autre ; montez ou descendez le doigt pour le vibrato.';

  @override
  String get stilettoWaveform => 'Forme d’onde';

  @override
  String get stilettoWaveSquare => 'Carrée';

  @override
  String get stilettoWaveSaw => 'Dent de scie';

  @override
  String get stilettoWaveSine => 'Sinus';

  @override
  String get stilettoWaveTriangle => 'Triangle';

  @override
  String get stilettoWaveSquareCaption =>
      'Le son des synthés de poche d’origine et des consoles 8 bits. Le rapport cyclique le rend plus fin ou plus rond.';

  @override
  String get stilettoWaveSawCaption =>
      'Brillant et mordant, façon synthé analogique.';

  @override
  String get stilettoWaveSineCaption => 'Doux et pur, presque une flûte.';

  @override
  String get stilettoWaveTriangleCaption =>
      'Rond et un peu creux : la basse des vieilles consoles.';

  @override
  String get stilettoDuty => 'Rapport cyclique';

  @override
  String get stilettoMute => 'Couper le son';

  @override
  String get stilettoMuteCaption =>
      'Le Stiletto se tait ; ses notes sortent toujours par MIDI OUT, pour jouer un autre instrument.';

  @override
  String get stilettoNoise => 'Bruit';

  @override
  String get stilettoSub => 'Sous-oscillateur';

  @override
  String get stilettoArp => 'Arpège';

  @override
  String get stilettoArpCaption => 'Joue l’accord note à note, très vite.';

  @override
  String get stilettoSubOctave => 'Octave du sous-oscillateur';

  @override
  String get stilettoResolution => 'Résolution';

  @override
  String get stilettoArpChord => 'Accord de l’arpège';

  @override
  String get stilettoChordMajor => 'Majeur';

  @override
  String get stilettoChordMinor => 'Mineur';

  @override
  String get stilettoChordDim => 'Diminué';

  @override
  String get stilettoChordMaj7 => 'Maj 7';

  @override
  String get stilettoChordMin7 => 'Min 7';

  @override
  String get stilettoChordDom7 => '7e';

  @override
  String get stilettoChordOctave => 'Octave';

  @override
  String get stilettoChordFifth => 'Quinte';

  @override
  String get stilettoChordHeld => 'Notes tenues';

  @override
  String get stilettoChordHeldSub => 'clavier';

  @override
  String get stilettoHeldCaption =>
      'L’accord vient des notes tenues sur le clavier branché au MIDI IN du Stiletto.';

  @override
  String get stilettoCadence => 'Cadence';

  @override
  String get stilettoCadencePal => '50 Hz · Europe';

  @override
  String get stilettoCadenceNtsc => '60 Hz · Japon, USA';

  @override
  String get stiletto8BitCaption =>
      'Bruit : un souffle mêlé au son.\nSous-oscillateur : une note plus grave sous la note jouée.\nRésolution : moins de bits, plus de grain.';

  @override
  String stilettoArpTag(String chord) {
    return 'Arpège $chord';
  }

  @override
  String stilettoOctDown(int count) {
    return '−$count oct';
  }

  @override
  String stilettoBits(int count) {
    return '$count bits';
  }

  @override
  String get stilettoVolume => 'Volume';

  @override
  String get jamSourceCard => 'Source';

  @override
  String get displaySection => 'Affichage';

  @override
  String get compactModeTitle => 'Mode compact';

  @override
  String get compactModeSubtitle =>
      'Des contrôles plus petits et des modules plus serrés, pour en voir davantage à l\'écran. Les explications se replient dans un bouton ? et les réglages du contrôleur MIDI s\'ouvrent depuis l\'en-tête du module. Activé par défaut sur un téléphone.';

  @override
  String get rackCcChip => 'CC';

  @override
  String get rackHelpTooltip => 'Comment marche ce module';

  @override
  String get historyTitle => 'Historique';

  @override
  String get historyUndo => 'Annuler';

  @override
  String get historyRedo => 'Rétablir';

  @override
  String get historyEmpty => 'Aucune modification pour l\'instant.';

  @override
  String get historyNow => 'Actuel';

  @override
  String get historyHint =>
      'Touchez un état pour y ramener le projet. Rien n\'est perdu : l\'état que vous quittez reste dans la liste.';

  @override
  String historyBackTo(String time) {
    return 'Retour à $time';
  }

  @override
  String historyMore(int count) {
    return '+$count autres';
  }

  @override
  String get historyStart => 'Projet à l\'ouverture';

  @override
  String historyTempo(String from, String to) {
    return 'Tempo $from → $to';
  }

  @override
  String historyTimeSignature(String from, String to) {
    return 'Mesure $from → $to';
  }

  @override
  String get historyTransport => 'Swing ou métronome';

  @override
  String historyModuleAdded(String name) {
    return 'Ajout : $name';
  }

  @override
  String historyModuleRemoved(String name) {
    return 'Suppression : $name';
  }

  @override
  String historyModuleChanged(String name) {
    return 'Réglages : $name';
  }

  @override
  String get historyRackReordered => 'Modules réordonnés';

  @override
  String get historyCables => 'Câbles';

  @override
  String get historySongForm => 'Song form';

  @override
  String get historyCcMappings => 'Assignations du contrôleur MIDI';

  @override
  String historyLooperAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'MIDI Looper : $count pistes enregistrées',
      one: 'MIDI Looper : 1 piste enregistrée',
    );
    return '$_temp0';
  }

  @override
  String historyLooperRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'MIDI Looper : $count pistes effacées',
      one: 'MIDI Looper : 1 piste effacée',
    );
    return '$_temp0';
  }

  @override
  String get historyLooperEdited => 'MIDI Looper : pistes modifiées';

  @override
  String get historyAudioLooper => 'Prise de l\'Audio Looper';

  @override
  String historyRestored(String time) {
    return 'Retour à l\'état de $time';
  }

  @override
  String get historyOther => 'Autre modification';

  @override
  String get rackAddChip => 'Chip';

  @override
  String get rackAddChipSubtitle =>
      'Un canal d\'une puce sonore d\'époque, comme un instrument de tracker';

  @override
  String get chipChipCard => 'Puce';

  @override
  String get chipChannel => 'Canal';

  @override
  String get chipSoundCard => 'Son';

  @override
  String get chipPlayCard => 'Jeu';

  @override
  String get chipEnvelopeCard => 'Enveloppe';

  @override
  String get chipFidelityCard => 'Fidélité';

  @override
  String get chipSub2a03 => '4 canaux · console de salon 8 bits';

  @override
  String get chipSubLr35902 => '4 canaux · console portable';

  @override
  String get chipSubSn76489 => '4 canaux · consoles et micros';

  @override
  String get chipSubAy8910 => '3 canaux · micro-ordinateurs';

  @override
  String get chipCaption2a03 =>
      'Deux pulses, un triangle en marches et un bruit : le son des consoles de salon 8 bits.';

  @override
  String get chipCaptionLr35902 =>
      'Comme le 2A03, avec une onde que l\'on dessine soi-même : le son des consoles portables.';

  @override
  String get chipCaptionSn76489 =>
      'Trois carrées pures et un bruit, au volume en 16 crans.';

  @override
  String get chipCaptionAy8910 =>
      'Trois carrées, un bruit, et une enveloppe matérielle qui fait vrombir les basses : le son des micro-ordinateurs européens.';

  @override
  String get chipChPulse => 'Pulse';

  @override
  String get chipChSquare => 'Carrée';

  @override
  String get chipChTriangle => 'Triangle';

  @override
  String get chipChWave => 'Onde';

  @override
  String get chipChNoise => 'Bruit';

  @override
  String get chipChToneNoise => 'Carrée + bruit';

  @override
  String get chipChKit => 'Batterie';

  @override
  String get chipChPulseCaption =>
      'La mélodie des musiques 8 bits : fine et nasillarde à 12,5 %, ronde à 50 %.';

  @override
  String get chipChSquareCaption =>
      'Une carrée pure : creuse et stable, faite pour les mélodies et les accords.';

  @override
  String get chipChTriangleCaption =>
      'La basse des consoles : douce, en 32 marches, et toujours à plein volume.';

  @override
  String get chipChWaveCaption =>
      '32 points de 16 niveaux : dessine n\'importe quel timbre, de la flûte à la basse qui gronde.';

  @override
  String get chipChNoiseCaption =>
      'Souffle pour les cymbales et les explosions, métallique pour les charleys et les moteurs.';

  @override
  String get chipChToneNoiseCaption =>
      'Une carrée recouverte du bruit : des mélodies granuleuses et des bruitages.';

  @override
  String get chipChKitCaption =>
      'Les notes de batterie General MIDI jouent des sons faits avec les canaux de la puce.';

  @override
  String get chipDuty => 'Rapport cyclique';

  @override
  String get chipNoiseMode => 'Bruit';

  @override
  String get chipNoiseLong => 'Souffle';

  @override
  String get chipNoiseShort => 'Métallique';

  @override
  String get chipNoiseWhite => 'Blanc';

  @override
  String get chipNoisePeriodic => 'Périodique';

  @override
  String get chipNoiseKeyCaption =>
      'La touche jouée choisit la hauteur du bruit.';

  @override
  String get chipWaveDraw => 'Onde : dessine-la';

  @override
  String get chipStartFrom => 'Partir de';

  @override
  String get chipWaveSine => 'Sinus';

  @override
  String get chipWaveSaw => 'Dent de scie';

  @override
  String get chipWaveSquare => 'Carrée';

  @override
  String get chipWaveOrgan => 'Orgue';

  @override
  String get chipAyEnv => 'Enveloppe matérielle';

  @override
  String get chipAyEnvCaption =>
      'L\'enveloppe de l\'AY règle le volume à la place de celle dessinée.';

  @override
  String get chipAyShape => 'Forme';

  @override
  String get chipAyFall => 'Descente';

  @override
  String get chipAyRise => 'Montée';

  @override
  String get chipAySaw => 'Dents';

  @override
  String get chipAyTriangle => 'Triangle';

  @override
  String get chipAyFollow => 'Suivre la note';

  @override
  String get chipAyFollowCaption =>
      'La forme se répète à la hauteur de la note : la basse qui vrombit des micro-ordinateurs.';

  @override
  String get chipKitKick => 'Grosse caisse';

  @override
  String get chipKitSnare => 'Caisse claire';

  @override
  String get chipKitClosedHat => 'Charley fermé';

  @override
  String get chipKitOpenHat => 'Charley ouvert';

  @override
  String get chipKitTom => 'Tom';

  @override
  String get chipKitCrash => 'Crash';

  @override
  String get chipKitPitch => 'Hauteur';

  @override
  String get chipVolume => 'Volume';

  @override
  String get chipVibrato => 'Vibrato';

  @override
  String get chipGlide => 'Glissé';

  @override
  String get chipSweep => 'Balayage';

  @override
  String chipSweepDown(String pct) {
    return 'Descend $pct';
  }

  @override
  String chipSweepUp(String pct) {
    return 'Monte $pct';
  }

  @override
  String chipMs(int ms) {
    return '$ms ms';
  }

  @override
  String chipSemitones(String value) {
    return '$value dt';
  }

  @override
  String get chipArp => 'Arpège';

  @override
  String get chipArpCaption => 'Joue l\'accord note à note, très vite.';

  @override
  String get chipArpChord => 'Accord de l\'arpège';

  @override
  String get chipArpHeldCaption =>
      'L\'accord vient des notes tenues sur le clavier branché au MIDI IN.';

  @override
  String get chipEnvDraw => 'Volume, image par image';

  @override
  String get chipEnvHeld => 'Tenu';

  @override
  String get chipEnvPluck => 'Pincé';

  @override
  String get chipEnvEcho => 'Écho';

  @override
  String get chipEnvSwell => 'Montée';

  @override
  String get chipEnvLoop => 'Boucler';

  @override
  String get chipEnvLoopCaption =>
      'Répète l\'enveloppe tant que la touche est tenue.';

  @override
  String get chipEnvAyCaption =>
      'L\'enveloppe matérielle règle le volume : coupe-la dans Son pour utiliser celle-ci.';

  @override
  String get chipPolyphony => 'Polyphonie';

  @override
  String get chipOneVoice => '1 voix, comme la puce';

  @override
  String get chipEightVoices => '8 voix';

  @override
  String get chipAuthentic => 'Fausses notes d\'origine';

  @override
  String get chipAuthenticCaption =>
      'Les notes aiguës sortent un peu fausses, comme sur la vraie puce.';

  @override
  String get chipOutFilter => 'Filtre de sortie d\'origine';

  @override
  String get chipOutFilterCaption =>
      'Les filtres de la machine : des aigus plus doux et des graves plus légers.';

  @override
  String get chipXenCaption =>
      'Branché à Xen, Chip prend son accord microtonal ; les fausses notes d\'origine s\'effacent alors.';

  @override
  String get chipBendRange => 'Amplitude du bend';

  @override
  String get chipPresetLabel => 'Preset';

  @override
  String get chipPresetNone => '—';

  @override
  String get chipPresetLead => 'Lead';

  @override
  String get chipPresetBass => 'Basse';

  @override
  String get chipPresetChord => 'Accord rapide';

  @override
  String get chipPresetEcho => 'Écho';

  @override
  String get chipPresetLaser => 'Laser';

  @override
  String get chipPresetDrums => 'Batterie';

  @override
  String get chipTry => 'Essayer';

  @override
  String get chipCcChip => 'Puce (suivante)';

  @override
  String get chipCcChannel => 'Canal (suivant)';

  @override
  String get chipCcDuty => 'Rapport cyclique (suivant)';

  @override
  String get chipCcArp => 'Arpège (marche / arrêt)';

  @override
  String get chipCcChord => 'Accord de l\'arpège (suivant)';

  @override
  String get chipSubYm2612 => '6 canaux · FM 4 opérateurs · console 16 bits';

  @override
  String get chipSubYm3812 => '9 canaux · FM 2 opérateurs · carte son PC';

  @override
  String get chipCaptionYm2612 =>
      'Quatre opérateurs par voix : les cuivres, les basses slap et les pianos électriques des consoles 16 bits.';

  @override
  String get chipCaptionYm3812 =>
      'Deux opérateurs par voix : les orgues, les cloches et les leads doux des premières cartes son PC.';

  @override
  String get chipChFm => 'FM';

  @override
  String get chipChFmCaption =>
      'Les opérateurs sont des sinus qui se tordent la hauteur l\'un l\'autre : plus la modulation est forte, plus le son est brillant et riche.';

  @override
  String get chipFmAlgorithm => 'Algorithme : qui module qui';

  @override
  String get chipFmLink => 'Liaison des opérateurs';

  @override
  String chipFmAlgo(int n) {
    return 'Algorithme $n';
  }

  @override
  String chipFmAlgoShort(int n) {
    return 'ALGO $n';
  }

  @override
  String get chipFmModulates => 'FM';

  @override
  String get chipFmAdditive => 'Additif';

  @override
  String get chipFmBright => 'Brillance';

  @override
  String get chipFmBite => 'Mordant';

  @override
  String get chipFmSoundCaption =>
      'Les cases pleines sont les porteurs : on les entend. Les autres, les modulateurs, leur donnent leur couleur.\nBrillance : la force des modulateurs. Mordant : l\'opérateur 1 se module lui-même, le son devient râpeux.';

  @override
  String get chipOperatorsCard => 'Opérateurs';

  @override
  String chipOperatorCarrier(int n) {
    return 'Opérateur $n · porteur, on l\'entend';
  }

  @override
  String chipOperatorModulator(int n) {
    return 'Opérateur $n · modulateur, il colore le son';
  }

  @override
  String get chipOpRatio => 'Rapport';

  @override
  String get chipOpRatioHalf => '× 0,5';

  @override
  String get chipOpLevel => 'Niveau';

  @override
  String get chipOpAttack => 'Attaque';

  @override
  String get chipOpDecay => 'Déclin';

  @override
  String get chipOpSustain => 'Maintien';

  @override
  String get chipOpRelease => 'Relâche';

  @override
  String get chipOpInstant => 'Immédiat';

  @override
  String get chipOpWave => 'Onde';

  @override
  String get chipOpWaveHalf => 'Demi';

  @override
  String get chipOpWaveAbs => 'Bosses';

  @override
  String get chipOpWaveQuarter => 'Quarts';

  @override
  String get chipOneChannel => '1 voix, un canal';

  @override
  String chipWholeChip(int n) {
    return '$n voix, toute la puce';
  }

  @override
  String chipFmVoicesCaption(int n) {
    return 'En mode $n voix, chaque note prend un canal libre de la puce, avec le même son.';
  }

  @override
  String get chipFmXenCaption =>
      'Branché à Xen, Chip prend son accord microtonal.';

  @override
  String get chipFmGrain => 'Grain du convertisseur';

  @override
  String get chipFmGrainCaption =>
      'Le léger grésillement du convertisseur 9 bits de la puce, audible sur les notes douces.';

  @override
  String get chipDacSounds => 'Sons';

  @override
  String get chipDacSoundsFm => 'FM';

  @override
  String get chipDacSoundsSamples => 'Échantillons (DAC)';

  @override
  String get chipDacCaption =>
      'Grosse caisse, caisses claires, clap, toms, charleys et cymbales jouent des échantillons 8 bits sur le convertisseur de la puce, comme dans les jeux de la console ; le reste du kit reste en FM. Le convertisseur prend le sixième canal de la puce.';

  @override
  String get chipDacKit => 'Kit';

  @override
  String get chipDacKitRock => 'Rock';

  @override
  String get chipDacKitElectro => 'Électro';

  @override
  String get chipDacKitHeavy => 'Lourd';

  @override
  String get chipDacRate => 'Fréquence du DAC';

  @override
  String get chipDacRateCaption =>
      'Plus elle est basse, plus le son est granuleux : le pilote envoyait moins de points par seconde au convertisseur.';

  @override
  String get chipDacMix => 'Échantillons en même temps';

  @override
  String get chipDacMixOne => '1, comme les premiers jeux';

  @override
  String get chipDacMixThree => '3, mélangés';

  @override
  String get chipDacMixCaption =>
      'Avec 1, un nouvel échantillon coupe le précédent, comme les premiers pilotes : un charley arrête la grosse caisse.';

  @override
  String get chipDacTitle => 'DAC';

  @override
  String get chipPresetEPiano => 'Piano électrique';

  @override
  String get chipPresetBrass => 'Cuivres';

  @override
  String get chipPresetOrgan => 'Orgue';

  @override
  String get chipPresetBell => 'Cloche';

  @override
  String get chipCatLead => 'Leads';

  @override
  String get chipCatBass => 'Basses';

  @override
  String get chipCatKeys => 'Claviers';

  @override
  String get chipCatBrass => 'Cuivres';

  @override
  String get chipCatPad => 'Nappes';

  @override
  String get chipCatFx => 'Effets';

  @override
  String get chipCatDrums => 'Batterie';

  @override
  String get chipPresetThinLead => 'Lead nasillard';

  @override
  String get chipPresetSoftLead => 'Lead doux';

  @override
  String get chipPresetGlideLead => 'Lead glissé';

  @override
  String get chipPresetFlute => 'Flûte';

  @override
  String get chipPresetPulseBass => 'Basse pulse';

  @override
  String get chipPresetPluckBass => 'Basse pincée';

  @override
  String get chipPresetBuzzBass => 'Basse qui vrombit';

  @override
  String get chipPresetMinorChord => 'Accord mineur';

  @override
  String get chipPresetHeldChord => 'Accord des touches tenues';

  @override
  String get chipPresetChime => 'Carillon';

  @override
  String get chipPresetToyPiano => 'Piano jouet';

  @override
  String get chipPresetPad => 'Nappe';

  @override
  String get chipPresetTremoloPad => 'Nappe trémolo';

  @override
  String get chipPresetJump => 'Saut';

  @override
  String get chipPresetCoin => 'Pièce';

  @override
  String get chipPresetSiren => 'Sirène';

  @override
  String get chipPresetBlast => 'Explosion';

  @override
  String get chipPresetSquareLead => 'Lead carré';

  @override
  String get chipPresetBrightLead => 'Lead brillant';

  @override
  String get chipPresetGuitar => 'Guitare saturée';

  @override
  String get chipPresetSlapBass => 'Basse slap';

  @override
  String get chipPresetSynthBass => 'Basse synthé';

  @override
  String get chipPresetDeepBass => 'Basse ronde';

  @override
  String get chipPresetPiano => 'Piano';

  @override
  String get chipPresetMarimba => 'Marimba';

  @override
  String get chipPresetVibraphone => 'Vibraphone';

  @override
  String get chipPresetHarpsichord => 'Clavecin';

  @override
  String get chipPresetSynthBrass => 'Cuivres synthé';

  @override
  String get chipPresetOrchHit => 'Coup d\'orchestre';

  @override
  String get chipPresetStrings => 'Cordes';

  @override
  String get chipPresetMetal => 'Choc métallique';

  @override
  String get chipCcAlgorithm => 'Algorithme (suivant)';

  @override
  String get guideChipTitle => 'Chip';

  @override
  String get guideChipBody =>
      'Chip joue un canal d\'une puce sonore d\'époque, comme un instrument de tracker : choisis la puce (2A03, LR35902, SN76489 ou AY-3-8910, les puces FM YM2612 et YM3812, ou le 6581), puis son canal. Ajoute un Chip par canal pour monter une console entière : deux pulses pour la mélodie et les accords, le triangle ou l\'onde dessinée pour la basse, le bruit et la batterie pour le rythme. Le Bass Generator peut jouer sur un Chip, et le Drum Generator sur un Chip réglé sur Batterie. Les presets, rangés par catégorie (leads, basses, claviers, cuivres, nappes, effets, batterie), règlent tout d\'un coup ; l\'arpège joue les accords à la façon des musiques chiptune, une note par image ; l\'enveloppe se dessine pas à pas dans Réglages fins. Sur une puce FM, les schémas d\'algorithme choisissent quels opérateurs en modulent d\'autres, et le rapport et l\'enveloppe de chaque opérateur sont dans Réglages fins. Sur le 6581, allume une onde ou plusieurs, ajoute la synchro ou la modulation en anneau, et façonne le son avec son ADSR et son filtre résonant dans Réglages fins. Sur le YM2612, la batterie peut jouer des échantillons 8 bits sur le convertisseur de la puce : passe Sons sur Échantillons, puis choisis le kit et la fréquence.';

  @override
  String get drumPlaysOnLabel => 'Joue sur';

  @override
  String get drumPlaysOnOwnSound => 'Sa soundfont';

  @override
  String get drumPlaysOnNotKit =>
      'Ce Chip n\'est pas réglé sur Batterie : choisis son canal Batterie pour entendre une batterie.';

  @override
  String generatorPlaysOnSeveral(int count) {
    return 'Joue sur $count instruments, par câble';
  }

  @override
  String get chipOpToEdit => 'Opérateur à régler';

  @override
  String chipOpShort(int n) {
    return 'Op $n';
  }

  @override
  String get chipOpGraphHeld => 'touche tenue';

  @override
  String get chipOpGraphReleased => 'relâchée';

  @override
  String get chipOpGraphCaption4 =>
      'Désaccord : l\'opérateur s\'écarte d\'un cheveu de la note. Deux opérateurs désaccordés en sens contraire donnent un son large qui chorusse.\nExtinction : touche tenue, le son continue de baisser. Les pianos, les basses et les guitares en ont besoin ; les orgues et les cuivres, non.';

  @override
  String get chipOpGraphCaption2 =>
      'Suivi du clavier : plus la note est aiguë, plus l\'enveloppe va vite et plus l\'opérateur s\'adoucit, comme sur un vrai instrument.';

  @override
  String get chipOpDetune => 'Désaccord';

  @override
  String get chipOpFade => 'Extinction';

  @override
  String get chipOpHeld => 'Tenue';

  @override
  String get chipOpKeys => 'Suivi du clavier';

  @override
  String get chipOpKeysNone => 'Aucun';

  @override
  String get chipOpKeysLight => 'Léger';

  @override
  String get chipOpKeysMedium => 'Moyen';

  @override
  String get chipOpKeysStrong => 'Fort';

  @override
  String get chipOpFadesHeld => 'S\'éteint touche tenue';

  @override
  String get chipOpFadesHeldCaption =>
      'Après le déclin, le son continue de baisser à la vitesse de la relâche, comme une corde pincée.';

  @override
  String get chipOpTremolo => 'Trémolo';

  @override
  String get chipOpTremoloCaption =>
      'Le LFO de la puce fait onduler le volume de cet opérateur.';

  @override
  String get chipLfoTitle => 'LFO de la puce';

  @override
  String get chipLfoSpeed => 'Vitesse';

  @override
  String chipLfoHz(double hz) {
    final intl.NumberFormat hzNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String hzString = hzNumberFormat.format(hz);

    return '$hzString Hz';
  }

  @override
  String get chipLfoTremolo => 'Trémolo';

  @override
  String get chipLfoCaption =>
      'Un seul LFO pour toute la puce. Le Vibrato de la carte Jeu passe aussi par lui, à cette vitesse.\nÀ 48 et 72 Hz, il ne fait plus onduler : il grésille, pour les sons métalliques.';

  @override
  String get chipLfoDepth => 'Profondeur';

  @override
  String get chipLfoLight => 'Légère';

  @override
  String get chipLfoDeep => 'Forte';

  @override
  String get chipLfoFixedCaption =>
      'Le LFO de cette puce a une vitesse fixe : 6 Hz pour le vibrato, 3,7 Hz pour le trémolo. Le Vibrato de la carte Jeu passe par lui.';

  @override
  String get chipFmVibratoCaption =>
      'Sur une puce FM, le Vibrato passe par le LFO de la puce, réglé dans Opérateurs.';

  @override
  String get chipSub6581 => '1 voix · filtre · micro-ordinateur';

  @override
  String get chipCaption6581 =>
      'Trois ondes à combiner, synchro et modulation en anneau, et un filtre résonant : les basses qui grognent et les leads qui ondulent des micro-ordinateurs 8 bits.';

  @override
  String get chipChVoice => 'Voix';

  @override
  String get chipChVoiceCaption =>
      'Une voix de la puce : ses ondes, une enveloppe ADSR et son filtre, chaque note avec les siens.';

  @override
  String get chipSidWaves => 'Ondes';

  @override
  String get chipSidTri => 'Tri';

  @override
  String get chipSidSaw => 'Scie';

  @override
  String get chipSidPulse => 'Pulse';

  @override
  String get chipSidNoise => 'Bruit';

  @override
  String get chipSidWavesOne =>
      'Une onde seule joue telle quelle. Allumez-en plusieurs pour les combiner à la façon de la puce : plus maigre, plus métallique.';

  @override
  String get chipSidWavesSeveral =>
      'Les ondes sont combinées bit à bit, comme sur la puce : un son maigre et métallique.';

  @override
  String get chipSidWavesSilent =>
      'Aucune onde allumée : la voix se tait, comme sur la puce.';

  @override
  String get chipSidPw => 'Largeur';

  @override
  String get chipSidPwmDepth => 'Balancement';

  @override
  String get chipSidPwmRate => 'Vitesse';

  @override
  String get chipSidSync => 'Synchro';

  @override
  String get chipSidSyncCaption =>
      'La note relance une onde accordée plus haut : un son mordant, presque vocal.';

  @override
  String get chipSidRing => 'Anneau';

  @override
  String get chipSidRingCaption =>
      'Le triangle est replié par une seconde onde : cloches et métal.';

  @override
  String get chipSidSemis => 'Écart';

  @override
  String get chipSidModCaption =>
      'À quelle distance au-dessus de la note joue la seconde onde. Elle ne prend pas de voix.';

  @override
  String get chipSidRingTriCaption =>
      'La modulation en anneau n\'agit que sur le triangle : allumez-le pour l\'entendre.';

  @override
  String get chipSidEnvGraph => 'Le volume au fil du temps';

  @override
  String get chipSidEnvCaption =>
      'Les seize crans de la puce pour chaque durée ; le maintien est le niveau tenu tant que la touche est enfoncée.';

  @override
  String chipSidSeconds(double s) {
    final intl.NumberFormat sNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String sString = sNumberFormat.format(s);

    return '$sString s';
  }

  @override
  String get chipSidFilterCard => 'Filtre';

  @override
  String get chipSidFilterTypes => 'Types (combinables)';

  @override
  String get chipSidLp => 'Passe-bas';

  @override
  String get chipSidBp => 'Passe-bande';

  @override
  String get chipSidHp => 'Passe-haut';

  @override
  String get chipSidCutoff => 'Coupure';

  @override
  String get chipSidRes => 'Résonance';

  @override
  String get chipSidFenv => 'Enveloppe';

  @override
  String chipSidFenvOpen(String pct) {
    return 'Ouvre $pct';
  }

  @override
  String chipSidFenvClose(String pct) {
    return 'Ferme $pct';
  }

  @override
  String get chipSidFilterGraph => 'Ce que le filtre laisse passer';

  @override
  String get chipSidFilterBypass =>
      'Aucun type allumé : le filtre est contourné';

  @override
  String get chipSidGraphLow => 'Grave';

  @override
  String get chipSidGraphHigh => 'Aigu';

  @override
  String get chipSidFilterCaption =>
      'Sur la puce, les trois voix partagent un seul filtre ; ici chaque note a le sien, pour que les accords restent justes.';

  @override
  String chipHz(int hz) {
    return '$hz Hz';
  }

  @override
  String chipKhz(double khz) {
    final intl.NumberFormat khzNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String khzString = khzNumberFormat.format(khz);

    return '$khzString kHz';
  }

  @override
  String get chipSidModel => 'Modèle';

  @override
  String get chipSidModel6581 => '6581';

  @override
  String get chipSidModel8580 => '8580';

  @override
  String get chipSidFidelityCaption =>
      'Le 6581 est l\'original : son filtre grogne quand la résonance monte, ses mélanges d\'ondes sont faibles. Le 8580 est plus net, avec des mélanges plus forts.';

  @override
  String get chipPresetSyncLead => 'Lead synchro';

  @override
  String get chipPresetResoBass => 'Basse résonante';

  @override
  String get chipPresetFilteredPad => 'Nappe filtrée';

  @override
  String get chipPresetPwmPad => 'Nappe PWM';

  @override
  String get chipPresetWind => 'Vent';

  @override
  String get trackerEffectArpeggio => 'Arpège';

  @override
  String get trackerEffectSlideUp => 'Monter';

  @override
  String get trackerEffectSlideDown => 'Descendre';

  @override
  String get trackerEffectGlide => 'Glisser vers la note';

  @override
  String get trackerEffectVibrato => 'Vibrato';

  @override
  String get trackerEffectVolumeSlide => 'Fondu de volume';

  @override
  String get trackerEffectSetVolume => 'Régler le volume';

  @override
  String get trackerEffectRetrigger => 'Répéter la note';

  @override
  String get trackerEffectNoteCut => 'Couper la note';

  @override
  String get trackerEffectNoteDelay => 'Retarder la note';

  @override
  String get trackerSayUnknown =>
      'un effet que le tracker ne joue pas (gardé tel quel)';

  @override
  String trackerSayArpeggio(int x, int y) {
    return 'joue la note, puis $x et $y demi-tons au-dessus, une par tick';
  }

  @override
  String trackerSaySlideUp(int speed) {
    return 'la hauteur monte de $speed seizièmes de demi-ton par tick';
  }

  @override
  String trackerSaySlideDown(int speed) {
    return 'la hauteur descend de $speed seizièmes de demi-ton par tick';
  }

  @override
  String trackerSayGlide(int speed) {
    return 'glisse vers la note, vitesse $speed';
  }

  @override
  String get trackerSayGlideKeep =>
      'glisse vers la note aussi vite que la dernière fois';

  @override
  String trackerSayVibrato(int speed, int depth) {
    return 'vibrato, vitesse $speed, profondeur $depth';
  }

  @override
  String trackerSayVolumeUp(int amount) {
    return 'le volume monte de $amount par tick';
  }

  @override
  String trackerSayVolumeDown(int amount) {
    return 'le volume baisse de $amount par tick';
  }

  @override
  String trackerSaySetVolume(int volume) {
    return 'le volume passe à $volume sur 64';
  }

  @override
  String trackerSayRetrigger(int ticks) {
    return 'rejoue la note tous les $ticks ticks';
  }

  @override
  String trackerSayNoteCut(int ticks) {
    return 'coupe la note après $ticks ticks';
  }

  @override
  String trackerSayNoteDelay(int ticks) {
    return 'joue la note $ticks ticks plus tard';
  }

  @override
  String get trackerEffectHint =>
      'Une ligne dure 6 ticks. Les montées, les glissés et le vibrato courbent la hauteur de tout l\'instrument ; les effets de volume passent par son expression (CC 11).';

  @override
  String get trackerEffectRemove => 'Retirer l\'effet';

  @override
  String trackerEffectWrite(String code) {
    return 'Écrire $code';
  }

  @override
  String get trackerEffectsTitle => 'Effets';

  @override
  String get trackerParamUp => 'Monter';

  @override
  String get trackerParamDown => 'Baisser';

  @override
  String get trackerParamFirst => '1er intervalle';

  @override
  String get trackerParamSecond => '2e intervalle';

  @override
  String get trackerParamSpeed => 'Vitesse';

  @override
  String get trackerParamDepth => 'Profondeur';

  @override
  String get trackerParamVolume => 'Volume';

  @override
  String get trackerParamTicks => 'Ticks';

  @override
  String trackerTitle(String part) {
    return '$part · tracker';
  }

  @override
  String get trackerNoTrack =>
      'Ajoute un instrument au rack pour écrire dans le tracker.';

  @override
  String get trackerLinesPerBeatTooltip => 'Lignes par temps';

  @override
  String trackerLinesPerBeat(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lignes par temps',
      one: '1 ligne par temps',
    );
    return '$_temp0';
  }

  @override
  String get trackerStepTooltip =>
      'Lignes que le curseur descend après chaque saisie';

  @override
  String trackerStep(int count) {
    return 'Avance : $count';
  }

  @override
  String get trackerHex => 'Hexadécimal';

  @override
  String get trackerDecimal => 'Décimal';

  @override
  String get trackerSettingsTooltip => 'Réglages du tracker';

  @override
  String get trackerHelpTooltip => 'Comment marche le tracker';

  @override
  String trackerLayer(int index, int count) {
    return 'couche $index/$count';
  }

  @override
  String get trackerOpenPianoRoll => 'Ouvrir au piano roll';

  @override
  String trackerStatusLine(String line) {
    return 'Ligne $line';
  }

  @override
  String trackerLineEffect(String line) {
    return 'Effet de la ligne $line';
  }

  @override
  String get trackerKeysTitle => 'Clavier';

  @override
  String trackerKeysHelp(int octave) {
    return 'Notes : les deux rangées de lettres du bas jouent l\'octave $octave comme un piano (Z est le do en QWERTY, W en AZERTY), les deux rangées du haut l\'octave au-dessus (Q, ou A en AZERTY). 1 : note coupée. Suppr : effacer. Flèches : se déplacer ; Tab : piste suivante. Les chiffres tapent un volume ou un effet (3 chiffres hexadécimaux : 308). Espace : lecture. + et - du pavé numérique : octave.';
  }

  @override
  String get trackerHelp =>
      'Le tracker montre la partie ligne par ligne, de haut en bas, une colonne par instrument. Chaque ligne contient une note, son volume (de 0 à 64, 40 en hexadécimal) et l\'effet de la piste. Une note sonne jusqu\'à la note suivante de sa colonne ou jusqu\'à une note coupée (===). Un accord prend plusieurs colonnes. Ce que tu écris change les clips de la partie : on l\'entend dans tous les blocs de la partie, comme le dit la ligne sous le titre.';

  @override
  String get trackerTrackMenu => 'Options de la piste';

  @override
  String get trackerAddColumn => 'Ajouter une colonne de notes';

  @override
  String get trackerNextLayer => 'Écrire dans la couche suivante';

  @override
  String get trackerPadNote => 'Note';

  @override
  String get trackerPadVolume => 'Volume';

  @override
  String get trackerPadEffect => 'Effet…';

  @override
  String get trackerOctaveDown => 'Octave en dessous';

  @override
  String get trackerOctaveUp => 'Octave au-dessus';

  @override
  String trackerOctave(int octave) {
    return 'Octave $octave';
  }

  @override
  String get trackerOff => '=== coupe';

  @override
  String get trackerClear => 'Effacer';

  @override
  String get trackerVolumeHint =>
      'Règle le volume de la note de la ligne du curseur.';

  @override
  String trackerVolumeWrite(String volume) {
    return 'Écrire $volume';
  }

  @override
  String get trackerOpen => 'Tracker';

  @override
  String get trackerOpenTooltip => 'Ouvrir la partie dans le tracker';

  @override
  String trackerStepShort(int count) {
    return 'Avance $count';
  }

  @override
  String midiImportChipBudget(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Le rack peut encore faire jouer $count Chips : chaque piste en prend un, les autres voix restent vides.',
      one:
          'Le rack peut encore faire jouer un Chip : chaque piste en prend un, les autres voix restent vides.',
      zero:
          'Le rack ne peut plus faire jouer de Chip : retires-en un pour importer.',
    );
    return '$_temp0';
  }

  @override
  String midiImportTooManyChips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Le rack ne peut plus faire jouer que $count Chips : retire des pistes.',
      one: 'Le rack ne peut plus faire jouer qu\'un Chip : retire des pistes.',
      zero:
          'Le rack ne peut plus faire jouer de Chip : retire les pistes, ou un Chip du rack.',
    );
    return '$_temp0';
  }

  @override
  String rackAddNoFreeChip(int count) {
    return 'Le rack fait déjà jouer $count Chips, le maximum.';
  }

  @override
  String get midiImportMerge => 'Fusionner ce qui n\'a pas de place';

  @override
  String get midiImportMergeHint =>
      'Chaque piste joue avec une piste placée du même genre ; la voix joue les deux en un seul arpège rapide, à la manière chiptune.';

  @override
  String midiImportMergeWith(String track) {
    return 'Joue avec $track';
  }

  @override
  String get midiImportMergeNone => 'Mise de côté';

  @override
  String midiImportMergedInto(String tracks) {
    return '+ $tracks';
  }

  @override
  String get soundLibraryNewTrack => 'Nouvelle piste';

  @override
  String get soundLibraryNewTrackHint => 'Choisissez le son qu’elle joue';

  @override
  String get soundLibraryChangeSound => 'Changer de son';

  @override
  String get soundLibraryChangeSoundHint =>
      'Ses clips restent, et jouent avec le nouveau son';

  @override
  String soundLibraryTabProject(int count) {
    return 'Ce projet · $count';
  }

  @override
  String get soundLibraryTabFactory => 'Banque d’usine';

  @override
  String get soundLibraryTabRack => 'Rack';

  @override
  String get soundLibraryGaugeTitle => 'Sons Chip';

  @override
  String soundLibraryGaugeCount(int used, int total) {
    return '$used sur $total places';
  }

  @override
  String soundLibraryGaugeDetail(int rack, int tracks) {
    return 'Modules Chip du rack : $rack. Pistes de sons : $tracks. Chacun prend une place.';
  }

  @override
  String soundLibraryFull(int max) {
    return 'Le rack fait déjà jouer $max Chips : retirez-en un pour ajouter une piste.';
  }

  @override
  String get soundLibraryEmpty =>
      'Aucun son dans ce projet pour l’instant. Partez d’un preset d’usine, ou copiez un module Chip du rack.';

  @override
  String soundLibraryUses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pistes',
      one: '1 piste',
      zero: 'libre',
    );
    return '$_temp0';
  }

  @override
  String get soundLibraryRename => 'Renommer le son';

  @override
  String get soundLibraryDelete => 'Supprimer le son';

  @override
  String get soundLibraryDeleteInUse =>
      'Une piste le joue : donnez-lui d’abord un autre son';

  @override
  String get soundLibraryNameHint => 'Nom du son';

  @override
  String get soundLibraryRackEmpty => 'Le rack n’a aucun module Chip.';

  @override
  String get soundLibraryRackCopy => 'Copie ses réglages dans la bibliothèque';

  @override
  String get soundLibraryShareNote =>
      'Un module Chip du rack peut aussi charger un de ces sons, ou y enregistrer ses réglages : le jeu en direct et le séquenceur partagent les mêmes sons.';

  @override
  String soundTrackSheetSubtitle(String detail) {
    return 'Piste de son · $detail';
  }

  @override
  String get soundTrackEdit => 'Modifier le son';

  @override
  String get soundTrackRemove => 'Retirer la piste';

  @override
  String soundTrackRemoveConfirm(String name) {
    return 'Retirer la piste $name et ses clips ? Le son reste dans la bibliothèque.';
  }

  @override
  String soundTrackSilent(int max) {
    return 'Pas de place : le rack fait déjà jouer $max Chips, cette piste reste muette.';
  }

  @override
  String get soundTrackMissing =>
      'Le son de cette piste n’est plus dans la bibliothèque : elle ne joue rien.';

  @override
  String soundTrackShared(int count) {
    return '$count pistes jouent ce son : vos réglages les changent toutes.';
  }

  @override
  String get looperGridSoundRow => 'Son';

  @override
  String get looperGridSoundSilent => 'Muette';

  @override
  String get looperGridSoundMissing => 'Son introuvable';

  @override
  String get chipLibraryMenu => 'Bibliothèque de sons';

  @override
  String get chipLibraryLoad => 'Charger un son';

  @override
  String get chipLibrarySave => 'Enregistrer dans la bibliothèque';

  @override
  String chipLibrarySaved(String name) {
    return 'Enregistré dans la bibliothèque : $name';
  }

  @override
  String get chipLibraryEmpty => 'La bibliothèque n’a encore aucun son';
}
