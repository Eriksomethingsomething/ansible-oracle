# Arkitektur

Dette dokumentet beskriver hvordan ansible-oracle er bygget opp. Se [README.md](../README.md) for en kort oversikt, og [operations.md](operations.md) for hvordan det brukes.

## 1. Hvorfor kode

- Serveren kan bygges på nytt fra kode, ikke fra hukommelsen.
- Hver kjøring gir samme resultat.
- Alle endringer ligger i Git. Da ser jeg hva som ble endret, og når.

## 2. Struktur

```text
ansible-oracle/
├── ansible.cfg            innstillinger: inventory, roller og Vault-passordfil
├── inventory.ini          serverlista: hvilke servere Ansible styrer
├── site.yml               kjører alt oppsett i riktig rekkefølge
├── .pre-commit-config.yaml  Gitleaks før hver commit (lokalt)
├── .github/workflows/
│   └── ci.yml             Gitleaks, Trivy og syntakssjekk ved hver push
├── group_vars/oracle/
│   └── vault.yml          krypterte passord
├── docs/                  architecture.md og operations.md
├── terraform/             lager en testserver i Oracle
│   ├── main.tf            kobler til Oracle, finner availability domain
│   ├── network.tf         VCN, subnet, internet gateway, rute, Security List
│   ├── server.tf          selve serveren, og IP-en som output
│   ├── .terraform.lock.hcl  låser versjonen av Oracle-provideren
│   └── .gitignore         holder tfstate og tfvars utenfor Git
├── roles/                 appene som roller
│   ├── oppetidsvakt/
│   │   ├── tasks/main.yml
│   │   ├── handlers/main.yml
│   │   ├── files/oppetidsvakt.service       systemd-tjenesten
│   │   └── templates/oppetidsvakt.env.j2    mal for .env
│   └── overvaking/
│       ├── tasks/main.yml
│       ├── handlers/main.yml
│       └── templates/monitoring.env.j2      mal for monitoring/.env
└── playbooks/
    ├── sikkerhet/         1. Hvem slipper inn?
    │   ├── ssh-nokler.yml
    │   ├── ssh-sikkerhet.yml
    │   ├── sikkerhetsoppdateringer.yml
    │   └── brannmur.yml
    ├── oppsett/           2. Hva trenger serveren?
    │   ├── swap.yml
    │   └── docker.yml
    ├── apper/             3. Hva skal kjøre på serveren?
    │   ├── trailbound.yml
    │   ├── deploy.yml
    │   ├── overvaking.yml
    │   ├── oppetidsvakt.yml
    │   └── files/deploy_key.pub             offentlig del av deploy-nøkkelen
    └── vedlikehold/       Kjøres ved behov, ikke fra site.yml
        ├── oppdater.yml
        ├── omstart.yml
        ├── diskplass.yml
        ├── minne.yml
        └── grafana-passord.yml
```

Sikkerhet, oppsett og apper bygger serveren. Vedlikehold er ikke med i `site.yml`, for det skal bare skje når jeg velger det.

## 3. Playbooks

Playbookene er delt i fire mapper etter hva de gjør. `site.yml` kjører de tre første i rekkefølge. Vedlikehold kjører jeg selv når det trengs.

### 3.1 Sikkerhet: hvem slipper inn?

Kjøres først, fordi serveren står på internett fra den blir laget.

| Playbook | Hva den gjør |
| --- | --- |
| `ssh-nokler.yml` | Legger SSH-nøklene mine fra GitHub inn på serveren |
| `ssh-sikkerhet.yml` | Bare nøkler, ingen passord, og root kan ikke logge inn |
| `sikkerhetsoppdateringer.yml` | Serveren installerer sikkerhetsoppdateringer selv hver dag |
| `brannmur.yml` | Lager brannmuren: bare SSH og ping slipper inn, alt annet stoppes. Reglene lagres, så de gjelder etter omstart |

### 3.2 Oppsett: hva trenger serveren?

Grunnmuren som appene bygger på.

| Playbook | Hva den gjør |
| --- | --- |
| `swap.yml` | Lager 2 GB swap, så programmer ikke krasjer når minnet er fullt |
| `docker.yml` | Installerer Docker og Compose, og gir `ubuntu` tilgang |

### 3.3 Apper: hva skal kjøre på serveren?

Kjøres sist, fordi de trenger Docker og et sikret system.

Overvåkingen og Oppetidsvakt bruker nå roller. Playbooken sier bare hvilken rolle som skal kjøres, og selve jobben ligger i `roles/`. Det gir gjenbruk: samme rolle kan brukes i en annen playbook eller på en annen server. Og det gir fast struktur: hver app har oppgaver, handlers, maler og filer på samme sted.

| Playbook | Hva den gjør |
| --- | --- |
| `trailbound.yml` | Kloner nettsiden, lager nettverk og volumer, bygger og starter TRAILBOUND |
| `deploy.yml` | Legger `deploy.sh` i hjemmemappen, og legger inn deploy-nøkkelen slik at den bare kan kjøre `deploy.sh` |
| `overvaking.yml` | Kjører rollen `overvaking`: lager `monitoring/.env` med passord fra Vault, og starter overvåkingen (Prometheus, Grafana, Node Exporter og Blackbox Exporter) |
| `oppetidsvakt.yml` | Kjører rollen `oppetidsvakt`: henter koden, lager `.env` med passord fra Vault, og kjører den som systemd-tjeneste |

### 3.4 Vedlikehold: holde serveren frisk

Ikke med i `site.yml`. Oppsett gjøres når serveren bygges, vedlikehold når jeg velger det.

| Playbook | Hva den gjør |
| --- | --- |
| `oppdater.yml` | Oppdaterer pakkene, sier om omstart trengs, og sjekker at nettsiden svarer |
| `omstart.yml` | Starter på nytt bare hvis det trengs, og venter til nettsiden svarer |
| `diskplass.yml` | Viser diskplassen på serveren |
| `minne.yml` | Viser minne og swap på serveren |
| `grafana-passord.yml` | Setter Grafana-passordet til det som ligger i Vault |

## 4. Roller

En rolle er en mappe med fast oppsett. Ansible finner den i `roles/`, fordi `ansible.cfg` har `roles_path = ./roles`.

| Mappe | Innhold |
| --- | --- |
| `tasks/main.yml` | Stegene som skal kjøres |
| `handlers/main.yml` | Omstart, som bare skjer når noe er endret |
| `templates/` | Maler som fylles inn med verdier fra Vault |
| `files/` | Filer som kopieres som de er |

Ansible leter selv i `templates/` og `files/`, så stiene i oppgavene blir korte.

## 5. Oppetidsvakt

Oppetidsvakt sjekker nettsiden og varsler på ntfy og e-post når den går ned eller kommer opp igjen. Alt under ligger i rollen `roles/oppetidsvakt`.

1. Koden hentes fra GitHub-repoet `oppetidsvakt`.
2. `.env` lages fra malen `oppetidsvakt.env.j2`. Passordene og adressen til Healthchecks.io fylles inn fra Vault, filen får `0600`, og `no_log` hindrer at de vises i loggen.
3. Tjenestefila legges i `/etc/systemd/system/`, så programmet starter etter omstart og igjen hvis det krasjer.
4. En handler starter tjenesten på nytt bare når koden, `.env` eller tjenestefila er endret.

Testet ved å stoppe nettsiden med vilje: varselet kom fram, og andre kjøring av playbooken ga `changed=0`.

Oppetidsvakt sender også et livstegn til Healthchecks.io hvert 60. sekund. Varslingen settes opp i Healthchecks.io, ikke i dette repoet.

## 6. CI: mer om sjekkene

Jobbene står i [README.md](../README.md#ci).

- Gitleaks kan også kjøres før hver commit, via `.pre-commit-config.yaml`. Det krever `pre-commit install` på hver maskin.
- CI kobler seg ikke til serveren. Vault-passordet i CI er bare en plassholder, så ingen hemmeligheter ligger i GitHub.
- Det er CI, ikke CD: GitHub kjører ikke playbookene. Det ville krevd full tilgang til serveren i GitHub, altså en SSH-nøkkel med sudo og Vault-passordet. Deploy-nøkkelen til `docker-web-cicd` kan bare kjøre `deploy.sh`, og slik vil jeg ha det.

## 7. Terraform

Terraform lager en testserver i Oracle Cloud fra kode. Ansible kan bare sette opp en server som allerede finnes, og Terraform lager en tom server å teste på. Den ekte serveren er ikke laget med Terraform.

### 7.1 Hva hver fil lager

| Fil | Hva den lager |
| --- | --- |
| `main.tf` | Provideren `oracle/oci`, som kobler til Oracle med profilen `DEFAULT` i `~/.oci/config`. Variabelen `tenancy_ocid`. Henter listen over availability domains og viser den som output |
| `network.tf` | VCN `test-vcn` (`10.10.0.0/16`), subnet `test-subnet` (`10.10.1.0/24`), internet gateway, en rute som sender all trafikk ut via gatewayen, og Security List `test-brannmur` |
| `server.tf` | Serveren `test-server`: nyeste Ubuntu 24.04, formen `VM.Standard.E2.1.Micro` (Always Free, AMD), offentlig IP og min offentlige SSH-nøkkel. Output `test_server_ip` viser IP-en |

Security List slipper bare inn TCP på port 22 (SSH). Alt annet inn stoppes, og all trafikk ut er lov. Inne på serveren lager `brannmur.yml` i tillegg sin egen brannmur.

### 7.2 Hva som aldri ligger i Git

| Fil | Hvorfor |
| --- | --- |
| `~/.oci/config` og API-nøkkelen | Gir full tilgang til Oracle-kontoen. Ligger bare i hjemmemappen, aldri i repoet |
| `*.tfvars` | Verdier for variablene, som `tenancy_ocid`. Kontoinfo hører ikke hjemme i Git |
| `*.tfstate` | Terraforms oversikt over alt den har laget, med ID-er og IP-adresser. Kan også inneholde hemmeligheter i klartekst |

`terraform/.gitignore` stopper `*.tfvars`, `*.tfstate` og mappen `.terraform/`. Ligger noe av dette først på GitHub, ligger det i historikken selv om fila slettes senere.

## 8. Sammenheng med docker-web-cicd

| | ansible-oracle | docker-web-cicd |
| --- | --- | --- |
| Jobb | Gjør serveren klar | Leverer nye versjoner av nettsiden |
| Når | Når jeg kjører det | Ved hver push til `main` |
| Hvordan | `ansible-playbook` over SSH | GitHub Actions → SSH → `~/deploy.sh` |

`trailbound.yml` står for første oppstart. Den kloner repoet og lager Docker-nettverket `docker-web-cicd_default`. Den lager også volumene til overvåkingen og bygger `nginx-website:local`.

`deploy.yml` legger `deploy.sh` og deploy-nøkkelen på plass, så GitHub Actions kan deploye.

Etter det tar CI/CD over. Ansible rører ikke repoet når det først finnes.

## 9. Vault-variabler

Passordene ligger kryptert i `group_vars/oracle/vault.yml`. Hvordan de leses og endres, står i [operations.md](operations.md#4-vault-passord).

| Variabel | Brukes til |
| --- | --- |
| `vault_grafana_passord` | Innlogging i Grafana |
| `vault_smtp_passord` | Gmail-app-passord for varsler |
| `vault_ntfy_emne` | ntfy-emnet for mobilvarsler |
| `vault_varsel_til` | E-postadressen som får varslene |
| `vault_healthchecks_url` | Adressen Oppetidsvakt sender livstegn til på Healthchecks.io |

## 10. Valg jeg har tatt

- **Ingen automatisk omstart.** Det gjør jeg med `omstart.yml`.
- **SSH-nøkler legges bare til, aldri slettes.** Da kan jeg ikke låse meg ute.
- **Root kan ikke logge inn.** Innstillingene ligger i `00-sikkerhet.conf`, og fila testes med `sshd -t` før den lagres.
- **Ansible lager brannmuren.** Da får også en ny server riktige regler, uten å stole på Oracles standardoppsett.
- **Repoet klones bare hvis det mangler**, så CI/CD og deploy-nøkkelen ikke blir rørt.
- **Docker fra Ubuntus egne pakker.**
- **Passord bare i Vault.** Malen inneholder bare variabelnavn, så den kan ligge i Git.

## 11. Alle kjente begrensninger

De viktigste står også i [README.md](../README.md#viktigste-begrensninger).

- **Trivy fanget ikke at port 22 er åpen for alle på testserveren.** Security List i `network.tf` slipper inn SSH fra `0.0.0.0/0`, og `trivy config` i CI ga ingen feil. Skanneren finner bare det den har regler for, så grønn CI betyr ikke at alt er sikkert.
- Bare én server i `inventory.ini`.
- Oppetidsvakt kjører på samme server som den overvåker. Går hele serveren ned, kan ikke Oppetidsvakt selv varsle. Da er det bare livstegnet til Healthchecks.io som uteblir.
- `ssh-nokler.yml` fjerner ikke nøkler som er slettet fra GitHub.
- Brukeren `ubuntu` er i docker-gruppen. Det gir nesten samme makt som root.
- I WSL må repoet ligge i Linux-hjemmemappen (`~`), ikke under `/mnt/c/`. Ellers hopper Ansible over `ansible.cfg`.
- Første kjøring av `site.yml` på en ny server tar ca. 15 minutter på 1 GB RAM, mest på grunn av nedlasting av Docker-bilder.
