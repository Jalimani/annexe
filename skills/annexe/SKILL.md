---
name: annexe
description: Pose sur un serveur Linux existant (VPS, VM, dédié Debian/Ubuntu) une annexe de développement isolée pour une équipe qui code avec Claude — conteneur systemd-nspawn à identités décalées, volume à plafond physique, murs réseau fail-closed, Docker, Node et Claude Code dedans, accès SSH par clés, sauvegarde et veille — sans pouvoir toucher à la production déjà en place sur la machine. À utiliser quand un client demande « un espace sur le serveur pour développer », « un conteneur pour mon équipe », « déposer notre application », « travailler avec Claude sur notre VPS », ou pour gérer une annexe existante (ajouter/retirer un appareil, état, épreuves, retrait).
---

# Annexe

Une annexe, c'est un bâtiment qu'on construit **à côté** du principal sans
toucher au principal. Ici : un conteneur de développement sur un serveur qui
porte déjà une production, avec la garantie — prouvée, pas promise — qu'aucune
action dans l'annexe, humaine ou d'un agent, n'atteint la production.

Tout a été joué en réel. `references/pieges.md` dit ce que chaque règle a coûté.
**Lis-le avant la première installation.**

## Règles non négociables

1. **Inventaire avant toute écriture**, en lecture seule.
2. **La taille se déduit de la pente**, pas de l'espace libre. Annoncer le
   préavis de l'hôte en mois ; sous 6 mois, faire valider ou agrandir d'abord.
3. **Aucune installation sans simulation** : `installer-sans-risque.sh` refuse
   si un paquet de la production serait installé ou mis à jour.
4. **Jamais le socket Docker de l'hôte** à l'équipe : Docker vit dans le conteneur.
5. **Trois barrières prouvées** : volume réellement alloué, `UID Shift` non nul,
   murs `FORWARD` **et** `INPUT`.
6. **Fail-closed** : le conteneur ne démarre pas sans ses murs.
7. **Rien n'est livré sans `eprouver.sh` à 0 échec**, plus l'entrée SSH testée
   depuis l'extérieur.
8. **Livré fermé** : zéro clé. L'équipe envoie une clé **publique** par appareil.

## Hors du skill sans le go explicite du responsable

Publier une application sur Internet (DNS, proxy de la production, certificat) ·
agrandir le disque chez l'hébergeur · modifier une règle de pare-feu existante
(le skill **ajoute** des chaînes nommées) · réparer ce qu'il trouve cassé en
production (il le **signale**) · supprimer l'image disque d'une annexe retirée.

## Déroulé

Les scripts tournent **en root sur le serveur**. Copie le dossier `scripts/`
(par exemple dans `/root/annexe/`), puis :

1. **Inventaire** — `./inventaire.sh [taille_voulue_go]`
   Machine, disque et espace non alloué, croissance sur 30/90 j, production en
   place, ports, réseaux privés utilisés, gestionnaire de l'interface
   principale, **état réel** du pare-feu (UFW peut être en panne en silence),
   taille conseillée et préavis. Présente la conclusion au responsable.
2. **Volume** — si l'hyperviseur appartient au client ou à toi (retrouver la
   VM par la MAC que donne l'inventaire), **ajoute un disque vierge dédié** et
   mets `DISQUE=/dev/sdX` : isolation physique, racine intacte. Sinon, image
   sur la racine, dimensionnée sur la pente.
3. **Configuration** — `cp annexe.conf.exemple annexe.conf`, remplir avec les
   valeurs de l'inventaire (`TAILLE_GO`, `RESEAU` libre, `PENTE_INITIALE`,
   `SERVICES_PRIORITAIRES`, `VERIFS_PROD`).
4. **Création** — `./creer.sh` enchaîne et s'arrête à la première erreur :
   `sauvegarde-etat` → `creer-volume` → `creer-conteneur` → `reseau` → `murs`
   → `outillage` → `installer-outils-hote` → `eprouver`.
   Chaque étape porte sa propre preuve et refuse si une condition manque.
5. **Entrée SSH depuis l'extérieur** — depuis ton poste, avec une clé jetable
   ajoutée par `annexe <nom> appareil ajouter`, puis retirée.
6. **Passation** — `./remplir-modele.sh ../modeles/CLAUDE.md` : à déposer à la
   racine du premier dépôt (il arrive au Claude de l'équipe au premier clone).
   `./remplir-modele.sh ../modeles/fiche-client.md` : pour le responsable.
   Aucun secret dans l'un ni l'autre.

## Exploitation (après installation)

```
annexe <nom> appareil liste | ajouter <appareil> "<clé publique>" | retirer <appareil>
annexe <nom> etat          # dernier relevé de la veille
annexe <nom> veille        # relevé immédiat
annexe <nom> sauvegarde
annexe <nom> eprouver      # rejoue toutes les preuves (redémarre le conteneur)
annexe <nom> retirer --simuler | --faire
```

Planifié par `installer-outils-hote.sh` : sauvegarde 03:45 (rétention par
nombre), veille chaque heure (préavis mesuré, conteneur, murs présents,
sauvegarde, plafond mémoire), alerte ntfy si `NTFY_URL`.

## Côté équipe

Chacun se connecte en `ssh dev@<adresse> -p <port>`, lance `claude` et fait
`/login` avec **son propre compte Claude** (Pro, Team, Enterprise). Claude Code
travaille alors dans le conteneur, avec sudo et Docker, sans rien voir du
serveur. L'application web Claude.ai ne peut pas joindre le serveur : c'est
Claude Code qui fait le travail.

## Retour arrière

`annexe <nom> retirer --simuler` d'abord, puis `--faire` : arrêt, murs,
configuration, réseau, tâches planifiées, montage, fstab, et `systemd-networkd`
s'il était inactif avant. **L'image disque et les sauvegardes sont conservées.**
