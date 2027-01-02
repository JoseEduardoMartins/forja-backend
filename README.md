# Forja — banco de dados

Banco do aplicativo Forja no Supabase: Postgres, Auth e Row Level Security. Não há API própria:
o app fala direto com o Supabase usando só a chave pública, e a segurança fica no banco (RLS e
`CHECK`).

O aplicativo fica em [`forja-frontend`](https://github.com/JoseEduardoMartins/forja-frontend).

> **Estado:** Fase 2 em andamento — catálogo, schema, RLS, seed, sincronização (`sync_push` e
> `sync_pull`) e testes pgTAP prontos. O SQLite do app chega na parte 2d.

## Estrutura

```text
catalog/          # fonte única do catálogo de exercícios (TypeScript + Zod)
contracts/        # contratos com o app: casos dos controles (CTL-08) e tabelas sincronizadas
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
8. `sync_push`: lista fixa de tabelas sincronizadas, `processed_mutations` e a RPC de envio.
9. `sync_pull`: a RPC de recebimento por páginas.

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

## Sincronização

O app nunca lê nem grava tabelas diretamente: só chama estas duas funções, que rodam como quem
chama (RLS vale para tudo). As tabelas e colunas permitidas estão em
[`contracts/sync-tables.ts`](contracts/sync-tables.ts), que gera `generated/sync-tables.json` para o
SQLite do app; um teste confere que o banco tem exatamente essa lista.

**`sync_push(mutations)`** aplica um lote de até 500 itens, em ordem:

```json
[
  {
    "mutation_id": "uuid",
    "table_name": "workouts",
    "operation": "upsert",
    "payload": { "id": "…" }
  }
]
```

- `upsert` grava as colunas enviadas; `delete` só preenche `deleted_at`.
- `user_id`, `updated_at` e o dono do exercício enviados são ignorados. Coluna ou tabela fora da
  lista recusa o item.
- Cada item volta com um status:
  - `applied`: aplicado.
  - `duplicate`: esse `mutation_id` já tinha sido aplicado (`processed_mutations`). Trate como
    confirmado.
  - `superseded`: a linha foi excluída e a exclusão vence. Trate como confirmado e receba de novo.
  - `rejected`: erro de validação, com `code` (SQLSTATE) e `message`. O app marca como bloqueado; os
    outros itens do lote seguem.
  - `retry`: falha passageira do banco. O app tenta de novo depois.
- Ativar um plano arquiva os outros, e definir um ambiente padrão desmarca o anterior, na mesma
  transação: o último recebido vence.

**`sync_pull(table_name, after_updated_at, after_key, page_size)`** devolve
`{ rows, has_more, next }`, em ordem de `(updated_at, chave)`, até 500 linhas. Para a próxima página,
passe `next.updated_at` e `next.key`. Guarde `updated_at` como texto: ele tem microssegundos, que um
`Date` do JavaScript perderia. Voltar 5 minutos no cursor a cada ciclo é papel do app.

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
- `sync-tables.json` e `supabase/tests/support/sync-tables.generated.psql`: a lista de tabelas e
  colunas sincronizadas, de `contracts/sync-tables.ts`.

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
| `npm run test:upgrade`             | Atualização da versão anterior com dados (SEG-09, abaixo)   |
| `npm run catalog:build -- --check` | Confere se seed, catálogo e casos gerados estão atualizados |
| `npm run test:all`                 | Tudo acima                                                  |

O CI roda tipos, formatação e `npm test` a cada PR. O workflow `Banco` sobe só o Postgres do
Supabase local, aplica as migrações do zero e o seed, roda o pgTAP e a atualização com dados, em
PRs que mudam `supabase/`, `catalog/` ou `contracts/` e sempre na branch principal.

### Atualização com dados (SEG-09)

`npm run test:upgrade` confere que quem já tem o banco da versão publicada chega à atual sem
perder nada. A versão anterior é um commit, em `supabase/upgrade/previous-release` (decisão 167):

1. As migrações daquele commit continuam iguais aqui: migração publicada nunca é editada.
2. O banco **local** é recriado só com elas e com o seed daquele commit.
3. Os construtores de teste daquele commit gravam dois usuários com uma linha em cada tabela, e
   `supabase/upgrade/snapshot.sql` tira a foto de todas as linhas.
4. As migrações novas são aplicadas e `supabase/upgrade/check.sql` (pgTAP) confere: nenhuma linha
   sumiu nem mudou (o `updated_at`, que é do servidor, só pode avançar, decisão 168), o recebimento
   devolve tudo e só do dono, e o envio grava numa linha de antes.
5. No fim, passando ou não, o banco local volta ao estado atual (`db reset`).

O teste apaga os dados do banco local e recusa qualquer banco que não seja desta máquina. Depois de
cada publicação, troque o commit em `previous-release` pelo publicado (veja
`docs/publicacao.md`).

Os testes pgTAP rodam cada arquivo numa transação desfeita no fim. Os construtores em
`supabase/tests/support/helpers.psql` criam usuários fictícios e dados válidos; `tests.as_user()`
troca para o papel `authenticated` com `auth.uid()` do usuário, para testar a RLS de verdade.

## Variáveis do app

Copie de `npm run db:status` para o `.env.local` do `forja-frontend`:

- `EXPO_PUBLIC_SUPABASE_URL` — a URL da API
- `EXPO_PUBLIC_SUPABASE_ANON_KEY` — a chave **pública** (anon/publishable)

A chave de serviço (`service_role`/secret) nunca vai para o aplicativo nem para o repositório.
