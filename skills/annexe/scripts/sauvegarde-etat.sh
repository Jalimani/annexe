#!/bin/bash
# Photographie de la machine AVANT toute ecriture. Lecture seule sur le systeme.
. "$(dirname "$0")/commun.sh"
D=/root/avant-annexe-$NOM-$(date +%Y%m%d-%H%M%S)
mkdir -p "$D"
for f in /etc/fstab /etc/passwd /etc/group /etc/subuid /etc/subgid; do [ -e "$f" ] && cp -a "$f" "$D/"; done
crontab -l > "$D/crontab.txt" 2>/dev/null || true
iptables-save > "$D/iptables.rules" 2>/dev/null || true
ip6tables-save > "$D/ip6tables.rules" 2>/dev/null || true
nft list ruleset > "$D/nftables.txt" 2>/dev/null || true
dpkg -l > "$D/paquets.txt"
systemctl list-units --type=service --state=running --no-legend > "$D/services.txt"
df -h > "$D/disque.txt"
ls -1 /etc/systemd/network/ > "$D/networkd.txt" 2>/dev/null || true
systemctl is-enabled systemd-networkd > "$D/networkd-etat.txt" 2>&1 || true
echo "$D" > /root/annexe-$NOM-etat-initial.txt
echo "etat initial : $D"; ls -1 "$D" | sed 's/^/  /'
