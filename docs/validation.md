# Validation — 7 décembre 2026

Environnement constaté : Mac ARM64, macOS 14.1 (23B2073), Swift 5.9 des
Command Line Tools. Tablette connectée : Wacom Intuos PTM, USB `056a:0303`.
Deux écrans détectés : écran Retina intégré et ARZOPA externe.

## Vérifié

- Compilation native ARM64 avec `scripts/build.sh`, sans Xcode complet ni dépendance externe.
- **41/41 vérifications** du décodage et de la machine d’état souris avec `scripts/test.sh`.
- Trois interfaces HID détectées : stylet (`ff0d:0001`, 10 octets),
  multitouch (`ff00:0080`, 64 octets), souris de compatibilité (`0001:0002`, 4 octets).
- Lecture brute du matériel : **267 rapports stylet en deux secondes**, sans événement émis.
- Essai matériel de trois secondes en mode actif : **401 rapports stylet reçus,
  279 événements souris émis**. Un observateur Quartz indépendant a reçu les
  **279 mouvements** attribués au PID du pilote, autour de `(1253.6, 384.5)`
  sur l’écran principal. Il ne s’agit pas seulement d’un compteur interne.
- Ouverture exclusive de l’interface souris de compatibilité réussie.
- Arrêt temporisé et arrêt par SIGTERM terminés proprement, avec fermeture des interfaces.
- Arguments invalides (durée, écran absent, modes incompatibles) rejetés ;
  verrou d’instance unique vérifié avec un second détenteur du verrou.
- `Info.plist` valide et signature locale de `dist/W4c0m.app` vérifiée par `codesign`.
- Application lancée via Launch Services et fenêtre inspectée par capture :
  commandes, choix d’écran et autorisations visibles, sans contenu tronqué.

Le lancement via Launch Services donne à W4c0m ses propres autorisations,
distinctes du processus ayant exécuté les essais en ligne de commande.
L’application reste en pause tant que ces autorisations ne sont pas accordées.
Après un signalement de fenêtre disparue, le processus a été retrouvé actif :
la fenêtre était fermée. La gestion de réouverture depuis le Dock a été ajoutée
et l’application reconstruite puis relancée.

À la demande de l’utilisateur, les restes du pilote propriétaire Wacom ont ensuite
été retirés : 13 composants système sauvegardés hors de leurs emplacements
d’installation, quatre tâches launchd déchargées, reçu `com.wacom.TabletInstaller`
supprimé. Aucun processus Wacom propriétaire ne subsistait à la vérification.
W4c0m a été relancé ; ses deux autorisations macOS restaient à accorder.

## Correction du parcours d’autorisation (0.1.1)

Les captures fournies montraient les deux interrupteurs activés, alors qu’une
relance du binaire signalait encore un refus. La signature ad hoc utilisait
un `cdhash` propre à chaque compilation. La nouvelle application est signée
avec le certificat Developer ID existant et installée dans `~/Applications`.
Sa designated requirement a été vérifiée : elle dépend de l’identifiant de
l’application et de l’équipe du certificat, plus du hash du binaire.

La demande d’Accessibilité utilise `AXIsProcessTrustedWithOptions` ; la lecture
de la tablette est vérifiée et demandée avec les API `IOHIDCheckAccess` et
`IOHIDRequestAccess`. Le contrôle `CGPreflightPostEventAccess` reste obligatoire
avant toute émission de mouvement. Un accès refusé ouvre désormais le réglage
correspondant depuis **Configurer les accès…**, sans alerte bloquante.
Les boutons **Relancer** et **Afficher l’app** permettent de prendre en compte
les autorisations et de sélectionner l’exemplaire installé.

Les entrées Accessibilité et ListenEvent de `org.w4c0m.CTH680` ont été
réinitialisées avec `tccutil`, pour permettre l’autorisation de cette version.
Aucune autorisation n’a été accordée automatiquement.

L’utilisateur a ensuite signalé que W4c0m n’apparaissait plus dans les réglages,
puis demandé un redémarrage. Avant celui-ci, un nouveau contrôle ne trouvait
aucun processus Wacom, aucune tâche launchd Wacom, aucun kext Wacom ni aucune
extension système Wacom chargée. La sauvegarde des anciens composants a été
compressée en `legacy-wacom-backup.tar.gz` (38 579 203 octets, présence des
13 composants vérifiée) pour ne plus laisser d’anciens bundles `.app` exposés.

Point de reprise après redémarrage : ouvrir `~/Applications/W4c0m.app`, la
version 0.1.1 signée Developer ID. Vérifier les accès dans ce processus et,
si nécessaire, ajouter cet exemplaire avec **+** dans les deux réglages macOS.
Le fonctionnement après autorisation de cette version restait à confirmer.

## Après le redémarrage

La version installée a été lancée via Launch Services avec `--diagnose` :
`Accessibilité=true, émission souris=true, lecture HID=true`.
Les trois interfaces USB de la CTH-680 sont toujours présentes. Aucun processus
ou agent Wacom propriétaire n’est revenu après le démarrage du Mac.

L’application graphique signée a ensuite démarré le pilote sans erreur :
interface souris de compatibilité réservée et interface stylet connectée.
Les gestes physiques (position, pointe, boutons et glisser-déposer) ont été
demandés à l’utilisateur pour confirmation.

L’utilisateur a ensuite confirmé le fonctionnement : « ça maaaarche ».
Le blocage au démarrage est donc résolu dans la session après redémarrage.
Cette confirmation ne détaille pas séparément tous les essais manuels listés
plus haut (notamment veille, reconnexion et changement d’écran).

## Icône et interface anglaise (0.2.0)

Le portrait fourni a été préparé avec imagegen, avec un cadrage sur la tête
entière. Le PNG maître et le prompt sont conservés dans `Resources/`.
Le fichier ICNS a été reconverti en iconset pour vérifier ses dix dimensions
standard et Retina, de 16 à 1024 pixels.

L’application a été compilée, signée, installée et relancée. Le fichier
Info.plist référence l’icône et la langue anglaise. La designated requirement
est identique à celle de la version installée auparavant ; les trois contrôles
d’accès restent positifs. Une capture de la fenêtre a confirmé l’affichage
de l’icône, les libellés anglais et l’absence de contenu tronqué.

La tablette n’était pas branchée pendant cette vérification de présentation
(aucune interface CTH-680 dans IORegistry). L’état « Waiting for tablet… »
est donc attendu ; aucun nouvel essai du stylet n’est revendiqué pour cette
mise à jour de présentation.

## Pression du stylet (0.3.0)

La sortie ajoute les sous-types tablette aux mouvements, clics et glissers.
Les événements de proximité annoncent un stylet Wacom, la pression et un
identifiant commun non nul. Aucune capacité d’inclinaison n’est annoncée.
La pression USB est transmise linéairement, y compris sans mouvement ; les
relâchements de sécurité remettent la pression à zéro avant la sortie de proximité.
Un changement d’application provoque une nouvelle annonce des capacités,
différée après le trait si un bouton est encore enfoncé.

- **51/51 tests du cœur** : paquets, coordonnées, boutons, clics/glissers et
  variations de pression sans déplacement.
- **64/64 tests natifs Quartz/AppKit** : conversion des événements en `NSEvent`,
  reconnaissance du stylet, capacités, identité, valeurs de pression graduées,
  boutons simultanés, absence de proximité parasite pendant un trait, fins de
  trait, perte de proximité, coordonnées invalides et arrêt du pilote.
- Ces tests n’injectent aucun événement dans le bureau. Ils utilisent une sortie
  de capture avec les mêmes constructeurs `CGEvent` que le pilote.
- Sur macOS 14.1, le champ tablette Quartz conserve la précision de la structure
  16 bits. `NSEvent.pressure` des glissers utilise le champ souris historique de
  8 bits : la conversion est donc testée avec cette tolérance, sans prétendre
  mesurer 1024 niveaux distincts dans toutes les applications.
- Application 0.3.0 signée, installée dans `~/Applications/W4c0m.app` et lancée
  via Launch Services. Les contrôles Accessibilité, émission et lecture HID
  restent positifs. Les trois interfaces de la tablette sont présentes.

Un observateur Quartz indépendant, limité au PID de l’application installée,
a reçu en 60 secondes **3 534 événements**, dont **3 098 points pendant que
Photoshop était actif**, et **680 valeurs de pression distinctes**. La plage
observée va de 0,0674 à 0,9550 ; 18 appuis et 18 relâchements de pointe ont été
reçus à cet instant. Cela vérifie la transmission depuis le matériel jusqu’au
flux d’événements de session, sans déduire le rendu du pinceau de ces compteurs.

L’utilisateur a ensuite confirmé dans **Photoshop 2022**, avec un pinceau
configuré sur **Pen Pressure** : **« Oui, l’épaisseur varie »**, puis
**« ça marche »**. La variation physique d’épaisseur est donc validée dans
cette configuration. La variation d’opacité, les autres logiciels de dessin
et les autres versions de Photoshop n’ont pas été testés séparément.

## Gomme au dos du stylet (0.4.0)

Le bit `0x08` du rapport USB sélectionne maintenant le type natif gomme
(`NX_TABLET_POINTER_ERASER`, valeur 3), au lieu du type stylet (valeur 1).
Le changement passe par une sortie de proximité de l’ancien outil, puis une
entrée du nouveau. Tout trait précédent est terminé à pression nulle et la
machine de clic est réinitialisée, y compris si aucun paquet de sortie de portée
n’a été reçu entre les deux extrémités. L’identité de la gomme est conservée
jusqu’à sa sortie, même si le dernier paquet USB est entièrement nul.

- **55/55 tests du cœur** et **84/84 tests natifs Quartz/AppKit** passent.
- Cas ajoutés : détection de la gomme au survol et au contact, pression de la
  gomme, variations sans déplacement, inversion directe pendant un trait,
  retour à la pointe, réannonce à une autre application, sortie et arrêt du pilote.
- Application 0.4.0 signée, installée et relancée. Les autorisations d’émission
  et de lecture HID restent valides ; la tablette est active.

Un observateur indépendant du flux Quartz a reçu une annonce de type gomme
émise par le pilote pendant l’essai matériel. L’utilisateur a ensuite confirmé
dans Photoshop : **« Oui, gomme et retour au pinceau fonctionnent »**.
L’effacement avec le dos du stylet et le retour au dessin avec la pointe sont
donc validés dans Photoshop 2022. La variation de pression de la gomme est
couverte par les tests natifs, sans confirmation physique distincte de son effet
sur la taille ou l’opacité de l’effacement.

## README anglais et icône arrondie (0.4.1)

Le README principal a été traduit en anglais et réduit d’environ 56 %, en
conservant l’installation, les autorisations, les réglages Photoshop, le
dépannage et les commandes de développement. Les liens locaux et les scripts
référencés ont été vérifiés.

Le portrait original est conservé dans `Resources/AppIconSource.png`. Le script
Swift `scripts/round-icon.swift` le place dans une tuile arrondie avec un canal
alpha, sans redessiner le personnage. Le maître final est un PNG RGBA de
1024 × 1024 pixels. Son extérieur est transparent, son centre opaque et ses
bords anticrénelés. Les dix représentations standard et Retina ont été
recontrôlées après conversion aller-retour du fichier ICNS ; elles conservent
toutes l’alpha.

L’application 0.4.1 a été compilée, signée explicitement avec le certificat
Developer ID Application existant de l’utilisateur, puis installée et relancée.
`codesign --verify --strict` réussit. La designated requirement est identique à
celle de la version précédente et les contrôles Accessibilité, émission et
lecture HID restent positifs. Une capture de la fenêtre confirme l’affichage
de la nouvelle icône arrondie et des autorisations accordées.

La tablette n’était pas connectée pendant cette vérification de présentation ;
l’état « Waiting for tablet… » est attendu. Aucun nouveau test matériel du
stylet n’est revendiqué pour cette mise à jour.

## Essais manuels restant à confirmer

Le comportement de la pointe et des boutons est couvert par les tests de
rapports et de transitions ; les gestes physiques suivants nécessitent une
confirmation de l’utilisateur :

- Survoler les coins et le centre de la tablette, vérifier le positionnement.
- Cliquer et double-cliquer avec la pointe ; déplacer une fenêtre en maintenant la pointe.
- Faire un clic droit avec le premier bouton et un clic milieu avec le second
  dans une application qui utilise le clic milieu.
- Débrancher/rebrancher l’USB, essayer la veille et le réveil.
- Sélectionner l’écran externe, changer la disposition des écrans et tester en Retina.

La variation d’épaisseur dans Photoshop est confirmée ci-dessus. La variation
d’opacité et les autres logiciels restent à essayer. Le multitouch reste hors
du périmètre de cette version.
