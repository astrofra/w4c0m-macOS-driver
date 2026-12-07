# W4c0m — Intuos CTH-680 sur macOS

Pilote minimal en Swift pour la **Wacom Intuos CTH-680 branchée en USB**
(`056a:0303`, « Intuos PTM »). Il lit les rapports HID du stylet avec IOKit
et les convertit en événements de pointeur et de tablette Quartz, en espace utilisateur.

- Position absolue, y compris au survol.
- Pointe : clic gauche ; premier bouton latéral : clic droit ; second : clic milieu.
- Glisser-déposer, double-clic et modificateurs du clavier.
- Pression du stylet transmise aux applications de dessin, avec les informations
  de proximité et de capacités nécessaires à Photoshop.
- Gomme au dos du stylet : changement automatique d’outil et pression conservée.
- Sélection d’un écran ; conservation des proportions par défaut, par recadrage centré
  de la zone active de la tablette. Décocher l’option utilise toute la surface.
- Pause, reconnexion USB et relâchement des boutons à la sortie de proximité,
  au débranchement, à l’arrêt ou après deux secondes sans données.

Pas de dépendance externe, de `sudo`, d’extension noyau, ni de modification de SIP.
Le pilote fonctionne uniquement pendant que son application ou sa commande est active.

## Construire et lancer

macOS 13 minimum et outils de ligne de commande Apple (`xcode-select --install`
s’ils sont absents). Le script compile pour l’architecture du Mac, notamment ARM64.
Xcode complet et Swift Package Manager ne sont pas nécessaires.

```sh
./scripts/install-app.sh
open "$HOME/Applications/W4c0m.app"
```

L’application apparaît aussi dans la barre des menus. Elle démarre le pilote si
les autorisations sont déjà disponibles. Sinon, **Set Up…** ouvre
le réglage manquant. Ses boutons permettent également d’autoriser
**W4c0m** dans Réglages Système → Confidentialité et sécurité :

1. **Accessibilité**, pour déplacer le pointeur et produire les clics.
2. **Surveillance de l’entrée**, pour ouvrir les interfaces HID.
3. Cliquer sur **Restart App** si macOS le demande, puis sur **Start**.

Pour arrêter : **Pause** ou **Quit W4c0m**. Fermer la fenêtre laisse
le pilote actif dans la barre des menus. Le trackpad et les autres souris restent utilisables.
Un clic sur l’icône du Dock ou **Show W4c0m** dans le menu rouvre la fenêtre.
L’application ne s’ajoute pas automatiquement aux éléments d’ouverture.

Le script installe l’application dans `~/Applications/W4c0m.app`, à un emplacement
fixe. Il utilise un certificat **Developer ID Application** déjà présent dans le
trousseau s’il en trouve un, ou l’identité définie par `W4C0M_SIGN_IDENTITY`.
La signature avec un certificat conserve une identité vérifiable entre les
compilations. Aucune clé n’est exportée, aucune notarisation n’est demandée.
Sans certificat, la construction utilise une signature ad hoc et l’annonce ;
celle-ci peut invalider les autorisations à chaque reconstruction.

Si les interrupteurs sont activés mais que l’application indique un refus,
retirer l’ancienne entrée **W4c0m** avec **−**, puis ajouter avec **+** l’application
installée dans `~/Applications`. **Show App** sélectionne le bon exemplaire
dans le Finder. Terminer par **Restart App**. Cela peut être nécessaire lors du
premier passage d’une signature ad hoc à une signature Developer ID.
Une seule instance active est admise.

Pour seulement produire l’application, sans l’installer : `./scripts/build-app.sh`
(résultat dans `dist/W4c0m.app`). Quitter W4c0m avant de remplacer sa version installée.

## Ligne de commande et diagnostic

```sh
./scripts/build.sh
.build/native/w4c0m --diagnose
.build/native/w4c0m --raw --duration 10
.build/native/w4c0m --run
.build/native/w4c0m --run --duration 10
.build/native/w4c0m --run --display 1 --stretch
```

Remplacer `1` par l’identifiant d’écran donné par `--diagnose`. `Ctrl-C` arrête
le pilote et relâche ses clics. Lancer sans argument ouvre l’interface graphique.
En ligne de commande, macOS peut attribuer les autorisations à l’application qui
lance le programme (Terminal, par exemple), plutôt qu’à W4c0m.

`--diagnose` ne modifie pas le matériel et ne demande pas d’autorisation.
`--raw` lit uniquement l’interface du stylet, sans changer son mode ni injecter
d’événements. Mettre l’autre instance en pause avant une capture brute.
Les journaux vont sur stderr, les paquets bruts sur stdout ; l’application
n’enregistre pas les mouvements sur disque.

Si aucun paquet n’arrive : approcher le stylet, vérifier les autorisations,
fermer les autres pilotes de tablette, puis débrancher/rebrancher l’USB et
mettre en pause/redémarrer W4c0m. Le pilote attend une tablette même si elle
est absente au lancement.

## Pression dans Photoshop

Lancer W4c0m, puis choisir un pinceau dans Photoshop. Dans **Brush Settings →
Shape Dynamics**, sélectionner **Pen Pressure** pour **Control** et un
**Minimum Diameter** inférieur à 100 % (par exemple 0 %). La taille du trait
peut alors varier avec la pression. Pour l’opacité, utiliser **Transfer →
Opacity Jitter → Control: Pen Pressure**. Ces réglages appartiennent au pinceau ;
le pilote ne modifie pas les préférences de Photoshop.

Après la mise à jour, soulever le stylet hors de portée puis le rapprocher pour
annoncer ses capacités. Si Photoshop ne reconnaît pas encore la pression,
le relancer après avoir enregistré les documents ouverts, en laissant W4c0m actif.

La valeur USB `0...1023` est convertie linéairement en `0...1`, sans courbe ni
seuil supplémentaire. La pression est également transmise lorsque la pointe
reste immobile. Elle revient à zéro au relâchement et lors des arrêts de sécurité.
Le champ tablette Quartz conserve une précision de 16 bits ; certaines voies
AppKit utilisent le champ souris historique de 8 bits.

Voir [les réglages de dynamique des pinceaux Adobe](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/fill-objects-selections-layers/brush-dynamics-settings.html)
et les résultats effectivement vérifiés dans [docs/validation.md](docs/validation.md).

## Gomme au dos du stylet

Retourner le stylet et approcher sa gomme de la tablette. W4c0m annonce alors
l’outil gomme natif de macOS ; Photoshop peut l’utiliser pour effacer, avec la
pression. Revenir à la pointe annonce à nouveau le stylet pour dessiner.
Aucun raccourci clavier n’est envoyé et le pilote ne modifie pas les préférences
de Photoshop. Le stylet doit posséder une gomme électronique compatible.

Le changement d’outil termine d’abord le trait précédent, même si le rapport USB
de sortie de portée a été perdu. Cela évite de conserver un clic enfoncé ou de
transformer le premier contact de l’autre extrémité en double-clic.

## Portée

Le pilote émet des événements souris contenant les données natives du stylet,
ainsi que des événements de proximité. Le multitouch, l’inclinaison, les quatre boutons
de la tablette, le kit sans fil et les autres modèles ne sont pas implémentés.
La configuration de l’écran est valable pour la session courante.

L’interface souris USB de compatibilité de la CTH-680 est réservée pendant
l’exécution pour éviter les mouvements en double. L’interface multitouch n’est
pas lue. Le rapport feature `02 02` active le mode tablette si nécessaire ;
le mode initial est restauré à l’arrêt lorsqu’il a pu être lu. Un débranchement
USB réinitialise également la tablette. Après un arrêt forcé (`kill -9`),
relancer puis quitter normalement, ou débrancher/rebrancher.

## Vérification

L’interface est en anglais. Son icône vient du portrait fourni pour le projet,
recadré sur la tête entière. Le PNG source est dans [Resources/AppIcon.png](Resources/AppIcon.png) ;
`scripts/build-icon.sh` prépare les tailles standard et Retina, puis le fichier
ICNS est inclus dans l’application. La préparation de l’image est documentée
dans [Resources/README.md](Resources/README.md).

```sh
./scripts/test.sh
```

Les tests vérifient un paquet réellement reçu de la CTH-680, les données
tronquées, les limites d’écran, les proportions, les boutons simultanés,
les transitions de clic/glisser, le double-clic, la pression sans mouvement,
le passage pointe/gomme et les relâchements de sécurité. Les tests natifs contrôlent aussi les données reçues
par `NSEvent` depuis les vrais événements Quartz, sans les injecter à l’écran.
Ils ne déplacent pas le pointeur. Le fichier [docs/validation.md](docs/validation.md)
distingue les vérifications automatiques des essais matériels réalisés.

## Protocole et sources

L’implémentation macOS est écrite dans ce dépôt. Les descriptions publiques
suivantes servent à identifier le protocole USB, sans dépendance d’exécution :

- [Configuration CTH-680 d’OpenTabletDriver](https://github.com/OpenTabletDriver/OpenTabletDriver/blob/master/OpenTabletDriver.Configurations/Configurations/Wacom/CTH-680.json) : identifiants, dimensions 21600 × 13500 et initialisation.
- [Rapports Intuos d’OpenTabletDriver](https://github.com/OpenTabletDriver/OpenTabletDriver/blob/master/OpenTabletDriver.Configurations/Parsers/Wacom/Intuos/IntuosTabletReport.cs) : disposition des champs.
- [Pilote Wacom Linux v6.12](https://github.com/torvalds/linux/blob/v6.12/drivers/hid/wacom_wac.c), `wacom_bpt_pen` : bits de proximité, disponibilité et boutons.
- [Apple IOHIDDevice](https://developer.apple.com/documentation/iokit/iohiddevice) et [Quartz CGEvent](https://developer.apple.com/documentation/coregraphics/cgevent) : accès HID et émission des événements.
- [Compatibilité Adobe d’OpenTabletDriver, PR #3761](https://github.com/OpenTabletDriver/OpenTabletDriver/pull/3761) : identifiant commun entre proximité et points, capacités Wacom et sous-types tablette.
- [Correction des relâchements, PR #3764](https://github.com/OpenTabletDriver/OpenTabletDriver/pull/3764) : ne pas intercaler une annonce de proximité sur un relâchement.
- En-tête Apple `IOKit/hidsystem/IOLLEvent.h` : masques de capacités `NX_TABLET_CAPABILITY_*`, boutons et structure des événements.

Rapport de 10 octets : `02 flags x_lo x_hi y_lo y_hi p_lo p_hi distance reserved`.
Flags : `0x80` portée, `0x40` position valide, `0x20` prêt,
`0x01` pointe, `0x02` bouton 1, `0x04` bouton 2, `0x08` gomme.

Licence : [GPL version 3 ou ultérieure](LICENSE).
