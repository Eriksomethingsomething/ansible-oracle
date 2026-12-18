# ansible-oracle

Ansible-oppsett som sikrer, setter opp og vedlikeholder Oracle Cloud-serveren min (`docker-web-cicd`), der nettsiden TRAILBOUND, overvåkingen og Oppetidsvakt kjører.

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
3. Apper: TRAILBOUND og Oppetidsvakt

Rekkefølgen betyr noe: serveren sikres før noe annet, og Docker må finnes før appene kan starte.

## Struktur

```text
ansible-oracle/
├── ansible.cfg            innstillinger: SSH-nøkkel og Vault-passordfil
├── inventory.ini          serverlista: hvilke servere Ansible styrer
├── site.yml               kjører alt oppsett i riktig rekkefølge
├── group_vars/oracle/
│   └── vault.yml          krypterte passord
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
    │   ├── oppetidsvakt.yml
    │   ├── files/oppetidsvakt.service       systemd-tjenesten
    │   └── templates/oppetidsvakt.env.j2    mal for .env
    └── vedlikehold/       Kjøres ved behov, ikke fra site.yml
        ├── oppdater.yml
        ├── omstart.yml
        ├── diskplass.yml
        └── minne.yml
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
| `brannmur.yml` | Sjekker at brannmuren er på, og at bare SSH slipper inn |

### 2. Oppsett: hva trenger serveren?

Grunnmuren som appene bygger på.

| Playbook | Hva den gjør |
| --- | --- |
| `swap.yml` | Lager 2 GB swap, så programmer ikke krasjer når minnet er fullt |
| `docker.yml` | Installerer Docker og Compose, og gir `ubuntu` tilgang |

### 3. Apper: hva skal kjøre på serveren?

Kjøres sist, fordi de trenger Docker og et sikret system.

| Playbook | Hva den gjør |
| --- | --- |
| `trailbound.yml` | Kloner nettsiden, lager nettverk og volumer, bygger og starter TRAILBOUND |
| `oppetidsvakt.yml` | Henter Oppetidsvakt, lager `.env` med passord fra Vault, og kjører den som systemd-tjeneste |

### Vedlikehold: holde serveren frisk

Ikke med i `site.yml`. Oppsett gjøres når serveren bygges, vedlikehold når jeg velger det.

| Playbook | Hva den gjør |
| --- | --- |
| `oppdater.yml` | Oppdaterer pakkene, sier om omstart trengs, og sjekker at nettsiden svarer |
| `omstart.yml` | Starter på nytt bare hvis det trengs, og venter til nettsiden svarer |
| `diskplass.yml` | Viser diskplassen på serveren |
| `minne.yml` | Viser minne og swap på serveren |

## Oppetidsvakt

Oppetidsvakt sjekker nettsiden og varsler på ntfy og e-post når den går ned eller kommer opp igjen.

1. Koden hentes fra GitHub-repoet `oppetidsvakt`.
2. `.env` lages fra malen `oppetidsvakt.env.j2`. Passordene fylles inn fra Vault, filen får `0600`, og `no_log` hindrer at de vises i loggen.
3. Tjenestefila legges i `/etc/systemd/system/`, så programmet starter etter omstart og igjen hvis det krasjer.
4. En handler starter tjenesten på nytt bare når koden, `.env` eller tjenestefila er endret.

Testet ved å stoppe nettsiden med vilje: varselet kom fram, og andre kjøring av playbooken ga `changed=0`.

## Sammenheng med docker-web-cicd

| | ansible-oracle | docker-web-cicd |
| --- | --- | --- |
| Jobb | Gjør serveren klar | Leverer nye versjoner av nettsiden |
| Når | Når jeg kjører det | Ved hver push til `main` |
| Hvordan | `ansible-playbook` over SSH | GitHub Actions → SSH → `~/deploy.sh` |

`trailbound.yml` står for første oppstart. Den kloner repoet og lager Docker-nettverket `docker-web-cicd_default`. Den lager også volumene til overvåkingen og bygger `nginx-website:local`.

Etter det tar CI/CD over. Ansible rører ikke repoet når det først finnes.

## Valg jeg har tatt

- **Ingen automatisk omstart.** Det gjør jeg med `omstart.yml`.
- **SSH-nøkler legges bare til, aldri slettes.** Da kan jeg ikke låse meg ute.
- **Root kan ikke logge inn.** Innstillingene ligger i `00-sikkerhet.conf`, og fila testes med `sshd -t` før den lagres.
- **Brannmuren sjekkes, ikke skrives på nytt.** Oracles regler er allerede riktige.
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
- `site.yml` kan ikke bygge serveren helt fra null. Dette må gjøres for hånd:
  - overvåkingen (med Grafana-passordet)
  - `~/deploy.sh`
  - deploy-nøkkelen med tvunget kommando i `authorized_keys`
- Portene 8082, 3000 og 9090 er åpne på alle nettverkskort i Docker. Docker går forbi iptables. Det er Oracles Security List som stopper dem.
- `brannmur.yml` sjekker reglene, men lager dem ikke. En server uten Oracles standardregler får derfor ingen brannmur.
- Oppetidsvakt kjører på samme server som den overvåker. Går hele serveren ned, kommer det ikke noe varsel.
- `ssh-nokler.yml` fjerner ikke nøkler som er slettet fra GitHub.
- Brukeren `ubuntu` er i docker-gruppen. Det gir nesten samme makt som root.
- I WSL må repoet ligge i Linux-hjemmemappen (`~`), ikke under `/mnt/c/`. Ellers hopper Ansible over `ansible.cfg`.