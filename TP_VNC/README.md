# TP VNC et noVNC : Configuration et utilisation de VNC et noVNC

**Établissement :** Université Cheikh Anta Diop de Dakar, École Supérieure Polytechnique (ESP)  
**Cours :** Services Réseaux Avancés, DGI-ESP, Licence 3 GLSI, année 2026-2027  
**Enseignant :** Dr GUEYE  
**Binôme :** Omar Aminata Diop et Pape Moussa Gassama  
**Date :** 25 novembre 2026  

---

## Sommaire

1. [Introduction et objectifs](#1-introduction-et-objectifs)
2. [Environnement et architecture](#2-environnement-et-architecture)
3. [Partie 1 : installation et configuration du serveur VNC](#3-partie-1--installation-et-configuration-du-serveur-vnc)
4. [Partie 2 : connexion depuis le client Windows](#4-partie-2--connexion-depuis-le-client-windows)
5. [Partie 3 : sécurisation avec un tunnel SSH](#5-partie-3--sécurisation-avec-un-tunnel-ssh)
6. [Partie noVNC : accès via un navigateur](#6-partie-novnc--accès-via-un-navigateur)
7. [Démarrage automatique et test de stabilité](#7-démarrage-automatique-et-test-de-stabilité)
8. [Questions de réflexion](#8-questions-de-réflexion)
9. [Différences entre l'énoncé et notre réalisation](#9-différences-entre-lénoncé-et-notre-réalisation)
10. [Conclusion](#10-conclusion)

---

## 1. Introduction et objectifs

Ce TP a pour but de mettre en place une prise de contrôle à distance d'une machine Linux avec **VNC (Virtual Network Computing)**, de sécuriser cette connexion avec un **tunnel SSH**, puis de rendre le bureau accessible depuis un simple navigateur web grâce à **noVNC**.

> **Analogie :** VNC fonctionne comme une télécommande de télévision. Le serveur est la télévision que l'on contrôle, le client est la télécommande. Le tunnel SSH est un couloir fermé et sécurisé entre les deux. noVNC est une télécommande intégrée à une page web : aucun logiciel à installer.

Les objectifs sont les suivants :

- installer et configurer un serveur VNC (TigerVNC) avec le bureau XFCE ;
- se connecter depuis une machine cliente Windows avec un client VNC ;
- chiffrer le trafic VNC avec un tunnel SSH ;
- installer noVNC et websockify pour accéder au bureau via un navigateur ;
- faire démarrer automatiquement les services au redémarrage de la machine.

## 2. Environnement et architecture

Le TP a été réalisé en binôme : l'un des deux postes fait office de serveur sous Linux, l'autre de client sous Windows.

| Élément | Rôle | Système | Adresse / paramètre |
|---|---|---|---|
| `omar-hp` | Serveur VNC et noVNC | Linux (Ubuntu) | `172.20.10.5` |
| Poste du binôme | Client | Windows | `172.20.10.6` |
| Session VNC | Bureau XFCE | TigerVNC | Display `:2`, port `5902` |
| noVNC / websockify | Passerelle navigateur | Linux | Port `6080` |

Le serveur VNC n'écoute que sur l'interface locale (`127.0.0.1`). Il n'est donc pas joignable directement depuis le réseau : l'accès passe obligatoirement par le tunnel SSH. Le proxy noVNC (port 6080) écoute en revanche sur toutes les interfaces ; l'accès est donc également fait via un tunnel SSH.

---

## 3. Partie 1 : installation et configuration du serveur VNC

### 3.1 Installation des paquets

Mise à jour du système, installation de TigerVNC et de l'environnement de bureau XFCE :

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install tigervnc-standalone-server -y
sudo apt install xfce4 xfce4-goodies -y
which startxfce4
```

![Figure 1 : Vérification de l'installation de TigerVNC, puis état du service SSH](captures/01-tigervnc-installe-service-ssh.png)
*Figure 1 : Vérification de l'installation de TigerVNC (`/usr/bin/vncserver`), puis état du service SSH (actif, port 22)*

### 3.2 Mot de passe VNC

```bash
vncpasswd
```

Le mot de passe VNC est distinct du mot de passe de la session Linux. Il est stocké dans `~/.config/tigervnc/passwd`.

![Figure 2 : Création du mot de passe VNC avec vncpasswd](captures/02-vncpasswd.png)
*Figure 2 : Création du mot de passe VNC avec `vncpasswd` (premier essai refusé : 6 caractères minimum)*

### 3.3 Fichier xstartup

Le fichier `xstartup` indique au serveur VNC quel bureau lancer. Sur cette version de TigerVNC, il se trouve dans `~/.config/tigervnc/xstartup` et non dans `~/.vnc/` comme indiqué dans l'énoncé.

```bash
#!/bin/bash
unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
unset WAYLAND_DISPLAY
export XDG_SESSION_TYPE=x11
export GDK_BACKEND=x11
xrdb $HOME/.Xresources
exec dbus-launch --exit-with-session startxfce4
```

```bash
chmod +x ~/.config/tigervnc/xstartup
```

### 3.4 Démarrage du serveur

Les displays `:0` et `:1` étaient déjà utilisés sur la machine, la session VNC a donc été lancée sur le display `:2`, qui correspond au port `5902`.

```bash
vncserver :2
vncserver -list
ss -tlnp | grep 590
```

![Figure 3 : Port 5902 en écoute sur 127.0.0.1 et ::1](captures/03-port-5902-ecoute.png)
*Figure 3 : Port 5902 en écoute sur `127.0.0.1` et `::1` (processus Xtigervnc)*

### 3.5 Problèmes rencontrés et solutions

| Symptôme | Cause | Solution |
|---|---|---|
| La session `:2` disparaissait 5 secondes après le lancement | TigerVNC ne lisait pas `~/.vnc/xstartup` et lançait sa session par défaut (GNOME), qui plantait | Créer le fichier dans `~/.config/tigervnc/xstartup` |
| Fenêtres XFCE affichées sur l'écran réel au lieu du bureau VNC | XFCE héritait de la variable `WAYLAND_DISPLAY` de la session GNOME | `unset WAYLAND_DISPLAY`, `XDG_SESSION_TYPE=x11`, `GDK_BACKEND=x11` |
| Conflit entre sessions graphiques | Variables `SESSION_MANAGER` et `DBUS_SESSION_BUS_ADDRESS` héritées | Les vider et lancer XFCE avec `dbus-launch` |
| Message « light-locker s'est arrêtée » | Verrouilleur d'écran sans session logind dans la session VNC | Sans conséquence, ignoré |

---

## 4. Partie 2 : connexion depuis le client Windows

Le binôme a ouvert un client VNC (**RealVNC Viewer**) sur la machine Windows et s'est connecté au serveur. Comme le serveur n'écoute qu'en local, la connexion a été faite à travers le tunnel SSH décrit dans la partie suivante, à l'adresse `localhost:5902`, avec le mot de passe VNC.

![Figure 4 : Bureau XFCE du serveur affiché dans RealVNC Viewer](captures/04-bureau-xfce-realvnc.png)
*Figure 4 : Bureau XFCE du serveur affiché dans RealVNC Viewer (`localhost:5902`, `omar-hp:2`)*

---

## 5. Partie 3 : sécurisation avec un tunnel SSH

VNC seul ne chiffre pas ses échanges. Un tunnel SSH enveloppe le trafic dans une connexion chiffrée.

> **Analogie :** au lieu d'envoyer une carte postale lisible par tous les facteurs, on la place dans une valise fermée à clé.

### 5.1 Préparation du serveur SSH

```bash
systemctl status ssh
ip a
```

Le service SSH était actif et en écoute sur le port 22 (figure 1). Le pare-feu `ufw` a été désactivé temporairement pendant les tests, puis la règle autorisant SSH a été ajoutée avant de le réactiver :

```bash
sudo ufw allow 22/tcp
sudo ufw enable
```

![Figure 5 : Règle ufw autorisant SSH (port 22)](captures/05-ufw-allow-ssh.png)
*Figure 5 : Règle ufw autorisant SSH (port 22)*

### 5.2 Ouverture du tunnel (poste Windows, PowerShell)

```powershell
ssh -L 5902:localhost:5902 doa@172.20.10.5
```

Cette commande redirige le port 5902 du client vers le port 5902 du serveur, à l'intérieur de la connexion SSH. La fenêtre PowerShell doit rester ouverte pendant toute la session.

![Figure 6 : Ouverture du tunnel SSH depuis PowerShell sur le poste Windows du binôme](captures/06-tunnel-ssh-powershell.png)
*Figure 6 : Ouverture du tunnel SSH depuis PowerShell sur le poste Windows du binôme*

### 5.3 Connexion VNC via le tunnel

Dans le client VNC, l'adresse saisie est `localhost:5902`. Un avertissement « Unencrypted connection » s'affiche : il est normal, car le client VNC ne voit que la liaison locale, le chiffrement étant assuré par SSH.

![Figure 7 : Avertissement « La connexion à cet appareil ne sera pas chiffrée » du client VNC](captures/07-avertissement-connexion-non-chiffree.png)
*Figure 7 : Avertissement « La connexion à cet appareil ne sera pas chiffrée » du client VNC*

### 5.4 Vérification du chiffrement

```bash
sudo journalctl -u ssh -n 3 --no-pager
ss -tnp | grep 5902
```

Le journal SSH montre la connexion du client (`172.20.10.6`) avec la ligne « `Accepted publickey for doa` ». La commande `ss` montre que les deux extrémités de la connexion VNC sont en `127.0.0.1`, ce qui prouve que le trafic est arrivé par le tunnel et non directement depuis le réseau.

![Figure 8 : Saisie du mot de passe VNC pour localhost:5902](captures/08-mot-de-passe-vnc.png)
*Figure 8 : Saisie du mot de passe VNC pour `localhost:5902`*

![Figure 9 : Journal SSH : connexion acceptée (Accepted publickey) depuis 172.20.10.6](captures/09-journal-ssh-accepted-publickey.png)
*Figure 9 : Journal SSH : connexion acceptée (`Accepted publickey`) depuis `172.20.10.6`*

---

## 6. Partie noVNC : accès via un navigateur

### 6.1 Installation de noVNC et websockify

```bash
sudo apt install git -y
cd /opt
sudo git clone https://github.com/novnc/noVNC.git
ls /opt/noVNC
sudo apt install websockify -y
which websockify
```

Websockify a été installé avec `apt` et non avec `pip3` : sur cette version d'Ubuntu, pip refuse d'installer des paquets au niveau du système (environnement géré par la distribution).

### 6.2 Lancement du proxy noVNC

```bash
cd /opt/noVNC
./utils/novnc_proxy --vnc localhost:5902
```

Le proxy écoute sur le port `6080` et relaie le trafic vers le serveur VNC sur le port `5902` (et non `5901` comme dans l'énoncé).

### 6.3 Accès depuis le navigateur du binôme

Par défaut, `novnc_proxy` écoute sur toutes les interfaces (`0.0.0.0:6080`), comme le montre la commande `ss` plus bas. Pour rester cohérent avec la sécurisation du TP (étape 5 optionnelle de l'énoncé), le binôme passe par un tunnel SSH dédié puis utilise son navigateur. Il est aussi possible de limiter le proxy à l'interface locale avec l'option `--listen localhost:6080`.

```powershell
ssh -L 6080:localhost:6080 doa@172.20.10.5
```

Il ouvre ensuite l'adresse `http://localhost:6080/vnc.html`, clique sur « Connecter » et saisit le mot de passe VNC.

![Figure 10 : Page d'accueil noVNC ouverte dans le navigateur du binôme](captures/10-novnc-accueil-navigateur-binome.png)
*Figure 10 : Page d'accueil noVNC ouverte dans le navigateur du binôme (`localhost:6080/vnc.html`)*

![Figure 11 : Test local de la page noVNC depuis le serveur](captures/11-novnc-test-local-serveur.png)
*Figure 11 : Test local de la page noVNC depuis le serveur*

![Figure 12 : Bureau XFCE affiché dans le navigateur du binôme](captures/12-bureau-xfce-navigateur.png)
*Figure 12 : Bureau XFCE affiché dans le navigateur du binôme*

Côté serveur, la commande suivante confirme les connexions gérées par websockify (processus `python3`) :

```bash
ss -tnp | grep 6080
```

![Figure 13 : Connexions établies sur le port 6080, gérées par python3 (websockify)](captures/13-connexions-port-6080-websockify.png)
*Figure 13 : Connexions établies sur le port 6080, gérées par `python3` (websockify)*

---

## 7. Démarrage automatique et test de stabilité

Pour que VNC et noVNC redémarrent seuls avec la machine, deux services systemd ont été créés.

### 7.1 Service VNC

Fichier : `/etc/systemd/system/vncserver.service`

```ini
[Unit]
Description=TigerVNC server display 2
After=network.target

[Service]
Type=simple
User=doa
ExecStart=/usr/bin/vncserver :2 -fg
ExecStop=/usr/bin/vncserver -kill :2
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

### 7.2 Service noVNC

Fichier : `/etc/systemd/system/novnc.service`

```ini
[Unit]
Description=noVNC proxy
After=vncserver.service
Requires=vncserver.service

[Service]
Type=simple
User=doa
WorkingDirectory=/opt/noVNC
ExecStart=/opt/noVNC/utils/novnc_proxy --vnc localhost:5902
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

### 7.3 Activation

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now vncserver.service
sudo systemctl enable --now novnc.service
systemctl status vncserver.service --no-pager
systemctl status novnc.service --no-pager
```

![Figure 14 : Création des services systemd et activation de vncserver.service](captures/14-creation-services-systemd.png)
*Figure 14 : Création des services systemd et activation de `vncserver.service`*

![Figure 15 : vncserver.service actif (active running)](captures/15-vncserver-service-actif.png)
*Figure 15 : `vncserver.service` actif (`active (running)`)*

![Figure 16 : Les deux services sont actifs](captures/16-deux-services-actifs.png)
*Figure 16 : Les deux services sont actifs*

![Figure 17 : Ports 5902 (Xtigervnc) et 6080 (websockify) en écoute](captures/17-ports-5902-6080-ecoute.png)
*Figure 17 : Ports 5902 (Xtigervnc) et 6080 (websockify) en écoute*

### 7.4 Problème rencontré : port 6080 déjà occupé

Au premier démarrage, `novnc.service` est tombé en échec : un ancien processus `novnc_proxy`, lancé à la main pendant les tests, occupait déjà le port 6080. Il a fallu le repérer, l'arrêter, puis relancer le service :

```bash
journalctl -u novnc.service -n 30 --no-pager
sudo ss -ltnp | grep ':6080'
sudo kill 30357
sudo systemctl reset-failed novnc.service
sudo systemctl start novnc.service
systemctl is-active vncserver.service novnc.service
```

Le numéro `30357` est l'identifiant (PID) du processus qui occupait le port, relevé avec `ss`. Une fois ce processus arrêté, les deux services sont passés à l'état actif.

### 7.5 Test après redémarrage

```bash
sudo reboot
systemctl is-active vncserver.service novnc.service
ss -tlnp | grep -E "5902|6080"
```

Les deux services sont activés avec `systemctl enable` : ils sont donc lancés automatiquement à chaque démarrage de la machine. Après un redémarrage, la vérification se fait avec les commandes ci-dessus : les deux services doivent être à l'état `active` et les ports 5902 et 6080 en écoute.

![Figure 18 : Redémarrage de la machine](captures/18-reboot.png)
*Figure 18 : Redémarrage de la machine*

---

## 8. Questions de réflexion

### 8.1 Quelle est l'utilité de websockify dans l'architecture de noVNC ?

Un navigateur web ne peut pas ouvrir de connexion TCP brute : il ne sait communiquer qu'en HTTP et en WebSocket. Or un serveur VNC parle le protocole RFB sur TCP. **Websockify joue le rôle d'interprète** : il reçoit les messages WebSocket du navigateur et les retransmet en TCP au serveur VNC, et inversement. Avec `novnc_proxy`, il sert aussi les fichiers de la page noVNC (`vnc.html`).

### 8.2 Quelles sont les différences entre noVNC et les autres clients VNC standards ?

| Critère | noVNC | Client VNC standard |
|---|---|---|
| Installation | Aucune, un navigateur suffit | Logiciel à installer |
| Technologie | HTML5 et JavaScript, WebSocket | Application native, TCP direct (RFB) |
| Composant serveur | Nécessite websockify | Se connecte directement au serveur VNC |
| Plateformes | Tout appareil avec navigateur | Dépend de la disponibilité du client |
| Fonctionnalités | Plus limitées | Plus complètes (transfert de fichiers, qualité réglable) |

### 8.3 Avantages et inconvénients de noVNC par rapport à une application VNC native

| Avantages | Inconvénients |
|---|---|
| Aucun logiciel à installer côté client | Composant supplémentaire à maintenir (websockify) |
| Multiplateforme, utilisable depuis n'importe quel navigateur | Performances souvent inférieures à un client natif |
| Passe facilement les pare-feu (trafic web) | Moins de fonctionnalités avancées |
| Pratique pour dépanner un poste distant rapidement | Sans TLS ni tunnel SSH, le trafic n'est pas chiffré, et la surface d'attaque augmente |

---

## 9. Différences entre l'énoncé et notre réalisation

| Élément | Énoncé du TP | Notre machine |
|---|---|---|
| Fichier xstartup | `~/.vnc/xstartup` | `~/.config/tigervnc/xstartup` |
| Display et port | `:1`, port 5901 | `:2`, port 5902 |
| Installation de websockify | `pip3 install websockify` | `apt install websockify` |
| Authentification SSH | Mot de passe | Clé publique |
| Lancement de XFCE | `startxfce4 &` | `exec dbus-launch` avec nettoyage des variables Wayland |
| Démarrage automatique | Test de redémarrage simple | Services systemd `vncserver` et `novnc` |

---

## 10. Conclusion

Ce TP nous a permis de mettre en place un accès distant complet : un serveur TigerVNC avec bureau XFCE, un client Windows connecté à travers un tunnel SSH chiffré, puis un accès par navigateur grâce à noVNC et websockify, le tout démarrant automatiquement avec la machine.

Nous avons surtout appris à diagnostiquer des pannes réelles : lecture des journaux de TigerVNC, découverte du nouvel emplacement du fichier `xstartup`, et conflit avec une session Wayland. L'architecture retenue, où aucun port VNC n'est exposé directement et où tout passe par SSH, illustre une bonne pratique du contrôle à distance sécurisé sous Linux.
