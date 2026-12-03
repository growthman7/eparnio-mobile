# eparnio-mobile

Application Flutter d'EPARNIO (Android, iOS, et web pour la démonstration). Gestion d'état : Riverpod.

> « Maîtrisez votre argent. Construisez votre avenir. »

## Lancer

```powershell
flutter pub get
flutter run                      # appareil ou émulateur
flutter run -d chrome            # aperçu web
flutter test                     # tests du moteur financier
```

Aperçu d'un écran précis sur le web : `?screen=home&tab=2`, `?screen=simulator`, `?screen=forecast`…
Image figée de l'intro : `?t=1500` (millisecondes).

## Connexion à l'API

Sans `API_URL`, l'appli tourne en **mode démonstration** (données d'exemple, aucun serveur).
Avec `API_URL`, elle crée un vrai compte, garde les jetons dans le Keychain/Keystore et synchronise :

```powershell
flutter run --dart-define=API_URL=http://10.0.2.2:8000/api/v1      # émulateur Android -> PC
flutter run --dart-define=API_URL=http://127.0.0.1:8000/api/v1     # simulateur iOS ou web
```

- Chaque opération, objectif, versement, budget ou dette est écrit d'abord en SQLite (`lib/data/local/`)
  puis mis en file (`sync_queue`). Les opérations gèrent les conflits de version ; le reste suit la dernière écriture.
- La file part au lancement, au retour dans l'appli et après chaque saisie ; les conflits et refus
  apparaissent dans Profil › « À vérifier ».
- Sur le web, la base locale est en mémoire : la session reste, les données reviennent du serveur.

## Organisation (cahier des charges §5.1)

```
lib/
  core/       thème (tokens, typographie Manrope), argent (int XOF), animations 3D
  shared/     composants (Panel, TxTile, TrendLine, logo)
  domain/     modèles, règles du ledger, simulateur achat/crédit (sans flottants)
  data/       store Riverpod, file de synchronisation hors ligne, données de démo
  features/   splash, onboarding, shell, dashboard, transactions, goals, planning,
              simulator, budgets, accounts, debts, analytics, assistant,
              notifications, profile
```

## Animations 3D

Toutes en `Transform` + `Matrix4` avec perspective (aucune dépendance) dans `core/motion/three_d.dart` :

| Effet | Où |
|---|---|
| `Coin3D` — pièce-logo avec une vraie épaisseur (16 disques, tranche striée) | intro, simulateur, assistant, état vide |
| Intro : pièce qui arrive en tournant, pousse qui grandit, lettres qui basculent | `features/splash` |
| `Tilt3D` — inclinaison au doigt/souris + reflet + flottement | cartes du tableau de bord, accueil, outils |
| `Carousel3D` — cartes de comptes qui pivotent en profondeur | tableau de bord |
| Onglets sur les faces d'un cube | barre de navigation |
| `DoorRoute` — pages qui s'ouvrent comme une porte | toutes les navigations |
| `FlipIn` — contenus qui se redressent en cascade | listes |
| Barres prismatiques 3D | prévisions, statistiques |
| Carte qui se retourne | comptes |

Toutes respectent le réglage système « réduire les animations ».

## Règles financières respectées

- Montants en `int` (FCFA), crédit calculé en entiers à virgule fixe ; mêmes résultats que l'API Django.
- Opérations prévues sans effet sur le solde réel ; transferts ni revenus ni dépenses.
- Réserves protégées exclues des sommes mobilisables ; obligations déduites une seule fois.
- Contributions aux objectifs = affectations virtuelles.
- Chaque opération créée hors ligne reçoit un UUID et entre dans une file de synchronisation.

## Pas encore fait

- Catégories personnalisées et opérations récurrentes : pas encore de formulaire ni de synchronisation.
- Modifier ou archiver un objectif, une dette : seule la création est disponible.
- Notifications FCM/locales, exports PDF/CSV/XLSX, import CSV/XLSX.
- Icônes de lancement Android/iOS (icônes web faites à partir de `brand/`).
