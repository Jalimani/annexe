# Pièges rencontrés en conditions réelles

Chacun a été trouvé par une épreuve, pas par la lecture. Chacun a coûté du
temps ou une panne. Le skill les évite ; ce fichier dit pourquoi.

## Disque

**`mkfs.ext4` perfore une image créée par `fallocate`.** Le discard par défaut
libère les blocs réservés : une image de 25 Go n'occupait plus que 138 Mo sur
l'hôte. Le plafond n'était plus garanti — l'hôte pouvait se remplir quand même.
→ `mkfs.ext4 -E nodiscard`, monter sans `discard`, et **vérifier avec
`du -B1G` que l'espace libre de l'hôte a baissé du montant réservé**.

**On dimensionne sur la pente, pas sur l'espace libre.** Le serveur avait
74 Go libres ; la messagerie grossissait de 3,7 Go/mois. Réserver 50 Go
laissait 6 mois avant l'arrêt du courrier. Mesurer la croissance de ce qui
vit déjà sur la machine (fichiers créés sur 30 et 90 jours) avant d'annoncer
une taille.

**Identifier l'hyperviseur avant de dire « chez l'hébergeur ».** Un serveur
présenté comme un VPS était en fait une VM de notre propre Proxmox, retrouvée
par l'adresse MAC de sa carte réseau. Le « il faut agrandir chez l'hébergeur »
était faux : un **second disque dédié** s'ajoute à chaud, laisse la racine intacte
(pas de swap à casser derrière la partition) et isole physiquement l'annexe.
Le disque du serveur est passé de 25 à 75 Go libres.

**Déplacer un conteneur à identités décalées** : `rsync -aHAX --numeric-ids`,
conteneur arrêté, puis comparer chemins, propriétaires et droits
(`find -printf "%p %u %g %m"`). Seul `lost+found` doit différer.

**Une partition peut déjà occuper tout le disque virtuel.** `lsblk` et
`fdisk -l` avant de promettre un agrandissement : s'il n'y a pas d'espace non
alloué, l'agrandissement se fait chez l'hébergeur, pas sur le serveur.

## Paquets

**`apt-get install docker-ce-rootless-extras` a mis à jour docker-ce en prod.**
Le démon a redémarré, deux applications en production sont tombées 2 min 04.
→ **Toujours `apt-get install -s` (simulation) d'abord**, et refuser si la
simulation touche un paquet qui fait tourner la production (docker, nginx,
exim, dovecot, postgres, php, mariadb).

**Une application qui fait `next build` au démarrage de son conteneur
transforme tout redémarrage de Docker en panne de plusieurs minutes.** À
repérer à l'inventaire (`docker logs` au démarrage) et à signaler au client.

## Cloisonnement

**Le socket Docker de l'hôte équivaut à root.** Un développeur dans le groupe
`docker` lit tout le serveur. Jamais.

**Des ACL et un compte non privilégié ne suffisent pas.** Le premier essai
laissait lisible le `.env.production` d'une application en prod. Un vrai
conteneur (`systemd-nspawn`) avec **`PrivateUsers=pick`** : root dans le
conteneur devient un identifiant sans aucun droit sur l'hôte. Vérifier
`UID Shift` dans `machinectl status`.

**`nodev,nosuid` sur le volume empêche `debootstrap`.** La protection vient
du décalage d'identités, pas des options de montage.

## Réseau

**Le DHCP de `networkd` vers le conteneur peut ne jamais aboutir.** Adresses
statiques sur un /30 dédié, fichiers `.network` préfixés `70-` pour passer
avant les modèles `80-container-*`.

**Activer `systemd-networkd` sur un serveur en `ifupdown` est sans risque
seulement si aucun `.network` ne correspond à l'interface principale.**
Vérifier, puis prouver après coup : `networkctl status <iface>` doit dire
`unmanaged`.

**Bloquer `FORWARD` ne suffit pas.** Les passerelles des réseaux Docker
(`172.18.0.1`…) et l'IP publique sont des adresses **de l'hôte** : le trafic
passe par `INPUT`, et le conteneur atteignait le nginx de production. Il faut
**deux** murs : `FORWARD` (réseaux privés interdits, Internet permis) et
`INPUT` (l'hôte entier interdit depuis l'interface du conteneur).

**UFW peut être cassé sans que personne ne le sache** (« problem running
ip6tables »). Des `ufw allow` n'appliquent alors rien, en silence. Poser les
règles dans des chaînes iptables nommées, appliquées par `ExecStartPre` du
conteneur : s'il n'a pas ses murs, il ne démarre pas.

**Les réponses du conteneur doivent passer, même vers une adresse privée.**
Un développeur qui se connecte depuis un LAN, un VPN ou Tailscale a une
adresse privée : la réponse du conteneur tombait sur l'interdiction des
réseaux internes et la connexion expirait. Invisible quand on teste depuis
une adresse publique. Règle `-i <iface> ESTABLISHED,RELATED -j ACCEPT` avant
les interdictions : elle ne laisse passer aucune connexion que le conteneur
ouvrirait lui-même. **Toujours éprouver l'entrée SSH depuis une adresse
privée ET publique.**

**Docker sur l'hôte replace ses sauts au-dessus de `FORWARD` à chaque
redémarrage.** Depuis Docker 28, il bloque lui-même l'accès direct aux
adresses de ses conteneurs depuis une autre interface : épreuve faite, rien
ne s'ouvre. Sur un Docker plus ancien, ses règles accepteraient les ports
publiés. Le mur s'accroche aussi à `DOCKER-USER`, la seule chaîne que Docker
évalue en premier et ne vide jamais.

**La table ARP ne connaît que les conteneurs qui ont parlé récemment.** Un
balayage des conteneurs de production fondé sur `ip neigh` a sauté deux
conteneurs sur une machine fraîche et a conclu « aucun voisin ». Les
adresses viennent de `docker network inspect`, et un test qui ne trouve rien
à tester alors que des conteneurs tournent est un **échec**, pas un succès.

**Une Debian minimale n'a pas `cron`.** `crontab` absent : la sauvegarde et la
veille n'étaient pas planifiées, et le script annonçait quand même son succès.
Minuteries systemd, vérifiées actives après pose.

**Une image cloud gère déjà son interface principale avec `systemd-networkd`.**
Le garde-fou « l'interface doit rester `unmanaged` » aurait arrêté la
création à tort. Le bon garde-fou : l'état de l'interface **ne change pas**,
et l'hôte sort toujours sur Internet. Fichiers `.network` de l'annexe
préfixés `05-` pour passer avant les fichiers génériques des images cloud.

**`/backup` n'existe pas partout.** Créer le dossier de sauvegarde avant de
mesurer sa place.

**Un conteneur de production sans politique de redémarrage (`no`) s'éteint au
premier redémarrage de Docker.** L'inventaire le signale comme risque.

## Scripts

**`grep -v` qui vide un fichier renvoie 1.** `grep -v … > tmp && mv tmp f`
n'exécute jamais le `mv` quand on retire la dernière ligne : le script annonce
« retiré » et rien ne l'est. `|| true` puis `mv`.

**Un contrôle qui dit « tout va bien » doit prouver qu'il sait trouver un
défaut.** Chaque veille s'éprouve dans les deux sens : seuil forcé → SOUCI,
seuil remis → OK.

**Une clé SSH collée peut être tronquée.** Valider chaque ligne avec
`ssh-keygen -lf -` avant de l'écrire.
