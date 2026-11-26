#!/bin/bash
# Installe les murs reseau de l'annexe, les branche en ExecStartPre (fail-closed),
# puis demarre le conteneur.
. "$(dirname "$0")/commun.sh"
M=/usr/local/sbin/annexe-$NOM-murs
cat > "$M" <<CONF
#!/bin/bash
# Murs reseau de l'annexe $NOM. Lance AVANT le conteneur : s'il echoue, le
# conteneur ne demarre pas.
# FORWARD : Internet permis, tout reseau prive interdit (production, LAN, VPN).
# INPUT   : l'hote entier interdit depuis le conteneur, quelle que soit
#           l'adresse visee (passerelles docker, IP publique...).
set -eu
IF=$IFACE; C=$IP_CONT; T=$CHAINE
for t in "\$T" "\$T-IN"; do iptables -N "\$t" 2>/dev/null || iptables -F "\$t"; done
while iptables -D FORWARD -j "\$T" 2>/dev/null; do :; done
while iptables -D INPUT -i "\$IF" -j "\$T-IN" 2>/dev/null; do :; done
iptables -A "\$T" -o "\$IF" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT -m comment --comment "annexe $NOM: retour"
# REPONSES du conteneur aux connexions qu'on lui a ouvertes (SSH depuis un LAN, un VPN,
# Tailscale : adresses privees). Sans cette regle, la reponse tombe sur l'interdiction
# des reseaux internes. Ne laisse passer aucune connexion que le conteneur ouvrirait.
iptables -A "\$T" -i "\$IF" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT -m comment --comment "annexe $NOM: reponses"
iptables -A "\$T" -o "\$IF" -d "\$C" -p tcp --dport 22 -j ACCEPT -m comment --comment "annexe $NOM: SSH entrant"
for r in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10 169.254.0.0/16 127.0.0.0/8; do
  iptables -A "\$T" -i "\$IF" -d "\$r" -j REJECT --reject-with icmp-admin-prohibited -m comment --comment "annexe $NOM: reseaux internes"
done
iptables -A "\$T" -i "\$IF" -j ACCEPT -m comment --comment "annexe $NOM: Internet"
iptables -A "\$T" -o "\$IF" -j REJECT -m comment --comment "annexe $NOM: rien d autre n entre"
iptables -I FORWARD 1 -j "\$T"
# Si Docker tourne sur l'hote, il replace ses propres sauts AU-DESSUS de FORWARD a
# chaque redemarrage, et sa chaine accepte les ports publies de ses conteneurs
# depuis n'importe quelle interface. DOCKER-USER est la seule chaine qu'il evalue
# en premier et ne vide jamais : on s'y accroche aussi.
if command -v dockerd >/dev/null 2>&1; then
  iptables -N DOCKER-USER 2>/dev/null || true
  while iptables -D DOCKER-USER -j "\$T" 2>/dev/null; do :; done
  iptables -I DOCKER-USER 1 -j "\$T"
fi
iptables -A "\$T-IN" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
iptables -A "\$T-IN" -j REJECT --reject-with icmp-admin-prohibited -m comment --comment "annexe $NOM: hote interdit"
iptables -I INPUT 1 -i "\$IF" -j "\$T-IN"
ip6tables -N "\$T"6 2>/dev/null || ip6tables -F "\$T"6
while ip6tables -D FORWARD -j "\$T"6 2>/dev/null; do :; done
while ip6tables -D INPUT -i "\$IF" -j "\$T"6 2>/dev/null; do :; done
ip6tables -A "\$T"6 -i "\$IF" -j DROP
ip6tables -A "\$T"6 -o "\$IF" -j DROP
ip6tables -I FORWARD 1 -j "\$T"6
ip6tables -I INPUT 1 -i "\$IF" -j "\$T"6
CONF
chmod 700 "$M"
bash -n "$M"
mkdir -p "/etc/systemd/system/systemd-nspawn@$NOM.service.d"
printf "[Service]\n# Le conteneur ne demarre jamais sans ses murs.\nExecStartPre=%s\n" "$M" > "/etc/systemd/system/systemd-nspawn@$NOM.service.d/murs.conf"
systemctl daemon-reload
systemctl enable "systemd-nspawn@$NOM.service" >/dev/null 2>&1
etape "demarrage"
systemctl restart "systemd-nspawn@$NOM.service"
for i in $(seq 1 40); do [ "$(machinectl show "$NOM" -p State --value 2>/dev/null)" = running ] && break; sleep 3; done
sleep 6
etat=$(machinectl show "$NOM" -p State --value 2>/dev/null || echo absent)
echo "  conteneur : $etat"
[ "$etat" = running ] || { journalctl -u "systemd-nspawn@$NOM" -n 20 --no-pager >&2; exit 1; }
decalage=$(machinectl status "$NOM" 2>/dev/null | awk -F': ' '/UID Shift/ {print $2}')
echo "  UID Shift : ${decalage:-ABSENT}"
[ -n "$decalage" ] && [ "$decalage" != 0 ] || { echo "ECHEC : identites non decalees" >&2; exit 1; }
echo "  regles : $(iptables -S "$CHAINE" | grep -c '^-A') FORWARD, $(iptables -S "$CHAINE-IN" | grep -c '^-A') INPUT"
