# healthri-ictu-infrastructure

Docker Compose stacks for Health-RI services, deployed on Portainer from this repository (GitOps).

## Layout

```
compose.yml    # the stack Portainer deploys (currently a hello-world container)
.env.example   # variable names with safe defaults; real values live in Portainer
```

## Deploying

In Portainer, create a stack from the Git source for this repository:

- Repository reference: `refs/heads/main`
- Compose path: `compose.yml`
- Enable polling or a webhook so a push to `main` redeploys

Then open `http://<portainer-host>:8080`. The `traefik/whoami` container answers with its hostname and the request headers.

## Conventions

- Pin image tags; never use `latest`.
- Never commit secrets, tokens or passwords. Set them as stack environment variables in Portainer. `.env.example` lists names only.
- Change infrastructure through a pull request to `main`; Portainer deploys what is on `main`.
