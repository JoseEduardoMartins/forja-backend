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

## Catálogo de exercícios

A fonte única do catálogo fica em [`catalog/`](catalog/), em TypeScript, validada com Zod:
grupos musculares, equipamentos, famílias de variações, exercícios e os 5 modelos de ambiente.
Os IDs são UUID v5 gerados do slug (`catalog/ids.ts`), então o app e o servidor chegam aos mesmos
IDs sem consultar um ao outro.

```bash
npm run catalog:build
```

O comando gera, em [`generated/`](generated/):

- `catalog.json`: o catálogo publicado, com IDs, versão e hash. O app guarda uma cópia.
- `coverage.json` e [`coverage-report.md`](generated/coverage-report.md): quantos exercícios cada
  modelo de ambiente libera, por grupo muscular e dificuldade.

Os arquivos gerados são versionados; um teste falha se estiverem desatualizados. A cada mudança de
conteúdo, suba `CATALOG_VERSION` em `catalog/index.ts`.

Regras de escrita: instruções originais, em português, sem copiar textos ou imagens de terceiros.
Objetos da casa (cadeira, mesa, degrau, toalha, mochila) têm `isImprovised` e nunca entram nos
modelos de ambiente.

> **Pendente de revisão por profissional de educação física.** Instruções, músculos, dificuldade,
> impacto, contraindicações e controles padrão foram escritos sem essa revisão e não devem ir para
> as lojas antes dela.

## Testes

A matriz de regras e testes está em [`docs/test-matrix.md`](docs/test-matrix.md) (cópia; a
principal fica no `forja-frontend`). Cada teste traz o código da regra no nome.

| Comando                | O que roda                                                |
| ---------------------- | --------------------------------------------------------- |
| `npm test`             | Testes sem banco (`node --test`): catálogo e segredos     |
| `npm run test:catalog` | Só os testes do catálogo e do relatório de cobertura      |
| `npm run test:secrets` | Só a varredura de chave de serviço (SEG-07)               |
| `npm run typecheck`    | Tipos (`tsc`)                                             |
| `npm run test:db`      | Testes pgTAP em `supabase/tests/` (precisa de `db:start`) |
| `npm run test:all`     | Tudo acima                                                |

O CI roda tipos, formatação e `npm test` a cada PR. O job com Supabase local e pgTAP entra na Fase 2, junto com os
primeiros testes de banco.

## Variáveis do app

Copie de `npm run db:status` para o `.env.local` do `forja-frontend`:

- `EXPO_PUBLIC_SUPABASE_URL` — a URL da API
- `EXPO_PUBLIC_SUPABASE_ANON_KEY` — a chave **pública** (anon/publishable)

A chave de serviço (`service_role`/secret) nunca vai para o aplicativo nem para o repositório.
