# ansible-oracle

Ansible-oppsett som bygger og vedlikeholder Oracle Cloud-serveren min (`docker-web-cicd`), der nettsiden TRAILBOUND og overvåkingen kjører.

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
3. Apper: TRAILBOUND

## Struktur

```text
ansible-oracle/
├── ansible.cfg                  innstillinger
├── inventory.ini                serverlista
├── site.yml                     kjører alt oppsett
├── group_vars/oracle/vault.yml  krypterte passord
└── playbooks/
    ├── vedlikehold/   oppdater.yml, omstart.yml
    ├── sikkerhet/     ssh-nokler.yml, ssh-sikkerhet.yml, sikkerhetsoppdateringer.yml, brannmur.yml
    ├── oppsett/       swap.yml, docker.yml
    └── apper/         trailbound.yml
```

## Playbooks

| Playbook | Hva den gjør |
| --- | --- |
| `vedlikehold/oppdater.yml` | Oppdaterer pakkene, sier om omstart trengs, og sjekker at nettsiden svarer |
| `vedlikehold/omstart.yml` | Starter på nytt bare hvis det trengs, og venter til nettsiden svarer |
| `sikkerhet/ssh-nokler.yml` | Legger SSH-nøklene mine fra GitHub inn på serveren |
| `sikkerhet/ssh-sikkerhet.yml` | Bare nøkler, ingen passord, og root kan ikke logge inn |
| `sikkerhet/sikkerhetsoppdateringer.yml` | Serveren installerer sikkerhetsoppdateringer selv hver dag |
| `sikkerhet/brannmur.yml` | Sjekker at brannmuren er på, og at bare SSH slipper inn |
| `oppsett/swap.yml` | Lager 2 GB swap, så programmer ikke krasjer når minnet er fullt |
| `oppsett/docker.yml` | Installerer Docker og Compose, og gir `ubuntu` tilgang |
| `apper/trailbound.yml` | Kloner nettsiden, lager nettverk og volumer, bygger og starter TRAILBOUND |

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

## Hvor jeg kjører Ansible fra

| Sted | Maskin | Linux |
| --- | --- | --- |
| Hjemme | Mac | VMware Ubuntu |
| Jobb | Windows | WSL Ubuntu (`wsl ~`) |

Begge har repoet i `~/web-projects/ansible-oracle`, sin egen SSH-nøkkel og `~/.vault_pass`.

## Vault (passord)

Passordene ligger kryptert i `group_vars/oracle/vault.yml`. Vault-passordet ligger i `~/.vault_pass` på hver maskin (`chmod 600`) og i Passwords-appen.

- Se: `ansible-vault view group_vars/oracle/vault.yml`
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
  - overvåkingen (med Grafana-passordet) og Oppetidsvakt
  - `~/deploy.sh`
  - deploy-nøkkelen med tvunget kommando i `authorized_keys`
- Portene 8082, 3000 og 9090 er åpne på alle nettverkskort i Docker. Docker går forbi iptables. Det er Oracles Security List som stopper dem.
- `brannmur.yml` sjekker reglene, men lager dem ikke. En server uten Oracles standardregler får derfor ingen brannmur.
- `ssh-nokler.yml` fjerner ikke nøkler som er slettet fra GitHub.
- Brukeren `ubuntu` er i docker-gruppen. Det gir nesten samme makt som root.
- I WSL må repoet ligge i Linux-hjemmemappen (`~`), ikke under `/mnt/c/`. Ellers hopper Ansible over `ansible.cfg`.