<#
    Tests Windows - Projet GLSI (SMARTTECH)
    A lancer dans PowerShell en administrateur.
    Aucun mot de passe n'est stocke : ceux qui sont necessaires sont
    demandes a l'invite par "net use ... *".
#>

$ErrorActionPreference = 'Continue'
$sortie = Join-Path $PSScriptRoot ("preuves-windows-{0}.txt" -f (Get-Date -Format 'yyyyMMdd-HHmm'))
Start-Transcript -Path $sortie -Force

Write-Host "===== 1. Identite du poste =====" -ForegroundColor Cyan
hostname
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, OSArchitecture | Format-List
Get-NetIPConfiguration | Format-List InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer

Write-Host "`n===== 2. Lien Tailscale et route du labo =====" -ForegroundColor Cyan
tailscale status
tailscale ip -4
route print | Select-String "192.168.50"

Write-Host "`n===== 3. Resolution DNS (mission 3) =====" -ForegroundColor Cyan
Clear-DnsClientCache
Get-DnsClientServerAddress | Format-Table -AutoSize
'srv-glsi','dns','dhcp','fichiers','projets','comptabilite','administratif','pc-direction' |
  ForEach-Object {
    $n = "$_.glsi.local"
    try   { $r = (Resolve-DnsName $n -Type A -ErrorAction Stop).IPAddress -join ', ' }
    catch { $r = 'ECHEC' }
    [pscustomobject]@{ FQDN = $n; Adresse = $r }
  } | Format-Table -AutoSize

Write-Host "--- Version nslookup demandee par le sujet (serveur nomme explicitement) ---"
Write-Host "nslookup court-circuite le service Client DNS, donc le NRPT du split DNS Tailscale."
'srv-glsi','dns','dhcp','fichiers','projets','comptabilite','administratif','pc-direction' |
  ForEach-Object { nslookup "$_.glsi.local" 100.76.192.22 }

Write-Host "--- Preuve du contournement du NRPT : nslookup SANS serveur echoue ---"
nslookup fichiers.glsi.local

Write-Host "--- Regles NRPT installees par Tailscale ---"
Get-DnsClientNrptPolicy | Format-Table -AutoSize

Write-Host "--- Resolution inverse ---"
try { Resolve-DnsName 192.168.50.10 -ErrorAction Stop | Format-Table -AutoSize }
catch { "ECHEC resolution inverse" }

Write-Host "`n===== 4. Ports des services, par FQDN (mission 4 et 5) =====" -ForegroundColor Cyan
@(
  @{ Hote='srv-glsi.glsi.local';      Port=22;   Service='SSH'   },
  @{ Hote='srv-glsi.glsi.local';      Port=53;   Service='DNS'   },
  @{ Hote='fichiers.glsi.local';      Port=445;  Service='SMB'   },
  @{ Hote='projets.glsi.local';       Port=445;  Service='SMB'   },
  @{ Hote='comptabilite.glsi.local';  Port=445;  Service='SMB'   },
  @{ Hote='srv-glsi.glsi.local';      Port=5901; Service='VNC'   },
  @{ Hote='srv-glsi.glsi.local';      Port=6080; Service='noVNC' }
) | ForEach-Object {
    $t = Test-NetConnection -ComputerName $_.Hote -Port $_.Port -WarningAction SilentlyContinue
    [pscustomobject]@{
      Service   = $_.Service
      FQDN      = $_.Hote
      Port      = $_.Port
      Resolu    = $t.RemoteAddress
      Ouvert    = $t.TcpTestSucceeded
    }
} | Format-Table -AutoSize

Write-Host "`n===== 5. Etat RDP local (mission 4.2) =====" -ForegroundColor Cyan
(Get-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server').fDenyTSConnections
Get-Service TermService | Format-Table -AutoSize
Get-NetTCPConnection -LocalPort 3389 -State Listen -ErrorAction SilentlyContinue | Format-Table -AutoSize
Get-NetFirewallRule -DisplayGroup "Bureau à distance" -ErrorAction SilentlyContinue |
  Select-Object DisplayName, Enabled | Format-Table -AutoSize

Write-Host "`n===== 6. Partages visibles =====" -ForegroundColor Cyan
net view \\srv-glsi.glsi.local

Write-Host "`n===== 7. Montage du partage Projets (mot de passe a l'invite) =====" -ForegroundColor Cyan
# Erreur 1219 : un seul jeu d'identifiants par serveur -> on repart propre
net use * /delete /y 2>$null
net use P: \\projets.glsi.local\Projets /user:dev01 *
if (Test-Path P:\) {
  dir P:
  "Fichier cree depuis Windows par dev01 le $(Get-Date -Format s)" |
    Out-File "P:\preuve-windows-$(Get-Date -Format 'yyyyMMdd-HHmm').txt" -Encoding utf8
  Write-Host "--- Apres ecriture ---"
  dir P:
}
net use

Write-Host "`n===== 8. Preuve de refus sur Comptabilite (mission 6) =====" -ForegroundColor Cyan
Write-Host "dev01 ne fait pas partie du groupe Comptabilite : erreur 5 attendue."
net use * /delete /y 2>$null
net use Z: \\comptabilite.glsi.local\Comptabilite /user:dev01 * 2>&1
net use Z: /delete /y 2>$null

Write-Host "`n===== Nettoyage =====" -ForegroundColor Cyan
net use * /delete /y 2>$null

Stop-Transcript
Write-Host "`nPreuves ecrites dans : $sortie" -ForegroundColor Green
