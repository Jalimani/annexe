#!/bin/bash
# Rejoue toutes les preuves. Rien n'est declare livre sans cette sortie a 0 echec.
. "$(dirname "$0")/commun.sh"
ok=0; ko=0
r() { if [ "$1" = 0 ]; then ok=$((ok+1)); printf "  ok     %s\n" "$2"; else ko=$((ko+1)); printf "  ECHEC  %s\n" "$2"; fi; }
etape "1. volume"
if [ -n "${DISQUE:-}" ]; then
  [ "$(findmnt -n -o SOURCE "$MONT")" = "$DISQUE" ]; r $? "volume sur disque dedie $DISQUE"
else
  a=$(du -B1G "$IMAGE" | cut -f1); [ "$a" -ge "$((TAILLE_GO-1))" ]; r $? "image reellement allouee : $a Go"
fi
h1=$(df -B1G / | awk 'NR==2{print $4}')
dans "dd if=/dev/zero of=/root/.pave bs=1M count=2048 status=none; sync"
h2=$(df -B1G / | awk 'NR==2{print $4}'); dans "rm -f /root/.pave"
[ "$((h1-h2))" -le 0 ]; r $? "2 Go ecrits dans l'annexe : hote $h1 -> $h2 Go"
etape "2. identites et visibilite"
u=$(machinectl status "$NOM" | awk -F': ' '/UID Shift/{print $2}'); [ -n "$u" ] && [ "$u" != 0 ]; r $? "UID Shift : ${u:-absent}"
pc=$(dans "ps -e --no-headers | wc -l"); ph=$(ps -e --no-headers | wc -l); [ "$pc" -lt "$((ph/2))" ]; r $? "processus visibles : $pc (hote : $ph)"
for d in $(ls /home); do dans "test -e /home/$d" && [ "$d" != dev ] && { r 1 "/home/$d de l'hote visible"; }; done; r 0 "aucun /home de l'hote visible"
etape "3. murs reseau (depuis le conteneur)"
dans "curl -s -o /dev/null -m 10 https://deb.debian.org/"; r $? "Internet joignable"
dans "curl -s -o /dev/null -m 10 https://api.anthropic.com/"; r $? "API Anthropic joignable"
cibles="$(ip -4 -o addr | awk '{split($4,a,"/"); print a[1]}' | grep -v '^127\.') 192.168.1.1"
for c in $cibles; do
  # une adresse qui existe aussi DANS le conteneur (son propre docker0 en 172.17.0.1)
  # n'est pas l'hote : la route y est locale, le test ne prouverait rien
  dans "ip route get $c 2>/dev/null | grep -q '^local'" && { printf "  --     %s est locale au conteneur (son docker0), ignoree\n" "$c"; continue; }
  dans "curl -s -o /dev/null -m 4 http://$c/ || timeout 4 bash -c '</dev/tcp/$c/22'" 2>/dev/null; [ $? != 0 ]; r $? "hote / reseau interne $c injoignable"
done
# les CONTENEURS de production (pas seulement leurs passerelles)
# adresses donnees par Docker (la table ARP seule ne connait que les conteneurs qui ont parle recemment)
voisins=$( { command -v docker >/dev/null && for n in $(docker network ls -q 2>/dev/null); do
               docker network inspect -f '{{range .Containers}}{{.IPv4Address}} {{end}}' "$n" 2>/dev/null; done | tr ' ' '\n' | cut -d/ -f1
             for b in $(ip -br link | awk '/^br-|^docker0/ {print $1}'); do ip -4 neigh show dev "$b" | awk '{print $1}'; done; } | grep -E '^[0-9]' | sort -u)
for v in $voisins; do
  dans "for p in 22 80 443 3000 3001 3306 5432 6379 8080 27017; do timeout 3 bash -c \"</dev/tcp/$v/\$p\" 2>/dev/null && exit 0; done; exit 1"; [ $? != 0 ]; r $? "conteneur de production $v injoignable (10 ports)"
done
if [ -z "$voisins" ]; then
  if command -v docker >/dev/null && [ "$(docker ps -q | wc -l)" -gt 0 ]; then r 1 "des conteneurs tournent mais aucune adresse trouvee : test impossible"
  else echo "  --     aucun conteneur sur l'hote"; fi
fi
if command -v dockerd >/dev/null 2>&1; then
  iptables -C DOCKER-USER -j "$CHAINE" 2>/dev/null; r $? "mur accroche a DOCKER-USER (survit aux redemarrages de Docker)"
fi
etape "4. murs au redemarrage (fail-closed)"
iptables -D FORWARD -j "$CHAINE"; iptables -F "$CHAINE"
"$ICI/veille.sh" >/dev/null 2>&1; [ $? != 0 ]; r $? "veille : murs retires -> SOUCI"
systemctl restart "systemd-nspawn@$NOM.service"
for i in $(seq 1 30); do [ "$(machinectl show "$NOM" -p State --value 2>/dev/null)" = running ] && break; sleep 2; done; sleep 6
iptables -C FORWARD -j "$CHAINE" 2>/dev/null; r $? "murs reposes seuls au redemarrage"
etape "5. outillage"
for i in 1 2 3 4 5; do dans "systemctl is-active -q docker" && break; sleep 3; done
dans "docker run --rm hello-world 2>&1 | grep -q 'Hello from Docker'"; r $? "Docker dans le conteneur"
dans "claude --version >/dev/null 2>&1"; r $? "Claude Code present"
etape "6. appareils"
T=$(mktemp -d); ssh-keygen -q -t ed25519 -N "" -f "$T/k" -C epreuve
"$ICI/appareil.sh" ajouter epreuve-auto "$(cat "$T/k.pub")" >/dev/null; r $? "ajout d'une cle"
co() { ssh -i "$T/k" -p 22 -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 "dev@$IP_CONT" true 2>/dev/null; }
co; r $? "connexion SSH avec la cle"
"$ICI/appareil.sh" retirer epreuve-auto >/dev/null; r $? "retrait de la cle"
co; [ $? != 0 ]; r $? "connexion refusee apres retrait"
"$ICI/appareil.sh" ajouter x "ssh-ed25519 AAAAtronquee" >/dev/null 2>&1; [ $? != 0 ]; r $? "cle tronquee refusee"
rm -f "$T/k" "$T/k.pub"; rmdir "$T"
etape "7. veille et sauvegarde"
"$ICI/sauvegarde.sh"; r $? "sauvegarde produite"
"$ICI/veille.sh" >/dev/null; r $? "veille : etat OK"
etape "8. production de l'hote"
for s in $SERVICES_PRIORITAIRES; do systemctl is-active -q "$s"; r $? "$s actif"; done
for u in ${VERIFS_PROD:-}; do c=$(curl -s -o /dev/null -w %{http_code} -m 15 "$u"); case "$c" in 2*|3*) r 0 "$u : $c" ;; *) r 1 "$u : $c" ;; esac; done
printf "\n=== %s reussies, %s echec(s) ===\n" "$ok" "$ko"
echo "  (le DNAT du port $PORT_SSH ne s'eprouve que depuis l'exterieur : ssh dev@$ADRESSE_PUBLIQUE -p $PORT_SSH)"
[ "$ko" = 0 ]
