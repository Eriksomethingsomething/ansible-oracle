# ansible-oracle

Kode som lager, sikrer, setter opp og vedlikeholder Oracle Cloud-serveren min (`docker-web-cicd`), der nettsiden TRAILBOUND, overvåkingen og Oppetidsvakt kjører.

## Ett system i tre prosjekter

Tre prosjekter drifter sammen en nettside på en Oracle Cloud-server, fra tom konto til varsel på mobilen:

| Prosjekt | Rolle |
| :--- | :--- |
| **ansible-oracle** (dette) | **Bygger serveren.** Terraform lager den, og Ansible sikrer den og setter den opp |
| [docker-web-cicd](https://github.com/Eriksomethingsomething/docker-web-cicd) | **Leverer nettsiden.** Hver push til `main` blir testet, bygget og deployet automatisk, med rollback |
| [oppetidsvakt](https://github.com/Eriksomethingsomething/oppetidsvakt) | **Passer på.** Sjekker nettsiden hvert 10. sekund og varsler på mobil og e-post |

Diagrammet over hele systemet ligger i [docker-web-cicd](https://github.com/Eriksomethingsomething/docker-web-cicd#arkitektur).

Prosjektet bruker to verktøy:

- **Terraform lager serveren:** nettverk, brannmur i Oracle og selve maskinen.
- **Ansible setter den opp:** sikkerhet, Docker og appene.

Ansible kobler seg til serveren over SSH. Ingenting må installeres på serveren utenom SSH og Python.

## Hvorfor

- Serveren kan bygges på nytt fra kode, ikke fra hukommelsen.
- Hver kjøring gir samme resultat.
- Alle endringer ligger i Git. Da ser jeg hva som ble endret, og når.

## Bygg en server med én kommando

```bash
ansible-playbook site.yml
```

`site.yml` kjører playbookene i denne rekkefølgen:

1. Sikkerhet: SSH-nøkler, SSH-sikkerhet, sikkerhetsoppdateringer, brannmur
2. Grunnmur: swap og Docker
3. Apper: TRAILBOUND, deploy, overvåking og Oppetidsvakt

Rekkefølgen betyr noe: serveren sikres før noe annet, og Docker må finnes før appene kan starte. Repoet til TRAILBOUND må også finnes før deploy og overvåking, fordi `deploy.sh` og overvåkingen ligger der.

## Struktur

```text
ansible-oracle/
├── ansible.cfg            innstillinger: SSH-nøkkel og Vault-passordfil
├── inventory.ini          serverlista: hvilke servere Ansible styrer
├── site.yml               kjører alt oppsett i riktig rekkefølge
├── .github/workflows/
│   └── ci.yml             sjekker syntaksen ved hver push
├── group_vars/oracle/
│   └── vault.yml          krypterte passord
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

## Playbooks

Playbookene er delt i fire mapper etter hva de gjør. `site.yml` kjører de tre første i rekkefølge. Vedlikehold kjører jeg selv når det trengs.

### 1. Sikkerhet: hvem slipper inn?

Kjøres først, fordi serveren står på internett fra den blir laget.

| Playbook | Hva den gjør |
| --- | --- |
| `ssh-nokler.yml` | Legger SSH-nøklene mine fra GitHub inn på serveren |
| `ssh-sikkerhet.yml` | Bare nøkler, ingen passord, og root kan ikke logge inn |
| `sikkerhetsoppdateringer.yml` | Serveren installerer sikkerhetsoppdateringer selv hver dag |
| `brannmur.yml` | Lager brannmuren: bare SSH og ping slipper inn, alt annet stoppes. Reglene lagres, så de gjelder etter omstart |

### 2. Oppsett: hva trenger serveren?

Grunnmuren som appene bygger på.

| Playbook | Hva den gjør |
| --- | --- |
| `swap.yml` | Lager 2 GB swap, så programmer ikke krasjer når minnet er fullt |
| `docker.yml` | Installerer Docker og Compose, og gir `ubuntu` tilgang |

### 3. Apper: hva skal kjøre på serveren?

Kjøres sist, fordi de trenger Docker og et sikret system.

Overvåkingen og Oppetidsvakt bruker nå roller. Playbooken sier bare hvilken rolle som skal kjøres, og selve jobben ligger i `roles/`. Det gir gjenbruk: samme rolle kan brukes i en annen playbook eller på en annen server. Og det gir fast struktur: hver app har oppgaver, handlers, maler og filer på samme sted.

| Playbook | Hva den gjør |
| --- | --- |
| `trailbound.yml` | Kloner nettsiden, lager nettverk og volumer, bygger og starter TRAILBOUND |
| `deploy.yml` | Legger `deploy.sh` i hjemmemappen, og legger inn deploy-nøkkelen slik at den bare kan kjøre `deploy.sh` |
| `overvaking.yml` | Kjører rollen `overvaking`: lager `monitoring/.env` med passord fra Vault, og starter Prometheus og Grafana |
| `oppetidsvakt.yml` | Kjører rollen `oppetidsvakt`: henter koden, lager `.env` med passord fra Vault, og kjører den som systemd-tjeneste |

### Vedlikehold: holde serveren frisk

Ikke med i `site.yml`. Oppsett gjøres når serveren bygges, vedlikehold når jeg velger det.

| Playbook | Hva den gjør |
| --- | --- |
| `oppdater.yml` | Oppdaterer pakkene, sier om omstart trengs, og sjekker at nettsiden svarer |
| `omstart.yml` | Starter på nytt bare hvis det trengs, og venter til nettsiden svarer |
| `diskplass.yml` | Viser diskplassen på serveren |
| `minne.yml` | Viser minne og swap på serveren |
| `grafana-passord.yml` | Setter Grafana-passordet til det som ligger i Vault |

## Roller

En rolle er en mappe med fast oppsett. Ansible finner den i `roles/`, fordi `ansible.cfg` har `roles_path = ./roles`.

| Mappe | Innhold |
| --- | --- |
| `tasks/main.yml` | Stegene som skal kjøres |
| `handlers/main.yml` | Omstart, som bare skjer når noe er endret |
| `templates/` | Maler som fylles inn med verdier fra Vault |
| `files/` | Filer som kopieres som de er |

Ansible leter selv i `templates/` og `files/`, så stiene i oppgavene blir korte.

## CI

`.github/workflows/ci.yml` kjører ved hver push og pull request til `main`. Den installerer Ansible og sjekker syntaksen i `site.yml` og alle playbookene med `--syntax-check`. Da oppdager jeg skrivefeil før jeg kjører noe mot serveren.

Den kobler seg ikke til serveren. Vault-passordet i CI er bare en plassholder, så ingen hemmeligheter ligger i GitHub.

Det er CI, ikke CD: GitHub kjører ikke playbookene. Det ville krevd full tilgang til serveren i GitHub, altså en SSH-nøkkel med sudo og Vault-passordet. Deploy-nøkkelen til `docker-web-cicd` kan bare kjøre `deploy.sh`, og slik vil jeg ha det.

## Oppetidsvakt

Oppetidsvakt sjekker nettsiden og varsler på ntfy og e-post når den går ned eller kommer opp igjen. Alt under ligger i rollen `roles/oppetidsvakt`.

1. Koden hentes fra GitHub-repoet `oppetidsvakt`.
2. `.env` lages fra malen `oppetidsvakt.env.j2`. Passordene fylles inn fra Vault, filen får `0600`, og `no_log` hindrer at de vises i loggen.
3. Tjenestefila legges i `/etc/systemd/system/`, så programmet starter etter omstart og igjen hvis det krasjer.
4. En handler starter tjenesten på nytt bare når koden, `.env` eller tjenestefila er endret.

Testet ved å stoppe nettsiden med vilje: varselet kom fram, og andre kjøring av playbooken ga `changed=0`.

## Terraform

Terraform lager serveren i Oracle Cloud fra kode. Ansible kan bare sette opp en server som allerede finnes. Terraform lager den.

### Hva hver fil lager

| Fil | Hva den lager |
| --- | --- |
| `main.tf` | Provideren `oracle/oci`, som kobler til Oracle med profilen `DEFAULT` i `~/.oci/config`. Variabelen `tenancy_ocid`. Henter listen over availability domains og viser den som output |
| `network.tf` | VCN `test-vcn` (`10.10.0.0/16`), subnet `test-subnet` (`10.10.1.0/24`), internet gateway, en rute som sender all trafikk ut via gatewayen, og Security List `test-brannmur` |
| `server.tf` | Serveren `test-server`: nyeste Ubuntu 24.04, formen `VM.Standard.E2.1.Micro` (Always Free, AMD), offentlig IP og min offentlige SSH-nøkkel. Output `test_server_ip` viser IP-en |

Security List slipper bare inn TCP på port 22 (SSH). Alt annet inn stoppes, og all trafikk ut er lov. Det er den samme regelen som på den ekte serveren. Inne på serveren lager `brannmur.yml` i tillegg sin egen brannmur.

### Kommandoene

Kjøres fra mappen `terraform/`:

```bash
cd terraform
terraform init      # laster ned Oracle-provideren, én gang
terraform plan      # viser hva som blir laget, endrer ingenting
terraform apply     # lager alt, spør om ja først
terraform destroy   # sletter alt Terraform har laget
```

Les alltid `plan` før `apply`. Da ser jeg hva som blir laget, endret eller slettet før det skjer.

### Hva som aldri ligger i Git

| Fil | Hvorfor |
| --- | --- |
| `~/.oci/config` og API-nøkkelen | Gir full tilgang til Oracle-kontoen. Ligger bare i hjemmemappen, aldri i repoet |
| `*.tfvars` | Verdier for variablene, som `tenancy_ocid`. Kontoinfo hører ikke hjemme i Git |
| `*.tfstate` | Terraforms oversikt over alt den har laget, med ID-er og IP-adresser. Kan også inneholde hemmeligheter i klartekst |

`terraform/.gitignore` stopper `*.tfvars`, `*.tfstate` og mappen `.terraform/`. Ligger noe av dette først på GitHub, ligger det i historikken selv om fila slettes senere.

## Testmiljø

Med Terraform kan jeg teste `site.yml` på en helt tom server uten å røre den ekte.

1. `terraform apply` lager en tom testserver og skriver ut IP-en.
2. IP-en legges i `inventory-test.ini`. Fila ligger i `.gitignore`, så IP-en havner ikke i Git.
3. `ansible-playbook -i inventory-test.ini site.yml` setter opp testserveren fra null.
4. Andre kjøring skal gi `changed=0`. Da er playbookene idempotente.
5. `terraform destroy` sletter serveren og hele nettverket.

Resultat fra testen: `site.yml` bygget en tom server uten feil, og andre kjøring ga `changed=0` og `failed=0`.

## Feil funnet i testmiljøet

`docker.yml` legger `ubuntu` i docker-gruppen. Men en ny gruppe gjelder først ved neste innlogging, og Ansible gjenbruker samme SSH-tilkobling gjennom hele kjøringen. Derfor fikk de neste playbookene ikke brukt Docker uten sudo.

Løst med `meta: reset_connection` sist i `docker.yml`. Den lukker tilkoblingen, så Ansible logger inn på nytt og gruppen gjelder med en gang.

Feilen viste seg aldri på den gamle serveren. Der var `ubuntu` allerede i docker-gruppen fra før. Bare en helt tom server avslørte den.

## Sammenheng med docker-web-cicd

| | ansible-oracle | docker-web-cicd |
| --- | --- | --- |
| Jobb | Gjør serveren klar | Leverer nye versjoner av nettsiden |
| Når | Når jeg kjører det | Ved hver push til `main` |
| Hvordan | `ansible-playbook` over SSH | GitHub Actions → SSH → `~/deploy.sh` |

`trailbound.yml` står for første oppstart. Den kloner repoet og lager Docker-nettverket `docker-web-cicd_default`. Den lager også volumene til overvåkingen og bygger `nginx-website:local`.

`deploy.yml` legger `deploy.sh` og deploy-nøkkelen på plass, så GitHub Actions kan deploye.

Etter det tar CI/CD over. Ansible rører ikke repoet når det først finnes.

## Valg jeg har tatt

- **Ingen automatisk omstart.** Det gjør jeg med `omstart.yml`.
- **SSH-nøkler legges bare til, aldri slettes.** Da kan jeg ikke låse meg ute.
- **Root kan ikke logge inn.** Innstillingene ligger i `00-sikkerhet.conf`, og fila testes med `sshd -t` før den lagres.
- **Ansible lager brannmuren.** Da får også en ny server riktige regler, uten å stole på Oracles standardoppsett.
- **Repoet klones bare hvis det mangler**, så CI/CD og deploy-nøkkelen ikke blir rørt.
- **Docker fra Ubuntus egne pakker.**
- **Passord bare i Vault.** Malen inneholder bare variabelnavn, så den kan ligge i Git.

## Hvor jeg kjører Ansible fra

| Sted | Maskin | Linux |
| --- | --- | --- |
| Hjemme | Mac | VMware Ubuntu |
| Jobb | Windows | WSL Ubuntu (`wsl ~`) |

Begge har repoet i `~/web-projects/ansible-oracle`, sin egen SSH-nøkkel og `~/.vault_pass`.

## Vault (passord)

Passordene ligger kryptert i `group_vars/oracle/vault.yml`. Vault-passordet ligger i `~/.vault_pass` på hver maskin (`chmod 600`) og i Passwords-appen.

| Variabel | Brukes til |
| --- | --- |
| `vault_grafana_passord` | Innlogging i Grafana |
| `vault_smtp_passord` | Gmail-app-passord for varsler |
| `vault_ntfy_emne` | ntfy-emnet for mobilvarsler |
| `vault_varsel_til` | E-postadressen som får varslene |

- Se navnene: `ansible-vault view group_vars/oracle/vault.yml | cut -d: -f1`
- Endre: `EDITOR=nano ansible-vault edit group_vars/oracle/vault.yml`
- Rotere Grafana-passordet: endre `vault_grafana_passord`, og kjør `playbooks/vedlikehold/grafana-passord.yml`. Grafana leser passordet fra `.env` bare første gang den starter. Etter det ligger det i Grafanas egen database, så det må byttes med `grafana cli`, som playbooken gjør.

## Ny maskin

1. Lag en SSH-nøkkel og legg den på GitHub.
2. Første gang: legg nøkkelen inn på serveren fra en maskin som allerede kommer inn.
3. `git config --global user.name` og `user.email`.
4. `git clone` til `~/web-projects/ansible-oracle`.
5. Lag `~/.vault_pass` med Vault-passordet, og kjør `chmod 600 ~/.vault_pass`.
6. `ansible oracle -m ping` skal svare `pong`.

## Slik kjører jeg en playbook

```bash
cd ~/web-projects/ansible-oracle
git pull
ansible-playbook playbooks/oppsett/swap.yml --check --diff   # test
ansible-playbook playbooks/oppsett/swap.yml                  # kjør
git push
```

Endrer jeg SSH eller brannmur: hold en innlogging åpen som reserve mens jeg tester.

Alle playbookene er idempotente: de endrer bare det som ikke allerede er riktig.

## Kjente begrensninger

- Bare én server i `inventory.ini`.
- Oppetidsvakt kjører på samme server som den overvåker. Går hele serveren ned, kommer det ikke noe varsel.
- `ssh-nokler.yml` fjerner ikke nøkler som er slettet fra GitHub.
- Brukeren `ubuntu` er i docker-gruppen. Det gir nesten samme makt som root.
- I WSL må repoet ligge i Linux-hjemmemappen (`~`), ikke under `/mnt/c/`. Ellers hopper Ansible over `ansible.cfg`.
- Første kjøring av `site.yml` på en ny server tar ca. 15 minutter på 1 GB RAM, mest på grunn av nedlasting av Docker-bilder.