# stack_secrets

Places secret files (keystores, certificates, key files) on a deploy host, **outside the git checkout**, from Ansible Vault. Containers mount them from `stack_secrets_dir` (default `/var/lib/stack-secrets`).

Run it by hand, like `runner.yml`; the unattended deploy never needs the vault password:

```
ansible-playbook playbooks/secrets.yml --ask-vault-pass
```

Run it before the first deploy, and again to rotate a secret. A file is only changed when its content differs.

## Describing the files

In your (git-ignored) inventory or group vars:

```yaml
stack_secrets_files:
  # A vault-encrypted file on the control node (binary files work):
  - path: domibus-europe/keystores/gateway_keystore.jks
    src: /path/to/secrets/domibus-europe/gateway_keystore.jks   # ansible-vault encrypt <file>
  # Or the content in a vault variable (use binary: true for base64 of a binary file):
  - path: domibus-europe/keystores/gateway_truststore.jks
    content: "{{ vault_domibus_europe_truststore_b64 }}"
    binary: true
  # A templated file with passwords:
  - path: domibus-europe/domibus.properties
    content: "{{ lookup('ansible.builtin.template', 'domibus-europe.properties.j2') }}"
```

### Domibus passwords

The keystore passwords are not in the committed `domibus.properties`. Place them as an environment file next to the keystores (an item with `content:`, as in `inventory/hosts.example.yml`). The drop-ins `quadlet/domibus-europe.container.d/10-secrets.conf` and `quadlet/domibus-national.container.d/10-secrets.conf` load `/var/lib/stack-secrets/domibus-<name>/domibus.env` with `EnvironmentFile=`; the lines are property names, such as `domibus.security.keystore.password=...`. If you change `stack_secrets_dir`, change the drop-ins too. The unit does not start until the file exists.

Encrypt a file: `ansible-vault encrypt gateway_keystore.jks`. Never commit the unencrypted file.

## Variables

| Variable | Default | |
| --- | --- | --- |
| `stack_secrets_dir` | `/var/lib/stack-secrets` | Directory for the files (mode 0700). |
| `stack_secrets_owner` / `stack_secrets_group` | `quadlet_stack_user`, or `root` | Owner of the files, normally the user that runs the containers. |
| `stack_secrets_files` | `[]` | The files to place (see above). `mode` defaults to `0400`. |

Content is never printed (`no_log`).
