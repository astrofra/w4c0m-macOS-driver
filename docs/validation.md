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

Les pressions destinées aux applications de dessin et le multitouch sont hors
du périmètre de cette version ; aucun test ne prétend les valider.
