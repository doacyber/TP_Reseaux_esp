#!/usr/bin/env bash
# Captures du rapport qui exigent root. A lancer UNE fois :
#   sudo ~/TP_Reseaux_esp/Projet_Mi_Parcours/outils/captures-root.sh
# Chaque commande est reellement executee dans un terminal root (bash, prompt root@noob),
# puis la fenetre est capturee. Aucun mot de passe n'apparait a l'ecran : smbclient lit
# des fichiers d'identifiants en mode 600.
set -u
[ "$EUID" -eq 0 ] || { echo "A lancer avec sudo : sudo $0"; exit 1; }
P=/home/doa/TP_Reseaux_esp/Projet_Mi_Parcours
C0=$P/outils/capture.sh
C() { local n; n=$(basename "$1" | cut -c1-2); if [ -n "$FILTRE" ] && ! grep -qw "$n" <<<"$FILTRE"; then return; fi; "$C0" "$@"; }
FILTRE="$*"
D=$P/captures

# Fichier d'identifiants temporaire pour compta01 (supprime a la fin)
PWC=$(awk '$1=="compta01"{print $2; exit}' /root/glsi-secrets.txt)
umask 077; printf 'username=compta01\npassword=%s\n' "$PWC" > /root/.smb-compta01; unset PWC

C $D/03-kea-config-commentee.png "grep -nE '\"interfaces\"|\"subnet\"|\"pool\"|\"name\"|\"data\"|\"valid-lifetime\"|hw-address|ip-address|hostname' /etc/kea/kea-dhcp4.conf | grep -vE 'kea-dhcp4\"|output'"
C $D/04-kea-syntaxe-et-service.png 'sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf >/dev/null 2>&1 && echo "Syntaxe Kea : OK" ; systemctl status kea-dhcp4-server --no-pager | head -6' 8
C $D/05-kea-ecoute-interface.png "ip -br a show virbr-glsi ; ss -ulpn | grep ':67 '"
C $D/13-ports-services.png "ss -Htuln4 | grep -E ':(22|53|67|445|5902|6080) ' | grep -v 127.0.0 ; systemctl is-active kea-dhcp4-server named smbd ssh novnc-glsi"
C $D/18-groupes-et-comptes.png 'pdbedit -L ; id dev01 ; id compta01 ; id dir01'
C $D/22-montage-cifs-fqdn.png 'umount /mnt/projets 2>/dev/null ; mount -t cifs //projets.glsi.local/Projets /mnt/projets -o credentials=/root/.smbcredentials-dev01,vers=3.0 ; findmnt -t cifs ; df -hT /mnt/projets' 12
C $D/23-fstab-et-credentials.png 'grep cifs /etc/fstab ; ls -l /root/.smbcredentials-dev01 ; umount /mnt/projets ; mount -a ; findmnt -t cifs' 12
C $D/25-journaux-samba.png 'ls /var/log/samba/ ; grep -h "not permitted" /var/log/samba/log.* | tail -5'
C $D/26-matrice-acces.png "$P/outils/matrice.sh" 60
C $D/28-incident-apparmor-kea.png "journalctl -k | grep -i 'apparmor.*kea' | tail -4 ; ls -l /etc/kea/kea-dhcp4.conf"
C $D/30-acces-autorise-dev01.png "smbclient //projets.glsi.local/Projets -A /root/.smbcredentials-dev01 -c 'ls; put /etc/hostname cree-par-dev01.txt; ls'" 12
C $D/31-acces-refuse-dev01.png 'smbclient //comptabilite.glsi.local/Comptabilite -A /root/.smbcredentials-dev01 -c ls ; smbclient //comptabilite.glsi.local/Comptabilite -A /root/.smb-compta01 -c ls' 14
C $D/32-smbstatus.png 'smbstatus'
C $D/44-journal-ssh.png "journalctl --since today --no-pager | grep -i 'accepted password for admin_glsi' | tail -3 ; grep admin_glsi /etc/group"
C $D/56-incident-ssh-journal.png "journalctl -u ssh --since '-3h' --no-pager | grep -E 'Failed password|Accepted password' | tail -5"
C $D/43-baux-kea.png "cut -d, -f1,2,4,5,9 /var/lib/kea/kea-leases4.csv | column -s, -t | tail -8"

rm -f /root/.smb-compta01
chown doa:doa "$D"/*.png
echo
echo "Termine. Captures dans $D"
