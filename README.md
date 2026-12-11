# TP Réseaux : Services Réseaux Avancés

**Cours :** Services Réseaux Avancés, L3 GLSI, DGI-ESP / UCAD, année 2026-2027  
**Enseignant :** Dr. GUEYE  
**Binôme :** Pape Moussa Gassama et Omar Aminata Diop  

Ce dépôt regroupe nos comptes rendus de TP sur l'accès et la prise de contrôle à distance, ainsi que sur l'attribution automatique des adresses avec DHCP et la résolution de noms avec DNS. Chaque dossier contient un `README.md` détaillé et un dossier `captures/` avec les captures d'écran.

---

## Sommaire des TP

| TP | Sujet | Date | Points clés |
|---|---|---|---|
| [TP SSH](TP_SSH/README.md) | Mise en place du protocole SSH | 14/11/2026 | OpenSSH, Tailscale, authentification par clés, tunnels SSH vers Apache et MariaDB |
| [TP RDP](TP_RDP/README.md) | Configuration et utilisation de Remote Desktop Protocol | 24/11/2026 | Bureau à distance Windows, client Remmina, gestion des sessions, Linux en serveur RDP |
| [TP VNC](TP_VNC/README.md) | Configuration et utilisation de VNC et noVNC | 25/11/2026 | TigerVNC et XFCE, tunnel SSH, noVNC et websockify, services systemd |
| [TP DHCP](TP_DHCP/README.md) | Serveur DHCP avec ISC Kea | 08/12/2026 | Pool et réservation par MAC, cycle DORA sous Wireshark, backend MySQL, API REST `lease4-get-all` |
| [TP DNS](TP_DNS/README.md) | Service DNS avec BIND9 | 11/12/2026 | Cache récursif, zones directe et inverse, intégration Kea, secondaire avec NOTIFY, TSIG, nftables et journaux |

---

## Structure du dépôt

```
TP_RESEAUX/
├── README.md
├── TP_SSH/
│   ├── README.md
│   └── captures/
├── TP_RDP/
│   ├── README.md
│   └── captures/
├── TP_VNC/
│   ├── README.md
│   └── captures/
├── TP_DHCP/
│   ├── README.md
│   └── captures/
└── TP_DNS/
    ├── README.md
    └── captures/
```
