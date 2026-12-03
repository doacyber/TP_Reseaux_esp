# TP SSH : Mise en place du protocole SSH

**Établissement :** DGI ESP / UCAD  
**Cours :** Services Réseaux Avancés, L3 GLSI, année universitaire 2026/2027  
**Enseignant :** Dr. GUEYE  
**Binôme :** Pape Moussa Gassama et Omar Aminata Diop  
**Date de réalisation :** 14 novembre 2026  

---

## Sommaire

1. [Introduction](#1-introduction)
2. [Environnement de travail](#2-environnement-de-travail)
3. [Vérification de la connectivité réseau](#3-vérification-de-la-connectivité-réseau)
4. [Installation du serveur SSH](#4-installation-du-serveur-ssh)
5. [Connexion SSH depuis le client](#5-connexion-ssh-depuis-le-client)
6. [Configuration de l'authentification par clés SSH](#6-configuration-de-lauthentification-par-clés-ssh)
7. [Tunnel SSH en ligne de commande](#7-tunnel-ssh-en-ligne-de-commande)
8. [Analyse et bonnes pratiques de sécurité](#8-analyse-et-bonnes-pratiques-de-sécurité)
9. [Conclusion](#9-conclusion)

---

## 1. Introduction

Le protocole **SSH (Secure Shell)** permet d'accéder à une machine distante à travers un canal chiffré et authentifié. Il remplace des protocoles historiques non sécurisés comme Telnet ou FTP, dans lesquels les identifiants et les données circulent en clair.

Ce TP a pour objectif de comprendre comment utiliser SSH pour sécuriser l'accès à une machine distante. Il se décompose en quatre étapes : l'installation du serveur SSH, la connexion depuis un client, la configuration de l'authentification par clés, puis la création de tunnels SSH pour accéder à un serveur web (Apache) et à une base de données (MariaDB).

## 2. Environnement de travail

Les deux machines n'étant pas sur le même réseau local, nous avons utilisé **Tailscale**, un VPN maillé, pour leur donner un accès réseau direct et privé entre elles. Chaque machine reçoit une adresse IP privée de la plage `100.x.x.x`.

| Rôle | Nom d'hôte | Système | Adresse Tailscale | Utilisateur |
|---|---|---|---|---|
| Client SSH | `pape-moussa` | Windows (PowerShell) | `100.70.54.121` | `gassa` |
| Serveur SSH, Apache2, MariaDB | `omar-hp` | Ubuntu 26.04.1 LTS (noyau Linux 7.0.0-43-generic) | `100.76.192.22` | `doa` |

**Logiciels et versions utilisés :** OpenSSH (client Windows et serveur Ubuntu), Apache 2.4.66, MariaDB 11.8.6, HeidiSQL 12.22.0.7382 et Google Chrome.

---

## 3. Vérification de la connectivité réseau

Avant toute configuration SSH, nous avons vérifié que les deux machines se voyaient bien dans le réseau Tailscale. La commande `tailscale status` liste les deux appareils (`pape-moussa` sous Windows et `omar-hp` sous Linux).

Un test `ping 100.76.192.22` a ensuite donné 4 paquets envoyés, 4 reçus et 0 perdu (0 % de perte), avec un temps de réponse moyen de 9 ms et un TTL de 64, valeur typique d'une machine Linux.

Enfin, la commande suivante a permis de vérifier que le port 22 du serveur est ouvert :

```powershell
Test-NetConnection -ComputerName 100.76.192.22 -Port 22
```

Le résultat `TcpTestSucceeded : True` (interface Tailscale, adresse source `100.70.54.121`) confirme que le service SSH est à l'écoute et accessible depuis le client.

![Figure 1 : Vérification de la connectivité (Tailscale, ping, port 22)](captures/01-connectivite-tailscale-ping-port22.png)
*Figure 1 : Vérification de la connectivité (Tailscale, ping, port 22)*

---

## 4. Installation du serveur SSH

Sur la machine Linux (serveur), le serveur SSH s'installe et s'active avec les commandes demandées par le TP :

```bash
sudo apt update
sudo apt install openssh-server
sudo systemctl enable ssh
sudo systemctl start ssh
```

La vérification que le port 22 est ouvert se fait côté serveur avec `netstat -anp | grep -w 22` (ou `ss -tlnp | grep :22`), qui doit montrer `sshd` en écoute sur `0.0.0.0:22`. Dans notre cas, le service est opérationnel : le test de la section 3 prouve que le port 22 répond depuis le client, et les connexions SSH des sections suivantes aboutissent.

---

## 5. Connexion SSH depuis le client

Depuis le client Windows, la connexion au serveur se fait avec la commande :

```powershell
ssh doa@100.76.192.22
```

À la première connexion, SSH affiche un message indiquant que l'authenticité de l'hôte ne peut pas être établie et présente l'empreinte de sa clé publique (ED25519, `SHA256:CWUzX5ERTJPWuJ16Q3a0/j7FebC7uW6qq8ymOQ4dj7A`). Après confirmation par `yes`, l'adresse du serveur est enregistrée dans le fichier `known_hosts` du client. Cela permet de détecter, lors des connexions suivantes, une éventuelle usurpation du serveur (attaque de l'homme du milieu).

Le mot de passe de l'utilisateur `doa` est ensuite demandé, puis la bannière d'Ubuntu s'affiche et l'invite `doa@omar-hp:~$` apparaît : la session distante est ouverte, et tout ce qui transite sur le réseau est chiffré.

![Figure 2 : Première connexion SSH et acceptation de l'empreinte du serveur](captures/02-premiere-connexion-ssh.png)
*Figure 2 : Première connexion SSH et acceptation de l'empreinte du serveur*

---

## 6. Configuration de l'authentification par clés SSH

L'authentification par mot de passe est vulnérable aux attaques par force brute et à l'interception des mots de passe. L'authentification par clés repose sur une paire asymétrique : la clé privée reste secrète sur le client, et la clé publique est déposée sur le serveur.

### 6.1 Génération de la paire de clés

Sur le client Windows, nous avons généré une paire de clés RSA de 4096 bits :

```powershell
ssh-keygen -t rsa -b 4096
```

Les clés ont été enregistrées dans le dossier `C:\Users\gassa\.ssh\` : `id_rsa` (clé privée) et `id_rsa.pub` (clé publique). Aucune passphrase n'a été définie, afin d'obtenir une connexion sans aucune saisie, comme le demande le TP. L'empreinte de la clé est `SHA256:yS7eFcYhBOTTg9QDa0GwqWtcRd3OIT8NuyLtQDGNOgs`.

![Figure 3 : Génération de la paire de clés RSA 4096 bits](captures/03-generation-cles-rsa.png)
*Figure 3 : Génération de la paire de clés RSA 4096 bits*

### 6.2 Copie de la clé publique sur le serveur

La clé publique du client a été ajoutée au fichier `~/.ssh/authorized_keys` de l'utilisateur `doa` sur le serveur, avec la commande suivante exécutée depuis PowerShell :

```powershell
type C:\Users\gassa\.ssh\id_rsa.pub | ssh doa@100.76.192.22 "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys"
```

Cette commande envoie le contenu de la clé publique au serveur à travers SSH, crée le dossier `~/.ssh` s'il n'existe pas, ajoute la clé à `authorized_keys` et applique les permissions strictes exigées par SSH (`700` sur le dossier, `600` sur le fichier). Le mot de passe n'est demandé qu'une seule fois, pour cette opération.

> **Remarque :** l'énoncé du TP évoque la génération des clés sur le serveur puis leur envoi vers le client. Nous avons appliqué le schéma standard de SSH, où la paire de clés est générée sur le client qui veut se connecter et où seule la clé publique est copiée sur le serveur. Le résultat attendu est le même : une connexion sans mot de passe.

### 6.3 Test de connexion sans mot de passe

Après la copie de la clé, la commande `ssh doa@100.76.192.22` ouvre directement la session sans demander de mot de passe. Le message `Last login ... from 100.70.54.121` confirme la connexion depuis notre poste client. L'authentification par clé fonctionne donc correctement.

![Figure 4 : Copie de la clé publique et connexion sans mot de passe](captures/04-copie-cle-connexion-sans-mdp.png)
*Figure 4 : Copie de la clé publique et connexion sans mot de passe*

---

## 7. Tunnel SSH en ligne de commande

Un tunnel SSH (ou redirection de port) fait transiter un autre protocole (HTTP, MySQL, FTP, etc.) à travers la connexion SSH chiffrée. Le trafic passe ainsi par un port déjà autorisé (22) et se trouve protégé, même si le service d'origine n'est pas chiffré.

La syntaxe utilisée est :

```powershell
ssh -L 1024:127.0.0.1:80 doa@100.76.192.22
```

L'option `-L` crée une redirection de port locale. Le nombre `1024` est le port local du client, sur lequel le navigateur se connectera. La destination `127.0.0.1:80` est vue depuis le serveur : il s'agit du service web local sur le port 80. Tout le trafic envoyé au port 1024 du client est donc chiffré, transporté par SSH, puis délivré au port 80 du serveur.

![Figure 5 : Création du tunnel SSH vers le port 80 du serveur](captures/05-tunnel-ssh-port80.png)
*Figure 5 : Création du tunnel SSH vers le port 80 du serveur*

### 7.1 Test avec un serveur web (Apache2)

Au préalable, un serveur web doit être installé sur la machine Linux. Nous avons vérifié la présence d'Apache : la commande `apache -v` n'existe pas, car le paquet s'appelle `apache2`, et `apache2 -v` retourne bien `Apache/2.4.66 (Ubuntu)`.

![Figure 6 : Vérification de l'installation d'Apache2](captures/06-verification-apache2.png)
*Figure 6 : Vérification de l'installation d'Apache2*

Le tunnel étant actif, nous avons ouvert un navigateur sur le client à l'adresse `http://localhost:1024`. La page par défaut « **Apache2 Ubuntu Default Page : It works!** » s'affiche. Cette page est bien servie par le serveur distant `omar-hp` et non par la machine locale. Le tunnel fonctionne donc correctement.

![Figure 7 : Accès à la page Apache du serveur à travers le tunnel SSH](captures/07-page-apache-via-tunnel.png)
*Figure 7 : Accès à la page Apache du serveur à travers le tunnel SSH*

### 7.2 Test avec une base de données (MariaDB)

Nous avons également testé le tunnel avec une base de données MariaDB installée sur le serveur.

**Vérification du service.** La commande `sudo systemctl status mariadb` indique que le service MariaDB 11.8.6 est `active (running)`. Le journal contient un message d'erreur (`ERROR 1045`) émis par le script `debian-start`, qui lance des vérifications au démarrage. Il n'empêche pas le fonctionnement du serveur, qui reste actif et affiche « Taking your SQL requests now... ». La commande `sudo ss -tlnp | grep :3306` montre que `mariadbd` écoute sur `127.0.0.1:3306`, c'est-à-dire uniquement en local.

![Figure 8 : Service MariaDB actif et en écoute sur 127.0.0.1:3306](captures/08-mariadb-service-port3306.png)
*Figure 8 : Service MariaDB actif et en écoute sur 127.0.0.1:3306*

**Création de la base et de l'utilisateur.** Dans le client `mariadb` du serveur, nous avons exécuté :

```sql
CREATE DATABASE tp_ssh;
CREATE USER 'tpuser'@'localhost' IDENTIFIED BY 'tp1234';
GRANT ALL PRIVILEGES ON tp_ssh.* TO 'tpuser'@'localhost';
FLUSH PRIVILEGES;
SHOW DATABASES;
```

La base `tp_ssh` apparaît dans la liste, aux côtés des bases système `information_schema`, `mysql`, `performance_schema` et `sys`.

![Figure 9 : Création de la base de données tp_ssh et de l'utilisateur tpuser](captures/09-creation-base-tp_ssh.png)
*Figure 9 : Création de la base de données tp_ssh et de l'utilisateur tpuser*

**Accès depuis le client.** Depuis le poste Windows, nous nous sommes connectés à la base avec le logiciel **HeidiSQL**, à travers le tunnel SSH. Le serveur MariaDB n'écoute que sur `127.0.0.1` et n'est donc pas exposé sur le réseau : seul le tunnel SSH permet d'y accéder depuis l'extérieur. HeidiSQL affiche la base `tp_ssh` (0 objet, puisqu'elle vient d'être créée), la version du serveur (MariaDB 11.8.6) et l'état « Connecté », ce qui prouve que le tunnel fonctionne aussi pour le protocole MySQL.

![Figure 10 : Connexion à la base tp_ssh depuis HeidiSQL via le tunnel SSH](captures/10-heidisql-via-tunnel.png)
*Figure 10 : Connexion à la base tp_ssh depuis HeidiSQL via le tunnel SSH*

---

## 8. Analyse et bonnes pratiques de sécurité

| Mesure | Rôle dans le TP |
|---|---|
| **Chiffrement du canal** | Garantit la confidentialité des échanges : toutes les commandes et toutes les données ont transité par SSH. |
| **Empreinte de l'hôte** | Enregistrée dans `known_hosts`, elle permet de détecter un serveur usurpé. Nous l'avons vérifiée à la première connexion. |
| **Authentification par clés** | Plus sûre que le mot de passe, elle permet une connexion directe sans saisie après la copie de la clé publique. |
| **Permissions strictes** | SSH refuse les clés dont les droits sont trop larges ; nous avons appliqué `700` sur `~/.ssh` et `600` sur `authorized_keys`. |
| **Tunnel SSH** | Protège des protocoles non chiffrés comme HTTP et MySQL : Apache et MariaDB ont été atteints par le port 22. |
| **Services liés à 127.0.0.1** | MariaDB n'écoute qu'en local, donc elle n'est pas exposée directement sur le réseau. |

Pour une utilisation en production, plusieurs mesures complémentaires seraient recommandées :

1. définir une passphrase sur la clé privée et ne jamais la partager ;
2. désactiver l'authentification par mot de passe (`PasswordAuthentication no`) et la connexion de root dans `/etc/ssh/sshd_config` ;
3. utiliser une clé moderne comme ED25519 ;
4. choisir un mot de passe fort pour les comptes de base de données (celui du TP, `tp1234`, ne sert qu'à la démonstration) ;
5. appliquer les mises à jour de sécurité en attente sur le serveur (52 mises à jour, dont 49 de sécurité, étaient disponibles).

---

## 9. Conclusion

Ce TP nous a permis de mettre en œuvre le protocole SSH de bout en bout : vérification de la connectivité entre deux machines via Tailscale, connexion à un serveur Ubuntu depuis un client Windows, mise en place d'une authentification par clés qui supprime le besoin de mot de passe, et création de tunnels SSH pour accéder de façon sécurisée à un serveur web Apache et à une base de données MariaDB qui ne sont pas exposés directement.

Tous les tests demandés ont été réalisés avec succès, comme le montrent les captures d'écran de ce rapport. Nous retenons que SSH sert à la fois à administrer une machine distante et à protéger d'autres services grâce au chiffrement et à la redirection de ports.
