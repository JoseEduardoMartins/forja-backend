# Forja — banco de dados

Banco do aplicativo Forja no Supabase: Postgres, Auth e Row Level Security. Não há API própria:
o app fala direto com o Supabase usando só a chave pública, e a segurança fica no banco (RLS e
`CHECK`).

O aplicativo fica em [`forja-frontend`](https://github.com/JoseEduardoMartins/forja-frontend).

> **Estado:** Fase 1 (base) — projeto Supabase inicializado. Migrações, RLS, seed e testes pgTAP
> chegam na Fase 2.

## Estrutura

```text
supabase/
  config.jsonc    # configuração do ambiente local
  migrations/     # migrações SQL, em ordem
  seed/           # dados iniciais idempotentes (catálogo de exercícios)
  tests/          # testes pgTAP (constraints e isolamento por RLS)
```

## Requisitos

- Node.js 22 e npm (o Supabase CLI vem como dependência de desenvolvimento)
- Docker, para o Supabase local

## Uso local

```bash
npm install
npm run db:start    # sobe Postgres, Auth e Studio no Docker
npm run db:status   # mostra a URL e a chave pública para o .env.local do app
npm run db:reset    # recria o banco aplicando migrações e seed
npm run db:test     # roda os testes pgTAP
npm run db:stop
```

Portas padrão: API em `54321`, Postgres em `54322`, Studio em `54323`.

## Variáveis do app

Copie de `npm run db:status` para o `.env.local` do `forja-frontend`:

- `EXPO_PUBLIC_SUPABASE_URL` — a URL da API
- `EXPO_PUBLIC_SUPABASE_ANON_KEY` — a chave **pública** (anon/publishable)

A chave de serviço (`service_role`/secret) nunca vai para o aplicativo nem para o repositório.
