#!/bin/bash
# Volume a plafond PHYSIQUE : image reellement allouee, ext4 sans discard.
. "$(dirname "$0")/commun.sh"
if [ -n "${DISQUE:-}" ]; then
  etape "disque dedie $DISQUE"
  [ -b "$DISQUE" ] || { echo "REFUS : $DISQUE n'est pas un disque" >&2; exit 1; }
  [ "$(lsblk -no NAME "$DISQUE" | wc -l)" = 1 ] || { echo "REFUS : $DISQUE a des partitions" >&2; exit 1; }
  [ -z "$(blkid -o value -s TYPE "$DISQUE" 2>/dev/null)" ] || { echo "REFUS : $DISQUE porte deja un systeme de fichiers" >&2; exit 1; }
  findmnt -S "$DISQUE" >/dev/null && { echo "REFUS : $DISQUE est monte" >&2; exit 1; }
  avant=$(df -B1G / | awk 'NR==2 {print $4}')
  mkfs.ext4 -q -L "annexe-$NOM" -m 1 "$DISQUE"
  uuid=$(blkid -s UUID -o value "$DISQUE")
  mkdir -p "$MONT"
  grep -q " $MONT " /etc/fstab || echo "UUID=$uuid  $MONT  ext4  noatime,nofail  0  2" >> /etc/fstab
  mount "$MONT"
  etape "preuve"
  echo "  $MONT : $(findmnt -n -o SOURCE,SIZE "$MONT")"
  echo "  hote : $avant -> $(df -B1G / | awk 'NR==2 {print $4}') Go libres (inchange)"
  [ "$(findmnt -n -o SOURCE "$MONT")" = "$DISQUE" ] || { echo "ECHEC : $MONT n'est pas sur $DISQUE" >&2; exit 1; }
  echo "  OK"
  exit 0
fi
etape "verifications"
[ -e "$IMAGE" ] && { echo "REFUS : $IMAGE existe deja" >&2; exit 1; }
libre=$(df -B1G /srv | awk 'NR==2 {print $4}')
[ "$libre" -gt "$((TAILLE_GO + 10))" ] || { echo "REFUS : $libre Go libres, il en faut $TAILLE_GO + 10 de marge" >&2; exit 1; }
avant=$libre
etape "allocation de $TAILLE_GO Go"
fallocate -l "${TAILLE_GO}G" "$IMAGE"; chmod 600 "$IMAGE"
# -E nodiscard : sans lui, mkfs perfore l'image et le plafond n'est plus garanti
mkfs.ext4 -q -L "annexe-$NOM" -m 1 -E nodiscard "$IMAGE"
mkdir -p "$MONT"
grep -q " $MONT " /etc/fstab || echo "$IMAGE  $MONT  ext4  loop,noatime,nofail  0  2" >> /etc/fstab
mount "$MONT"
sync
apres=$(df -B1G /srv | awk 'NR==2 {print $4}')
alloue=$(du -B1G "$IMAGE" | cut -f1)
etape "preuve"
echo "  image : $alloue Go reellement alloues (attendu ~$TAILLE_GO)"
echo "  hote  : $avant -> $apres Go libres"
[ "$alloue" -ge "$((TAILLE_GO - 1))" ] || { echo "ECHEC : image creuse, plafond non garanti" >&2; exit 1; }
[ "$((avant - apres))" -ge "$((TAILLE_GO - 2))" ] || { echo "ECHEC : l'espace de l'hote n'a pas baisse" >&2; exit 1; }
echo "  OK"
