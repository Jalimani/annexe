#!/bin/bash
# Conteneur systemd-nspawn a identites decalees, limites de ressources, nom propre.
. "$(dirname "$0")/commun.sh"
etape "outils"
"$ICI/installer-sans-risque.sh" systemd-container debootstrap
findmnt -M "$MONT" >/dev/null || { echo "REFUS : $MONT non monte (lancer creer-volume.sh)" >&2; exit 1; }
[ -e "$RACINE/etc/debian_version" ] && { echo "REFUS : un conteneur existe deja dans $RACINE" >&2; exit 1; }

etape "systeme Debian $DEBIAN (quelques minutes)"
mkdir -p "$RACINE"
debootstrap --variant=minbase \
  --include=systemd,systemd-sysv,dbus,openssh-server,ca-certificates,curl,wget,git,sudo,locales,procps,less,nano,gnupg,iproute2,iputils-ping,python3,build-essential,htop,tmux,jq,unzip,ripgrep \
  "$DEBIAN" "$RACINE" http://deb.debian.org/debian >/dev/null
echo "  $(cat "$RACINE/etc/debian_version")"
# debootstrap recopie le nom de l'hote : l'equipe croirait etre sur le serveur
echo "$NOM" > "$RACINE/etc/hostname"
printf "127.0.0.1 localhost\n127.0.1.1 %s\n" "$NOM" > "$RACINE/etc/hosts"
printf "nameserver 1.1.1.1\nnameserver 9.9.9.9\noptions timeout:2 attempts:2\n" > "$RACINE/etc/resolv.conf.annexe"
rm -f "$RACINE/etc/resolv.conf"; mv "$RACINE/etc/resolv.conf.annexe" "$RACINE/etc/resolv.conf"
ln -sf /lib/systemd/system/systemd-networkd.service "$RACINE/etc/systemd/system/multi-user.target.wants/systemd-networkd.service"

etape "machine $NOM"
mkdir -p /var/lib/machines /etc/systemd/nspawn
ln -sfn "$RACINE" "/var/lib/machines/$NOM"
cat > "/etc/systemd/nspawn/$NOM.nspawn" <<CONF
# Annexe $NOM pour $CLIENT. Genere par annexe/creer-conteneur.sh le $(date +%F).
[Exec]
Boot=yes
Hostname=$NOM
# Identites decalees : root du conteneur n'a aucun droit sur l'hote.
PrivateUsers=pick
LinkJournal=no
# runc (Docker) cree un trousseau de session par conteneur.
SystemCallFilter=add_key keyctl request_key

[Files]
PrivateUsersOwnership=chown

[Network]
Private=yes
VirtualEthernet=yes
Port=tcp:$PORT_SSH:22
CONF

etape "ressources (la production passe devant)"
mkdir -p "/etc/systemd/system/systemd-nspawn@$NOM.service.d"
cat > "/etc/systemd/system/systemd-nspawn@$NOM.service.d/limites.conf" <<CONF
[Service]
MemoryHigh=$MEM_HIGH
MemoryMax=$MEM_MAX
MemorySwapMax=1G
CPUWeight=20
CPUQuota=$CPU_QUOTA
IOWeight=20
TasksMax=4096
CONF
for s in $SERVICES_PRIORITAIRES; do
  systemctl cat "$s.service" >/dev/null 2>&1 || continue
  mkdir -p "/etc/systemd/system/$s.service.d"
  printf "[Service]\nCPUWeight=200\nIOWeight=200\n" > "/etc/systemd/system/$s.service.d/annexe-priorite.conf"
  echo "  $s : prioritaire"
done
systemctl daemon-reload
echo "  conteneur pret (demarrage apres reseau.sh et murs.sh)"
