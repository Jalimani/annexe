# Atelier de développement — {{CLIENT}}

Tu travailles dans un **conteneur isolé** (`{{NOM}}`). Il tourne sur un
serveur qui porte des services de la société en
production. Tu n'as **aucun accès** à ce serveur : ni à ses fichiers, ni à
ses processus, ni à ses réseaux internes. C'est construit ainsi, et vérifié.

Dans le conteneur, en revanche, tu as les pleins pouvoirs : `sudo` sans mot de
passe, Docker, Node 22, Git. Sers-t'en librement, il est fait pour ça.

---

## Ce que tu peux faire

- installer ce dont l'application a besoin (`sudo apt install …`, `npm …`) ;
- faire tourner l'application et ses services avec `docker compose` ;
- créer des dépôts : `nouveau-depot <nom>` ;
- tout casser et recommencer **dans le conteneur** : il est sauvegardé chaque
  nuit et ne peut rien abîmer d'autre.

## Ce qui est bloqué, et qu'il ne faut pas chercher à contourner

- **Le serveur hôte et ses réseaux internes** : toute tentative de joindre une
  adresse privée (10.x, 172.16-31.x, 192.168.x, 100.64-127.x) est refusée.
  C'est voulu. Si une commande échoue avec « admin prohibited », c'est ce mur.
- **Internet entrant** : rien n'est publié. Pour voir l'application depuis un
  poste, passe par un tunnel SSH (voir plus bas). La mise en ligne publique
  d'une application se fait **avec l'administrateur**, jamais depuis ici.

## Interdits de méthode

1. **Aucun secret en clair** dans un fichier suivi par Git, un message de
   commit ou un journal. Les valeurs vont dans un `.env` ignoré par Git ; le
   dépôt ne contient qu'un `.env.example` sans valeur réelle.
2. **Aucune donnée réelle de la société** comme jeu d'essai (fichiers clients,
   courriels, export de base de production). Fabrique des données fictives.
3. **Pas de `rm -rf` à l'aveugle**, même dans le conteneur : regarde avant.
4. **Pousse souvent.** La sauvegarde nocturne prend `/srv/depots` et
   `/home/dev`, mais pas `node_modules`, `.next`, `dist`, `build` ni les
   images Docker. Ce qui n'est pas poussé dans Git peut se perdre.

---

## Les limites

| Ressource | Limite | Ce qui se passe au-delà |
|---|---|---|
| Disque | {{TAILLE_GO}} Go | l'écriture échoue dans le conteneur, rien d'autre n'est touché |
| Mémoire | {{MEM_MAX}} | le processus le plus gourmand est arrêté |
| Processeur | priorité basse | les compilations ralentissent quand la production travaille — normal |

Place qui reste : `df -h /`. Pour en récupérer :
`docker system prune -a` et la suppression des `node_modules` inutiles.

---

## Travailler avec Claude

Claude Code est installé dans le conteneur. Chaque membre de l'équipe l'utilise
avec **son propre compte Claude** (votre abonnement Team) :

```bash
ssh dev@{{ADRESSE_PUBLIQUE}} -p {{PORT_SSH}}
cd /home/dev/<projet>
claude
```

À la première ouverture, tape `/login` : Claude affiche une adresse à ouvrir
dans le navigateur de ton poste, tu te connectes avec ton compte Team, et tu
recolles le code dans le terminal. La connexion est ensuite mémorisée.

Ce fichier `CLAUDE.md` est lu automatiquement par Claude à chaque session dans
ce dépôt : **laisse-le en place**, et ajoute en dessous les règles propres à
votre application (stack, commandes de test, conventions).

---

## Au quotidien

```bash
# récupérer le code sur un poste
git clone ssh://dev@{{ADRESSE_PUBLIQUE}}:{{PORT_SSH}}/srv/depots/application.git

# voir l'application dans le navigateur du poste (laisser tourner)
ssh -N -L 3000:127.0.0.1:3000 dev@{{ADRESSE_PUBLIQUE}} -p {{PORT_SSH}}
#   puis http://localhost:3000

# lancer l'application dans le conteneur
docker compose up -d
docker compose logs -f --tail 100
```

Place systématiquement un `.gitignore` qui exclut au minimum `node_modules/`,
`.next/`, `dist/`, `build/`, `.env` et `*.log`.

---

## En cas de doute

Si une action semble demander un accès hors du conteneur, **arrête-toi et
demande** à {{CONTACT}}. Le blocage est volontaire ;
le contourner n'est jamais la solution.
