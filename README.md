# Annexe

**Give a development team — and their Claude — an isolated workspace on a server that already runs production, with proof that nothing done in the workspace can reach that production.**
Annexe is a Claude Code skill that inventories a Linux server, sizes the workspace from the measured disk growth, then builds a `systemd-nspawn` container with shifted user IDs, a hard-capped disk volume and fail-closed network walls, installs Docker, Node and Claude Code inside, and proves every barrier before handing over.

---

## Ce que ça fait

Un client a un serveur (VPS, VM, dédié) qui porte déjà sa production — site,
messagerie, applications. Son équipe veut y développer avec Claude. Annexe pose
**à côté** un conteneur où l'équipe a sudo, Docker, Node et Claude Code, et
qui ne voit ni les fichiers, ni les processus, ni les réseaux du serveur.

| Barrière | Mécanisme | Preuve rejouée |
|---|---|---|
| Disque | disque dédié, ou image ext4 **réellement allouée** (`-E nodiscard`) | écrire dans l'annexe ne bouge pas le disque de l'hôte |
| Identités | `PrivateUsers=pick` | `UID Shift` non nul : root du conteneur n'a aucun droit sur l'hôte |
| Réseau | chaînes `FORWARD` + `INPUT` dédiées, posées en `ExecStartPre` | hôte, passerelles Docker, IP publique, LAN, VPN injoignables ; Internet joignable ; murs reposés seuls au redémarrage |
| Ressources | `MemoryMax`, `CPUWeight=20`, `IOWeight=20` | la production garde la priorité |

## Prérequis

- Debian 12 ou Ubuntu 22.04+ avec systemd ≥ 250, accès root par SSH.
- De l'espace disque mesuré par l'inventaire (le skill refuse de dimensionner
  sur l'espace libre seul).
- Côté équipe : un compte Claude (Pro, Team ou Enterprise) pour `claude /login`.

## Installation dans Claude Code

```
/plugin marketplace add <compte>/annexe
/plugin install annexe@annexe
```

Puis demande à Claude, par exemple : « Prépare une annexe de développement de
50 Go pour l'équipe de la société X sur leur serveur ». Le skill commence
toujours par un inventaire en lecture seule et te présente la taille et le
préavis avant d'écrire quoi que ce soit.

## Ce qu'il ne fait jamais sans ton accord

Publier une application sur Internet, agrandir un disque chez l'hébergeur,
modifier une règle de pare-feu existante, réparer la production, supprimer les
données d'une annexe retirée.

## Exploitation

```
annexe <nom> appareil ajouter <appareil> "<clé publique>"
annexe <nom> appareil retirer <appareil>
annexe <nom> etat | veille | sauvegarde | eprouver
annexe <nom> retirer --simuler | --faire
```

## État

Version 0.1.0, éprouvée de deux façons :

- **Création complète sur une Debian 12 vierge** (VM cloud, 2 cœurs, 3 Go),
  avec une fausse production en place (nginx et deux conteneurs Docker) :
  `creer.sh` de bout en bout puis **29/29 épreuves**, code 0. Entrée SSH
  éprouvée depuis une adresse privée, retour arrière réel comparé à l'état
  initial (aucune règle restante, `fstab` et réseau identiques), mode disque
  dédié et ses refus (disque système, disque déjà formaté).
- **Sur un serveur de production réel** (messagerie et deux applications
  Docker) : 29/29, entrée SSH depuis Internet.

Chaque défaut trouvé par ces épreuves est corrigé et consigné.

Les pièges rencontrés, et ce que chacun a coûté : [`skills/annexe/references/pieges.md`](skills/annexe/references/pieges.md).

## Licence

MIT
