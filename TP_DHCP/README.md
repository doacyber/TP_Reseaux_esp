# TP DHCP : Serveur DHCP avec ISC Kea

**Établissement :** Université Cheikh Anta Diop de Dakar, École Supérieure Polytechnique (ESP)  
**Cours :** Services Réseaux Avancés, DGI-ESP, Licence 3 GLSI, année 2026-2027  
**Enseignant :** Dr. GUEYE  
**Binôme :** Pape Moussa Gassama et Omar Aminata Diop  
**Date :** 8 décembre 2026  

---

## Sommaire

1. [Introduction et objectifs](#1-introduction-et-objectifs)
2. [Environnement et architecture](#2-environnement-et-architecture)
3. [Tâche 1 : installation et configuration de Kea](#3-tâche-1--installation-et-configuration-de-kea)
4. [Tâche 2 : validation de la syntaxe et redémarrage](#4-tâche-2--validation-de-la-syntaxe-et-redémarrage)
5. [Tâche 3 : observation du cycle DORA avec Wireshark](#5-tâche-3--observation-du-cycle-dora-avec-wireshark)
6. [Tâche 4 : vérification de la réservation par adresse MAC](#6-tâche-4--vérification-de-la-réservation-par-adresse-mac)
7. [Tâche 5 : backend MySQL et API REST](#7-tâche-5--backend-mysql-et-api-rest)
8. [Différences entre l'énoncé et notre réalisation](#8-différences-entre-lénoncé-et-notre-réalisation)
9. [Conclusion](#9-conclusion)

---

## 1. Introduction et objectifs

Le protocole **DHCP (Dynamic Host Configuration Protocol)** distribue automatiquement aux postes d'un réseau leur configuration IP : adresse, masque, passerelle, serveurs DNS et nom de domaine. Sans lui, il faudrait configurer chaque machine à la main.

> **Analogie :** le serveur DHCP fonctionne comme l'accueil d'un hôtel. Un client arrive (Discover), l'accueil lui propose une chambre libre (Offer), le client l'accepte (Request) et l'accueil lui remet la clé pour une durée donnée (ACK). Une réservation, c'est un client habitué à qui l'on garde toujours la même chambre.

Ce TP utilise **ISC Kea**, le successeur moderne du serveur ISC DHCP. Les tâches demandées sont :

1. installer `kea-dhcp4-server` et configurer un subnet avec un pool d'adresses et une réservation par adresse MAC ;
2. valider la syntaxe (`kea-dhcp4 -t`) puis redémarrer le service ;
3. depuis un poste client, provoquer une demande d'adresse et observer le cycle DORA avec Wireshark (filtre `bootp`) ;
4. vérifier que le poste dont le MAC est réservé reçoit systématiquement l'adresse fixée ;
5. basculer le backend vers MySQL (`kea-admin db-init`) et interroger les baux actifs via l'API REST (`lease4-get-all`).

## 2. Environnement et architecture

Le TP a été réalisé avec deux machines virtuelles Kali Linux (KVM/libvirt) sur le poste `omar-hp`. Elles sont reliées par un réseau virtuel **isolé** (`tp-dhcp`), sans DHCP de l'hyperviseur : Kea est le seul serveur DHCP du réseau, ce qui évite toute interférence.

| Élément | Rôle | Système | Adresse / paramètre |
|---|---|---|---|
| `srv-dhcp` | Serveur DHCP Kea et MariaDB | Kali Linux | `eth1` en IP fixe `192.168.10.1/24`, MAC `52:54:00:10:00:01` |
| `poste-client` | Client DHCP | Kali Linux | `eth1` en DHCP, MAC `52:54:00:10:00:42` |
| Réseau du TP | Sous-réseau desservi | `tp-dhcp` (isolé) | `192.168.10.0/24` |
| Pool dynamique | Adresses distribuées | — | `192.168.10.100` à `192.168.10.200` |
| Réservation | Adresse fixe du client | — | `52:54:00:10:00:42` → `192.168.10.50` |

```
     poste-client                         srv-dhcp
  MAC 52:54:00:10:00:42              MAC 52:54:00:10:00:01
  eth1 : adresse par DHCP  <------>  eth1 : 192.168.10.1/24 (Kea + MariaDB)
                 réseau isolé "tp-dhcp" (192.168.10.0/24)
```

**Logiciels et versions utilisés :** Kea DHCPv4 3.0.4, MariaDB 11.8.9, Wireshark 4.6.6 et dhcpcd 10.5.2.

---

## 3. Tâche 1 : installation et configuration de Kea

### 3.1 Installation des paquets

On installe le serveur DHCPv4, l'outil d'administration `kea-admin` (utile pour la tâche 5) et MariaDB, compatible MySQL :

```bash
sudo apt install kea-dhcp4-server kea-admin mariadb-server -y
```

![Figure 1 : Téléchargement des paquets kea-admin et kea-dhcp4-server 3.0.4](captures/01-installation-kea-mariadb.png)
*Figure 1 : Téléchargement des paquets `kea-admin` et `kea-dhcp4-server` en version 3.0.4*

![Figure 2 : Fin de l'installation, service kea-dhcp4-server désactivé par Kali](captures/02-fin-installation-service-desactive.png)
*Figure 2 : Fin de l'installation : sur Kali, le service `kea-dhcp4-server` est installé mais désactivé*

> **Remarque :** Kali Linux désactive par défaut les services réseau nouvellement installés (« It looks like a network service, we disable it »). Il faut donc les activer avec `systemctl enable` (section 4).

### 3.2 Adresse IP fixe du serveur

Un serveur DHCP doit avoir une adresse **fixe** dans le réseau qu'il dessert. L'interface `eth1` a été configurée avec NetworkManager :

```bash
sudo nmcli con add type ethernet ifname eth1 con-name lan-dhcp \
     ipv4.method manual ipv4.addresses 192.168.10.1/24 ipv6.method disabled
sudo nmcli con up lan-dhcp
```

Le fichier de configuration d'origine (un exemple de 23 Ko) a été sauvegardé sous `kea-dhcp4.conf.orig` avant d'être remplacé.

![Figure 3 : Sauvegarde du fichier d'origine et IP fixe 192.168.10.1 sur eth1](captures/03-sauvegarde-config-ip-fixe-eth1.png)
*Figure 3 : Sauvegarde du fichier d'origine (`kea-dhcp4.conf.orig`) et IP fixe `192.168.10.1` sur `eth1`*

### 3.3 Fichier /etc/kea/kea-dhcp4.conf

```json
{
  "Dhcp4": {
    "interfaces-config": {
      "interfaces": [ "eth1" ]
    },

    "lease-database": {
      "type": "memfile",
      "persist": true,
      "name": "/var/lib/kea/kea-leases4.csv"
    },

    "valid-lifetime": 3600,
    "renew-timer": 900,
    "rebind-timer": 1800,

    "authoritative": true,

    "subnet4": [
      {
        "id": 1,
        "subnet": "192.168.10.0/24",

        "pools": [
          { "pool": "192.168.10.100 - 192.168.10.200" }
        ],

        "option-data": [
          { "name": "routers", "data": "192.168.10.1" },
          { "name": "domain-name-servers", "data": "1.1.1.1, 8.8.8.8" },
          { "name": "domain-name", "data": "glsi.local" }
        ],

        "reservations": [
          {
            "hw-address": "52:54:00:10:00:42",
            "ip-address": "192.168.10.50",
            "hostname": "poste-client"
          }
        ]
      }
    ]
  }
}
```

![Figure 4 : Interface d'écoute eth1, sous-réseau 192.168.10.0/24 et pool](captures/04-config-interface-subnet-pool.png)
*Figure 4 : Interface d'écoute `eth1`, sous-réseau `192.168.10.0/24` et pool d'adresses*

![Figure 5 : Réservation de 192.168.10.50 pour la MAC 52:54:00:10:00:42](captures/05-config-reservation-mac.png)
*Figure 5 : Réservation : la MAC `52:54:00:10:00:42` reçoit toujours `192.168.10.50`*

| Paramètre | Rôle |
|---|---|
| `interfaces-config` | Interface sur laquelle Kea écoute les requêtes DHCP : `eth1` (réseau du TP) |
| `lease-database: memfile` | Les baux sont stockés dans un fichier CSV ; `persist: true` les conserve après un redémarrage |
| `valid-lifetime: 3600` | Durée de validité d'un bail : 1 heure |
| `renew-timer: 900` | T1 : après 15 min, le client demande le renouvellement au même serveur |
| `rebind-timer: 1800` | T2 : après 30 min sans réponse, le client s'adresse à n'importe quel serveur |
| `authoritative: true` | Le serveur répond NAK aux demandes d'adresses qui ne lui appartiennent pas |
| `subnet4` / `id` / `subnet` | Sous-réseau `192.168.10.0/24`, identifié par l'id 1 |
| `pools` | Plage dynamique `192.168.10.100` à `192.168.10.200` (101 adresses) |
| `option-data` | Options envoyées aux clients : passerelle (`routers`), serveurs DNS, domaine `glsi.local` |
| `reservations` | Association fixe MAC → IP. L'adresse réservée (`.50`) est **hors du pool**, pour qu'elle ne soit jamais donnée à un autre poste |

---

## 4. Tâche 2 : validation de la syntaxe et redémarrage

L'option `-t` de `kea-dhcp4` analyse le fichier **sans démarrer le serveur**. En cas d'erreur (JSON mal formé, paramètre inconnu), elle l'indique ; sinon, elle affiche la configuration chargée.

```bash
sudo kea-dhcp4 -t /etc/kea/kea-dhcp4.conf
```

![Figure 6 : Validation réussie, sous-réseau ajouté et écoute sur eth1](captures/06-validation-kea-dhcp4-t.png)
*Figure 6 : Validation réussie : le sous-réseau `192.168.10.0/24` est ajouté et Kea écoute sur `eth1`*

Les deux avertissements (`WARN`) sont normaux : ils signalent simplement que le multi-threading est actif. La configuration étant valide, on active le service au démarrage, puis on le redémarre :

```bash
sudo systemctl enable --now kea-dhcp4-server
sudo systemctl restart kea-dhcp4-server
systemctl status kea-dhcp4-server --no-pager
```

![Figure 7 : Service actif, un premier bail est déjà offert au client](captures/07-service-kea-actif.png)
*Figure 7 : Service `active (running)` ; les journaux montrent déjà un bail offert au poste client*

---

## 5. Tâche 3 : observation du cycle DORA avec Wireshark

Le cycle **DORA** est l'échange de quatre messages par lequel un client obtient une adresse :

| Message | Sens | Rôle |
|---|---|---|
| **D**iscover | client → broadcast | Le client, sans adresse (source `0.0.0.0`), cherche un serveur DHCP |
| **O**ffer | serveur → client | Le serveur propose une adresse et les options réseau |
| **R**equest | client → broadcast | Le client accepte l'offre ; le broadcast prévient les autres serveurs éventuels |
| **A**CK | serveur → client | Le serveur confirme : le bail est attribué |

### 5.1 Préparation du client

Sur le poste client, NetworkManager demandait automatiquement une adresse. Pour provoquer la demande nous-mêmes, on lui retire la gestion de `eth1` et on efface l'adresse :

```bash
sudo nmcli device set eth1 managed no
sudo ip addr flush dev eth1
```

![Figure 8 : L'interface eth1 du client n'a plus d'adresse IPv4](captures/08-client-eth1-sans-adresse.png)
*Figure 8 : L'interface `eth1` du client n'a plus d'adresse IPv4*

### 5.2 Capture et demande d'adresse

Wireshark est lancé sur `eth1` avec le filtre d'affichage `bootp`, puis le client demande une adresse avec `dhcpcd` (`-4` : IPv4, `-1` : une seule demande puis sortie) :

```bash
wireshark -i eth1 -k &
sudo dhcpcd -4 -1 eth1
```

![Figure 9 : dhcpcd obtient un bail, Wireshark affiche les 4 messages DORA](captures/09-dhcpcd-bail-et-wireshark.png)
*Figure 9 : `dhcpcd` obtient un bail ; Wireshark (à droite) affiche les 4 messages DORA*

![Figure 10 : Cycle DORA complet avec le filtre bootp](captures/10-wireshark-cycle-dora-bootp.png)
*Figure 10 : Cycle DORA complet avec le filtre `bootp` : même Transaction ID `0x3a317652` pour les 4 messages*

> **Filtre bootp :** le filtre s'affiche en **jaune** dans Wireshark 4.6. DHCP est une extension de l'ancien protocole BOOTP ; depuis Wireshark 3.0 le filtre s'appelle `dhcp` et `bootp` est conservé comme **alias obsolète**. Il fonctionne, mais `dhcp` est recommandé.

### 5.3 Analyse des paquets

Les paquets ont été analysés avec `tshark`, la version en ligne de commande de Wireshark :

| N° | Source → Destination | Type | Points importants |
|---|---|---|---|
| 26 | `0.0.0.0` → `255.255.255.255` | Discover | Client sans adresse, MAC `52:54:00:10:00:42`, ports UDP 68 → 67 |
| 27 | `192.168.10.1` → `192.168.10.100` | Offer | Adresse proposée `192.168.10.100`, serveur `192.168.10.1`, bail de 3600 s |
| 28 | `0.0.0.0` → `255.255.255.255` | Request | Le client demande l'adresse offerte au serveur `192.168.10.1` |
| 29 | `192.168.10.1` → `192.168.10.100` | ACK | Confirmation : masque /24, routeur `.1`, DNS `1.1.1.1` et `8.8.8.8`, domaine `glsi.local` |

```bash
tshark -r /tmp/wireshark_eth1CGQ7Z3.pcapng -Y 'frame.number==99' -O dhcp | grep -E 'Your|Option: \('
```

![Figure 11 : Options DHCP d'un paquet Offer](captures/11-tshark-options-offer.png)
*Figure 11 : Options DHCP d'un paquet Offer : adresse proposée, masque, routeur, DNS, domaine, durée du bail, identifiant du serveur*

On retrouve exactement les valeurs du fichier de configuration : option 1 (masque `255.255.255.0`), option 3 (routeur), option 6 (DNS), option 15 (`glsi.local`), option 51 (bail de 3600 s), option 54 (identifiant du serveur `192.168.10.1`), options 58 et 59 (T1 = 900 s, T2 = 1800 s).

---

## 6. Tâche 4 : vérification de la réservation par adresse MAC

### 6.1 Problème rencontré : la réservation est ignorée

Lors de la capture précédente, le client a reçu `192.168.10.100` (adresse du pool) au lieu de `192.168.10.50` (adresse réservée), alors que sa MAC est bien celle de la réservation.

**Cause :** au démarrage de la VM, NetworkManager avait déjà obtenu `192.168.10.50` en s'identifiant avec un **client-id** (option 61). `dhcpcd` envoie un client-id **différent**, basé sur un DUID. Par défaut, Kea identifie un client par son client-id : il a donc pris `dhcpcd` pour un **autre client**, et ne pouvait pas lui donner une adresse déjà louée. Il a pris une adresse du pool.

### 6.2 Correction

On demande à Kea d'ignorer le client-id et d'identifier les clients **uniquement par leur adresse MAC**, ce qui correspond exactement à l'objectif d'une réservation par MAC. On ajoute dans la section `Dhcp4` :

```json
"match-client-id": false,
```

![Figure 12 : Ajout de match-client-id false, validation et redémarrage](captures/12-match-client-id-false.png)
*Figure 12 : Ajout de `match-client-id: false`, validation puis redémarrage : le service est actif*

### 6.3 Vérification

Le client redemande une adresse. Son ancien bail (`.100`) n'est plus valable : le serveur répond **NAK** (refus, grâce à `authoritative: true`). Le client recommence alors un cycle DORA complet et reçoit l'adresse réservée.

![Figure 13 : NAK sur l'ancienne adresse puis attribution de 192.168.10.50](captures/13-nak-puis-adresse-reservee.png)
*Figure 13 : NAK sur l'ancienne adresse, puis nouveau DORA : le client obtient `192.168.10.50`*

Pour montrer que l'attribution est **systématique**, l'adresse est effacée puis redemandée trois fois de suite :

```bash
for i in 1 2 3; do
  echo "--- essai $i"
  sudo ip addr flush dev eth1
  sudo dhcpcd -4 -1 eth1 2>&1 | grep -E 'offered|leased'
done
```

![Figure 14 : Trois demandes successives, 192.168.10.50 à chaque fois](captures/14-reservation-trois-essais.png)
*Figure 14 : Trois demandes successives : `192.168.10.50` est attribuée à chaque fois*

**Contre-épreuve :** on change temporairement l'adresse MAC du client. Une MAC non réservée doit recevoir une adresse du pool, et la vraie MAC doit retrouver son adresse réservée.

```bash
sudo ip link set eth1 down
sudo ip link set eth1 address 52:54:00:aa:bb:cc   # MAC non réservée
sudo ip link set eth1 up
sudo dhcpcd -4 -1 eth1                            # → adresse du pool
# puis retour à la vraie MAC 52:54:00:10:00:42    # → 192.168.10.50
```

![Figure 15 : MAC non réservée → pool, MAC réservée → 192.168.10.50](captures/15-mac-differente-adresse-pool.png)
*Figure 15 : MAC `52:54:00:aa:bb:cc` → `192.168.10.101` (pool) ; MAC réservée → `192.168.10.50`*

La réservation fonctionne : le poste de MAC `52:54:00:10:00:42` reçoit systématiquement `192.168.10.50`, alors qu'un autre poste reçoit une adresse du pool.

---

## 7. Tâche 5 : backend MySQL et API REST

Jusqu'ici, les baux étaient stockés dans un fichier CSV (`memfile`). On les stocke maintenant dans une base **MySQL** (ici MariaDB). Cela permet de les consulter en SQL et de partager la base entre plusieurs serveurs DHCP.

### 7.1 Préparation de la base de données

```bash
sudo systemctl enable --now mariadb
```

![Figure 16 : Service MariaDB activé et démarré](captures/16-mariadb-active.png)
*Figure 16 : Service MariaDB activé et démarré*

```sql
sudo mariadb
CREATE DATABASE kea;
CREATE USER 'kea'@'localhost' IDENTIFIED BY 'passer123';
GRANT ALL PRIVILEGES ON kea.* TO 'kea'@'localhost';
FLUSH PRIVILEGES;
SHOW DATABASES;
```

![Figure 17 : Création de la base kea et de l'utilisateur kea](captures/17-creation-base-kea.png)
*Figure 17 : Création de la base `kea` et de l'utilisateur `kea` avec tous les droits sur cette base*

### 7.2 Initialisation du schéma avec kea-admin

`kea-admin db-init` crée toutes les tables dont Kea a besoin, en exécutant le script SQL fourni avec Kea :

```bash
sudo kea-admin db-init mysql -u kea -p passer123 -n kea
```

| Option | Rôle |
|---|---|
| `db-init mysql` | Initialise une base de type MySQL |
| `-u kea` | Utilisateur de la base |
| `-p passer123` | Mot de passe de cet utilisateur |
| `-n kea` | Nom de la base |

![Figure 18 : Initialisation réussie, schéma version 30.0](captures/18-kea-admin-db-init.png)
*Figure 18 : Initialisation réussie : schéma version 30.0*

![Figure 19 : 59 tables créées, dont lease4](captures/19-tables-et-lease4.png)
*Figure 19 : 59 tables créées, dont `lease4` qui contiendra les baux IPv4 (adresse, MAC, durée, expiration…)*

### 7.3 Nouvelle configuration de Kea

L'ancienne version (`memfile`) est sauvegardée dans `kea-dhcp4.conf.memfile`. Trois blocs sont modifiés ou ajoutés :

```json
"lease-database": {
  "type": "mysql",
  "name": "kea",
  "user": "kea",
  "password": "passer123",
  "host": "localhost",
  "port": 3306
},

"hooks-libraries": [
  { "library": "/usr/lib/x86_64-linux-gnu/kea/hooks/libdhcp_mysql.so" },
  { "library": "/usr/lib/x86_64-linux-gnu/kea/hooks/libdhcp_lease_cmds.so" }
],

"control-sockets": [
  {
    "socket-type": "http",
    "socket-address": "127.0.0.1",
    "socket-port": 8000
  }
],
```

![Figure 20 : lease-database en mysql, hooks et socket de contrôle HTTP](captures/20-config-mysql-hooks-api.png)
*Figure 20 : `lease-database` en `mysql`, bibliothèques hooks et socket de contrôle HTTP*

| Bloc | Rôle |
|---|---|
| `lease-database` | Type `mysql`, avec le nom de la base, l'utilisateur, le mot de passe, l'hôte et le port 3306 |
| `libdhcp_mysql.so` | Depuis Kea 2.6, le support MySQL est un **hook** séparé qu'il faut charger ; sinon Kea refuse le type `mysql` |
| `libdhcp_lease_cmds.so` | Hook qui ajoute les commandes de gestion des baux, dont `lease4-get-all` |
| `control-sockets` (`http`) | Ouvre l'API REST sur `127.0.0.1:8000`. Depuis Kea 3.0, le serveur DHCP expose lui-même l'API HTTP ; l'ancien agent séparé `kea-ctrl-agent` est obsolète |

```bash
sudo kea-dhcp4 -t kea-dhcp4.conf
sudo systemctl restart kea-dhcp4-server
systemctl status kea-dhcp4-server --no-pager
```

![Figure 21 : Configuration valide et service redémarré avec le backend MySQL](captures/21-redemarrage-backend-mysql.png)
*Figure 21 : Configuration valide et service redémarré avec le backend MySQL*

Les journaux du service (`journalctl -u kea-dhcp4-server`) confirment le chargement : `MYSQL_INIT_OK`, `HOOKS_LIBRARY_LOADED` pour les deux bibliothèques, et `HTTP_COMMAND_MGR_SERVICE_STARTED ... address: 127.0.0.1 port: 8000`.

### 7.4 Création de baux dans MySQL

La nouvelle base est vide. Le client redemande donc une adresse, avec sa MAC réservée puis avec la MAC `52:54:00:aa:bb:cc`, pour obtenir deux baux.

![Figure 22 : Deux baux obtenus, .50 et .100](captures/22-client-deux-baux.png)
*Figure 22 : Deux baux obtenus : `192.168.10.50` (MAC réservée) et `192.168.10.100` (autre MAC)*

```bash
sudo mariadb kea -e 'SELECT INET_NTOA(address) AS ip, HEX(hwaddr) AS mac, valid_lifetime, expire, subnet_id FROM lease4;'
```

![Figure 23 : Les deux baux enregistrés dans la table lease4](captures/23-select-lease4.png)
*Figure 23 : Les deux baux sont bien enregistrés dans la table `lease4` de MySQL*

Dans la table, l'adresse IP est stockée sous forme d'entier : `INET_NTOA()` la convertit en notation décimale pointée, et `HEX()` affiche la MAC stockée en binaire.

### 7.5 Interrogation des baux par l'API REST

L'API REST de Kea reçoit des commandes au format **JSON** dans une requête HTTP **POST** :

```bash
curl -s -X POST -H 'Content-Type: application/json' \
     -d '{"command": "lease4-get-all"}' http://127.0.0.1:8000/ | python3 -m json.tool
```

| Élément | Rôle |
|---|---|
| `-X POST` | Méthode HTTP utilisée pour envoyer une commande |
| `-H 'Content-Type: application/json'` | Le corps de la requête est du JSON |
| `-d '{"command": "lease4-get-all"}'` | La commande Kea : renvoyer tous les baux IPv4 actifs |
| `python3 -m json.tool` | Met en forme la réponse JSON pour la rendre lisible |

![Figure 24 : Réponse complète de l'API lease4-get-all](captures/24-api-rest-lease4-get-all.png)
*Figure 24 : Réponse complète de l'API : détail des deux baux (MAC, IP, hostname, durée, sous-réseau)*

![Figure 25 : Réponse résumée, result 0 et 2 baux trouvés](captures/25-api-rest-resume.png)
*Figure 25 : Réponse résumée : `"result": 0` (succès) et `"2 IPv4 lease(s) found."`*

Le code `"result": 0` signifie que la commande a réussi. L'API renvoie les mêmes baux que la requête SQL : ils sont donc bien lus depuis le backend MySQL.

---

## 8. Différences entre l'énoncé et notre réalisation

| Élément | Énoncé du TP | Notre réalisation |
|---|---|---|
| Machines | Serveur et poste client | Deux VM Kali Linux reliées par un réseau virtuel isolé |
| Activation du service | Redémarrage simple | `systemctl enable --now` nécessaire, car Kali désactive les services réseau à l'installation |
| Filtre Wireshark | `bootp` | `bootp` utilisé, accepté comme alias obsolète de `dhcp` (Wireshark 4.6) |
| Identification des clients | Par adresse MAC | Ajout de `"match-client-id": false`, sinon Kea identifie le client par son client-id et ignore la réservation |
| Backend MySQL | `kea-admin db-init` | Identique, plus le chargement du hook `libdhcp_mysql.so` (obligatoire depuis Kea 2.6) |
| API REST | Agent `kea-ctrl-agent` | Socket de contrôle `http` directement dans `kea-dhcp4` (Kea 3.0, où l'agent est obsolète) |

---

## 9. Conclusion

Ce TP nous a permis de mettre en place un serveur DHCP complet avec ISC Kea : distribution des adresses du sous-réseau `192.168.10.0/24` avec leurs options, validation de la configuration avant chaque redémarrage, et observation du cycle DORA dans Wireshark, où les quatre messages sont liés par un même Transaction ID.

Nous avons aussi appris à diagnostiquer un problème réel : une réservation ignorée parce que deux clients DHCP n'envoyaient pas le même client-id. Une fois l'identification faite uniquement par adresse MAC, le poste réservé reçoit systématiquement `192.168.10.50`. Enfin, le passage au backend MySQL et l'API REST permettent de consulter les baux actifs aussi bien en SQL qu'avec la commande `lease4-get-all`, ce qui facilite la supervision et l'automatisation du service.
