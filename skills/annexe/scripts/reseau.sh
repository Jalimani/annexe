#!/bin/bash
# Lien /30 statique hote <-> conteneur, NAT sortant par systemd-networkd.
. "$(dirname "$0")/commun.sh"
principale=$(ip route show default | awk '{print $5; exit}')
etape "garde-fou : l'interface $principale ne doit pas changer d'etat"
etat_avant=$(systemctl is-active -q systemd-networkd && networkctl status "$principale" 2>/dev/null | awk -F': ' '/State:/ {print $2; exit}' || echo "hors networkd")
echo "  avant : $etat_avant"
# networkd deja actif (images cloud) : il gere deja $principale, rien a craindre de son activation
systemctl is-active -q systemd-networkd || risque=$(grep -lE "^Name=(\*|$principale|en\*|eth\*)\$" /usr/lib/systemd/network/*.network /etc/systemd/network/*.network 2>/dev/null || true)
[ -z "${risque:-}" ] || { echo "REFUS : ces fichiers prendraient $principale : $risque" >&2; exit 1; }
ip -4 -o addr | grep -q " $RESEAU\." && ! ip -4 -o addr show "$IFACE" 2>/dev/null | grep -q "$IP_HOTE" && { echo "REFUS : $RESEAU.0/30 deja utilise" >&2; exit 1; }
echo "  aucun .network ne vise $principale"

cat > "/etc/systemd/network/05-annexe-$NOM.network" <<CONF
# Cote hote de l'annexe $NOM. Prefixe 05 : passe avant tout fichier generique
# (images cloud : 10-netplan-*, 50-cloud-init) et avant 80-container-ve.
[Match]
Name=$IFACE
Driver=veth

[Network]
Address=$IP_HOTE/30
IPMasquerade=ipv4
IPv4Forwarding=yes
ConfigureWithoutCarrier=yes
LinkLocalAddressing=no
CONF
mkdir -p "$RACINE/etc/systemd/network"
cat > "$RACINE/etc/systemd/network/05-annexe.network" <<CONF
[Match]
Name=host0

[Network]
Address=$IP_CONT/30
Gateway=$IP_HOTE
DNS=1.1.1.1
DNS=9.9.9.9
LinkLocalAddressing=no
CONF
# meme proprietaire que la racine : valable avant ET apres le decalage d identites
chown --reference="$RACINE" "$RACINE/etc/systemd/network" "$RACINE/etc/systemd/network/05-annexe.network"
systemctl enable --now systemd-networkd >/dev/null 2>&1
networkctl reload
sleep 2
etape "preuve"
etat=$(networkctl status "$principale" 2>/dev/null | awk -F': ' '/State:/ {print $2; exit}')
echo "  apres : $etat"
case "$etat_avant" in
  "hors networkd") case "$etat" in *unmanaged*) echo "  OK : networkd n'a pas pris $principale" ;; *) echo "ALERTE : networkd a pris $principale — restaurer depuis l'etat initial" >&2; exit 1 ;; esac ;;
  *) [ "$etat" = "$etat_avant" ] && echo "  OK : etat inchange" || { echo "ALERTE : $principale est passee de '$etat_avant' a '$etat'" >&2; exit 1; } ;;
esac
ping -c1 -W3 1.1.1.1 >/dev/null 2>&1 && echo "  l'hote sort toujours sur Internet" || { echo "ALERTE : l'hote a perdu Internet" >&2; exit 1; }
