#!/usr/bin/env bash
# Incident : Kea demarre mais n'ouvre aucune socket DHCP.
#
#   DHCPSRV_OPEN_SOCKET_FAIL  failed to bind fallback socket to address
#                             192.168.50.1, port 67 : Address already in use
#   DHCPSRV_NO_SOCKETS_OPEN   no interface configured to listen to DHCP traffic
#
# Cause : le dnsmasq du reseau libvirt "default" tient deja 0.0.0.0:67.
# Kea ouvre une socket RAW pour recevoir, mais aussi une socket UDP de repli
# pour emettre ; c'est cette derniere qui echoue, et Kea abandonne.
#
# Correction : arreter le reseau "default" pendant la demonstration du labo,
# puis redemarrer Kea pour qu'il ouvre ses sockets sur virbr-glsi.
#
#   sudo ./corriger-kea-port67.sh            applique la correction
#   sudo ./corriger-kea-port67.sh --revenir  remet "default" en service
set -uo pipefail
[ "$EUID" -eq 0 ] || { echo "A lancer en root : sudo $0"; exit 1; }

if [ "${1:-}" = "--revenir" ]; then
  echo "== Remise en service du reseau default =="
  virsh net-start default 2>&1 | sed 's/^/  /'
  echo "  (Kea perdra a nouveau ses sockets au prochain redemarrage du service)"
  exit 0
fi

echo "== 1/4 Qui occupe le port 67 ? =="
ss -ulnp | grep -E ':67\b' | sed 's/^/  /'

echo
echo "== 2/4 Arret du reseau libvirt default =="
# Seul le reseau du labo doit porter du DHCP. C'est exactement la situation
# decrite dans la mission 2, question 3 : deux serveurs DHCP sur un meme
# segment, dont un non desire.
virsh net-destroy default 2>&1 | sed 's/^/  /'
sleep 2
echo "  port 67 apres arret :"
ss -ulnp | grep -E ':67\b' | sed 's/^/    /' || echo "    libre"

echo
echo "== 3/4 Nettoyage des fichiers de baux perimes =="
# Second incident : le Lease File Cleanup laisse un PID perime derriere lui et
# Kea refuse alors d'ouvrir sa base :
#   DHCPSRV_MEMFILE_FAILED_TO_OPEN  Unable to read PID from file
#                                   '/var/lib/kea/kea-leases4.csv.pid'
systemctl stop kea-dhcp4-server 2>/dev/null
ls -l /var/lib/kea/ | sed 's/^/  /'
rm -f /var/lib/kea/kea-leases4.csv.pid \
      /var/lib/kea/kea-leases4.csv.1 \
      /var/lib/kea/kea-leases4.csv.2 \
      /var/lib/kea/kea-leases4.csv.output \
      /var/lib/kea/kea-leases4.csv.completed
touch /var/lib/kea/kea-leases4.csv
chown -R _kea:_kea /var/lib/kea
echo "  fichiers perimes supprimes"

echo
echo "== 4/4 Redemarrage de Kea =="
systemctl restart kea-dhcp4-server
sleep 4
systemctl is-active kea-dhcp4-server | sed 's/^/  service : /'

echo
echo "== Verification finale =="
if ! systemctl is-active --quiet kea-dhcp4-server ; then
  echo "  [ECHEC] le service ne tourne pas :"
  journalctl -u kea-dhcp4-server --since "2 min ago" --no-pager | grep -E 'ERROR|FAIL' | tail -4 | sed 's/^/    /'
  exit 1
fi
if journalctl -u kea-dhcp4-server --since "2 min ago" --no-pager | grep -q 'DHCPSRV_NO_SOCKETS_OPEN'; then
  echo "  [ECHEC] Kea tourne mais n'ouvre aucune socket :"
  journalctl -u kea-dhcp4-server --since "2 min ago" --no-pager | grep -E 'OPEN_SOCKET|NO_SOCKETS' | sed 's/^/    /'
  exit 1
fi
journalctl -u kea-dhcp4-server --since "2 min ago" --no-pager | grep -E 'ADD_IFACE|OPEN_SOCKET|NO_SOCKETS' | sed 's/^/  /'
echo
echo "  [OK] Kea ecoute sur virbr-glsi. Le client peut demander un bail :"
echo "       sudo dhcpcd -4 -t 25 eth3        (sur la VM cliente)"
echo
echo "Pour remettre le reseau default ensuite :  sudo $0 --revenir"
