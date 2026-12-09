# quadlet_stack

Installs the Podman Quadlet units from a checkout of this repository (`<quadlet_stack_src>/quadlet/`) and starts or restarts what changed. Uses only `ansible.builtin`.

## Behaviour

- **Rootless or rootful** follows the user the play runs as: a normal user gets `~/.config/containers/systemd/<name>/` and `systemctl --user` (lingering required); root gets `/etc/containers/systemd/<name>/`. Units live in their own subdirectory, so other Quadlet units on the host are never touched.
- **Validation first.** Units are staged and checked with `quadlet -dryrun`; if Quadlet rejects them, the live units are left as they are and the play fails with Quadlet's message.
- **Build paths.** Generated `.build` units use repository-relative paths; the role adds a `zz-deploy-paths.conf` drop-in with absolute paths into the checkout.
- **Bind mounts follow the checkout.** A relative bind-mount source such as `Volume=./config/x:/y` is rewritten to `<quadlet_stack_src>/config/x` when the units are installed, because Quadlet would otherwise resolve it against the unit directory. The host needs those files in the checkout.
- **Restart only what changed.** Each unit gets a fingerprint of its file, its drop-ins and, for `.build` units, its build context. Units whose fingerprint differs from the last successful run are restarted, plus containers that reference them (`Image=`, `Network=`, `Volume=`, `Pod=`). Everything else is only started if it is not running. Removed units are stopped and deleted.
- **Bounded starts.** Each `systemctl start` gets `quadlet_stack_start_timeout` seconds, including the units it pulls in. A `Type=oneshot` unit has no start timeout of its own, so without this a dependency that never exits would hang the play. On failure or timeout it prints the pending systemd jobs and the logs of the units they wait on.
- **Readiness.** Waits for every long-running container to be running, and healthy if it has a `HealthCmd=`; on timeout it prints the last log lines. Run-once containers (`Type=oneshot`, or `Restart=no` such as `mongo-init`) are skipped: they exit by design, and Quadlet removes them when they do.
- **State** (last deployed commit and fingerprints) is kept in `~/.local/state/<name>/deployed.json` (rootless) or `/var/lib/<name>/deployed.json` (root). Delete it to force a full restart on the next run.

## Variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `quadlet_stack_name` | `healthri-ictu-infrastructure` | Subdirectory for the units and state. |
| `quadlet_stack_src` | `/opt/stack` | Repository checkout on the host. |
| `quadlet_stack_git_repo` | `""` | If set, clone/update the checkout from this URL first. |
| `quadlet_stack_git_version` | `main` | Branch, tag or commit to check out. |
| `quadlet_stack_min_podman` | `"5.2"` | Minimum Podman version (`.build` units). |
| `quadlet_stack_start_timeout` | `600` | Seconds to wait for one service to start, dependencies included. |
| `quadlet_stack_health_timeout` | `300` | Seconds to wait per container. |

The playbook `playbooks/deploy.yml` also reads `quadlet_stack_user` (become this user, e.g. `stack`) and `quadlet_stack_hosts` (host pattern, default `quadlet_hosts`).
