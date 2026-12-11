# TP DNS : Service DNS avec BIND9

**Établissement :** DGI ESP / UCAD  
**Cours :** Services Réseaux Avancés, L3 GLSI, année universitaire 2026/2027  
**Enseignant :** Dr. GUEYE  
**Binôme :** Pape Moussa Gassama et Omar Aminata Diop  
**Date de réalisation :** 11 décembre 2026  

---

## Sommaire

1. [Introduction et objectifs](#1-introduction-et-objectifs)
2. [Environnement et architecture](#2-environnement-et-architecture)
3. [Cache DNS récursif](#3-cache-dns-récursif)
4. [Zone directe groupe56.lab](#4-zone-directe-groupe56lab)
5. [Zone inverse](#5-zone-inverse)
6. [Intégration avec le DHCP Kea](#6-intégration-avec-le-dhcp-kea)
7. [Serveur secondaire ns2](#7-serveur-secondaire-ns2)
8. [Sécurisation](#8-sécurisation)
9. [Différences entre l'énoncé et notre réalisation](#9-différences-entre-lénoncé-et-notre-réalisation)
10. [Conclusion](#10-conclusion)

---

## 1. Introduction et objectifs

Le **DNS (Domain Name System)** traduit les noms de machines en adresses IP (résolution directe) et inversement (résolution inverse). Un serveur DNS peut jouer deux rôles :

- **résolveur (cache)** : il cherche la réponse pour le client auprès d'autres serveurs, puis la garde en mémoire ;
- **serveur faisant autorité** : il détient les enregistrements d'une zone et répond avec certitude (drapeau `aa`).

Nous avons utilisé **BIND9** pour le domaine `groupe56.lab`. Les tâches demandées sont :

1. un cache récursif avec redirecteurs et ACL limitée au LAN ;
2. une zone directe (SOA, NS, A, CNAME, MX, TXT) et l'accès à `srv-web` par son nom en SSH et noVNC ;
3. une zone inverse (PTR) ;
4. la distribution des serveurs DNS et du domaine par le DHCP Kea ;
5. un serveur secondaire avec transfert de zone, NOTIFY et test de panne du primaire ;
6. la sécurisation : clé TSIG, version masquée, filtrage du port 53 et analyse des journaux.

## 2. Environnement et architecture

L'énoncé ne nous donne pas de numéro de groupe : nous avons pris **X = 56**, donc le domaine `groupe56.lab` et le réseau `192.168.56.0/24`. Les cinq machines sont des VM KVM/libvirt reliées par un réseau virtuel (`tp-dns`) où l'hyperviseur ne fait ni DHCP ni DNS. La passerelle est `192.168.56.1`.

| Machine | Rôle | Système | Adresse |
|---|---|---|---|
| `ns1` | DNS primaire (cache + autorité) | Kali Linux | `192.168.56.10` (fixe) |
| `ns2` | DNS secondaire | Kali Linux | `192.168.56.11` (fixe) |
| `dhcp` | Serveur DHCP Kea | Alpine Linux | `192.168.56.5` (fixe) |
| `srv-web` | SSH + noVNC | Alpine Linux | `192.168.56.20` (fixe) |
| `client1` | Poste client | Alpine Linux | `192.168.56.100` (par DHCP, réservation MAC) |

```
                         réseau "tp-dns" 192.168.56.0/24
   ┌──────────┬──────────────┬──────────────┬──────────────┬──────────────┐
   │          │              │              │              │              │
  ns1        ns2           dhcp          srv-web        client1        passerelle
  .10        .11            .5             .20         .100 (DHCP)        .1
 BIND9      BIND9       Kea DHCPv4     SSH + noVNC
primaire  secondaire
```

> **Remarque :** `ns1` et `ns2` sont les deux VM Kali du TP DHCP, avec une nouvelle carte réseau. Elles gardent leur nom d'hôte (`srv-dhcp` et `poste-client`), c'est ce qui apparaît dans les prompts des captures.

**Logiciels et versions utilisés :** BIND 9.20.31 (Kali), Kea DHCPv4 3.0.3 (Alpine 3.23), TigerVNC, noVNC et websockify, nftables 1.1.6.

---

## 3. Cache DNS récursif

Sur `ns1`, après avoir sauvegardé les fichiers d'origine (`.orig`), nous avons écrit `/etc/bind/named.conf.options` :

```
acl "lan" { 127.0.0.1; 192.168.56.0/24; };

options {
    directory "/var/cache/bind";
    listen-on { 127.0.0.1; 192.168.56.10; };
    listen-on-v6 { none; };
    recursion yes;
    allow-query { lan; };
    allow-recursion { lan; };
    forwarders { 8.8.8.8; 1.1.1.1; };
    forward only;
    dnssec-validation auto;
};
```

- l'ACL `lan` limite les requêtes et la récursion au réseau local ;
- les requêtes vers Internet passent par les **redirecteurs** 8.8.8.8 et 1.1.1.1 (`forward only`).

![Figure 1 : named.conf.options avec l'ACL lan et les redirecteurs](captures/01-options-acl-redirecteurs.png)
*Figure 1 : `named.conf.options` : ACL `lan` et redirecteurs, syntaxe validée par `named-checkconf`*

Nous vidons le cache (`rndc flush`) puis lançons deux fois la même requête :

![Figure 2 : Même requête deux fois, 447 ms puis 0 ms](captures/02-cache-query-time.png)
*Figure 2 : Même requête deux fois : 447 ms puis 0 ms*

La 1re requête passe par le redirecteur (**447 ms**). La 2e est servie par le cache de `ns1` (**0 ms**). Le TTL a baissé (21600 → 21599) : c'est bien la réponse gardée en mémoire.

---

## 4. Zone directe groupe56.lab

La zone est déclarée dans `/etc/bind/named.conf.local` :

```
zone "groupe56.lab" {
    type primary;
    file "/etc/bind/db.groupe56.lab";
};
```

Le fichier `/etc/bind/db.groupe56.lab` contient le SOA, les deux NS, un enregistrement A par machine, les CNAME `ssh` et `novnc` vers `srv-web`, un MX et un TXT. Il est validé avec `named-checkzone` :

![Figure 3 : Fichier de zone directe et validation](captures/03-zone-directe-named-checkzone.png)
*Figure 3 : Zone directe : `loaded serial 2026121101` et `OK`*

![Figure 4 : dig srv-web avec le drapeau aa](captures/04-dig-reponse-autoritaire-aa.png)
*Figure 4 : Réponse avec le drapeau `aa` : `ns1` fait autorité pour la zone*

![Figure 5 : Test des CNAME, MX, TXT et NS](captures/05-dig-cname-mx-txt-ns.png)
*Figure 5 : `ssh` et `novnc` pointent vers `srv-web` (192.168.56.20), MX, TXT et les deux NS*

Sur `srv-web`, nous avons installé TigerVNC (bureau Fluxbox) et noVNC sur le port 6080. Depuis `client1`, on se connecte **par le nom** :

![Figure 6 : SSH et noVNC par nom depuis client1](captures/06-ssh-novnc-par-nom.png)
*Figure 6 : `ssh.groupe56.lab` mène à `srv-web` et `http://novnc.groupe56.lab:6080/vnc.html` répond (page noVNC)*

---

## 5. Zone inverse

Zone `56.168.192.in-addr.arpa`, fichier `/etc/bind/db.192.168.56`, avec un PTR pour chaque machine fixe :

![Figure 7 : Zone inverse et validation](captures/07-zone-inverse-named-checkzone.png)
*Figure 7 : Zone inverse : PTR de .5, .10, .11 et .20, validée par `named-checkzone`*

![Figure 8 : Résolution inverse avec dig -x](captures/08-dig-x-ptr.png)
*Figure 8 : `dig -x` : chaque adresse renvoie son nom*

---

## 6. Intégration avec le DHCP Kea

Sur la VM `dhcp`, Kea distribue les deux serveurs DNS, le nom de domaine et le domaine de recherche. `client1` a une réservation par MAC (`192.168.56.100`) pour correspondre à son enregistrement A.

![Figure 9 : Options DNS dans kea-dhcp4.conf](captures/09-kea-options-dns.png)
*Figure 9 : `/etc/kea/kea-dhcp4.conf` : `domain-name-servers`, `domain-name` et `domain-search`*

![Figure 10 : client1 reçoit sa configuration et ping par nom court](captures/10-client1-dhcp-ping-nom-court.png)
*Figure 10 : `client1` reçoit `.100`, les DNS `.10` et `.11`, le domaine `groupe56.lab`, et `ping srv-web` fonctionne*

Grâce au domaine de recherche, le nom court `srv-web` est complété en `srv-web.groupe56.lab`.

---

## 7. Serveur secondaire ns2

### 7.1 Configuration

Sur `ns1`, chaque zone autorise le transfert uniquement vers `ns2` et le prévient à chaque changement :

```
    notify yes;
    allow-transfer { 192.168.56.11; };
    also-notify { 192.168.56.11; };
```

![Figure 11 : ns1 avec allow-transfer et notify](captures/11-ns1-allow-transfer-notify.png)
*Figure 11 : `named.conf.local` de `ns1`*

Sur `ns2`, les zones sont en `type secondary` avec `primaries { 192.168.56.10; };`. Les copies sont créées automatiquement dans `/var/cache/bind` :

![Figure 12 : Zones secondaires sur ns2](captures/12-ns2-zones-secondaires.png)
*Figure 12 : Zones secondaires et fichiers transférés sur `ns2`*

### 7.2 Propagation après incrément du serial

On ajoute `www IN CNAME srv-web` et on passe le serial de `2026121101` à `2026121102` :

![Figure 13 : Nouveau serial et NOTIFY envoyé](captures/13-ns1-serial-notify.png)
*Figure 13 : `ns1` charge le serial `2026121102` et envoie un NOTIFY à `ns2`*

![Figure 14 : Propagation sur ns2](captures/14-ns2-propagation-serial.png)
*Figure 14 : `ns2` reçoit le NOTIFY, transfère la zone et répond pour `www.groupe56.lab`*

Sans le serial plus grand, `ns2` garderait l'ancienne version de la zone.

### 7.3 Tentative d'AXFR depuis le client

![Figure 15 : AXFR refusé depuis client1](captures/15-axfr-client-refuse.png)
*Figure 15 : `Transfer failed` sur `ns1` et `ns2` : un client ne peut pas copier toute la zone*

### 7.4 Panne de ns1

![Figure 16 : Arrêt de ns1](captures/16-arret-ns1.png)
*Figure 16 : Arrêt du service DNS sur `ns1`*

![Figure 17 : Résolution via ns2](captures/17-resolution-via-ns2.png)
*Figure 17 : `ns1` refuse la connexion, le client bascule sur `192.168.56.11` et la résolution fonctionne*

`ns1` a ensuite été redémarré.

---

## 8. Sécurisation

### 8.1 Clé TSIG pour les transferts

Une clé partagée HMAC-SHA256 signe les transferts entre `ns1` et `ns2` :

```bash
tsig-keygen -a hmac-sha256 xfer-ns1-ns2 > /etc/bind/tsig-xfer.key
```

La clé est copiée sur `ns2`. Sur `ns1`, le transfert n'est plus autorisé par adresse mais par clé :

```
include "/etc/bind/tsig-xfer.key";
server 192.168.56.11 { keys { xfer-ns1-ns2; }; };
...
    allow-transfer { key xfer-ns1-ns2; };
```

`ns2` a la même ligne `server 192.168.56.10 { keys { xfer-ns1-ns2; }; };`.

![Figure 18 : Génération de la clé TSIG](captures/18-generation-cle-tsig.png)
*Figure 18 : Génération de la clé TSIG*

![Figure 19 : Transfert autorisé uniquement avec la clé](captures/19-ns1-transfert-avec-cle.png)
*Figure 19 : `ns1` : `allow-transfer { key xfer-ns1-ns2; };`*

![Figure 20 : Transfert signé sur ns2](captures/20-ns2-transfert-signe-tsig.png)
*Figure 20 : `ns2` : `transferred serial 2026121102: TSIG 'xfer-ns1-ns2'`*

![Figure 21 : AXFR sans et avec la clé](captures/21-axfr-sans-et-avec-cle.png)
*Figure 21 : Même depuis `ns2`, sans la clé le transfert est refusé ; avec la clé il passe*

### 8.2 Masquer la version de BIND

Dans `named.conf.options` de `ns1` et `ns2` :

```
    version "non disponible";
    hostname none;
    server-id none;
```

![Figure 22 : Version de BIND masquée](captures/22-version-bind-masquee.png)
*Figure 22 : Avant : `9.20.31-1-Debian`. Après : `non disponible`*

Connaître la version exacte aide un attaquant à chercher des failles connues.

### 8.3 Filtrage du port 53 avec nftables

Le port 53 (UDP et TCP) est accepté seulement depuis `192.168.56.0/24`. Le reste est rejeté et journalisé avec le préfixe `DNS-REFUSE`. Le fichier `/etc/nftables.conf` est le même sur `ns1` et `ns2`, et le service `nftables` est activé au démarrage.

![Figure 23 : Règles nftables](captures/23-nftables-regles-port53.png)
*Figure 23 : Règles nftables du port 53*

![Figure 24 : Requête depuis un autre réseau bloquée](captures/24-requete-hors-lan-bloquee.png)
*Figure 24 : Requête vers `ns1` depuis le réseau NAT `192.168.122.0/24` : `timed out`*

![Figure 25 : Requête depuis le LAN acceptée](captures/25-requete-lan-acceptee.png)
*Figure 25 : Depuis le LAN, la réponse arrive normalement*

![Figure 26 : Journal des paquets refusés](captures/26-journal-paquets-refuses.png)
*Figure 26 : Le paquet rejeté est journalisé et le compteur de la règle `drop` augmente*

### 8.4 Analyse des journaux

Nous avons ajouté un bloc `logging` qui sépare les journaux dans `/var/log/named` :

![Figure 27 : Configuration des journaux](captures/27-configuration-journaux.png)
*Figure 27 : Catégories `queries`, `xfer-in`, `xfer-out`, `notify` et `security`*

![Figure 28 : Analyse des journaux de ns1](captures/28-analyse-journaux.png)
*Figure 28 : Extraits des trois journaux de `ns1`*

- `requetes.log` : `client1` (192.168.56.100) demande un AXFR de la zone ;
- `securite.log` : ce transfert est refusé (`denied`) ;
- `transferts.log` : `ns2` reçoit la zone avec la clé `xfer-ns1-ns2` (14 enregistrements, serial `2026121102`).

---

## 9. Différences entre l'énoncé et notre réalisation

| Élément | Énoncé du TP | Notre réalisation |
|---|---|---|
| Numéro de groupe | `groupeX.lab`, `192.168.X.0/24` | Pas de numéro attribué : X = 56 |
| Machines | ns1, ns2, dhcp, srv-web, client1 | ns1 et ns2 sur les VM Kali du TP DHCP ; dhcp, srv-web et client1 en petites VM Alpine |
| Adresse de client1 | Par DHCP | Par DHCP avec une réservation MAC (`.100`), pour correspondre à son enregistrement A |
| noVNC | Accès par le nom | `http://novnc.groupe56.lab:6080/vnc.html` |
| Version masquée | Cacher la version | `version "non disponible"`, plus `hostname none` et `server-id none` |

---

## 10. Conclusion

Le domaine `groupe56.lab` fonctionne : `ns1` sert de cache (447 ms puis 0 ms) et fait autorité pour les zones directe et inverse. Kea transmet les DNS et le domaine aux clients, ce qui permet d'utiliser les noms courts. `ns2` reçoit les mises à jour par NOTIFY et prend le relais quand `ns1` tombe.

Côté sécurité, les transferts sont signés par TSIG, la version de BIND est cachée, le port 53 n'est ouvert qu'au LAN et les journaux montrent clairement les transferts autorisés et refusés.
