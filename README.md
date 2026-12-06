# crm-app — Comp AI CRM on Coolify

Docker bundle for [trycompai/crm](https://github.com/trycompai/crm) (MIT),
deployed on Coolify S1 at **https://comp.garzahub.app** (API at
**https://api.comp.garzahub.app**) — the redirect host of the existing
halfassmart.com-org Google OAuth client.

Upstream is a Bun/Turborepo monorepo built for Vercel with three processes
and no app Dockerfile; this repo adds one:

- `Dockerfile` — clones trycompai/crm at a pinned release tag, `bun install`,
  `bun run build`, and ships the whole tree as a runtime image.
- `docker-compose.yml` — references the prebuilt `crm-app:latest` image three
  times (api, app, agent) plus Postgres 17. There are no `build:` sections:
  the image is built once (below) because Coolify's compose-build path is
  slow/fragile for this 1.3 GB Bun/Turborepo image on this server. The API
  applies Prisma migrations on every start (`prisma migrate deploy` is
  idempotent).

## Building the image

On the Coolify server, from a checkout of this repo:

```sh
docker build --build-arg API_URL=https://api.comp.garzahub.app \
             --build-arg APP_URL=https://comp.garzahub.app \
             -t crm-app:latest .   # ~15 min; layer cache reuses most of it
```

To upgrade: change `CRM_REF` in the Dockerfile to the new tag, rebuild, then
redeploy the application in Coolify.

## Services

| Service | Runs | Port | Routing |
|---|---|---|---|
| `crm-app` | Next.js (`next start`) | 3000 | https://comp.garzahub.app (Coolify-generated Traefik labels) |
| `crm-api` | NestJS (`bun dist/main.js`) | 3001 | `Host(api.comp.garzahub.app) && PathPrefix(/api)`, priority 100 |
| `crm-agent` | eve agent (`bun scripts/start.ts`) | 2000 | internal only (`http://crm-agent:2000`) |
| `crm-postgres` | Postgres 17 | — | internal, volume `crm-postgres` |

The Next.js app proxies `/eve/v1/*` on its own origin to the agent, so the
agent needs no public route.

## Configuration

All values are Coolify application environment variables on the application
(no secrets in this repo). Required:

- `DATABASE_URL` — `postgresql://crm:<pw>@crm-postgres:5432/crm?schema=public`
- `POSTGRES_PASSWORD` — must match `DATABASE_URL`
- `BETTER_AUTH_SECRET` — `openssl rand -base64 32`
- `ALLOWED_SIGN_IN` — e.g. `halfassmart.com`
- `API_URL` / `APP_URL` — `https://api.comp.garzahub.app` / `https://comp.garzahub.app`
- `AUTH_COOKIE_DOMAIN` — `.garzahub.app` (app and API share the parent)
- `AGENT_BRIDGE_SECRET`, `CRON_SECRET`, `MCP_ENCRYPTION_KEY`,
  `CHAT_EVENT_ENCRYPTION_KEY` — `openssl rand -base64 32` each
- `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` — the existing client in
  project `comp-crm-512314` (halfassmart.com org, Internal consent),
  redirect URI `https://api.comp.garzahub.app/api/auth/callback/google`

Change a value by editing the application env in Coolify and redeploying.

## Upgrading

Change `CRM_REF` in the Dockerfile to the new release tag, rebuild the image
on the server, and redeploy.
