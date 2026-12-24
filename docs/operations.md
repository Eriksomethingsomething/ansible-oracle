# Drift og bruk

Dette er en håndbok for hvordan ansible-oracle brukes. Se [architecture.md](architecture.md) for hvordan det er bygget opp.

## 1. Hvor jeg kjører Ansible fra

| Sted | Maskin | Linux |
| --- | --- | --- |
| Hjemme | Mac | VMware Ubuntu |
| Jobb | Windows | WSL Ubuntu (`wsl ~`) |

Begge har repoet i `~/web-projects/ansible-oracle`, sin egen SSH-nøkkel og `~/.vault_pass`.

## 2. Ny maskin

1. Lag en SSH-nøkkel og legg den på GitHub.
2. Første gang: legg nøkkelen inn på serveren fra en maskin som allerede kommer inn.
3. `git config --global user.name` og `user.email`.
4. `git clone` til `~/web-projects/ansible-oracle`.
5. Lag `~/.vault_pass` med Vault-passordet, og kjør `chmod 600 ~/.vault_pass`.
6. `ansible oracle -m ping` skal svare `pong`.

## 3. Slik kjører jeg en playbook

```bash
cd ~/web-projects/ansible-oracle
git pull
ansible-playbook playbooks/oppsett/swap.yml --check --diff   # test
ansible-playbook playbooks/oppsett/swap.yml                  # kjør
git push
```

Endrer jeg SSH eller brannmur: hold en innlogging åpen som reserve mens jeg tester.

Alle playbookene er idempotente: de endrer bare det som ikke allerede er riktig.

## 4. Vault (passord)

Passordene ligger kryptert i `group_vars/oracle/vault.yml`. Vault-passordet ligger i `~/.vault_pass` på hver maskin (`chmod 600`) og i Passwords-appen. Variablene står i [architecture.md](architecture.md#9-vault-variabler).

- Se navnene: `ansible-vault view group_vars/oracle/vault.yml | cut -d: -f1`
- Endre: `EDITOR=nano ansible-vault edit group_vars/oracle/vault.yml`
- Rotere Grafana-passordet: endre `vault_grafana_passord`, og kjør `playbooks/vedlikehold/grafana-passord.yml`. Grafana leser passordet fra `.env` bare første gang den starter. Etter det ligger det i Grafanas egen database, så det må byttes med `grafana cli`, som playbooken gjør.

## 5. Terraform-kommandoene

Kjøres fra mappen `terraform/`:

```bash
cd terraform
terraform init      # laster ned Oracle-provideren, én gang
terraform plan      # viser hva som blir laget, endrer ingenting
terraform apply     # lager alt, spør om ja først
terraform destroy   # sletter alt Terraform har laget
```

Les alltid `plan` før `apply`. Da ser jeg hva som blir laget, endret eller slettet før det skjer.

## 6. Testmiljø

Med Terraform kan jeg teste `site.yml` på en helt tom server uten å røre den ekte.

1. `terraform apply` lager en tom testserver og skriver ut IP-en.
2. IP-en legges i `inventory-test.ini`. Fila ligger i `.gitignore`, så IP-en havner ikke i Git.
3. `ansible-playbook -i inventory-test.ini site.yml` setter opp testserveren fra null.
4. Andre kjøring skal gi `changed=0`. Da er playbookene idempotente.
5. `terraform destroy` sletter serveren og hele nettverket.

Resultatet fra siste test står i [README.md](../README.md#test-fra-tom-server).

## 7. Feil funnet i testmiljøet

`docker.yml` legger `ubuntu` i docker-gruppen. Men en ny gruppe gjelder først ved neste innlogging, og Ansible gjenbruker samme SSH-tilkobling gjennom hele kjøringen. Derfor fikk de neste playbookene ikke brukt Docker uten sudo.

Løst med `meta: reset_connection` sist i `docker.yml`. Den lukker tilkoblingen, så Ansible logger inn på nytt og gruppen gjelder med en gang.

Feilen viste seg aldri på den gamle serveren. Der var `ubuntu` allerede i docker-gruppen fra før. Bare en helt tom server avslørte den.
