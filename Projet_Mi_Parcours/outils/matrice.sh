#!/usr/bin/env bash
# Mission 6 - Matrice de controle des acces, testee par FQDN.
# Usage : sudo ./matrice.sh
# Les mots de passe sont lus dans /root/glsi-secrets.txt et passes a smbclient
# par la variable PASSWD : ils n'apparaissent ni a l'ecran ni dans ps.
[ "$EUID" -eq 0 ] || { echo "A lancer avec sudo : sudo $0"; exit 1; }
SECRETS=/root/glsi-secrets.txt
SERVEUR=fichiers.glsi.local
PARTAGES="Direction Projets Comptabilite Administratif Commun"
COMPTES="dir01 dev01 compta01 admin01 support01"
TMP=$(mktemp); echo "test matrice" > "$TMP"

tester() {   # $1=compte  $2=partage
  local pw; pw=$(awk -v u="$1" '$1==u{print $2; exit}' "$SECRETS")
  if ! PASSWD="$pw" smbclient "//$SERVEUR/$2" -U "$1" -m SMB3 -c "ls" >/dev/null 2>&1; then
    echo "REFUSE"; return
  fi
  if PASSWD="$pw" smbclient "//$SERVEUR/$2" -U "$1" -m SMB3 \
       -c "put $TMP matrice-$1.txt; del matrice-$1.txt" 2>&1 | grep -q NT_STATUS; then
    echo "LECTURE"
  else
    echo "LECT+ECRIT"
  fi
}

echo "Matrice des acces sur //$SERVEUR  ($(date '+%d/%m/%Y %H:%M'))"
echo
printf '%-10s' COMPTE; for p in $PARTAGES; do printf '%-14s' "$p"; done; echo
printf '%-10s' ------; for p in $PARTAGES; do printf '%-14s' "------------"; done; echo
for c in $COMPTES; do
  printf '%-10s' "$c"
  for p in $PARTAGES; do printf '%-14s' "$(tester "$c" "$p")"; done
  echo
done
rm -f "$TMP"
