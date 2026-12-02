# healthri-ictu-infrastructure

Docker Compose stacks for Health-RI services, deployed on Portainer from this repository (GitOps).

## Layout

```
docker-compose.yml    # the stack Portainer deploys (currently a hello-world nginx frontend)
frontend/             # the hello-world page and its Dockerfile
quadlet/              # the same stack as Podman Quadlet units, for hosts without Compose
.env.example          # variable names with safe defaults; real values live in Portainer
```

## Deploying

In Portainer, create a stack from the Git source for this repository:

- Repository reference: `refs/heads/main`
- Compose path: `docker-compose.yml`
- Enable polling or a webhook so a push to `main` redeploys

Then open `http://<portainer-host>:8080`. You should see the "Hello from Portainer" page; `/healthz` returns `ok`. Portainer builds the image from `frontend/` on the host.

## Deploying with Podman Quadlet (without Compose)

`quadlet/` holds the same stack as systemd units for Podman 5.2 or newer: `hello.build` builds the image from `frontend/`, and `hello.container` runs it on port 8080.

The units expect this repository to be checked out at `/opt/stack`. If it lives elsewhere, edit the paths in `quadlet/hello.build`.

Install as root (for a rootless setup, use `~/.config/containers/systemd/` and `systemctl --user`):

```bash
cp quadlet/hello.build quadlet/hello.container /etc/containers/systemd/
systemctl daemon-reload
systemctl start hello.service
```

The service starts at boot through the `[Install]` section; `systemctl enable` is neither needed nor possible for generated units.

After pulling new commits, rebuild the image and restart the container:

```bash
systemctl restart hello-build.service hello.service
```

Logs are in `journalctl -u hello.service`, and `podman healthcheck run hello` checks `/healthz`.

## Conventions

- Pin image tags; never use `latest`.
- Never commit secrets, tokens or passwords. Set them as stack environment variables in Portainer. `.env.example` lists names only.
- Change infrastructure through a pull request to `main`; Portainer deploys what is on `main`.
