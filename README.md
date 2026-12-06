# crm-app — Comp AI CRM on Coolify

Docker bundle for [trycompai/crm](https://github.com/trycompai/crm) (MIT),
deployed on Coolify S1 at **https://crm.app.garza.online**.

Upstream is a Bun/Turborepo monorepo built for Vercel with three processes
and no app Dockerfile; this repo adds one:

- `Dockerfile` — clones trycompai/crm at a pinned release tag, `bun install`,
  `bun run build`, and ships the whole tree as a runtime image.
- `docker-compose.yml` — runs that image three times (api, app, agent) plus
  Postgres 17. The API applies Prisma migrations on every start
  (`prisma migrate deploy` is idempotent).

## Services

| Service | Runs | Port | Routing |
|---|---|---|---|
| `crm-app` | Next.js (`next start`) | 3000 | base domain (Coolify-generated Traefik labels) |
| `crm-api` | NestJS (`bun dist/main.js`) | 3001 | `Host(crm.app.garza.online) && PathPrefix(/api)`, priority 100 |
| `crm-agent` | eve agent (`bun scripts/start.ts`) | 2000 | internal only (`http://crm-agent:2000`) |
| `crm-postgres` | Postgres 17 | — | internal, volume `crm-postgres` |

The Next.js app proxies `/eve/v1/*` on its own origin to the agent, so the
agent needs no public route.

## Configuration

All values are Coolify environment variables on the application (no secrets
in this repo). Required:

- `DATABASE_URL` — `postgresql://crm:<pw>@crm-postgres:5432/crm?schema=public`
- `POSTGRES_PASSWORD` — must match `DATABASE_URL`
- `BETTER_AUTH_SECRET` — `openssl rand -base64 32`
- `ALLOWED_SIGN_IN` — e.g. `garza.online`
- `API_URL` / `APP_URL` — `https://crm.app.garza.online`
- `AGENT_BRIDGE_SECRET`, `CRON_SECRET`, `MCP_ENCRYPTION_KEY`,
  `CHAT_EVENT_ENCRYPTION_KEY` — `openssl rand -base64 32` each
- `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` — Google OAuth client with
  redirect URI `https://crm.app.garza.online/api/auth/callback/google`

## Upgrading

Change `CRM_REF` in the Dockerfile to the new release tag and redeploy.
