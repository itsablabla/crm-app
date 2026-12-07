# Comp AI CRM (https://github.com/trycompai/crm) containerized for Coolify.
# Built from the itsablabla/crm fork (release branch) which carries the
# Manifest OpenAI-compatible model wiring in apps/agent/agent/lib/model.ts.
# MANIFEST_API_KEY must be present at runtime for the agent's LLM.
# Upstream is a Bun/Turborepo monorepo with three processes:
#   apps/app   Next.js  (next start, PORT)
#   apps/api   NestJS   (bun apps/api/dist/main.js, PORT)
#   apps/agent eve      (bun apps/agent/scripts/start.ts, AGENT_PORT)
# This image builds the whole monorepo once; docker-compose.yml runs it three
# times with different commands. All configuration is real environment
# variables at runtime (upstream: "Real environment variables always win").
#
# Notes:
# - apps/api/src/generated/server.ts is committed upstream and the build never
#   regenerates it (turbo `build` task only), so no special handling is needed.
# - packages/db postinstall runs `prisma generate` during bun install.
# - Migrations run at API startup: `prisma migrate deploy`.

# Node 24: the eve agent framework requires Node >= 24 (upstream engines only
# says >=22, but apps/agent's build fails on 22).
FROM node:24-bookworm-slim AS base
RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates openssl curl unzip \
 && rm -rf /var/lib/apt/lists/*
ENV BUN_VERSION=1.4.0
RUN curl -fsSL https://bun.sh/install | bash
ENV BUN_INSTALL="/root/.bun" PATH="/root/.bun/bin:${PATH}"

FROM base AS build
# Pin the fork's release branch, which carries the Manifest model wiring.
ARG CRM_REF=release
# Public origins, needed at build time because Next.js bakes
# NEXT_PUBLIC_API_URL into the client bundle.
ARG API_URL=https://comp.garzahub.app
ARG APP_URL=https://comp.garzahub.app
ARG MANIFEST_API_KEY
WORKDIR /crm
RUN git clone --depth 1 --branch "${CRM_REF}" https://github.com/itsablabla/crm.git .
# Build-time environment. DATABASE_URL is a dummy: prisma's postinstall and
# config loader require the variable to exist (no live database is reached;
# a prerender that touched real data would fail loudly instead).
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    API_URL=${API_URL} \
    APP_URL=${APP_URL} \
    NEXT_PUBLIC_API_URL=${API_URL} \
    DATABASE_URL="postgresql://build:build@localhost:5432/build?schema=public"
# Install workspace deps, then explicitly add the two packages the fork
# needs that are not yet in its committed lockfile / node_modules:
# - @ai-sdk/openai-compatible — the Manifest model provider (imported by
#   apps/agent/agent/lib/model.ts)
# - just-bash — eve's DefaultSandbox provider outside Vercel (build AND
#   runtime need it)
RUN bun install --no-save
RUN cd apps/agent && bun add @ai-sdk/openai-compatible@^3.0.100 just-bash@3.6.2
RUN bun run build

FROM base AS runtime
WORKDIR /crm
COPY --from=build /crm .
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    CRM_TELEMETRY_DISABLED=1
EXPOSE 3000 3001 2000
# The agent runs on the Manifest endpoint; the API/app ignore this var.
ENV MANIFEST_API_KEY=${MANIFEST_API_KEY}
# Default entrypoint: the API (migrations + start). docker-compose.yml
# overrides the command for the app and agent services.
CMD ["sh", "-c", "cd packages/db && bunx prisma migrate deploy && cd ../../apps/api && exec bun run start:prod"]
