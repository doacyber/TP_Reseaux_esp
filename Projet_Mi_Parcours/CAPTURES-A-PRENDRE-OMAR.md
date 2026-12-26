# Captures à prendre côté Linux

Je ne peux pas les prendre moi-même : sous **GNOME/Wayland**, l'API Screenshot est
réservée au Shell (`AccessDenied`), et `gnome-screenshot` tombe en repli X11, qui n'a
aucune fenêtre racine à capturer. C'est une restriction de sécurité de GNOME, pas un
réglage à contourner.

**Méthode** : ouvre un terminal, lance la commande, appuie sur **Impr. écran** (ou
`Maj+Impr. écran` pour une zone). Enregistre sous le nom indiqué.

Les captures vont dans `TP_Reseaux_esp/Projet_Mi_Parcours/captures/`.

> Astuce : agrandis la police du terminal (`Ctrl + +`) avant de commencer, les captures
> seront lisibles dans le rapport.

---

## Mission 1 — Diagnostic (2 captures)

| Fichier | Commande |
|---|---|
| `01-inventaire-hote.png` | `ip -br a ; ip route ; hostnamectl \| head -5` |
| `02-vm-et-reseaux.png` | `virsh list --all ; virsh net-list --all` |

## Mission 2 — Kea DHCPv4 (3 captures)

| Fichier | Commande |
|---|---|
| `03-kea-config-commentee.png` | `sudo sed -n '1,45p' /etc/kea/kea-dhcp4.conf` |
| `04-kea-syntaxe-et-service.png` | `sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf 2>&1 \| tail -6 ; systemctl is-active kea-dhcp4-server` |
| `05-kea-ecoute-interface.png` | `sudo grep -A3 '"interfaces"' /etc/kea/kea-dhcp4.conf ; ip -br a show virbr-glsi` |

> La preuve de bail (`06-bail-client.png`) se prend **depuis la VM cliente** après
> `sudo dhclient -v enp1s0` : il faut y voir DISCOVER / OFFER / REQUEST / ACK.

## Mission 3 — BIND9 (4 captures)

| Fichier | Commande |
|---|---|
| `07-zone-directe.png` | `sudo cat /etc/bind/zones/db.glsi.local` |
| `08-zone-inverse.png` | `sudo cat /etc/bind/zones/db.192.168.50` |
| `09-checkzone.png` | `sudo named-checkconf && sudo named-checkzone glsi.local /etc/bind/zones/db.glsi.local && sudo named-checkzone 50.168.192.in-addr.arpa /etc/bind/zones/db.192.168.50` |
| `10-resolution-8-fqdn.png` | `for n in srv-glsi dns dhcp fichiers projets comptabilite administratif pc-direction; do printf '%-28s %s\n' "$n.glsi.local" "$(dig +short @192.168.50.10 $n.glsi.local A)"; done` |
| `11-resolution-inverse.png` | `dig @192.168.50.10 -x 192.168.50.10` |

## Mission 4 — Accès distant (3 captures)

| Fichier | Commande |
|---|---|
| `12-ssh-par-fqdn.png` | `ssh admin_glsi@srv-glsi.glsi.local` puis `hostname -f ; id ; exit` |
| `13-ports-services.png` | `ss -tlnp \| grep -E ':(22\|53\|445\|590[0-9]\|6080)'` |
| `14-novnc-navigateur.png` | Navigateur sur `http://srv-glsi.glsi.local:6080/vnc.html` — **le nom DNS doit être visible dans la barre d'adresse** |

## Mission 5 — Samba et CIFS (5 captures)

| Fichier | Commande |
|---|---|
| `15-groupes-et-comptes.png` | `for g in Direction Developpeurs Comptabilite Administration Support Collaborateurs; do getent group $g; done ; sudo pdbedit -L` |
| `16-arborescence-permissions.png` | `ls -ld /srv/partages/*` |
| `17-acl-direction-projets.png` | `getfacl -p /srv/partages/Projets` |
| `18-testparm.png` | `testparm -s 2>/dev/null \| sed -n '/\[Projets\]/,/^$/p;/\[Comptabilite\]/,/^$/p'` |
| `19-montage-cifs-fqdn.png` | `findmnt -t cifs ; df -hT /mnt/projets ; ls -l /mnt/projets` |
| `20-fstab-et-credentials.png` | `grep projets.glsi.local /etc/fstab ; sudo ls -l /root/.smbcredentials-dev01` |

> Pour `20`, vérifie que la capture montre bien `-rw-------` et **pas** le contenu du
> fichier : le mot de passe ne doit apparaître nulle part.

## Mission 6 — Matrice d'accès (1 capture)

| Fichier | Commande |
|---|---|
| `21-matrice-acces.png` | `sed -n '/COMPTE/,$p' 07-tests/preuves/M6-matrice-*.txt` |

## Mission 8 — Incidents (2 captures côté Linux)

| Fichier | Quoi |
|---|---|
| `22-incident-apparmor-kea.png` | `sudo journalctl -k \| grep -i 'apparmor.*DENIED.*kea' \| tail -3` — le refus de `dac_override` |
| `23-incident-xwayland-display.png` | `ss -xl \| grep X11-unix` — les sockets abstraites qui bloquaient `:1` |

---

## Récapitulatif

**21 captures côté Linux**, dont 2 pour les incidents réellement rencontrés.
Ton binôme en fournit une dizaine côté Windows (étape 8 de son fichier : le script
`tests-windows.ps1` produit déjà le texte, il reste à capturer les écrans).

Les preuves **texte** horodatées sont déjà dans `07-tests/preuves/` et accompagneront
les captures : elles sont plus complètes et montrent les commandes exactes.
