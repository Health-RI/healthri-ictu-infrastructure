# forgejo_runner

Sets up a [Forgejo runner](https://forgejo.org/docs/latest/admin/actions/) on the deploy host that runs the **Deploy** workflow (`.forgejo/workflows/deploy.yml`). Run it as root (`become: true`); it needs only `ansible.builtin`.

```
GitHub ──pull mirror──> Forgejo ──push event──> forgejo-runner (user "stack", host executor)
                                                  ├─ git fetch main into /opt/stack
                                                  └─ ansible-playbook -c local playbooks/deploy.yml  (quadlet_stack role, rootless)
```

## What it does

- Creates the unprivileged user `stack` (checks it has `/etc/subuid` and `/etc/subgid` ranges for rootless Podman) and enables lingering, so its containers run without a login and start at boot.
- Creates `/opt/stack` (the checkout the workflow deploys from), owned by `stack`.
- Installs `ansible-core` from the distribution, for the workflow.
- Installs the `forgejo-runner` binary you provide, a minimal `config.yml` with the label `quadlet-host:host`, and `forgejo-runner-quadlet.service` (runs as `stack`).
- Keeps the runner token out of the config file: it is stored root-only in `/etc/forgejo-runner-quadlet/runner-token` and passed to the service as a systemd credential (`token_url: file:$CREDENTIALS_DIRECTORY/runner-token`).

## Setup

1. Download `forgejo-runner` from <https://code.forgejo.org/forgejo/runner/releases> on a machine with internet access and verify its signature (see the [Forgejo docs](https://forgejo.org/docs/latest/admin/actions/installation/binary/)). Current releases are v13.x and v12.x; both use this configuration format.
2. In Forgejo, open the mirrored repository, *Settings > Actions > Runners > Create new runner*. Registering at **repository** level means only this repository's workflows can run on the host. Copy the **UUID** and **token** it shows (`forgejo-runner register` is deprecated).
3. Put the settings in your inventory, the token in Ansible Vault:

   ```yaml
   forgejo_runner_instance_url: https://forgejo.example.internal
   forgejo_runner_uuid: 33834eef-e758-48c4-a676-1745426747aa
   forgejo_runner_token: "{{ vault_forgejo_runner_token }}"
   forgejo_runner_binary: /path/on/control/node/forgejo-runner
   ```

4. Run `ansible-playbook playbooks/runner.yml --ask-vault-pass`. The runner should show as online in Forgejo; then run *Actions > Deploy > Run workflow* once.

Forgejo Actions must be enabled for the repository. When the pull mirror syncs new commits on `main`, Forgejo emits a regular `push` event, so the Deploy workflow runs right after each sync; how soon that is after a merge on GitHub depends on the mirror interval (repository *Settings > Mirror settings*; Forgejo's default is 8h, minimum 10m unless the admin lowers `[mirror] MIN_INTERVAL`).

## Variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `forgejo_runner_instance_url` | `""` | Forgejo URL (required). |
| `forgejo_runner_uuid` | `""` | Runner UUID from Forgejo (required). |
| `forgejo_runner_token` | `""` | Runner token from Forgejo (required; use Vault). |
| `forgejo_runner_binary` | `""` | Path of the `forgejo-runner` binary on the control node (required). |
| `forgejo_runner_user` | `stack` | User that runs the runner and owns the containers. |
| `forgejo_runner_label` | `quadlet-host` | Label the Deploy workflow's `runs-on` uses. |
| `forgejo_runner_stack_dir` | `/opt/stack` | Checkout the workflow deploys from. |
| `forgejo_runner_install_ansible` | `true` | Install `ansible-core` from the distribution. |
| `forgejo_runner_service` | `forgejo-runner-quadlet` | systemd service name and `/etc/<name>/`. |

## Security

The host executor has no isolation: every workflow of this repository that targets `quadlet-host` runs as `stack` on the host, and can read what `stack` can read, including the runner's token via its credential directory. Because the pull mirror copies **all** branches, anyone who can push a branch to the GitHub repository can run commands on the host as `stack`. Keep write access to that repository tight, and keep the runner registered at repository level. `stack` has no root access and no sudo.

## Operating

| What | Command (on the host) |
| --- | --- |
| Runner logs | `journalctl -u forgejo-runner-quadlet.service -f` |
| Stack status | `sudo -u stack XDG_RUNTIME_DIR=/run/user/$(id -u stack) systemctl --user status <unit>.service` |
| Stack logs | `sudo -u stack XDG_RUNTIME_DIR=/run/user/$(id -u stack) journalctl --user -u <unit>.service` |
| Last deployment | `cat ~stack/.local/state/healthri-ictu-infrastructure/deployed.json` |
