# ansible-oracle

Ansible-oppsett som vedlikeholder og setter opp Oracle Cloud-serveren min (`docker-web-cicd`), der nettsiden TRAILBOUND og overvåkingen kjører.

Ansible kobler seg til serveren over SSH. Ingenting må installeres på serveren utenom SSH og Python.

## Hvor jeg kjører Ansible fra

| Sted | Maskin | Linux |
| --- | --- | --- |
| Hjemme | Mac | VMware Ubuntu |
| Jobb | Windows | WSL Ubuntu (`wsl ~`) |

Begge har repoet i `~/web-projects/ansible-oracle` og sin egen SSH-nøkkel. I WSL er `~/.ssh/oracle_ansible` en snarvei til `~/.ssh/id_ed25519`, så `inventory.ini` er lik på begge.

Hvorfor ikke fra serveren selv:

- Ansible kan starte serveren på nytt og vente til den er oppe igjen.
- Ansible kan senere bygge opp en ny server hvis den gamle forsvinner.
- SSH-nøklene ligger ikke på serveren.

## Filer

| Fil | Hva den gjør |
| --- | --- |
| `ansible.cfg` | Innstillinger: bruker `inventory.ini` og Python 3 på serveren |
| `inventory.ini` | Serverlista: serveren, brukeren `ubuntu` og SSH-nøkkelen |
| `oppdater.yml` | Oppdaterer pakkene, sier om omstart trengs, og sjekker at nettsiden svarer |
| `omstart.yml` | Starter på nytt bare hvis det trengs, og venter til nettsiden svarer |
| `sikkerhetsoppdateringer.yml` | Serveren installerer sikkerhetsoppdateringer selv hver dag |
| `ssh-nokler.yml` | Legger SSH-nøklene mine fra GitHub inn på serveren |
| `ssh-sikkerhet.yml` | Bare nøkler, ingen passord, og root kan ikke logge inn |
| `swap.yml` | Lager 2 GB swap, så programmer ikke krasjer når minnet er fullt |
| `docker.yml` | Installerer Docker og Compose, starter Docker, og gir `ubuntu` tilgang |
| `brannmur.yml` | Sjekker at brannmuren er på, og at bare SSH slipper inn |
| `group_vars/oracle/vault.yml` | Krypterte passord (Grafana, Gmail, ntfy) med Ansible Vault |

Valg jeg har tatt:

- **Ingen automatisk omstart.** Serveren starter aldri på nytt av seg selv. Det gjør jeg med `omstart.yml`.
- **SSH-nøkler legges bare til, aldri slettes.** Da kan jeg ikke låse meg ute.
- **Root kan ikke logge inn.** Jeg logger inn som `ubuntu` og bruker `sudo`. Innstillingene ligger i `00-sikkerhet.conf`, så de leses før Oracles egne. SSH-fila testes med `sshd -t` før den lagres.
- **Swap på 2 GB.** Serveren har bare 1 GB RAM.
- **Docker fra Ubuntus egne pakker** (`docker.io` og `docker-compose-v2`).

## Vault (passord)

Passordene ligger kryptert i `group_vars/oracle/vault.yml`. Vault-passordet ligger i `~/.vault_pass` på hver maskin (`chmod 600`) og i passordbehandleren min. `ansible.cfg` peker på fila.

- Se: `ansible-vault view group_vars/oracle/vault.yml`
- Endre: `EDITOR=nano ansible-vault edit group_vars/oracle/vault.yml`

## Ny maskin

1. Lag en SSH-nøkkel på maskinen og legg den på GitHub.
2. Første gang: legg nøkkelen inn på serveren fra en maskin som allerede kommer inn.
3. `git config --global user.name` og `user.email`.
4. `git clone` til `~/web-projects/ansible-oracle`.
5. `ansible oracle -m ping` skal svare `pong`.

## Slik kjører jeg en playbook

```bash
cd ~/web-projects/ansible-oracle
git pull                                     # hent det nyeste
ansible-playbook fil.yml --check --diff      # test og vis endringer
ansible-playbook fil.yml                     # kjør på ordentlig
git push                                     # lagre på GitHub
```

Endrer jeg SSH eller brannmur: hold en innlogging åpen som reserve mens jeg tester.

Alle playbookene er idempotente: de endrer bare det som ikke allerede er riktig.

## Kjente begrensninger

- Bare én server i `inventory.ini`.
- Selve appene (TRAILBOUND, overvåking, Oppetidsvakt) er fortsatt satt opp for hånd.
- `ssh-nokler.yml` fjerner ikke nøkler som er slettet fra GitHub.
