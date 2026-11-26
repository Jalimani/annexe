#!/bin/bash
# apt-get install, mais seulement si la SIMULATION ne touche aucun paquet de production.
# Usage : installer-sans-risque.sh paquet1 paquet2 ...
. "$(dirname "$0")/commun.sh"
[ $# -gt 0 ] || { echo "usage : $0 paquets..." >&2; exit 2; }
export DEBIAN_FRONTEND=noninteractive
sim=$(apt-get install -s -y --no-install-recommends "$@" 2>&1)
# un paquet de production deja installe qui serait MIS A JOUR, ou installe en dependance
touches=$(printf "%s\n" "$sim" | grep -E '^Inst ' | awk '{print $2}' | grep -E "^($PAQUETS_PROD)" || true)
maj=$(printf "%s\n" "$sim" | grep -E '^Inst [^ ]+ \[' | awk '{print $2}' || true)
echo "  installes : $(printf "%s\n" "$sim" | grep -cE '^Inst ')"
[ -n "$maj" ] && echo "  mis a jour : $(echo $maj)"
if [ -n "$touches" ]; then
  echo "REFUS : l'installation toucherait la production : $(echo $touches)" >&2
  echo "        (c'est ainsi qu'une mise a jour de docker-ce a coupe une prod 2 minutes)" >&2
  exit 1
fi
apt-get install -y -qq --no-install-recommends "$@" >/dev/null
echo "  OK : $*"
