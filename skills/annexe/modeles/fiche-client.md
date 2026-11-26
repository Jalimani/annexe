# Atelier de développement — {{CLIENT}}

Fiche de mise en service — {{DATE}}

---

## Ce que c'est

Un **conteneur de développement isolé**, sur le serveur de la société, pour
votre équipe et pour Claude. Vous y avez les pleins pouvoirs ; il n'a, lui,
aucun accès aux données ni aux applications en production hébergées sur
la même machine.

| | |
|---|---|
| **Adresse** | `{{ADRESSE_PUBLIQUE}}` |
| **Port SSH** | `{{PORT_SSH}}` |
| **Compte** | `dev` (sudo, Docker) |
| **Espace** | {{TAILLE_GO}} Go dédiés |
| **Mémoire** | {{MEM_MAX}} |
| **Installé** | Debian 12, Node 22, Docker, Git, Claude Code |
| **Dépôt de départ** | `/srv/depots/application.git` |

---

## 1. Envoyez une clé publique par appareil

L'atelier est **fermé** à la livraison. Sur chaque poste qui doit y accéder :

```bash
ssh-keygen -t ed25519 -C "poste-de-jean"
cat ~/.ssh/id_ed25519.pub
```

Envoyez-nous la ligne qui commence par `ssh-ed25519`. **La clé privée ne quitte
jamais votre poste.** Un appareil perdu se retire en une commande, sans toucher
aux autres.

## 2. Connexion

```bash
ssh dev@{{ADRESSE_PUBLIQUE}} -p {{PORT_SSH}}
```

## 3. Claude

Claude Code est installé. Chacun l'utilise avec **son compte Claude Team** :

```bash
claude
```

Au premier lancement, tapez `/login` : ouvrez l'adresse affichée dans le
navigateur de votre poste, connectez-vous, recollez le code. C'est mémorisé.

Le fichier `CLAUDE.md` à la racine du dépôt est lu par Claude à chaque séance :
il lui donne le cadre de travail. Gardez-le, et complétez-le avec les règles de
votre application.

## 4. Le code

```bash
git clone ssh://dev@{{ADRESSE_PUBLIQUE}}:{{PORT_SSH}}/srv/depots/application.git
```

Nouveau dépôt, une fois connecté : `nouveau-depot nom-de-lapplication`

## 5. Voir l'application dans le navigateur

Rien n'est publié sur Internet. Depuis votre poste :

```bash
ssh -N -L 3000:127.0.0.1:3000 dev@{{ADRESSE_PUBLIQUE}} -p {{PORT_SSH}}
```

puis `http://localhost:3000`. La mise en ligne publique d'une application se
fait avec nous.

---

## Automatique

- **Sauvegarde chaque nuit**, sept copies : les dépôts et votre espace de
  travail, hors `node_modules`, `.next`, builds et images Docker. Poussez
  souvent : ce qui n'est pas dans Git peut se perdre.
- **Surveillance chaque heure** : place disque, mémoire, sauvegarde, conteneur
  en marche.

## Limites

Le serveur porte d'abord les services de la société : le conteneur leur cède
la priorité. Une compilation un peu plus lente par moments est normale. Au-delà
de {{TAILLE_GO}} Go, l'écriture échoue dans le conteneur, rien d'autre n'est touché.

## Ce que le conteneur ne voit pas — vérifié

Les données, les bases et applications en production, les sauvegardes du
serveur, sa configuration et ses réseaux internes. Une erreur dans le
conteneur, de vous ou de Claude, ne peut pas les atteindre.

---

*{{CONTACT}}*
