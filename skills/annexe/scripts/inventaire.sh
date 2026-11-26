#!/bin/bash
# atelier-vps — inventaire en LECTURE SEULE. N'ecrit rien, n'installe rien.
# Usage : inventaire.sh [taille_voulue_go]
# Sortie : l'etat de la machine et une proposition de taille avec son preavis.
set -u
VOULU=${1:-0}
LANG=C

titre() { printf "\n=== %s ===\n" "$1"; }
ok()    { printf "  %-34s %s\n" "$1" "$2"; }

titre "Machine"
ok "systeme" "$(. /etc/os-release; echo "$PRETTY_NAME")"
ok "virtualisation" "$(systemd-detect-virt 2>/dev/null || echo inconnue)"
ok "coeurs" "$(nproc)"
ok "memoire totale / disponible" "$(free -m | awk '/^Mem/ {printf "%d Mo / %d Mo", $2, $7}')"
for c in pct lxc-create systemd-nspawn debootstrap docker; do ok "outil $c" "$(command -v $c >/dev/null && echo present || echo absent)"; done

titre "Disque"
racine=$(findmnt -n -o SOURCE /)
ok "racine" "$racine ($(findmnt -n -o FSTYPE /))"
df -B1G / | awk 'NR==2 {printf "  %-34s %s Go total, %s Go utilises, %s Go libres\n", "occupation", $2, $3, $4}'
disque=$(lsblk -no PKNAME "$racine" 2>/dev/null | head -1)
if [ -n "$disque" ]; then
  t_disque=$(lsblk -bno SIZE "/dev/$disque" | head -1)
  t_parts=$(lsblk -bno SIZE,TYPE "/dev/$disque" | awk '$2=="part" {s+=$1} END {printf "%.0f", s}')
  ok "disque $disque" "$((t_disque/1073741824)) Go, non alloue : $(( (t_disque - t_parts) / 1073741824 )) Go"
fi
vierges=$(lsblk -dpno NAME,SIZE,TYPE | awk '$3=="disk"' | while read -r d t _; do
  [ "$(lsblk -no NAME "$d" | wc -l)" = 1 ] && [ -z "$(blkid -o value -s TYPE "$d" 2>/dev/null)" ] && ! findmnt -S "$d" >/dev/null && echo "$d ($t)"
done | paste -sd' ' -)
ok "disques vierges" "${vierges:-aucun}"
command -v pvs >/dev/null && [ -n "$(pvs --noheadings 2>/dev/null)" ] && ok "LVM" "present ($(vgs --noheadings -o vg_free 2>/dev/null | tr -d ' ') libres)" || ok "LVM" "absent"

titre "Atelier deja present ?"
images=$(losetup -n -O BACK-FILE 2>/dev/null | grep -v '^$' | sort -u)
if [ -n "$images" ]; then
  for i in $images; do ok "image attachee" "$i ($(du -B1G "$i" 2>/dev/null | cut -f1) Go reserves)"; done
  ok "" ">>> ces images ne sont PAS comptees comme croissance"
else
  ok "image attachee" "aucune"
fi
command -v machinectl >/dev/null && machinectl list --no-legend 2>/dev/null | awk '{printf "  %-34s %s\n", "conteneur nspawn", $1}'

titre "Ce qui grossit (fichiers crees sur 30 et 90 jours)"
# on ne mesure que la racine : un autre systeme de fichiers (volume d'atelier,
# montage reseau) n'est pas de la croissance du disque de l'hote
exclus=$(printf "%s\n" $images | sed 's/^/! -path /' | paste -sd' ')
tot30=0
for d in $(for c in /home/* /var/lib/* /srv/* /opt/*; do
             [ -e "$c" ] || continue
             [ "$(stat -f -c %i "$c" 2>/dev/null)" = "$(stat -f -c %i / 2>/dev/null)" ] || continue
             [ -d "$c" ] || continue
             printf "%s\t%s\n" "$(du -xs "$c" 2>/dev/null | cut -f1)" "$c"
           done | sort -rn | head -6 | cut -f2); do
  g30=$(find "$d" -xdev -type f -newermt "-30 days" $exclus -printf "%s\n" 2>/dev/null | awk '{s+=$1} END {printf "%.2f", s/1073741824}')
  g90=$(find "$d" -xdev -type f -newermt "-90 days" $exclus -printf "%s\n" 2>/dev/null | awk '{s+=$1} END {printf "%.2f", s/1073741824}')
  printf "  %-34s %6s Go | +%s Go/30 j | +%s Go/90 j\n" "$d" "$(du -xs -B1G "$d" 2>/dev/null | cut -f1)" "$g30" "$g90"
  tot30=$(awk -v a="$tot30" -v b="$g30" 'BEGIN {printf "%.2f", a+b}')
done
ok "croissance estimee" "$tot30 Go/mois (majorant : des fichiers recrees comptent)"

titre "Production en place"
for s in nginx apache2 exim4 postfix dovecot mariadb mysql postgresql php*-fpm docker; do
  systemctl list-units --type=service --state=running --no-legend 2>/dev/null | grep -qE "^ *${s}[.@ ]" && ok "service" "$s"
done
command -v docker >/dev/null && docker ps --format '  conteneur                          {{.Names}} ({{.Status}})' 2>/dev/null
if command -v docker >/dev/null; then
  for n in $(docker ps -a --format '{{.Names}}' 2>/dev/null); do
    pol=$(docker container inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$n" 2>/dev/null)
    [ "$pol" = "no" ] && ok "  RISQUE" "$n ne redemarre pas seul (politique 'no') : un redemarrage de Docker l'eteint"
  done
fi
ok "ports sur 127.0.0.1" "$(ss -tlnH 2>/dev/null | awk '$4 ~ /^127\./ {split($4,a,":"); print a[2]}' | sort -nu | paste -sd' ')"
ok "ports publics" "$(ss -tlnH 2>/dev/null | awk '$4 ~ /^(0\.0\.0\.0|\*|\[::\])/ {n=split($4,a,":"); print a[n]}' | sort -nu | paste -sd' ')"

titre "Reseau"
iface=$(ip route show default 2>/dev/null | awk '{print $5; exit}')
ok "interface principale" "$iface (MAC $(cat /sys/class/net/$iface/address 2>/dev/null))"
ok "" "si l'hyperviseur vous appartient, retrouver la VM par cette MAC : un disque dedie (DISQUE=) vaut mieux qu'une image"
if command -v networkctl >/dev/null && systemctl is-active -q systemd-networkd; then
  ok "  geree par" "systemd-networkd ($(networkctl status "$iface" 2>/dev/null | awk -F': ' '/State:/ {print $2; exit}'))"
else
  ok "  geree par" "pas networkd (ifupdown / NetworkManager / cloud-init)"
fi
if ls /usr/lib/systemd/network/*.network /etc/systemd/network/*.network >/dev/null 2>&1; then
  risque=$(grep -lE "^Name=(\*|${iface}|en\*|eth\*)$" /usr/lib/systemd/network/*.network /etc/systemd/network/*.network 2>/dev/null | paste -sd' ')
  ok "  .network visant $iface" "${risque:-aucun (activer networkd est sans risque)}"
fi
ok "reseaux prives utilises" "$(ip -4 -o addr 2>/dev/null | awk '{print $4}' | grep -E '^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.|100\.)' | paste -sd' ')"
libre="aucun candidat libre"
for n in 77 78 79 87 97; do
  ip -4 -o addr | grep -q " 10\.$n\.0\." || { libre="10.$n.0.0/30"; break; }
done
ok "reseau propose pour l atelier" "$libre"

titre "Pare-feu (etat REEL)"
ok "politique INPUT / FORWARD" "$(iptables -S INPUT 2>/dev/null | awk '/^-P/ {print $3}') / $(iptables -S FORWARD 2>/dev/null | awk '/^-P/ {print $3}')"
if command -v ufw >/dev/null; then
  u=$(ufw status 2>&1 | head -1)
  case "$u" in *ERROR*|*problem*) ok "UFW" "EN PANNE : $u (ses regles ne s appliquent plus)" ;; *) ok "UFW" "$u" ;; esac
fi
for t in fail2ban crowdsec tailscaled wg-quick@wg0; do systemctl is-active -q "$t" 2>/dev/null && ok "actif" "$t"; done

titre "Proposition"
libre_go=$(df -B1G / | awk 'NR==2 {print $4}')
pente=$(awk -v t="$tot30" 'BEGIN {print (t<0.5)?0.5:t}')
marge_mois=9
taille=$(awk -v l="$libre_go" -v p="$pente" -v m="$marge_mois" 'BEGIN {t=int(l - p*m); if (t<10) t=0; print t}')
ok "taille max conseillee" "${taille} Go (garde ${marge_mois} mois de croissance a l hote)"
if [ -n "$images" ]; then
  preavis=$(awk -v l="$libre_go" -v p="$pente" 'BEGIN {printf "%.1f", l/p}')
  ok "preavis actuel de l hote" "${libre_go} Go libres, soit ${preavis} mois"
fi
if [ "$VOULU" -gt 0 ]; then
  reste=$((libre_go - VOULU))
  preavis=$(awk -v r="$reste" -v p="$pente" 'BEGIN {printf "%.1f", r/p}')
  ok "si ${VOULU} Go" "il reste ${reste} Go a l hote, soit ${preavis} mois"
  awk -v pv="$preavis" 'BEGIN {exit !(pv < 6)}' && ok "" ">>> MOINS DE 6 MOIS : faire valider ou agrandir le disque d abord"
fi
exit 0
