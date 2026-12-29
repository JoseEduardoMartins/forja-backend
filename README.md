# Forja — banco de dados

Banco do aplicativo Forja no Supabase: Postgres, Auth e Row Level Security. Não há API própria:
o app fala direto com o Supabase usando só a chave pública, e a segurança fica no banco (RLS e
`CHECK`).

O aplicativo fica em [`forja-frontend`](https://github.com/JoseEduardoMartins/forja-frontend).

> **Estado:** Fase 2 em andamento — catálogo, schema, RLS, seed e testes pgTAP prontos. As funções de
> sincronização (`sync_push` e `sync_pull`) chegam na parte 2c.

## Estrutura

```text
catalog/          # fonte única do catálogo de exercícios (TypeScript + Zod)
contracts/        # casos compartilhados com o app (tabela dos controles, CTL-08)
generated/        # arquivos gerados do catálogo e dos casos (versionados)
scripts/          # gerador do catálogo
supabase/
  config.jsonc    # configuração do ambiente local
  migrations/     # migrações SQL, em ordem
  seed/           # seed do catálogo, gerado e idempotente
  tests/          # testes pgTAP; support/ tem os construtores de dados
```

## Banco

As migrações em `supabase/migrations/` criam, em ordem:

1. `foundation`: esquema `private` com as funções internas (datas do servidor, "exclusão vence",
   dono do exercício, validação da prescrição copiada para a sessão).
2. `catalog`: grupos musculares, equipamentos, famílias, exercícios e ligações. Requisitos de
   equipamento usam `option_group`: itens do mesmo grupo são necessários juntos; grupos diferentes
   são alternativas.
3. `user_data`: perfil, medidas, preferências, triagem de saúde, limitações, favoritos e
   bloqueios, ambientes de treino e seus equipamentos.
4. `planning`: planos, treinos e exercícios prescritos, com os `CHECK` dos três controles.
5. `execution`: sessões, exercícios da sessão (com cópia da prescrição), séries e sugestões.
6. `rls`: RLS e permissões de todas as tabelas.
7. `account`: `delete_my_account()`, que exclui a conta de quem chama.

Regras que valem para todas as tabelas do usuário:

- `updated_at` é sempre definido pelo servidor; `created_at` enviado pelo aparelho é aceito só na
  criação.
- Em linhas com UUID, a exclusão vence: depois de `deleted_at`, nenhuma alteração é aplicada.
  Linhas de ligação (chave composta) podem ser marcadas de novo.
- Chaves estrangeiras compostas com `user_id` impedem que uma linha aponte para dado de outro
  usuário; um gatilho faz o mesmo com exercícios próprios.
- Excluir treino, plano ou ambiente não apaga sessões. Exercício com histórico não pode ser
  apagado, só desativado. Excluir a conta apaga tudo do usuário.
- Um plano ativo e um ambiente padrão por usuário (índices únicos parciais). Sessões em andamento
  não têm índice: a regra vale no aparelho, para não recusar dados registrados offline.
- Sessão finalizada nunca volta para "em andamento".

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

O comando gera:

- `catalog.json`: o catálogo publicado, com IDs, versão e hash. O app guarda uma cópia.
- `coverage.json` e [`coverage-report.md`](generated/coverage-report.md): quantos exercícios cada
  modelo de ambiente libera, por grupo muscular e dificuldade.
- `supabase/seed/010_catalog.generated.sql`: o seed do catálogo. Rodar de novo não reescreve
  nenhuma linha; exercício que sai da fonte é desativado, não apagado.
- `controls-cases.json` e `supabase/tests/support/controls-cases.generated.psql`: a tabela única de
  casos dos controles, de `contracts/controls-cases.ts`, usada pelo Postgres e pelo SQLite do app.

Os modelos de ambiente ficam só no `catalog.json`: são pontos de partida da tela de cadastro, que
funciona offline, e não uma tabela do banco.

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

| Comando                            | O que roda                                                  |
| ---------------------------------- | ----------------------------------------------------------- |
| `npm test`                         | Testes sem banco (`node --test`): catálogo e segredos       |
| `npm run test:catalog`             | Só os testes do catálogo e do relatório de cobertura        |
| `npm run test:secrets`             | Só a varredura de chave de serviço (SEG-07)                 |
| `npm run typecheck`                | Tipos (`tsc`)                                               |
| `npm run test:db`                  | Testes pgTAP em `supabase/tests/` (precisa de `db:start`)   |
| `npm run catalog:build -- --check` | Confere se seed, catálogo e casos gerados estão atualizados |
| `npm run test:all`                 | Tudo acima                                                  |

O CI roda tipos, formatação e `npm test` a cada PR. O workflow `Banco` sobe só o Postgres do
Supabase local, aplica as migrações do zero e o seed e roda o pgTAP, em PRs que mudam `supabase/`,
`catalog/` ou `contracts/` e sempre na branch principal.

Os testes pgTAP rodam cada arquivo numa transação desfeita no fim. Os construtores em
`supabase/tests/support/helpers.psql` criam usuários fictícios e dados válidos; `tests.as_user()`
troca para o papel `authenticated` com `auth.uid()` do usuário, para testar a RLS de verdade.

## Variáveis do app

Copie de `npm run db:status` para o `.env.local` do `forja-frontend`:

- `EXPO_PUBLIC_SUPABASE_URL` — a URL da API
- `EXPO_PUBLIC_SUPABASE_ANON_KEY` — a chave **pública** (anon/publishable)

A chave de serviço (`service_role`/secret) nunca vai para o aplicativo nem para o repositório.
