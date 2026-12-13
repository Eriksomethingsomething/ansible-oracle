# ansible-oracle

Ansible-oppsett som vedlikeholder Oracle Cloud-serveren min (`docker-web-cicd`), der nettsiden TRAILBOUND og overvåkingen kjører.

Ansible kjører fra VM-en min (`myserver`) og kobler seg til serveren over SSH. Ingenting må installeres på serveren utenom SSH og Python.

## Slik henger det sammen

```text
VM-en (myserver)                         Oracle-serveren (docker-web-cicd)
ansible-oracle/                          Ubuntu 24.04, Stockholm
  ansible.cfg      ──┐
  inventory.ini    ──┼── SSH, port 22 ──▶  oppdateringer, omstart,
  *.yml (playbooks)──┘                      SSH-nøkler
```

Hvorfor fra VM-en og ikke fra serveren:

- Ansible kan starte serveren på nytt og vente til den er oppe igjen.
- Ansible kan senere bygge opp en ny server hvis den gamle forsvinner.
- SSH-nøkkelen som Ansible bruker, ligger ikke på serveren.

## Filer

| Fil | Hva den gjør |
| --- | --- |
| `ansible.cfg` | Innstillinger: bruker `inventory.ini` og Python 3 på serveren |
| `inventory.ini` | Serverlista: serveren, brukeren `ubuntu` og SSH-nøkkelen |
| `oppdater.yml` | Oppdaterer pakkene, sier om omstart trengs, og sjekker at nettsiden svarer |
| `omstart.yml` | Starter på nytt bare hvis det trengs, og venter til nettsiden svarer |
| `sikkerhetsoppdateringer.yml` | Serveren installerer sikkerhetsoppdateringer selv hver dag |
| `ssh-nokler.yml` | Legger SSH-nøklene mine fra GitHub inn på serveren |

Valg jeg har tatt:

- **Ingen automatisk omstart.** Serveren starter aldri på nytt av seg selv. Det gjør jeg med `omstart.yml`, så nettsiden ikke blir borte uten at jeg vet det.
- **SSH-nøkler legges bare til, aldri slettes.** Da kan jeg ikke låse meg ute. En nøkkel jeg fjerner fra GitHub, må jeg derfor fjerne fra serveren selv.
- **Ny PC:** lag en nøkkel, legg den på GitHub, og kjør `ssh-nokler.yml`.

## Krav

- Ansible på VM-en
- `ansible-galaxy collection install ansible.posix`

## Slik kjører jeg en playbook

Fra `~/web-projects/ansible-oracle` på VM-en:

```bash
ansible oracle -m ping                       # når jeg serveren?
ansible-playbook fil.yml --syntax-check      # er fila riktig skrevet?
ansible-playbook fil.yml --check --diff      # test og vis endringer
ansible-playbook fil.yml                     # kjør på ordentlig
ansible-playbook fil.yml                     # en gang til: skal gi changed=0
```

Alle playbookene er idempotente: de endrer bare det som ikke allerede er riktig.

## Kjente begrensninger

- Bare én server i `inventory.ini`.
- Docker, brannmur, swap og selve appene er fortsatt satt opp for hånd.
- `authorized_key` gir en `DEPRECATION WARNING`. Den er ufarlig.
