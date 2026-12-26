# Pape Moussa — ce qu'il te reste à faire

Le serveur est **déployé et fonctionnel**. Le rapport est **rédigé**. Il ne manque que tes
preuves côté Windows.

Tout se lance dans **PowerShell en administrateur**. Capture d'écran à chaque étape : les
captures *sont* les preuves du rapport.

**Ce dont tu as besoin de ma part :** les mots de passe de `dev01`, `compta01` et `dir01`.
Je te les donne en direct, jamais par écrit.

---

## Étape 1 — Vérifier que tu atteins le labo (2 min)

```powershell
tailscale up --accept-routes
route print | Select-String "192.168.50"
Test-NetConnection 192.168.50.10 -Port 445
```

`TcpTestSucceeded` doit valoir `True`. Sinon préviens-moi : la route n'est pas approuvée.

---

## Étape 2 — Résolution DNS (capture `12-windows-resolution.png`)

```powershell
Clear-DnsClientCache

'srv-glsi','dns','dhcp','fichiers','projets','comptabilite','administratif','pc-direction' |
  ForEach-Object {
    $n = "$_.glsi.local"
    try   { $r = (Resolve-DnsName $n -Type A -ErrorAction Stop).IPAddress -join ', ' }
    catch { $r = 'ECHEC' }
    [pscustomobject]@{ FQDN = $n; Adresse = $r }
  } | Format-Table -AutoSize
```

Attendu : les 7 premiers sur `192.168.50.10`, `pc-direction` sur `100.70.54.121`.

**Important** — l'énoncé demande `nslookup`, mais il **échoue** chez nous : il court-circuite
le service Client DNS de Windows, donc les règles NRPT du split DNS Tailscale. Prends donc
**les deux**, l'échec est une preuve intéressante :

```powershell
nslookup fichiers.glsi.local 100.76.192.22   # fonctionne, serveur nommé
nslookup fichiers.glsi.local                 # échoue : c'est normal, garde la capture
```

---

## Étape 3 — RDP (captures `15-rdp-active-nla.png` et `16-rdp-par-fqdn.png`)

Ton poste est déjà configuré. Capture juste l'état :

```powershell
(Get-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server').fDenyTSConnections
Get-Service TermService
Get-NetTCPConnection -LocalPort 3389 -State Listen
Get-NetFirewallRule -DisplayGroup "Bureau à distance" | Select DisplayName, Enabled
```

J'ai déjà vérifié depuis mon poste que `pc-direction.glsi.local:3389` répond. On fera la
session RDP ensemble pour la capture `16`.

---

## Étape 4 — Partages Samba (captures `24-windows-net-use.png` et `25-fichier-partage-deux-sens.png`)

```powershell
Clear-DnsClientCache
Resolve-DnsName fichiers.glsi.local
Test-NetConnection fichiers.glsi.local -Port 445
net view \\srv-glsi.glsi.local

# IMPERATIF avant tout montage, sinon erreur 1219
net use * /delete /y

net use P: \\projets.glsi.local\Projets /user:dev01 *
dir P:
"Fichier cree depuis Windows le $(Get-Date -Format s)" | Out-File P:\preuve-windows.txt -Encoding utf8
dir P:
net use
```

Tu verras `preuve-linux.txt` que j'ai créé côté Linux : c'est la preuve du partage dans les
deux sens. **Préviens-moi** dès que `preuve-windows.txt` est créé, je vérifie côté serveur.

`Comptabilite` n'apparaît pas dans `net view` — c'est voulu (`browseable = no`).

---

## Étape 5 — Démonstration du refus (capture `26-matrice-acces.png`, partie Windows)

```powershell
net use * /delete /y
net use Z: \\comptabilite.glsi.local\Comptabilite /user:dev01 *
```

Attendu : **`Erreur système 5. Accès refusé.`** C'est une preuve, pas un échec.

Puis le contraste, qui montre que le partage marche et que c'est bien le compte qui est
refusé :

```powershell
net use * /delete /y
net use Z: \\comptabilite.glsi.local\Comptabilite /user:compta01 *
dir Z:
net use Z: /delete /y
```

> Si tu obtiens `1219` au lieu de `5`, c'est qu'une session est restée ouverte : relance
> `net use * /delete /y`. Windows n'accepte qu'un seul jeu d'identifiants par serveur.

---

## Étape 6 — noVNC (capture `17-novnc-navigateur.png`)

```
http://srv-glsi.glsi.local:6080/vnc.html
```

Le **nom DNS doit être visible dans la barre d'adresse**. Une capture avec une IP ne vaut
rien. Je te donne le mot de passe VNC en direct.

---

## Étape 7 — Script de collecte

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\tests-windows.ps1
```

Il produit un fichier texte horodaté. **Envoie-le-moi**, il ira dans `preuves/`.

---

## Étape 8 — Incidents 2 et 4 (captures `28` et `29` côté Windows, optionnel)

Si tu as le temps, on reproduit deux pannes. Pour le DNS, **ne change pas** le DNS de
l'interface, ça ne casserait rien — les règles NRPT priment :

```powershell
tailscale set --accept-dns=false
Clear-DnsClientCache
Resolve-DnsName fichiers.glsi.local          # ECHEC
ping 192.168.50.10                           # repond : seule la resolution est cassee
Get-DnsClientNrptPolicy                      # vide
tailscale set --accept-dns=true
Clear-DnsClientCache
Resolve-DnsName fichiers.glsi.local          # ca remarche
```

Les deux captures côte à côte — `ping` qui réussit et `Resolve-DnsName` qui échoue — sont la
meilleure illustration du projet.

---

## Checklist

- ☐ Étape 1 — route du labo reçue, port 445 joignable
- ☐ Étape 2 — les 8 FQDN résolvent + les deux variantes `nslookup`
- ☐ Étape 3 — état RDP capturé
- ☐ Étape 4 — `P:` monté, lecture et écriture prouvées
- ☐ Étape 5 — erreur 5 avec `dev01`, succès avec `compta01`
- ☐ Étape 6 — noVNC avec le nom DNS visible
- ☐ Étape 7 — `tests-windows.ps1` lancé et envoyé
- ☐ Étape 8 — incident 2 reproduit (optionnel)

Les captures vont dans `Projet_Mi_Parcours/captures/`, avec exactement les noms indiqués
entre parenthèses dans les titres d'étape.

---

## Si ça coince

| Symptôme | Ce que tu fais |
|---|---|
| `route print` ne montre rien en 192.168.50 | `tailscale up --accept-routes`, puis préviens-moi |
| Un FQDN ne résout pas | `Clear-DnsClientCache` puis réessaie |
| `nslookup` échoue mais `Resolve-DnsName` marche | Normal, c'est le NRPT. Utilise `nslookup <nom> 100.76.192.22` |
| `Erreur système 5` sur `Projets` | Mauvais mot de passe — redemande-le-moi |
| `Erreur système 1219` | `net use * /delete /y` |
| `Erreur système 53` ou `67` | Vérifie l'orthographe : `Comptabilite` **sans accent** |
| PowerShell refuse le script | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` |

Dans tous les cas, envoie-moi **la commande et le message d'erreur complet**.

---

## Les deux règles à ne jamais oublier

1. **Toujours par le nom DNS, jamais par l'IP.** L'énoncé est catégorique : une connexion
   finale par adresse ne valide pas la compétence correspondante.
2. **Aucun mot de passe dans une capture.** Si une capture en contient un, refais-la.
