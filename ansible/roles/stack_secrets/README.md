# stack_secrets

Writes the stack's secrets (API keys, passwords) to the host and restarts the services that use a secret that changed. Uses only `ansible.builtin`.

The deploy workflow runs on the host without Ansible Vault, so secrets cannot come from it. Run this role from a control node, where the vault is available; the host keeps the result in `<quadlet_stack_src>/secrets/` (git-ignored, directories `0700`, files `0644`: the containers run as a non-root user and could not read `0600` files; other host users cannot get past the `0700` directories). The Quadlet units read from there; the `quadlet_stack` role pins `./secrets/...` to the checkout like it does for other bind mounts.

## What it writes

| File in `secrets/` | Used by | Source |
| --- | --- | --- |
| `virtuoso.env`, `shadow-virtuoso.env` | virtuoso, shadow-virtuoso | `DBA_PASSWORD` |
| `hub-repo.env` | hdeu-hub-repo | `HUB_REPO_API_KEY`, `VIRTUOSO_CONFIG_PASS`, `SHADOW_VIRTUOSO_CONFIG_PASS` |
| `hub-repo/config.json` | hdeu-hub-repo | rendered from `config/hub-repo/config.json.j2` |
| `hub-search/config.json` | hdeu-hub-search | rendered from `config/hub-search/config.json.j2` |

Values are JSON-escaped in the config files, so passwords with quotes, `&` or backslashes are safe. Env-file values must not contain newlines.

## Setup

1. Put the values in Ansible Vault (e.g. `ansible-vault create ansible/inventory/group_vars/quadlet_hosts/vault.yml`) as `vault_hub_repo_api_key`, `vault_hub_search_api_key`, `vault_translation_api_key`, `vault_upload_api_key`, `vault_virtuoso_dba_password`, `vault_shadow_virtuoso_dba_password` and `vault_es_password`. Generate keys with e.g. `uuidgen` or `openssl rand -hex 24`.
2. Point the role variables at them in your inventory; see `inventory/hosts.example.yml`.
3. `ansible-playbook playbooks/secrets.yml --ask-vault-pass`, then deploy as usual. The first deployment fails if the secrets are not there yet (the units cannot find their files).

## Rotating a secret

Edit the vault, run `playbooks/secrets.yml` again. Only the files whose content changed are rewritten, and only the services that use them are restarted (`systemctl try-restart`, so nothing is started on a host that is not deployed yet). `hub_search_api_key` is used by both hub-repo and hub-search; rotating it restarts both.

**The Virtuoso `dba` passwords are the exception.** Virtuoso reads `DBA_PASSWORD` only when it creates its database, so changing it here does not change the password inside an existing volume. First change it in Virtuoso (`isql`, `set password <old> <new>;`), then in the vault, then run the playbook. Otherwise hub-repo can no longer log in.

## Variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `stack_secrets_hub_repo_api_key` | required | hub-repo's own API key. |
| `stack_secrets_hub_search_api_key` | required | hub-search's API key; hub-repo uses it to call hub-search. |
| `stack_secrets_translation_api_key` | required | hub-repo to the translation service. |
| `stack_secrets_upload_api_key` | required | hub-repo to the data upload service. |
| `stack_secrets_virtuoso_dba_password` | required | `dba` password of virtuoso. |
| `stack_secrets_shadow_virtuoso_dba_password` | required | `dba` password of shadow-virtuoso. |
| `stack_secrets_es_password` | required | hub-search to OpenSearch. |
| `stack_secrets_mqa_api_key` | `""` (optional) | hub-repo to the metadata quality service. Its services are not in this stack and `HDEU_MQA_CONFIG` is off; set it when you enable them. |
| `stack_secrets_src` | `quadlet_stack_src` or `/opt/stack` | The checkout on the host. |
| `stack_secrets_dir` | `<src>/secrets` | Where the files go. |
| `stack_secrets_repo_root` | `<playbook_dir>/../..` | This repository on the control node, where the `*.j2` templates are read. |
| `stack_secrets_file_mode` | `"0644"` | File mode. The containers run as a non-root user inside the container (hub-search as uid 999), so `0600` files owned by `stack` are unreadable to them. |
| `stack_secrets_restart` | `true` | Restart services whose secrets changed. |

The playbook reads `quadlet_stack_user` and `quadlet_stack_hosts` like `deploy.yml`.

## Local development

`docker-compose.yml` reads the same files. Create them by running the playbook against your machine (`ansible-playbook -i localhost, -c local -e quadlet_stack_hosts=all -e stack_secrets_dir=$PWD/secrets -e stack_secrets_restart=false ...` with the variables set) or write `secrets/*.env` and `secrets/*/config.json` by hand.

## Notes

- `hub-search` mounts `config/hub-search/conf/` and the rendered `config.json` over it. Podman creates an empty `config/hub-search/conf/config.json` in the checkout as the mount point; it is git-ignored.
- The values that were in this repository's history (before this role) are public to everyone with access to it: rotate them.
