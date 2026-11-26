#!/bin/bash
# Installe l'outillage DANS le conteneur (Node, Docker, Claude Code, SSH, depots).
. "$(dirname "$0")/commun.sh"
[ "$(machinectl show "$NOM" -p State --value 2>/dev/null)" = running ] || { echo "REFUS : conteneur $NOM arrete" >&2; exit 1; }
printf 'NOM=%q\nNODE_MAJEUR=%q\nADRESSE_PUBLIQUE=%q\nPORT_SSH=%q\nCLIENT=%q\n' "$NOM" "$NODE_MAJEUR" "$ADRESSE_PUBLIQUE" "$PORT_SSH" "$CLIENT" > /tmp/annexe.env
machinectl copy-to "$NOM" /tmp/annexe.env /root/annexe.env
machinectl copy-to "$NOM" "$ICI/interieur.sh" /root/interieur.sh
rm -f /tmp/annexe.env
dans "bash /root/interieur.sh"
dans "docker run --rm hello-world 2>&1 | grep -q 'Hello from Docker' && echo '  docker dans le conteneur : OK' || { echo '  docker dans le conteneur : ECHEC'; exit 1; }"
