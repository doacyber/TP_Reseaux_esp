# Projet de mi-parcours : services réseaux de SMARTTECH INFORMATIQUE

**Établissement :** DGI ESP / UCAD  
**Cours :** Services Réseaux Avancés, L3 GLSI, année universitaire 2026/2027  
**Enseignant :** Dr. GUEYE  
**Binôme :** Pape Moussa Gassama et Omar Aminata Diop  
**Date de réalisation :** 26 décembre 2026  
**Domaine interne :** `glsi.local` — **Serveur principal :** `srv-glsi`  

**Version PDF avec page de garde :** [Rapport_Projet_Mi_Parcours_GLSI.pdf](Rapport_Projet_Mi_Parcours_GLSI.pdf)

---

## Sommaire

1. [Introduction et objectifs](#1-introduction-et-objectifs)
2. [Environnement et architecture](#2-environnement-et-architecture)
3. [Mission 1 : diagnostic initial](#3-mission-1--diagnostic-initial)
4. [Mission 2 : Kea DHCPv4](#4-mission-2--kea-dhcpv4)
5. [Mission 3 : DNS BIND9](#5-mission-3--dns-bind9)
6. [Mission 4 : administration et accès à distance](#6-mission-4--administration-et-accès-à-distance)
7. [Mission 5 : utilisateurs, groupes et partages Samba](#7-mission-5--utilisateurs-groupes-et-partages-samba)
8. [Mission 6 : matrice de contrôle des accès](#8-mission-6--matrice-de-contrôle-des-accès)
9. [Mission 7 : scénario d'intégration](#9-mission-7--scénario-dintégration)
10. [Mission 8 : diagnostic et résolution d'incidents](#10-mission-8--diagnostic-et-résolution-dincidents)
11. [Différences entre l'énoncé et notre réalisation](#11-différences-entre-lénoncé-et-notre-réalisation)
12. [Conclusion, limites et recommandations](#12-conclusion-limites-et-recommandations)

---

## 1. Introduction et objectifs

SMARTTECH INFORMATIQUE veut fiabiliser quatre services pour ses 25 collaborateurs répartis
en six services : l'attribution automatique des paramètres réseau, la résolution des noms
internes, l'administration à distance et le partage contrôlé des fichiers entre postes
Windows et Linux.

L'exigence structurante de l'énoncé est le **nommage** : une connexion à un service
effectuée par adresse IP ne valide pas la compétence correspondante. Les adresses IP ne
servent qu'à la configuration et au diagnostic. Toutes nos démonstrations finales passent
donc par les FQDN du domaine `glsi.local`.

Les huit missions demandées :

1. état des lieux de l'infrastructure avant toute modification ;
2. vérification et exploitation de Kea DHCPv4 ;
3. zone DNS directe et inverse sous BIND9 ;
4. SSH, RDP, TigerVNC et noVNC, par FQDN ;
5. comptes, groupes, permissions Linux et partages Samba, avec montage CIFS persistant ;
6. matrice de contrôle des accès, politique justifiée ;
7. scénario complet « arrivée d'un nouveau développeur » ;
8. diagnostic et résolution d'incidents (12 fiches).

## 2. Environnement et architecture

### 2.1 Le choix du serveur

Nous avons retenu **l'hôte Linux lui-même comme `srv-glsi`**, et non une machine virtuelle.
Deux raisons :

- Samba, OpenSSH, TigerVNC et websockify y étaient déjà installés ;
- c'est lui qui porte l'interface Tailscale par laquelle le poste Windows du binôme rejoint
  le laboratoire. Une VM derrière le NAT libvirt n'aurait pas été joignable depuis ce poste.

### 2.2 Inventaire des machines

| | Poste Linux | Poste Windows |
|---|---|---|
| Nom machine | `noob` | `Pape_Moussa` |
| Rôle | `srv-glsi` — tous les services | `pc-direction` — client Windows |
| Système | Ubuntu, noyau 7.0.0-48-generic | Windows 11 Professionnel (10.0.26200) |
| Accès Internet | `wlp58s0` — 192.168.1.74/24 | Wi-Fi — 192.168.1.4/24 |
| Adresse Tailscale | **100.76.192.22** | **100.70.54.121** |
| Interface du labo | `virbr-glsi` — **192.168.50.10/24** | aucune (rejoint par Tailscale) |
| Pare-feu | ufw absent, nftables par libvirt | actif sur les 3 profils |
| Compte de test | `admin_glsi` (SSH + sudo) | `tpuser` (RDP) |

Machines virtuelles KVM/libvirt disponibles : `dns-client` et `winserver`, utilisées comme
clients DHCP, plus quatre VM des TP précédents hors périmètre.

![Figure 1 : Inventaire de l'hôte — interfaces, routes et identité](captures/01-inventaire-hote.png)

![Figure 2 : Machines virtuelles et réseaux virtuels](captures/02-vm-et-reseaux.png)

### 2.3 Plan d'adressage

| Paramètre | Valeur |
|---|---|
| Réseau du labo | 192.168.50.0/24 |
| Masque | 255.255.255.0 |
| Passerelle | 192.168.50.1 |
| `srv-glsi` (statique) | 192.168.50.10 |
| Plage DHCP | 192.168.50.100 – 192.168.50.200 |
| DNS distribué | 192.168.50.10 |
| Domaine de recherche | glsi.local |

La passerelle `.1` et le serveur `.10` sont **deux adresses du même bridge** : c'est
acceptable sur une maquette, nous le commentons en section 12.

### 2.4 Schéma de l'architecture réellement observée

```
        Réseau domestique A                      Réseau domestique B
        192.168.1.0/24                           192.168.1.0/24
              |                                         |
   +----------+------------+                 +----------+-----------+
   | noob  (Ubuntu)        |                 | Pape_Moussa (Win 11) |
   | wlp58s0 192.168.1.74  |                 | Wi-Fi 192.168.1.4    |
   +----------+------------+                 +----------+-----------+
              |                                         |
              +============ TAILSCALE (WireGuard) =======+
              |   100.76.192.22            100.70.54.121 |
              |                                          |
   +----------+-------------------+                      |
   | srv-glsi                     |        route 192.168.50.0/24
   | virbr-glsi 192.168.50.10/24  |<--------- annoncée + split DNS glsi.local
   | Kea · BIND9 · SSH · Samba    |
   | TigerVNC · noVNC             |
   +----------+-------------------+
              |
     réseau isolé glsi-lab 192.168.50.0/24  (sans DHCP libvirt)
              |
      +-------+--------+
      | VM dns-client  |  -> baux DHCP 192.168.50.100-200
      | VM winserver   |
      +----------------+
```

### 2.5 Table des FQDN

| FQDN | Type | Cible | Usage |
|---|---|---|---|
| srv-glsi.glsi.local | A | 192.168.50.10 | SSH, VNC, noVNC |
| dns.glsi.local | A | 192.168.50.10 | service DNS |
| dhcp.glsi.local | A | 192.168.50.10 | service DHCP |
| fichiers.glsi.local | A | 192.168.50.10 | accès général SMB |
| projets.glsi.local | A | 192.168.50.10 | partage Projets |
| comptabilite.glsi.local | A | 192.168.50.10 | partage Comptabilite |
| administratif.glsi.local | A | 192.168.50.10 | partage Administratif |
| pc-direction.glsi.local | A | 100.70.54.121 | RDP vers le poste Windows |

### 2.6 Le réseau isolé

Nous avons défini un réseau libvirt `glsi-lab` **sans bloc `<dhcp>`** : c'est Kea qui sert
les baux, et non le dnsmasq de libvirt. Laisser les deux actifs aurait créé exactement le
serveur DHCP pirate décrit en section 4.4.

```xml
<network>
  <name>glsi-lab</name>
  <bridge name='virbr-glsi' stp='on' delay='0'/>
  <!-- Pas de <forward> : réseau isolé du réseau réel.
       Pas de <dhcp>   : les baux sont distribués par Kea. -->
  <ip address='192.168.50.1' netmask='255.255.255.0'/>
</network>
```

### 2.7 Raccordement du poste Windows par Tailscale

Les deux postes du binôme sont dans des réseaux domestiques distincts. Le poste Windows
rejoint le laboratoire par Tailscale, en deux réglages faits dans la console
d'administration :

1. **Route de sous-réseau.** `srv-glsi` annonce `192.168.50.0/24`
   (`tailscale set --advertise-routes=192.168.50.0/24`). La route a été **approuvée** dans
   la console (*Machines → noob → Edit route settings*). Le poste Windows l'accepte avec
   `tailscale up --accept-routes`, ce qui lui permet de joindre `192.168.50.10`.
2. **Split DNS.** Dans *DNS → Nameservers*, le serveur `100.76.192.22` (BIND sur
   `srv-glsi`) a été ajouté avec **Restrict to domain = `glsi.local`**. Seules les requêtes
   qui se terminent par `glsi.local` sont envoyées à notre BIND ; tout le reste continue de
   passer par le DNS habituel du poste. C'est ce qui permet au poste Windows de joindre
   les services **par leur FQDN**, comme l'exige l'énoncé.

Côté serveur, BIND (ACL `reseau-labo`) et Samba (`hosts allow`) acceptent la plage
Tailscale `100.64.0.0/10`, et rien d'autre en dehors du réseau du labo.

![Figure 3 : Split DNS Tailscale — glsi.local résolu par le BIND de srv-glsi](captures/02b-tailscale-split-dns.png)

Vérification depuis `srv-glsi`, une fois la route approuvée : `tailscale status` montre la
route `192.168.50.0/24` active et le poste `Pape_Moussa` en ligne, `tailscale ping` répond
en 15 ms, et le port RDP 3389 du poste est joignable.

## 3. Mission 1 : diagnostic initial

Relevé **avant toute modification**. Écart notable avec l'énoncé : la fiche de présentation
annonce Kea et BIND9 comme « services déjà installés », or ils n'existaient que dans les VM
des TP précédents, pas sur la machine retenue comme serveur.

| Service attendu | État réel constaté | Action |
|---|---|---|
| OpenSSH | installé, actif | vérifié |
| Samba | installé 4.23.6, un partage de test `mon_partage` | reconfiguré |
| TigerVNC | installé | vérifié |
| noVNC / websockify | **websockify seul**, `/usr/share/novnc` absent | `novnc` installé |
| BIND9 | **serveur absent**, seul `bind9-dnsutils` présent | installé |
| Kea DHCPv4 | **absent** | installé |
| cifs-utils | **absent** | installé |

Il s'agit donc d'une première installation et non d'un écrasement : la consigne 10 est
respectée. Toute configuration préexistante a été sauvegardée sous
`*.bak-AAAAMMJJ-HHMMSS` avant modification.

Ports en écoute avant intervention : 22, 139, 445. Ni 53, ni 67, ni 6080. Aucune erreur
dans les journaux de `ssh` et `smbd` sur deux jours.

## 4. Mission 2 : Kea DHCPv4

### 4.1 Configuration commentée

Extraits de `/etc/kea/kea-dhcp4.conf` :

```json
"interfaces-config": {
    "interfaces": [ "virbr-glsi" ],
    "dhcp-socket-type": "raw"
},
```

Nous n'écoutons **que** sur le bridge du laboratoire. Répondre sur `wlp58s0` ferait de notre
serveur le DHCP pirate du réseau domestique.

```json
"valid-lifetime": 14400,   // 4 h
"renew-timer":     7200,   // T1 : renouvellement à 50 %
"rebind-timer":   12600,   // T2 : diffusion à 87,5 %
```

Quatre heures : assez court pour qu'un changement de DNS se propage dans la journée, assez
long pour ne pas saturer le serveur.

```json
"option-data": [
    { "name": "domain-name-servers", "data": "192.168.50.10" },
    { "name": "domain-name",         "data": "glsi.local" },
    { "name": "domain-search",       "data": "glsi.local" }
],
"subnet4": [{
    "id": 50,
    "subnet": "192.168.50.0/24",
    "pools": [ { "pool": "192.168.50.100 - 192.168.50.200" } ],
    "option-data": [
        { "name": "routers",     "data": "192.168.50.1" },
        { "name": "subnet-mask", "data": "255.255.255.0" }
    ],
    "reservations": [
        { "hw-address": "52:54:00:00:00:21",
          "ip-address": "192.168.50.21", "hostname": "pc-direction" },
        { "hw-address": "52:54:00:00:00:22",
          "ip-address": "192.168.50.22", "hostname": "pc-dev01" }
    ]
}]
```

Les deux réservations fixent l'adresse des postes nommés dans la zone DNS : `pc-dev01` reçoit
192.168.50.22, l'adresse de son enregistrement A. Celle de `pc-direction` (192.168.50.21) est
prévue pour le jour où le poste sera branché sur le réseau local ; aujourd'hui il est joint
par Tailscale, et son enregistrement A pointe donc vers 100.70.54.121 (section 11).

![Figure 4 : Configuration Kea commentée](captures/03-kea-config-commentee.png)

### 4.2 Validation de la syntaxe et démarrage

La validation se fait **sous l'utilisateur `_kea`** et non en root, pour les raisons
expliquées en section 10 (incident 1) :

```bash
sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf
```

Sortie obtenue :

```
INFO DHCPSRV_CFGMGR_NEW_SUBNET4 a new subnet has been added to configuration:
     192.168.50.0/24 with params: t1=7200, t2=12600, valid-lifetime=14400
INFO DHCPSRV_CFGMGR_SOCKET_TYPE_SELECT using socket type raw
INFO DHCPSRV_CFGMGR_ADD_IFACE listening on interface virbr-glsi
```

> **Attention à ne pas confondre les deux.** Les lignes ci-dessus viennent du *contrôle de
> syntaxe* (`kea-dhcp4 -t`), qui n'ouvre aucune socket réelle. Le service en fonctionnement,
> lui, a d'abord échoué silencieusement : `systemctl is-active` répondait `active` alors
> qu'aucun bail ne pouvait être distribué. Ce piège fait l'objet des incidents 9 et 10
> (section 10). La vérification qui compte est celle du journal du **service** :
>
> ```
> journalctl -u kea-dhcp4-server | grep -E 'ADD_IFACE|NO_SOCKETS_OPEN'
> ```

![Figure 5 : Validation de la syntaxe et état du service](captures/04-kea-syntaxe-et-service.png)

![Figure 6 : Interface d'écoute et adresse du serveur](captures/05-kea-ecoute-interface.png)

### 4.3 Tableau des paramètres distribués

| Paramètre | Option DHCP | Valeur |
|---|---|---|
| Adresse | — | 192.168.50.100 à .200 |
| Masque | `subnet-mask` (1) | 255.255.255.0 |
| Passerelle | `routers` (3) | 192.168.50.1 |
| Serveur DNS | `domain-name-servers` (6) | 192.168.50.10 |
| Nom de domaine | `domain-name` (15) | glsi.local |
| Domaine de recherche | `domain-search` (119) | glsi.local |
| Durée du bail | — | 14400 s (4 h) |

![Figure 7 : Bail obtenu par le client — cycle DISCOVER / OFFER / REQUEST / ACK](captures/06-bail-client.png)

**Renouvellement du bail.** `dhcpcd -n` force le client à redemander son bail avant
l'échéance. Kea lui renvoie **la même adresse** (192.168.50.100) : le bail est prolongé, pas
réattribué. Sans intervention, le client le fait seul à T1 = 7200 s (50 % de la durée).

![Figure 8 : Renouvellement du bail — le client conserve 192.168.50.100](captures/42-renouvellement-bail.png)

Côté serveur, le bail figure dans la base de Kea (`/var/lib/kea/kea-leases4.csv`), avec
l'adresse MAC du client, la durée de 14 400 s et le nom d'hôte transmis :

![Figure 9 : Baux attribués, vus dans la base de Kea](captures/43-baux-kea.png)

### 4.4 Réponses aux trois questions

**Adresse statique ou dynamique.** La statique est saisie sur la machine, permanente,
administrée une par une avec un risque de doublon ; elle convient à ce qui est **cible**
d'une connexion. La dynamique est attribuée par le serveur pour la durée d'un bail, gérée
de façon centralisée avec unicité garantie ; elle convient à ce qui **initie** les
connexions. Chez nous `srv-glsi` est statique, car son adresse est inscrite dans huit
enregistrements DNS ; les postes prennent une adresse du pool, leur adresse n'ayant aucune
importance puisqu'on ne les joint jamais par elle. Cas intermédiaire : la **réservation**,
qui donne la stabilité d'une adresse fixe avec l'administration centralisée du DHCP.

**Pourquoi distribuer le DNS interne par DHCP.** Sans lui, le poste résout `google.com`
mais échoue sur `fichiers.glsi.local`, car le domaine `.local` n'existe dans aucune zone
publique : l'utilisateur voit « le réseau marche » et « le serveur n'existe pas ». Le
distribuer par DHCP, c'est le faire depuis un point unique plutôt que sur 25 postes. Et
c'est le **seul canal disponible** : à cet instant le client n'a ni adresse, ni nom, ni
moyen d'interroger quoi que ce soit.

**Risques d'un DHCP non autorisé.** Le protocole n'a aucune authentification : le client
retient la première réponse reçue.

| Risque | Mécanisme | Conséquence |
|---|---|---|
| Déni de service | passerelle ou masque faux, épuisement du pool | panne généralisée, diagnostic difficile |
| Interception | le pirate se déclare passerelle | lecture et modification du trafic |
| Détournement DNS | il distribue son propre DNS | `fichiers.glsi.local` pointe chez lui, collecte des identifiants SMB |
| Contournement | postes hors du plan d'adressage | règles de pare-feu et journalisation inopérantes |

C'est le plus souvent involontaire : une box personnelle, ou un hyperviseur dont le réseau
virtuel garde son DHCP actif. D'où notre réseau `glsi-lab` **sans bloc `<dhcp>`**.
Contre-mesures en production : DHCP snooping, port security, 802.1X.

## 5. Mission 3 : DNS BIND9

### 5.1 Zone directe

`/etc/bind/zones/db.glsi.local` :

```
$TTL    604800
@       IN      SOA     srv-glsi.glsi.local. admin.glsi.local. (
                        2026122501     ; Serial — à incrémenter à chaque modification
                             604800    ; Refresh
                              86400    ; Retry
                            2419200    ; Expire
                             604800 )  ; Negative Cache TTL
@       IN      NS      srv-glsi.glsi.local.

srv-glsi        IN      A       192.168.50.10
dns             IN      A       192.168.50.10
dhcp            IN      A       192.168.50.10
fichiers        IN      A       192.168.50.10
projets         IN      A       192.168.50.10
comptabilite    IN      A       192.168.50.10
administratif   IN      A       192.168.50.10
pc-direction    IN      A       100.70.54.121
pc-dev01        IN      A       192.168.50.22
```

L'énoncé demande des enregistrements de **type A** : ils pointent donc tous vers l'adresse
du serveur. Des CNAME seraient équivalents à l'usage, mais nous restons sur des A pour
coller à la consigne. Ces noms sont des alias de machine : **ils ne créent aucun partage
Samba**, lequel doit être déclaré séparément dans `smb.conf`.

![Figure 10 : Fichier de zone directe](captures/07-zone-directe.png)

### 5.2 Zone inverse et explication

`/etc/bind/zones/db.192.168.50`, zone `50.168.192.in-addr.arpa` :

```
10      IN      PTR     srv-glsi.glsi.local.
22      IN      PTR     pc-dev01.glsi.local.
```

**Pourquoi les octets sont inversés.** La hiérarchie DNS se lit du plus spécifique à gauche
vers le plus général à droite (`www.exemple.com.`), alors qu'une adresse IPv4 s'écrit dans
l'autre sens, du réseau vers la machine. Pour déléguer la résolution inverse selon la même
logique de hiérarchie, on retourne donc les octets et on les place sous le domaine spécial
`in-addr.arpa`.

**À quoi elle sert.** À répondre « quel nom porte cette adresse ? ». Elle est interrogée par
les services qui journalisent un nom plutôt qu'une adresse — `sshd`, `smbd`, les outils de
supervision — et sert de contrôle de cohérence de la zone directe. Nous ne déclarons
**qu'un seul PTR par adresse** : on nomme la machine, pas ses alias de service.

![Figure 11 : Fichier de zone inverse](captures/08-zone-inverse.png)

### 5.3 Contrôle de syntaxe et rechargement

```bash
sudo named-checkconf
sudo named-checkzone glsi.local              /etc/bind/zones/db.glsi.local
sudo named-checkzone 50.168.192.in-addr.arpa /etc/bind/zones/db.192.168.50
sudo rndc reload
```

![Figure 12 : named-checkconf et named-checkzone](captures/09-checkzone.png)

### 5.4 Restriction du service

Dans `named.conf.options`, la récursion et les requêtes sont limitées au laboratoire — un
résolveur ouvert est exploitable en amplification DNS :

```
acl "reseau-labo" { 127.0.0.0/8; 192.168.50.0/24; 100.64.0.0/10; };
listen-on { 127.0.0.1; 192.168.50.10; 100.76.192.22; };
allow-recursion { reseau-labo; };
allow-query     { reseau-labo; };
allow-transfer  { none; };
```

### 5.5 Preuves de résolution

Les huit noms, depuis le serveur :

```
srv-glsi.glsi.local          192.168.50.10
dns.glsi.local               192.168.50.10
dhcp.glsi.local              192.168.50.10
fichiers.glsi.local          192.168.50.10
projets.glsi.local           192.168.50.10
comptabilite.glsi.local      192.168.50.10
administratif.glsi.local     192.168.50.10
pc-direction.glsi.local      100.70.54.121
```

Résolution inverse : `dig @192.168.50.10 -x 192.168.50.10` renvoie `srv-glsi.glsi.local.`

![Figure 13 : Résolution des huit FQDN](captures/10-resolution-8-fqdn.png)

![Figure 14 : Résolution inverse](captures/11-resolution-inverse.png)

![Figure 15 : Résolution des FQDN depuis le client Kali, avec le resolv.conf distribué par DHCP](captures/12-client-resolution-dns.png)

### 5.6 Le piège de `nslookup` sous Windows

L'énoncé demande `nslookup fichiers.glsi.local` depuis le poste Windows. Chez nous, cette
commande **échoue** alors que tout fonctionne. `nslookup` est un outil autonome : il
fabrique ses propres requêtes et les envoie au serveur DNS de l'interface principale,
court-circuitant le service Client DNS de Windows et donc les règles **NRPT** par lesquelles
Tailscale installe le split DNS. Il interroge la box, qui ignore `glsi.local`.

`Resolve-DnsName`, lui, passe par le service Client DNS et respecte le NRPT. Nous
fournissons les deux preuves, plus l'échec volontaire :

```powershell
Resolve-DnsName fichiers.glsi.local              # fonctionne
nslookup fichiers.glsi.local 100.76.192.22       # fonctionne, serveur nommé
nslookup fichiers.glsi.local                     # échoue : NRPT contourné
```

## 6. Mission 4 : administration et accès à distance

### 6.1 Tableau des tests, par FQDN

| Service | FQDN | Port | Résultat |
|---|---|---|---|
| SSH | srv-glsi.glsi.local | 22 | **OUVERT** |
| DNS | srv-glsi.glsi.local | 53 | **OUVERT** |
| SMB | fichiers.glsi.local | 445 | **OUVERT** |
| SMB | projets.glsi.local | 445 | **OUVERT** |
| SMB | comptabilite.glsi.local | 445 | **OUVERT** |
| SMB | administratif.glsi.local | 445 | **OUVERT** |
| noVNC | srv-glsi.glsi.local | 6080 | **OUVERT** |
| RDP | pc-direction.glsi.local | 3389 | **OUVERT** |
| VNC | srv-glsi.glsi.local | 5902 | **OUVERT** |

La colonne de résolution de `Test-NetConnection` prouve que le test est bien passé **par le
nom** et non par l'adresse.

![Figure 16 : Ports des services en écoute](captures/13-ports-services.png)

### 6.2 SSH

Compte d'administration dédié `admin_glsi`, membre de `sudo`, shell `/bin/bash`. Les dix
comptes de service ont volontairement `/usr/sbin/nologin` : leur rôle ne justifie pas une
connexion au système, ils n'accèdent qu'aux fichiers par SMB.

```bash
ssh admin_glsi@srv-glsi.glsi.local
```

Connexion depuis le client Linux (VM Kali du labo), **par le FQDN**. L'empreinte de la clé
hôte (`SHA256:CWUzX5…`) est celle déjà vérifiée au TP SSH : c'est bien le même serveur.
Une fois connecté, `groups` confirme que le compte appartient à `sudo`, conformément à son
rôle d'administration.

![Figure 17 : Connexion SSH par FQDN depuis le client Linux, compte admin_glsi](captures/14-ssh-par-fqdn.png)

![Figure 18 : Journal d'authentification de srv-glsi — connexion acceptée pour admin_glsi](captures/44-journal-ssh.png)

### 6.3 RDP

Le poste Windows autorise le Bureau à distance avec **NLA** (`UserAuthentication = 1`), le
pare-feu est ouvert, et le poste est enregistré sous `pc-direction.glsi.local`. La connexion
se fait par le FQDN :

```bash
xfreerdp3 /v:pc-direction.glsi.local /u:tpuser /dynamic-resolution
```

Le compte `tpuser` est membre du groupe local « Utilisateurs du Bureau à distance » :

![Figure 19 : Droits RDP — tpuser membre des Utilisateurs du Bureau à distance](captures/48-windows-droits-rdp.png)

Connexion depuis `srv-glsi` avec **Remmina**, en saisissant le **FQDN** du poste. Le
certificat présenté par le serveur RDP porte `CN = Pape_Moussa`, le nom réel du poste :
c'est bien la machine attendue derrière `pc-direction.glsi.local`.

![Figure 20 : Remmina vers pc-direction.glsi.local — authentification de tpuser](captures/15-rdp-remmina-fqdn.png)

Windows 11 n'accepte qu'**une session interactive à la fois** : il prévient que
l'utilisateur déjà connecté sera déconnecté, puis ouvre le bureau de `tpuser`.

![Figure 21 : Session RDP ouverte sur pc-direction.glsi.local](captures/16-rdp-session-ouverte.png)

### 6.4 TigerVNC et noVNC

Le port **6080** de l'énoncé n'est qu'un exemple : nous avons relevé les ports réellement
configurés avec `ss -tlnp`. websockify écoute bien sur 6080 et relaie vers la session VNC.

L'affichage `:1` s'est révélé **indisponible** : sous GNOME/Wayland, Xwayland le réserve par
une socket abstraite `@/tmp/.X11-unix/X1`, invisible dans `/tmp/.X11-unix`. L'affichage à
retenir est donc `:2`, port RFB **5902** (incident 5, section 10).

Ports relevés sur le serveur, et non supposés :

```
LISTEN 0 5    0.0.0.0:5902   users:(("Xtigervnc",pid=120682))
LISTEN 0 100  0.0.0.0:6080   users:(("websockify",pid=110854))
```

La session TigerVNC écoute sur **5902** et websockify relaie `6080 -> localhost:5902`.
Vérification de bout en bout **par le FQDN** :

```
$ getent hosts srv-glsi.glsi.local
192.168.50.10   srv-glsi.glsi.local

$ curl -o /dev/null -w '%{http_code} depuis %{remote_ip}:%{remote_port}\n' \
       http://srv-glsi.glsi.local:6080/vnc.html
200 depuis 192.168.50.10:6080

$ exec 3<>/dev/tcp/srv-glsi.glsi.local/5902 ; head -c 12 <&3
RFB 003.008
```

La bannière `RFB 003.008` confirme que c'est bien un serveur VNC qui répond derrière le nom,
et le code 200 que la page `vnc.html` est servie. L'authentification est exigée
(`-SecurityTypes VncAuth`, fichier `~/.vnc/passwd` en mode `600`).

```
http://srv-glsi.glsi.local:6080/vnc.html
```

![Figure 22 : noVNC ouvert par FQDN depuis le client Kali — le serveur VNC demande son mot de passe](captures/17-novnc-par-fqdn.png)

### 6.5 Observations de sécurité

- **SSH** : `PermitRootLogin` à désactiver, authentification par clé à privilégier,
  `AllowGroups` pour restreindre la connexion aux comptes d'administration.
- **RDP** : NLA actif, sinon une session s'ouvre avant que l'identité du client soit prouvée.
- **VNC** : le protocole ne chiffre que le mot de passe, pas l'écran, et le mot de passe est
  limité à **8 caractères utiles**. À ne jamais exposer sans tunnel SSH ou TLS.
- **noVNC** : servi en HTTP simple. Dans le laboratoire le transport est protégé par le
  chiffrement WireGuard de Tailscale, mais cette protection est **externe au service**.
- Tous les services n'écoutent que sur `lo`, `virbr-glsi` et `tailscale0` : l'uplink Wi-Fi
  est exclu par `bind interfaces only` et `listen-on`.

## 7. Mission 5 : utilisateurs, groupes et partages Samba

### 7.1 Comptes et groupes

Six groupes, deux comptes par service, soit dix comptes de service plus `admin_glsi`.

| Groupe | Utilisateurs | Droits attendus |
|---|---|---|
| Direction | dir01, dir02 | partage Direction |
| Developpeurs | dev01, dev02 | lecture/écriture sur Projets |
| Comptabilite | compta01, compta02 | partage Comptabilite |
| Administration | admin01, admin02 | partage Administratif |
| Support | support01, support02 | administration technique, pas les données |
| Collaborateurs | tous | partage Commun |

Les mots de passe sont générés aléatoirement et déposés dans `/root/glsi-secrets.txt` en
mode `600`. Ils n'apparaissent dans aucun fichier du dépôt ni dans aucune capture.

![Figure 23 : Groupes et comptes Samba](captures/18-groupes-et-comptes.png)

### 7.2 Arborescence et permissions

```
/srv/partages/Direction      -> root:Direction      drwxrws--- (2770)
/srv/partages/Projets        -> root:Developpeurs   drwxrws--- (2770)
/srv/partages/Comptabilite   -> root:Comptabilite   drwxrws--- (2770)
/srv/partages/Administratif  -> root:Administration drwxrws--- (2770)
/srv/partages/Commun         -> root:Collaborateurs drwxrws--- (2770)
```

Le mode **2770** se lit en deux parties :

- le **2** est le bit *setgid* : tout fichier créé hérite du groupe du répertoire. Sans lui,
  un fichier créé par `dev01` porterait son groupe primaire et deviendrait illisible pour
  le reste de l'équipe ;
- le **770** donne `rwx` au groupe et **rien** aux autres : un compte hors du groupe ne peut
  même pas lister le répertoire.

![Figure 24 : Arborescence et permissions](captures/19-arborescence-permissions.png)

### 7.3 Accès transversaux par ACL

`chmod` ne connaît qu'**un seul** groupe propriétaire. Pour que la Direction consulte
`Projets` et `Administratif` sans pouvoir les modifier, nous utilisons une **ACL POSIX** :

```bash
setfacl -m  g:Direction:r-x /srv/partages/Projets
setfacl -dm g:Direction:r-x /srv/partages/Projets
```

![Figure 25 : ACL donnant la lecture à Direction sur Projets](captures/20-acl-direction-projets.png)

### 7.4 Configuration Samba

Global :

```ini
security = user
map to guest = Never
passdb backend = tdbsam
interfaces = lo virbr-glsi tailscale0
bind interfaces only = yes
hosts allow = 127.0.0.1 192.168.50.0/24 100.64.0.0/10
hosts deny  = 0.0.0.0/0
server min protocol = SMB2_10
server signing = mandatory
smb encrypt = desired
```

SMB1 est désactivé (vulnérable, cf. WannaCry) et la signature exigée. L'uplink Wi-Fi est
exclu de l'écoute, conformément à la consigne 10 de l'énoncé.

Exemple de partage, `Projets` :

```ini
[Projets]
   comment = Projets et outils de developpement
   path = /srv/partages/Projets
   browseable = yes
   read only = yes
   valid users = @Developpeurs @Direction
   write list = @Developpeurs
   force group = Developpeurs
   create mask = 0660
   directory mask = 2770
   inherit acls = yes
```

`read only = yes` est la valeur par défaut du partage, levée pour les comptes de
`write list` : la Direction consulte, seuls les développeurs écrivent.

`Comptabilite` est en `browseable = no` : il n'apparaît pas dans `net view`. **Ce n'est pas
une protection** — on y accède en tapant son chemin complet — mais une réduction de surface.
La protection réelle vient de `valid users` et des permissions Linux.

![Figure 26 : testparm, configuration effective](captures/21-testparm.png)

![Figure 27 : Connexions actives et partages verrouillés (smbstatus)](captures/32-smbstatus.png)

### 7.5 Permissions Linux et restrictions Samba

Ce sont **deux contrôles successifs**, et l'accès effectif est leur **intersection**.

| | Permissions Linux | Restrictions Samba |
|---|---|---|
| Qui applique | le noyau, sur le système de fichiers | le démon `smbd`, avant tout accès disque |
| Sur quoi | propriétaire, groupe, autres, ACL POSIX | `valid users`, `write list`, `read only`, `browseable` |
| Portée | tout accès, y compris local et SSH | uniquement le protocole SMB |
| Identité | UID/GID Unix | compte de la base `tdbsam`, distincte de `/etc/shadow` |

Trois conséquences que nous avons vérifiées :

1. **Samba autorise, Linux refuse → refusé.** Ajouter `dir01` à `valid users` de
   `[Comptabilite]` sans droit Linux : la connexion réussit, le listage renvoie
   `NT_STATUS_ACCESS_DENIED`, car `smbd` agit avec l'UID de `dir01`.
2. **Linux autorise, Samba refuse → refusé.** `dev01` appartient au groupe propriétaire de
   `Projets`, mais retiré de `valid users` il est bloqué avant tout accès disque.
3. **Un compte Unix sans compte Samba ne peut pas se connecter.** C'est le cas
   d'`admin_glsi` : il existe dans `/etc/passwd`, il a `sudo`, et `smbclient -U admin_glsi`
   échoue en `NT_STATUS_LOGON_FAILURE`.

**Règle de conception** : poser d'abord les droits Linux au plus juste, puis n'utiliser
Samba que pour *restreindre davantage*. Samba ne peut pas accorder ce que le noyau refuse.

### 7.6 Montage CIFS par FQDN

```bash
sudo mount -t cifs //projets.glsi.local/Projets /mnt/projets \
     -o username=dev01,vers=3.0,uid=$(id -u dev01),gid=$(getent group Developpeurs|cut -d: -f3)
```

Résultat de `findmnt -t cifs` :

```
/mnt/projets //projets.glsi.local/Projets cifs rw,vers=3.0,username=dev01,domain=GLSI,
                                               addr=192.168.50.10,iocharset=utf8
```

Le fichier créé depuis Linux appartient bien au bon groupe, ce qui valide le bit setgid :

```
-rwxr-xr-x 1 dev01 Developpeurs 65 Dec 26 00:47 preuve-linux.txt
```

![Figure 28 : Montage CIFS par FQDN](captures/22-montage-cifs-fqdn.png)

### 7.7 Montage persistant et rôle des options

Le mot de passe ne va **pas** dans `/etc/fstab`, qui est lisible par tous en `0644` :

```
//projets.glsi.local/Projets /mnt/projets cifs \
  credentials=/root/.smbcredentials-dev01,vers=3.0,uid=1009,gid=1009,\
  iocharset=utf8,_netdev,nofail 0 0
```

| Option | Rôle | Sans elle |
|---|---|---|
| `credentials=` | identifiants dans un fichier en `600`, lisible par root seul | mot de passe en clair dans `fstab`, lisible par tout utilisateur, et visible dans `ps` pendant le `mount` |
| `vers=3.0` | fixe le dialecte SMB : signature obligatoire et chiffrement du transport | négociation automatique, repli possible sur un dialecte faible — cause n°1 d'un `Permission denied` trompeur |
| `_netdev` | déclare le montage comme dépendant du réseau ; systemd l'ordonne après `network-online.target` | `mount -a` s'exécute avant que le DNS réponde, le montage échoue |
| `nofail` | un échec n'interrompt pas le démarrage | si le serveur est éteint, la machine bascule en mode de secours et attend un mot de passe root sur la console |
| `uid=` / `gid=` | SMB ne transmet pas les UID Linux : décide à qui appartiennent les fichiers vus localement | tout appartient à root, l'utilisateur ne peut pas écrire côté client alors que le serveur l'autorise |

`nofail` protège le démarrage, `_netdev` protège le montage : les deux sont nécessaires et
ne se remplacent pas.

Validation : `sudo mount -a` sans erreur, puis `findmnt -t cifs` après redémarrage.

![Figure 29 : Ligne fstab et droits du fichier d'identifiants](captures/23-fstab-et-credentials.png)

### 7.8 Accès depuis Windows par nom DNS

```powershell
Resolve-DnsName fichiers.glsi.local
Test-NetConnection fichiers.glsi.local -Port 445
net view \\srv-glsi.glsi.local
net use * /delete /y
net use P: \\projets.glsi.local\Projets /user:dev01 *
dir P:
```

L'étoile finale demande le mot de passe à l'invite : il n'est jamais écrit dans la commande.

**Erreur 1219.** Windows n'accepte qu'**un seul jeu d'identifiants par serveur**. Changer de
compte sans purger les sessions renvoie « Plusieurs connexions à un serveur ou à une
ressource partagée par le même utilisateur ne sont pas autorisées ». D'où le
`net use * /delete /y` systématique. Nuance : Windows indexe ses sessions par **nom de
serveur**, pas par adresse, donc `projets.glsi.local` et `comptabilite.glsi.local` passent
parfois pour deux serveurs distincts — comportement trop fragile pour s'y fier.

**Preuves réalisées depuis le poste Windows `pc-direction`** (Windows 11, relié par Tailscale) :

![Figure 30 : Les huit FQDN résolus depuis Windows par Resolve-DnsName](captures/39-windows-resolution-fqdn.png)

![Figure 31 : Résolution inverse depuis Windows, en interrogeant le BIND de srv-glsi](captures/40-windows-resolution-inverse.png)

![Figure 32 : Ports des services testés par FQDN depuis Windows](captures/41-windows-ports-fqdn.png)

La figure 32 illustre l'exigence du sujet de **relever le port réellement configuré** : le
port VNC 5901, supposé par défaut, est fermé ; la session TigerVNC écoute sur **5902**
(incident 5), et noVNC répond bien sur 6080.

![Figure 33 : net use P: par FQDN avec le compte dev01, et liste des partages visibles](captures/36-windows-netuse-projets.png)

Avant toute authentification, `net view \\srv-glsi.glsi.local` renvoie l'**erreur système 5** :
Samba refuse la liste des partages à une session anonyme. Une fois `dev01` authentifié, la
liste s'affiche, et `Comptabilite` n'y figure pas (`browseable = no`).

![Figure 34 : dev01 crée un fichier depuis Windows dans Projets](captures/37-windows-ecriture-projets.png)

![Figure 35 : dev01 refusé sur Comptabilite (erreur système 5), compta01 accepté sur le même partage](captures/38-windows-refus-dev01-compta.png)

![Figure 36 : compta01 connecté au partage Comptabilite par FQDN](captures/35-windows-netuse-compta01.png)

Le même accès par l'**Explorateur de fichiers**, comme le demande le sujet : Windows réclame
des identifiants pour `comptabilite.glsi.local`, puis affiche le contenu du partage.

![Figure 37 : L'Explorateur demande les identifiants pour comptabilite.glsi.local](captures/45-windows-explorateur-identification.png)

![Figure 38 : \\\\comptabilite.glsi.local\\Comptabilite ouvert dans l'Explorateur avec compta01](captures/46-windows-explorateur-comptabilite.png)

![Figure 39 : admin_glsi existe sous Linux mais n'a pas de compte Samba — connexion refusée](captures/24-controle-deux-niveaux.png)

![Figure 40 : Journaux Samba par client et refus enregistrés](captures/25-journaux-samba.png)

## 8. Mission 6 : matrice de contrôle des accès

Résultats réels, obtenus par `smbclient` sur le FQDN `//fichiers.glsi.local`, en testant
pour chaque compte la connexion, la lecture et la création d'un fichier.

| Compte | Direction | Projets | Comptabilite | Administratif | Commun |
|---|---|---|---|---|---|
| dir01 | **LECT+ECRIT** | LECTURE | REFUSÉ | LECTURE | LECT+ECRIT |
| dir02 | **LECT+ECRIT** | LECTURE | REFUSÉ | LECTURE | LECT+ECRIT |
| dev01 | REFUSÉ | **LECT+ECRIT** | REFUSÉ | REFUSÉ | LECT+ECRIT |
| dev02 | REFUSÉ | **LECT+ECRIT** | REFUSÉ | REFUSÉ | LECT+ECRIT |
| compta01 | REFUSÉ | REFUSÉ | **LECT+ECRIT** | REFUSÉ | LECT+ECRIT |
| compta02 | REFUSÉ | REFUSÉ | **LECT+ECRIT** | REFUSÉ | LECT+ECRIT |
| admin01 | REFUSÉ | REFUSÉ | REFUSÉ | **LECT+ECRIT** | LECT+ECRIT |
| admin02 | REFUSÉ | REFUSÉ | REFUSÉ | **LECT+ECRIT** | LECT+ECRIT |
| support01 | REFUSÉ | REFUSÉ | REFUSÉ | REFUSÉ | LECT+ECRIT |
| support02 | REFUSÉ | REFUSÉ | REFUSÉ | REFUSÉ | LECT+ECRIT |

Les refus apparaissent côté serveur dans `/var/log/samba/` :

```
make_connection_snum: create_connection_session_info failed: NT_STATUS_ACCESS_DENIED
```

![Figure 41 : Matrice de contrôle des accès, testée depuis srv-glsi](captures/26-matrice-acces.png)

La même matrice, testée **depuis le poste Windows** par le binôme, donne exactement les mêmes
résultats pour `dev01`, `compta01` et `dir01` :

![Figure 42 : Matrice de contrôle des accès, testée depuis Windows](captures/34-windows-matrice.png)

Deux cas pris sur le vif, par FQDN :

![Figure 43 : Accès autorisé — dev01 lit et écrit dans Projets](captures/30-acces-autorise-dev01.png)

![Figure 44 : Accès refusé — dev01 sur Comptabilite, puis compta01 sur le même partage](captures/31-acces-refuse-dev01.png)

La figure 44 est la démonstration la plus nette de la politique : `dev01`, dont `id` montre
qu'il n'appartient qu'à `Developpeurs` et `Collaborateurs`, reçoit
`NT_STATUS_ACCESS_DENIED` ; `compta01`, membre de `Comptabilite`, liste le contenu du
**même** partage. Ce n'est donc ni le nom, ni le réseau, ni le service qui bloque : c'est
le compte.

### 8.1 Justification de la politique

**dir01 — Direction générale : lecture seule sur Projets et Administratif.**

La direction doit pouvoir consulter l'avancement des projets et les documents
administratifs sans passer par un intermédiaire ; lui refuser tout accès obligerait à des
copies manuelles dans `Commun`, ce qui multiplierait les versions. Mais elle n'est pas
productrice de ces contenus : l'écriture lui permettrait d'altérer un livrable sans que le
service responsable en soit informé, ce qui romprait la traçabilité. C'est le **besoin d'en
connaître** — le droit minimal qui couvre le besoin réel.

`Comptabilite` reste refusé **même à la direction** : c'est une **séparation des fonctions**.
Les pièces comptables engagent la responsabilité de l'entreprise, le service Comptabilité en
est seul dépositaire, et un accès direct au fichier brut affaiblirait leur valeur probante.
La direction obtient l'information par les états que la comptabilité produit.

**support01 — Support informatique : aucun accès aux données métier.**

Le support administre **le serveur**, pas **les données**. Il intervient par SSH avec
`admin_glsi` : redémarrer `smbd`, lire `/var/log/samba/`, corriger une ACL. Aucune de ces
tâches n'exige de lire le contenu des fichiers. Lui donner un accès en lecture aux cinq
partages créerait un **compte transversal qui voit tout** — la cible privilégiée d'une
attaque — et viderait la matrice de son sens.

Le support dispose déjà, par `sudo`, d'un pouvoir supérieur. La différence est essentielle :
une action sous `sudo` est **journalisée et exceptionnelle**, alors qu'un accès Samba
permanent est silencieux et quotidien. On accepte le pouvoir sous condition de traçabilité,
on refuse l'accès routinier.

**Note sur admin01.** C'est un utilisateur du service Administration, pas un administrateur
système. L'administrateur du serveur est `admin_glsi`, qui n'a volontairement **aucun compte
Samba** : il n'a rien à faire dans les partages.

## 9. Mission 7 : scénario d'intégration

Parcours complet d'un nouveau développeur, intégralement par FQDN.

| # | Étape | Preuve |
|---|---|---|
| 1 | Le poste obtient sa configuration par DHCP | journal Kea, `kea-leases4.csv` |
| 2 | Il résout `srv-glsi` et `projets.glsi.local` par le DNS interne | `dig`, `Resolve-DnsName` |
| 3 | `admin_glsi` ouvre une session SSH par FQDN | `journalctl -u ssh \| grep Accepted` |
| 4 | Depuis Windows, accès au partage Projets par son nom | `net use P: \\projets.glsi.local\Projets` |
| 5 | Depuis Linux, montage CIFS du même partage par FQDN | `findmnt -t cifs` |
| 6 | Un fichier créé d'un côté est visible de l'autre | `ls -l /mnt/projets`, `dir P:` |
| 7 | L'accès à Comptabilite est refusé | `Erreur système 5`, `NT_STATUS_ACCESS_DENIED` |
| 8 | Explication de la chaîne complète | ci-dessous |

Preuves, étape par étape :

| # | Figure(s) |
|---|---|
| 1 | figure 7 (bail obtenu par le client) |
| 2 | figures 15 (client Linux) et 30 (client Windows) |
| 3 | figure 16 (port 22 en écoute) et figure 32 (port 22 joignable par FQDN depuis Windows) |
| 4 | figure 33 (`net use P:` par FQDN) |
| 5 | figures 28 et 29 (montage CIFS ponctuel et persistant) |
| 6 | figures 34 et 45 (Windows → Linux), figure 46 (Linux → Windows) |
| 7 | figure 35 (erreur système 5 sous Windows) et figure 44 (`NT_STATUS_ACCESS_DENIED` sous Linux) |

![Figure 45 : Depuis Linux, le fichier créé sous Windows (test-windows.txt) et celui créé sous Linux sont dans le même partage](captures/33-fichier-croise-linux.png)

Et dans l'autre sens, le fichier créé sous Linux est lu depuis Windows :

![Figure 46 : Depuis Windows, lecture du fichier créé sous Linux dans le même partage](captures/47-windows-lit-fichier-linux.png)

### 9.1 La chaîne de fonctionnement

| # | Maillon | Ce qui se passe |
|---|---|---|
| 1 | **DHCP** | le poste diffuse un `DHCPDISCOVER` ; Kea répond avec adresse, masque, passerelle, **DNS** et domaine de recherche |
| 2 | **DNS** | le poste interroge `192.168.50.10`, reçu à l'étape 1 ; BIND9, autoritaire sur `glsi.local`, renvoie l'adresse |
| 3 | **Transport** | le client ouvre une session TCP sur le port 445 de cette adresse |
| 4 | **Authentification** | `smbd` vérifie le mot de passe dans la base `tdbsam`, **distincte de `/etc/shadow`** |
| 5 | **Autorisation Samba** | `valid users` autorise la connexion, `write list` décide de l'écriture |
| 6 | **Permissions Linux** | `smbd` agit avec l'UID du compte ; le noyau vérifie `drwxrws--- root Developpeurs` |
| 7 | **Accès effectif** | il faut que 4, 5 **et** 6 soient toutes favorables : l'accès est l'**intersection** des contrôles |

**Ce qu'il faut retenir** : une seule panne sur ce chemin se manifeste toujours comme une
panne du **dernier** maillon. Un DNS mal distribué par DHCP (étape 1) se voit comme « le
partage n'existe pas » (étape 3). D'où notre méthode de diagnostic : remonter la chaîne du
bas vers le haut — lien, adresse, résolution, port, authentification, autorisation — et
jamais en devinant.

## 10. Mission 8 : diagnostic et résolution d'incidents

Les incidents 1, 5, 9, 10, 11 et 12 sont **réellement survenus** pendant notre déploiement.
Les incidents 2, 3, 4, 6, 7 et 8 ont été **reproduits** pour l'exercice, côté client (VM Kali),
sans modifier la configuration du serveur : chacun est capturé avec son symptôme, son
diagnostic et sa validation.

### Incident 1 — Kea refuse de lire sa configuration *(réellement rencontré)*

**Symptôme.** `kea-dhcp4 -t /etc/kea/kea-dhcp4.conf` renvoie `Unable to open file`, alors
que le fichier existe et que la commande est lancée en root.

**Vérifications.**

```bash
sudo ls -ld /etc/kea                       # drwxr-x--- _kea _kea
grep -iE 'User|ExecStart' /usr/lib/systemd/system/kea-dhcp4-server.service
sudo journalctl -k | grep -i 'apparmor.*kea'
```

**Cause.** Le journal noyau est sans ambiguïté :

```
apparmor="DENIED" operation="capable" profile="kea-dhcp4" capname="dac_override"
```

Le paquet Ubuntu fait tourner `kea-dhcp4` sous l'utilisateur `_kea`, confiné par
`/etc/apparmor.d/usr.sbin.kea-dhcp4`. Notre fichier était déposé en `root:root` : pour le
lire, Kea devait s'appuyer sur la capacité `CAP_DAC_OVERRIDE`, que le profil n'accorde pas.
D'où un « fichier introuvable » pour un fichier parfaitement présent.

**Correction.**

```bash
sudo install -o _kea -g _kea -m 0640 kea-dhcp4.conf /etc/kea/kea-dhcp4.conf
sudo chown _kea:_kea /var/log/kea /var/lib/kea      # règles "owner" du profil
sudo -u _kea kea-dhcp4 -t /etc/kea/kea-dhcp4.conf   # test sous le bon utilisateur
```

**Validation.** Le service démarre, `listening on interface virbr-glsi`. Lancer le contrôle
de syntaxe **sous `_kea`** vérifie du même coup la syntaxe, les permissions et le
confinement.

![Figure 47 : Refus AppArmor de dac_override dans le journal noyau](captures/28-incident-apparmor-kea.png)

### Incident 2 — Le nom DNS ne se résout pas, la connectivité IP fonctionne

**Symptôme.** `ping 192.168.50.10` répond, `ping srv-glsi.glsi.local` renvoie « Nom ou
service inconnu ».

**Provoquer.** Côté Linux, retirer un `A` sans incrémenter le *serial*. Côté Windows,
`tailscale set --accept-dns=false` — changer le DNS de l'interface **ne suffit pas**, les
règles NRPT étant évaluées avant la configuration d'interface.

**Vérifications.**

```bash
resolvectl status                           # quel résolveur le client utilise-t-il ?
dig @192.168.50.10 srv-glsi.glsi.local A    # isole "client mal configuré" de "zone cassée"
sudo named-checkzone glsi.local /etc/bind/zones/db.glsi.local
sudo rndc zonestatus glsi.local
sudo rndc flush ; Clear-DnsClientCache
Get-DnsClientNrptPolicy                     # côté Windows
```

**Causes et corrections.**

| Cause | Correction |
|---|---|
| client sur un DNS public | corriger `domain-name-servers` dans Kea, renouveler le bail |
| enregistrement absent | l'ajouter, **incrémenter le serial**, `rndc reload` |
| serial non incrémenté | les caches gardent l'ancienne version |
| point final oublié | BIND produit `srv-glsi.glsi.local.glsi.local.` — ajouter le point |
| `allow-query` trop restrictif | ajouter le réseau à l'ACL `reseau-labo` |
| `accept-dns` désactivé | `tailscale set --accept-dns=true` |
| `nslookup` échoue seul | **faux positif** : utiliser `Resolve-DnsName` (section 5.6) |

**Validation.** Les huit FQDN résolvent depuis un client Linux et un client Windows.

**Reproduction réelle (client Kali).** Nous avons remplacé le DNS distribué par une adresse
où aucun serveur ne répond (`192.168.50.99`). Le ping par adresse passe, le ping par nom
échoue : la panne est bien dans la résolution, pas dans le réseau.

![Figure 48 : Incident DNS reproduit — le ping par IP répond, le ping par nom échoue](captures/49-incident-dns-symptome.png)

`dig @192.168.50.10` répond correctement : le serveur et la zone sont sains, c'est le client
qui interroge le mauvais serveur. La correction consiste à redemander la configuration au
DHCP (`dhcpcd -n eth3`), qui réécrit `/etc/resolv.conf` avec `nameserver 192.168.50.10` et
`domain glsi.local`. Le ping par nom repasse.

![Figure 49 : Diagnostic (dig direct sur le serveur), correction par DHCP et validation](captures/50-incident-dns-correction.png)

### Incident 3 — SSH refuse la connexion

**Lecture du message avant toute commande** — les trois erreurs ont trois causes
différentes :

| Message | Signification |
|---|---|
| `Could not resolve hostname` | problème DNS → incident 2 |
| `Connection refused` | le port est atteint, **rien n'écoute** → service arrêté |
| `Connection timed out` | aucune réponse → **pare-feu** ou routage |
| `Permission denied` | le service répond, l'**authentification** échoue |

**Vérifications.** `systemctl status ssh`, `ss -tlnp | grep :22`, `sudo sshd -T | grep -E
'port|permitrootlogin|allowgroups'`, `sudo passwd -S admin_glsi`, `journalctl -u ssh`.

**Piège rencontré.** `systemctl is-active ssh` renvoyait `inactive` alors que le port 22
écoutait : Ubuntu utilise l'**activation par socket**, il faut interroger `ssh.socket`.

**Correction.** Démarrer le service, ouvrir le pare-feu
(`ufw allow from 192.168.50.0/24 to any port 22 proto tcp`), déverrouiller le compte
(`passwd -u`). Un compte en `nologin` est normal pour nos comptes Samba : utiliser
`admin_glsi`.

**Reproduction réelle (client Kali).** Deux causes reproduites. Une faute de frappe dans le
nom (`glsi.lcoal`) donne `Could not resolve hostname` : c'est un problème de DNS, pas de SSH.
Avec le bon nom, `nc -zv` confirme que le port 22 est ouvert ; un mauvais mot de passe donne
alors `Permission denied (publickey,password)` : le service fonctionne, c'est
l'authentification qui échoue.

![Figure 50 : Incident SSH reproduit — nom mal saisi, puis mauvais mot de passe](captures/51-incident-ssh-symptome.png)

Le journal du serveur enregistre chaque échec, avec le compte visé et l'adresse du client
(`192.168.50.100`, la VM Kali). **Validation** : avec le bon mot de passe, la connexion par
FQDN aboutit (figure 17) et le journal l'enregistre comme `Accepted password` (figure 18).

![Figure 51 : Journal SSH de srv-glsi — les tentatives échouées depuis le client Kali](captures/56-incident-ssh-journal.png)

### Incident 4 — RDP échoue

**Vérifications.** Côté Linux : `dig +short pc-direction.glsi.local`,
`nc -zv pc-direction.glsi.local 3389`. Côté Windows : `fDenyTSConnections` doit valoir 0,
`Get-Service TermService`, `Get-NetFirewallRule -DisplayGroup "Bureau à distance"`,
`Get-LocalGroupMember`.

**Causes.** Enregistrement DNS absent ; A pointant vers l'adresse du labo alors que le poste
est joint par Tailscale ; Bureau à distance désactivé ; pare-feu ; utilisateur hors du
groupe autorisé ; échec de négociation NLA — à corriger par `/sec:nla`, **jamais** en
désactivant NLA.

**Reproduction réelle (client Kali vers pc-direction).** La méthode d'élimination se fait
couche par couche : le nom résout (`getent hosts`), le port 3389 répond (`nc -zv`), donc DNS,
réseau et pare-feu sont bons. Le test `xfreerdp3 +auth-only`, qui vérifie seulement
l'authentification sans ouvrir de session, renvoie `ERRCONNECT_LOGON_FAILURE` avec un mauvais
mot de passe : la cause est l'identifiant. **Validation** : avec le mot de passe réinitialisé
(`net user tpuser *`) et `tpuser` membre des Utilisateurs du Bureau à distance (figure 19), la
session s'ouvre par le FQDN (figure 21).

![Figure 52 : Incident RDP reproduit — DNS et port valides, échec d'authentification](captures/54-incident-rdp.png)

### Incident 5 — VNC refuse de démarrer *(réellement rencontré)*

**Symptôme.**

```
Fatal server error:
(EE) Cannot establish any listening sockets - Make sure an X server isn't already running
```

**Vérifications.**

```bash
ls -l /tmp/.X11-unix/        # X0 seulement : :1 semble libre
ss -xl | grep X11-unix       # @/tmp/.X11-unix/X0 ET @/tmp/.X11-unix/X1
ps -eo cmd | grep Xwayland
```

**Cause.** Sous GNOME/Wayland, Xwayland réserve `:0` **et** `:1` par des **sockets
abstraites**, qui n'apparaissent pas comme fichiers dans `/tmp/.X11-unix`. Tester la seule
présence du fichier conclut à tort que l'affichage est libre.

**Correction.** Retenir un affichage réellement libre, en interrogeant aussi `ss -xl` :

```bash
vncserver :2 -geometry 1280x800 -depth 24 -localhost no -SecurityTypes VncAuth
```

Le port RFB devient **5902**, et websockify doit être reconfiguré vers `localhost:5902`.

**Validation.** `ss -tln | grep 5902` renvoie bien `Xtigervnc` en écoute, et
`http://srv-glsi.glsi.local:6080/vnc.html` répond `200`. Correction appliquée et vérifiée.

![Figure 53 : Sockets abstraites Xwayland occupant l'affichage :1](captures/29-incident-xwayland-display.png)

### Incident 6 — Le partage est visible mais l'accès est refusé

**Vérifications, dans cet ordre.**

```bash
sudo pdbedit -L -v | grep -A3 dev01     # compte Samba présent et actif ? [U] vs [D]/[L]
id dev01 ; getent group Developpeurs    # appartenance aux groupes
testparm -s | sed -n '/\[Projets\]/,/^\[/p'
ls -ld /srv/partages/Projets            # cause la plus fréquente
getfacl -p /srv/partages/Projets
sudo tail -40 /var/log/samba/log.<client>
```

**Causes.** Compte Unix sans compte Samba (`smbpasswd -a` puis `-e`) ; utilisateur hors du
groupe — **penser à la reconnexion** ; permissions Linux trop strictes ; **bit setgid
manquant**, qui fait changer les fichiers de groupe ; `write list` oublié.

**Reproduction réelle.** `dev01` tente d'accéder à Comptabilite : refus côté Linux
(figure 44) et côté Windows avec l'erreur 5 (figure 35) ; le journal Samba l'enregistre
(figure 40). Le diagnostic, à faire dans l'ordre, montre la cause : le partage n'admet que
`@Comptabilite` et `dev01` n'appartient qu'à `Developpeurs` et `Collaborateurs`. Ici le refus
est **voulu** (matrice d'accès) : la « correction » serait d'ajouter le compte au groupe
(`usermod -aG Comptabilite`), ce que la politique interdit.

![Figure 54 : Diagnostic du refus — valid users = @Comptabilite, dev01 hors du groupe](captures/55-incident-samba-diagnostic.png)

### Incident 7 — Le montage CIFS retourne `Permission denied`

**Vérifications.** `dmesg | tail | grep -i cifs` nomme souvent la cause.
`smbclient //projets.glsi.local/Projets -U dev01 -c ls` isole « droits » de « montage ».
Essayer `vers=3.0`, `3.1.1`, `2.1` — **jamais `1.0`**. Vérifier `cifs-utils`, et le fichier
d'identifiants : pas d'espace autour du `=`, mode `600`.

**Côté Windows**, `Erreur système 1219` : purger avec `net use * /delete /y` (section 7.8).

**Reproduction réelle (client Kali).** Mauvais mot de passe : `mount error(13): Permission
denied`. Dialecte forcé à `vers=1.0` : `mount error(95): Operation not supported`, car Samba
refuse SMB1. `dmesg` distingue les deux (`-13` à la création de session, `-95` à la
négociation). **Validation** : avec le fichier d'identifiants et `vers=3.0`, le montage par
FQDN réussit (figure 28).

![Figure 55 : Incident CIFS reproduit — erreur 13 (identifiants) et 95 (SMB1 refusé)](captures/52-incident-cifs-permission-denied.png)

### Incident 8 — Le montage persistant échoue au démarrage

**Symptôme.** Le montage marche après `mount -a` à la main, mais `/mnt/projets` est vide
après redémarrage. Ou pire : la machine démarre en mode de secours.

**Vérifications.** `systemctl --failed`, `journalctl -b -u mnt-projets.mount`,
`cat /etc/fstab` (six champs, aucun espace dans les options),
`getent hosts projets.glsi.local`.

**Causes.** `_netdev` absent — le montage s'exécutait avant le réseau. `nofail` absent et
serveur éteint — la machine reste bloquée. Chemin du fichier d'identifiants non absolu.
Droits ≠ 600. Espace dans la liste d'options.

**Validation.** `sudo reboot`, puis `findmnt -t cifs` sans aucune commande manuelle.

**Reproduction réelle (client Kali).** Une ligne fstab pointant vers un fichier
d'identifiants absent : `mount -a` renvoie `error 2 ... opening credential file`. Grâce à
`nofail`, l'erreur n'empêche pas le reste des montages ni le démarrage. Correction : restaurer
la sauvegarde `/etc/fstab.bak` faite avant la modification, puis `systemctl daemon-reload`.
**Validation** : sur `srv-glsi`, `umount` puis `mount -a` remonte le partage depuis fstab
(figure 29).

![Figure 56 : Incident fstab reproduit — fichier d'identifiants absent, puis restauration](captures/53-incident-fstab.png)

### Incident 9 — Kea tourne mais ne distribue aucun bail *(réellement rencontré)*

**Symptôme.** `systemctl is-active kea-dhcp4-server` répond `active`, la configuration est
valide, et pourtant aucun client n'obtient d'adresse : le poste retombe en APIPA
(`169.254.x.x`) après `soliciting a DHCP lease`.

**Vérifications.**

```bash
journalctl -u kea-dhcp4-server | grep -E 'OPEN_SOCKET|NO_SOCKETS'
ss -ulnp | grep ':67'
ps -eo pid,cmd | grep dnsmasq
```

**Cause.** Le journal est sans ambiguïté :

```
DHCPSRV_OPEN_SOCKET_FAIL  failed to bind fallback socket to address 192.168.50.1,
                          port 67 : Address already in use - is another DHCP server running?
DHCPSRV_NO_SOCKETS_OPEN   no interface configured to listen to DHCP traffic
```

Le **dnsmasq du réseau libvirt `default`** occupe déjà `0.0.0.0:67`. Kea ouvre une socket
RAW pour recevoir, mais aussi une socket UDP de repli pour émettre ; cette dernière échoue
et Kea renonce à écouter. Le service reste pourtant `active`, d'où le diagnostic trompeur.

**Correction.** Arrêter le réseau `default` pendant les travaux du laboratoire, puis
redémarrer Kea :

```bash
sudo virsh net-destroy default
sudo systemctl restart kea-dhcp4-server
```

**Validation.** `DHCPSRV_CFGMGR_ADD_IFACE listening on interface virbr-glsi` sans
`NO_SOCKETS_OPEN`, puis un bail réellement obtenu par un client (figure 7).

**Ce que l'incident enseigne.** `systemctl is-active` prouve que le processus tourne, pas
qu'il rend le service. C'est aussi une illustration directe de la question 3 de la
mission 2 : deux serveurs DHCP sur un même segment, dont un non désiré.

### Incident 10 — Kea refuse de démarrer après le nettoyage des baux *(réellement rencontré)*

**Symptôme.** Après correction de l'incident 9, le service ne démarre plus du tout.

**Cause.**

```
DHCPSRV_MEMFILE_FAILED_TO_OPEN  Could not open lease file:
                                Unable to read PID from file '/var/lib/kea/kea-leases4.csv.pid'
DHCP4_INIT_FAIL                 failed to initialize Kea server
```

Le *Lease File Cleanup*, déclenché toutes les heures, s'était interrompu en laissant un
fichier PID périmé. Kea refuse alors d'ouvrir sa base de baux.

**Correction.**

```bash
sudo systemctl stop kea-dhcp4-server
sudo rm -f /var/lib/kea/kea-leases4.csv.{pid,1,2,output,completed}
sudo chown -R _kea:_kea /var/lib/kea
sudo systemctl restart kea-dhcp4-server
```

**Validation.** Service `active`, aucune ligne `ERROR` dans le journal, et le client
obtient `192.168.50.100` avec toutes les options attendues.

### Incident 11 — noVNC affiche la page mais ne se connecte pas *(réellement rencontré)*

**Symptôme.** Depuis le client Kali, `http://srv-glsi.glsi.local:6080/vnc.html` s'affiche,
mais le bouton *Connect* renvoie « Failed to connect to server ».

**Vérifications.** La page est servie, donc le DNS, le port 6080 et websockify fonctionnent.
Le journal du service montre la cause :

```
journalctl -u novnc-glsi    →  proxying from :6080 to localhost:5901
systemctl cat novnc-glsi    →  ExecStart=... 6080 localhost:5902
```

**Cause.** Le fichier de service avait été corrigé vers le port réel **5902** (incident 5),
mais le processus websockify en cours datait d'avant la correction et relayait toujours
vers **5901**, où rien n'écoute. Modifier un fichier d'unité ne change pas un processus
déjà lancé.

**Correction.** `sudo systemctl restart novnc-glsi`.

**Validation.** Le journal indique `proxying from :6080 to localhost:5902`. Depuis le client,
*Connect* n'échoue plus : le serveur VNC répond et **demande son mot de passe** (figure 22),
preuve que la chaîne navigateur → websockify → TigerVNC est rétablie et que l'accès reste
protégé par authentification.

### Incident 12 — Chaque connexion par nom prend 10 secondes *(réellement rencontré)*

**Symptôme.** Sur `srv-glsi`, `smbclient` et `mount -t cifs` vers `fichiers.glsi.local`
fonctionnent, mais chaque commande attend une dizaine de secondes.

**Vérifications.**

```
time getent ahostsv4 fichiers.glsi.local   →  0,003 s
time getent ahostsv6 fichiers.glsi.local   →  10,0 s
dig AAAA fichiers.glsi.local.home @127.0.0.53   →  aucune réponse (12 s)
```

**Cause.** Le système demande aussi une adresse IPv6 (AAAA). BIND répond qu'il n'y en a
pas ; la bibliothèque de résolution essaie alors les **domaines de recherche** un par un,
dont `home`, fourni par la box Internet sur l'interface Wi-Fi. La question
`fichiers.glsi.local.home` part vers la box, qui ne répond jamais : 10 secondes perdues à
chaque résolution.

**Correction.** Retirer le domaine de recherche de la box sur l'interface Wi-Fi :
`sudo resolvectl domain wlp58s0 ""`. La correction est temporaire (elle saute à la
reconnexion Wi-Fi) ; la solution durable est de ne pas mélanger le domaine de recherche
de la box et celui du laboratoire, par exemple en publiant le domaine du labo seul par DHCP.

**Validation.** `getent ahostsv6 fichiers.glsi.local` répond immédiatement, et les
connexions Samba sont instantanées.

### Récapitulatif

| # | Incident | Cause chez nous | Validation finale |
|---|---|---|---|
| 1 | Kea ne lit pas sa config | **AppArmor refuse `dac_override`** | service actif |
| 2 | Nom non résolu | DNS public, serial non incrémenté, NRPT | les 8 FQDN résolvent |
| 3 | SSH refusé | `ssh.socket` et non `ssh.service` | `ssh admin_glsi@srv-glsi.glsi.local` |
| 4 | RDP échoue | A manquant ou RDP désactivé | RDP sur `pc-direction.glsi.local` |
| 5 | VNC ne démarre pas | **Xwayland réserve `:1`** | port 5902 en écoute, page `vnc.html` en 200 |
| 6 | Accès refusé au partage | compte Samba absent, permissions | lecture + écriture par FQDN |
| 7 | CIFS `Permission denied` | `vers=` incompatible | `findmnt -t cifs` |
| 8 | Persistant échoue au boot | `_netdev` absent | `findmnt` après redémarrage |
| 9 | **Kea actif mais aucun bail** | **dnsmasq de `default` tient le port 67** | bail obtenu par le client |
| 10 | **Kea ne démarre plus** | **PID périmé du nettoyage de baux** | service actif, zéro erreur |
| 11 | **noVNC ne se connecte pas** | **websockify relaie encore vers 5901** | session ouverte par FQDN |
| 12 | **10 s à chaque connexion** | **domaine de recherche `home` de la box** | résolution instantanée |

## 11. Différences entre l'énoncé et notre réalisation

| Point de l'énoncé | Notre réalisation | Pourquoi |
|---|---|---|
| Services « déjà installés » | Kea, BIND9, noVNC et cifs-utils **installés par nous** | ils n'existaient que dans les VM des TP précédents |
| `srv-glsi` sur VM Ubuntu Server | l'**hôte Linux** lui-même | Samba, SSH et VNC y étaient déjà, et il porte Tailscale |
| Clients sur le même réseau physique | poste Windows relié par **Tailscale** | les deux postes sont dans des réseaux domestiques distincts |
| Client Windows en DHCP | DHCP démontré sur les **VM** | le DHCP repose sur des broadcasts, qui ne traversent pas Tailscale |
| `pc-direction` dans 192.168.50.0/24 | A vers **100.70.54.121** | le poste n'est pas sur le réseau isolé |
| `nslookup` pour tester le DNS | `Resolve-DnsName` + `nslookup <nom> <serveur>` | `nslookup` contourne le NRPT du split DNS (section 5.6) |
| Port noVNC 6080 | 6080 pour le proxy, **5902** pour le RFB | `:1` est réservé par Xwayland (incident 5) |
| Groupe de 3 à 4 étudiants | binôme de 2 | section 9 de l'énoncé prévoit les deux |
| Service Commercial (3 personnes) | pas de groupe ni de compte dédié | ses besoins (partage commun) sont couverts par le groupe Collaborateurs et le partage Commun |

## 12. Conclusion, limites et recommandations

### Ce que nous avons démontré

Un poste arrivant sur le réseau obtient automatiquement ses paramètres IPv4, résout les noms
du domaine interne, administre le serveur à distance et accède aux partages depuis Windows
comme depuis Linux, en étant contraint par une politique d'accès explicite et vérifiée
compte par compte.

Le fil conducteur est le DNS. Sans lui chaque service reste joignable par adresse, mais
l'infrastructure n'est plus exploitable : il faudrait reconfigurer chaque poste à chaque
changement d'adresse. Avec lui, l'adresse devient un détail d'implémentation.

### Limites constatées

1. **Le DHCP ne traverse pas le VPN.** Les messages DHCP étant des broadcasts de niveau 2,
   les preuves de la mission 2 ont été faites sur les VM du réseau isolé. Pour que le poste
   Windows accède quand même aux services par FQDN, nous combinons un **subnet router**
   (l'hôte annonce `192.168.50.0/24`) et un **split DNS** (nameserver `100.76.192.22`
   restreint à `glsi.local`). Le plan d'adressage de l'énoncé est ainsi respecté
   intégralement.
2. **Passerelle et serveur sur la même machine.** En production, un serveur de fichiers ne
   devrait pas router : une faille sur Samba donnerait accès au routage.
3. **Un seul serveur DNS.** Son arrêt rend tous les services inaccessibles par leur nom,
   c'est-à-dire inaccessibles tout court dans la logique de l'énoncé.
4. **noVNC en HTTP.** Le service fonctionne, mais `vnc.html` est servi en clair : le
   transport n'est protégé que par le chiffrement WireGuard de Tailscale, protection
   **externe au service**. De plus, le protocole VNC ne chiffre que l'authentification, pas
   le contenu de l'écran, et son mot de passe est limité à **8 caractères utiles**.
5. **Authentification par mot de passe uniquement**, sans clé ni second facteur.
6. **Trois bases de comptes** : `/etc/passwd`, `tdbsam`, et les comptes locaux Windows.
   Cette duplication est la première source de divergence dans la durée.

### Recommandations

**Court terme, réalisable sur cette maquette**

1. SSH par clé : `PasswordAuthentication no`, `PermitRootLogin no`, `AllowGroups`.
2. VNC par tunnel : `vncserver -localhost yes` et `ssh -L 5902:localhost:5902`.
3. TLS devant noVNC, avec un certificat interne.
4. DNS secondaire en `type slave`, transfert restreint par **TSIG** — déjà pratiqué au TP DNS.
5. Audit des accès Samba : `log level = 2 auth:3` et centralisation des journaux.
6. Expiration des mots de passe : `chage -M 90`.

**Moyen terme, en production**

1. **DHCP snooping** et **port security** contre les serveurs DHCP non autorisés.
2. **802.1X** : aucun équipement ne parle avant authentification.
3. **Segmentation par VLAN** : séparer Comptabilité et Direction, pour que le contrôle
   d'accès ne repose pas uniquement sur Samba.
4. **Annuaire centralisé** (Samba AD DC, ou LDAP + Kerberos) pour supprimer la triple base
   de comptes.
5. **Sauvegarde de `/srv/partages`** : le contrôle d'accès protège de la lecture, pas de la
   perte.
6. **Supervision** : alerte sur l'arrêt de `named`, `kea-dhcp4-server` ou `smbd`, et sur
   l'épuisement de la plage DHCP.

### Enseignement principal

Les services réseau ne valent que par leur **intégration**. Chacun pris isolément est
simple ; c'est leur enchaînement — DHCP qui distribue le DNS, DNS qui nomme les services,
services qui authentifient, noyau qui autorise — qui fait l'infrastructure. C'est aussi ce
qui rend le diagnostic contre-intuitif : **une panne se manifeste toujours à l'étape qui
suit celle où elle se produit**. Deux de nos incidents réels l'illustrent bien — un refus de
capacité AppArmor s'est présenté comme un fichier introuvable, et une socket invisible comme
un serveur X déjà lancé. D'où la méthode retenue : remonter la chaîne du bas vers le haut,
une couche à la fois, au lieu de deviner.
