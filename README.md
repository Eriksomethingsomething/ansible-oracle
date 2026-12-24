# ansible-oracle

Kode som sikrer, setter opp og vedlikeholder Oracle Cloud-serveren min (`docker-web-cicd`), der nettsiden TRAILBOUND, overvåkingen og Oppetidsvakt kjører. Terraform lager i tillegg en testserver, så oppsettet kan prøves på en tom maskin.

## Ett system i tre prosjekter

Tre prosjekter drifter sammen en nettside på en Oracle Cloud-server, fra tom server til varsel på mobilen:

| Prosjekt | Rolle |
| :--- | :--- |
| **ansible-oracle** (dette) | **Setter opp serveren.** Ansible sikrer den og setter den opp. Terraform lager en testserver |
| [docker-web-cicd](https://github.com/Eriksomethingsomething/docker-web-cicd) | **Leverer nettsiden.** Hver push til `main` blir testet, bygget og deployet automatisk, med rollback |
| [oppetidsvakt](https://github.com/Eriksomethingsomething/oppetidsvakt) | **Passer på.** Sjekker nettsiden hvert 10. sekund og varsler på mobil og e-post |

Diagrammet over hele systemet ligger i [docker-web-cicd](https://github.com/Eriksomethingsomething/docker-web-cicd#arkitektur).

## Terraform og Ansible

| | Terraform | Ansible |
| --- | --- | --- |
| Gjør | Lager en server: nettverk, brannmur i Oracle og selve maskinen | Setter opp en server som finnes: sikkerhet, Docker og appene |
| Brukes på | Bare testserveren. Den ekte serveren er ikke laget med Terraform | Den ekte serveren og testserveren |
| Kobler til | Oracle Cloud via API | Serveren over SSH. Trenger bare SSH og Python der |

Prosjektet er en del av et DevSecOps-oppsett. Serveren sikres før noe annet settes opp, passord ligger bare i Vault, og CI leter etter hemmeligheter og usikkert oppsett ved hver push.

## Hva site.yml setter opp

`site.yml` kjører playbookene i denne rekkefølgen:

1. **Sikkerhet:** SSH-nøkler fra GitHub, SSH uten passord og root, daglige sikkerhetsoppdateringer og brannmur (bare SSH og ping inn)
2. **Grunnmur:** 2 GB swap og Docker
3. **Apper:** TRAILBOUND, `deploy.sh` med låst deploy-nøkkel, overvåking og Oppetidsvakt

Rekkefølgen betyr noe: serveren sikres før noe annet, og Docker må finnes før appene kan starte. Repoet til TRAILBOUND må også finnes før deploy og overvåking, fordi `deploy.sh` og overvåkingen ligger der.

Vedlikehold (oppdatering, omstart, disk, minne, Grafana-passord) er ikke med i `site.yml`. Det kjører jeg selv når det trengs.

## Slik kjører du det

Krever SSH-nøkkel til serveren og Vault-passordet i `~/.vault_pass`. Se [docs/operations.md](docs/operations.md#2-ny-maskin) for ny maskin.

```bash
ansible-playbook site.yml                                    # hele serveren
ansible-playbook playbooks/oppsett/swap.yml --check --diff   # test én playbook
ansible-playbook playbooks/oppsett/swap.yml                  # kjør én playbook
```

Alle playbookene er idempotente: de endrer bare det som ikke allerede er riktig.

## CI

`.github/workflows/ci.yml` kjører ved hver push og pull request til `main`:

| Jobb | Hva den gjør |
| --- | --- |
| `hemmeligheter` | Gitleaks `v8.30.1` leter etter hemmeligheter i hele Git-historikken. Funn skrives ut sladdet |
| `oppsett` | Trivy `0.77.0` sjekker oppsettet i repoet, blant annet Terraform. Feiler ved `HIGH` eller `CRITICAL` |
| `syntaks` | Installerer Ansible og sjekker syntaksen i `site.yml` og alle playbookene med `--syntax-check` |

Hele historikken sjekkes, fordi en hemmelighet som er slettet senere, fortsatt ligger i Git. Syntakssjekken fanger skrivefeil før jeg kjører noe mot serveren. CI kobler seg ikke til serveren.

## Test fra tom server

Terraform lager en tom testserver, `site.yml` kjøres to ganger, og så slettes serveren. Fremgangsmåten står i [docs/operations.md](docs/operations.md#6-testmiljø).

Siste test, 24.12.2026:

| Kjøring av `site.yml` | Resultat |
| --- | --- |
| Første | `changed=29`, `failed=0` |
| Andre | `changed=0` |

Etterpå fjernet jeg serveren med `terraform destroy`.

## Viktigste begrensninger

- **Trivy fanget ikke at port 22 er åpen for alle på testserveren.** Security List i `network.tf` slipper inn SSH fra `0.0.0.0/0`, og `trivy config` i CI ga ingen feil. Skanneren finner bare det den har regler for, så grønn CI betyr ikke at alt er sikkert.
- Oppetidsvakt kjører på samme server som den overvåker. Går hele serveren ned, kan ikke Oppetidsvakt selv varsle. Da er det bare livstegnet til Healthchecks.io som uteblir.
- Brukeren `ubuntu` er i docker-gruppen. Det gir nesten samme makt som root.
- `ssh-nokler.yml` fjerner ikke nøkler som er slettet fra GitHub.

Alle begrensningene: [docs/architecture.md](docs/architecture.md#11-alle-kjente-begrensninger).

## Dokumentasjon

- [docs/architecture.md](docs/architecture.md): struktur, alle playbooks, roller, Oppetidsvakt, Terraform-filene, Vault-variabler, valg jeg har tatt og alle begrensninger.
- [docs/operations.md](docs/operations.md): maskiner, ny maskin, kjøre playbooks, Vault, Terraform-kommandoer, testmiljøet og feilen det fant.
