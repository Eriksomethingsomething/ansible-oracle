# ansible-oracle

[![Ansible CI](https://github.com/Eriksomethingsomething/ansible-oracle/actions/workflows/ci.yml/badge.svg)](https://github.com/Eriksomethingsomething/ansible-oracle/actions/workflows/ci.yml)

Infrastructure as Code that hardens, configures and maintains an Oracle Cloud server running the TRAILBOUND website, its monitoring stack and Oppetidsvakt. Ansible turns an empty Ubuntu server into a secured production host in one run, and Terraform creates a disposable test server so the full setup can be verified on a clean machine.

```mermaid
flowchart LR
    vault[("Ansible Vault (group_vars/oracle)")] --> ctrl
    ctrl["Control machine: ansible-playbook site.yml"] -->|"SSH"| prod
    ctrl -->|"SSH, inventory-test.ini"| test
    tf["Terraform"] -->|"apply / destroy"| test["Temporary test server"]
    subgraph prod["Oracle Cloud server (Ubuntu 24.04)"]
        direction TB
        sec["Step 1, security: SSH keys, SSH hardening, auto updates, firewall"] --> base["Step 2, base: swap, Docker"]
        base --> apps["Step 3, apps: TRAILBOUND website, deploy.sh, monitoring, Oppetidsvakt"]
    end
```

## Getting Started

### Prerequisites

On the machine you run Ansible from (Linux, macOS, or WSL on Windows):

- Python 3 and [pipx](https://pipx.pypa.io/)
- `ansible-core` and the `ansible.posix` collection
- Git
- An SSH key with access to the server (the inventory uses `~/.ssh/oracle_ansible`)
- The Ansible Vault password

For the optional test server:

- [Terraform](https://developer.hashicorp.com/terraform/install)
- An Oracle Cloud API key configured in `~/.oci/config` (profile `DEFAULT`)

The target server only needs SSH and Python 3.

### Installation

1. Install Ansible and the required collection:

   ```bash
   pipx install ansible-core
   ansible-galaxy collection install ansible.posix
   ```

2. Clone the repository:

   ```bash
   git clone https://github.com/Eriksomethingsomething/ansible-oracle.git
   cd ansible-oracle
   ```

3. Store the Vault password in `~/.vault_pass` (referenced by `ansible.cfg`) and restrict its permissions:

   ```bash
   nano ~/.vault_pass
   chmod 600 ~/.vault_pass
   ```

4. Verify the connection to the server:

   ```bash
   ansible oracle -m ping
   ```

   The expected answer is `pong`.

> On WSL, clone the repository into the Linux home directory (`~`), not under `/mnt/c/`. Otherwise Ansible ignores `ansible.cfg`.

## Usage

### Configure the whole server

```bash
ansible-playbook site.yml
```

### Run a single playbook

Always do a dry run first:

```bash
ansible-playbook playbooks/oppsett/swap.yml --check --diff   # dry run
ansible-playbook playbooks/oppsett/swap.yml                  # apply
```

When changing SSH or firewall settings, keep an existing SSH session open as a fallback.

### Maintenance

Maintenance playbooks are not part of `site.yml` and are run when needed:

```bash
ansible-playbook playbooks/vedlikehold/oppdater.yml          # update packages
ansible-playbook playbooks/vedlikehold/omstart.yml           # reboot only if required
ansible-playbook playbooks/vedlikehold/diskplass.yml         # show disk usage
ansible-playbook playbooks/vedlikehold/minne.yml             # show memory and swap
ansible-playbook playbooks/vedlikehold/grafana-passord.yml   # apply Grafana password from Vault
```

### Manage secrets

Secrets are encrypted in `group_vars/oracle/vault.yml`:

```bash
ansible-vault view group_vars/oracle/vault.yml | cut -d: -f1   # list variable names
EDITOR=nano ansible-vault edit group_vars/oracle/vault.yml     # edit
```

### Test on a clean server

Terraform creates a temporary test server. The real server is not managed by Terraform.

```bash
cd terraform
terraform init      # download the Oracle provider (first time only)
terraform plan      # preview changes
terraform apply     # create the test server and print its IP
```

Add the IP to `inventory-test.ini` (ignored by Git) under an `[oracle]` group, then run:

```bash
cd ..
ansible-playbook -i inventory-test.ini site.yml   # first run configures the server
ansible-playbook -i inventory-test.ini site.yml   # second run should report changed=0
cd terraform && terraform destroy                 # remove the server and network
```

## Technology and Features

### Features

`site.yml` runs the playbooks in this order:

| Step | Playbook | What it does |
| :--- | :--- | :--- |
| Security | `sikkerhet/ssh-nokler.yml` | Installs the owner's SSH keys from GitHub |
| | `sikkerhet/ssh-sikkerhet.yml` | Disables password and root login, validated with `sshd -t` |
| | `sikkerhet/sikkerhetsoppdateringer.yml` | Enables daily automatic security updates |
| | `sikkerhet/brannmur.yml` | Persistent iptables firewall that only allows SSH and ping |
| Base | `oppsett/swap.yml` | Creates 2 GB of swap |
| | `oppsett/docker.yml` | Installs Docker and Docker Compose from Ubuntu packages |
| Apps | `apper/trailbound.yml` | Clones the website, creates the network and volumes, builds and starts it |
| | `apper/deploy.yml` | Installs `deploy.sh` and a deploy key restricted to running only that script |
| | `apper/overvaking.yml` | Role `overvaking`: writes `monitoring/.env` from Vault and starts the monitoring stack |
| | `apper/oppetidsvakt.yml` | Role `oppetidsvakt`: installs Oppetidsvakt as a systemd service with secrets from Vault |

Other features:

- **Idempotent playbooks:** a second run of `site.yml` on a fresh server reports `changed=0`.
- **Secrets only in Ansible Vault.** Templates contain variable names only, and secret tasks use `no_log`.
- **Reusable roles** for the monitoring stack and Oppetidsvakt, with handlers that restart services only on change.
- **Continuous integration** on every push and pull request to `main`:
  - `hemmeligheter`: Gitleaks scans the full Git history for secrets.
  - `oppsett`: Trivy scans the configuration, including Terraform, and fails on `HIGH` or `CRITICAL`.
  - `syntaks`: `ansible-playbook --syntax-check` on `site.yml` and every playbook.
- CI never connects to the server and holds no production secrets.

### Technologies

| Area | Tools |
| :--- | :--- |
| Configuration management | Ansible (`ansible-core`, `ansible.posix`), Ansible Vault |
| Infrastructure as Code | Terraform with the `oracle/oci` provider |
| Cloud | Oracle Cloud Always Free (`VM.Standard.E2.1.Micro`), Ubuntu 24.04 |
| Server | iptables, systemd, unattended upgrades, Docker |
| CI | GitHub Actions, Gitleaks, Trivy, pre-commit |

### Project structure

```text
.
├── ansible.cfg            # Inventory, roles path and Vault password file
├── inventory.ini          # Production server
├── site.yml               # Full server setup
├── group_vars/oracle/     # Encrypted Vault variables
├── playbooks/
│   ├── sikkerhet/         # Security
│   ├── oppsett/           # Base setup
│   ├── apper/             # Applications
│   └── vedlikehold/       # Maintenance
├── roles/                 # overvaking, oppetidsvakt
└── terraform/             # Test server
```

### Related projects

| Project | Role |
| :--- | :--- |
| **ansible-oracle** (this project) | Provisions and hardens the server with Ansible, and creates a test server with Terraform |
| [docker-web-cicd](https://github.com/Eriksomethingsomething/docker-web-cicd) | Builds, tests and deploys the website |
| [oppetidsvakt](https://github.com/Eriksomethingsomething/oppetidsvakt) | Monitors the website and sends alerts by push notification and email |

### Known limitations

- Trivy did not flag that the Terraform test server allows SSH from `0.0.0.0/0`. A passing scan does not guarantee a secure configuration.
- Only one server is defined in `inventory.ini`.
- Oppetidsvakt runs on the server it monitors. If the whole server goes down, only the missing Healthchecks.io heartbeat reveals it.
- The `ubuntu` user is in the `docker` group, which is close to root access.
- `ssh-nokler.yml` adds keys but never removes keys deleted from GitHub.
- The first run of `site.yml` on a new 1 GB server takes about 15 minutes.

## Contributing and License

### Contributing

Bug reports and suggestions are welcome through [GitHub Issues](https://github.com/Eriksomethingsomething/ansible-oracle/issues).

To contribute a change:

1. Fork the repository and create a branch from `main`.
2. Install the pre-commit hook with `pre-commit install`.
3. Test your change with `--check --diff`, preferably against a Terraform test server.
4. Open a pull request against `main`. All CI checks must pass before it can be merged.

Never commit secrets, `*.tfvars`, `*.tfstate` or `~/.oci/config`. Store secrets in Ansible Vault.

### License

This project does not currently include a license file. Without a license, all rights are reserved by the author.
