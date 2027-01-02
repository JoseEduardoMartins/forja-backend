-- Depois das migrações novas (SEG-09): nenhuma linha some nem muda, o envio e o recebimento
-- continuam funcionando e um usuário segue sem ver os dados do outro. Tudo em rollback.
begin;
create extension if not exists pgtap with schema extensions;
\ir ../tests/support/helpers.psql
select plan(6);

select id as a from auth.users where email = 'upgrade-a@exemplo.test' \gset
select id as b from auth.users where email = 'upgrade-b@exemplo.test' \gset

-- A foto precisa ter dados dos dois usuários em todas as tabelas do usuário da versão anterior,
-- senão o teste não confere nada.
select is_empty(
  format($$select t from upgrade_check.user_tables u(t)
            where (select count(distinct s.row_data ->> 'user_id') from upgrade_check.snapshot s
                    where s.table_name = t and s.row_data ->> 'user_id' in (%L, %L)) <> 2$$,
         :'a', :'b'),
  'SEG-09: a foto tem linhas dos dois usuários em todas as tabelas do usuário'
);

-- Cada linha da foto ainda existe, com os mesmos valores (colunas novas podem ter entrado). O
-- updated_at é do servidor (SIN-19): a migração que atualiza uma linha dá a ela um horário novo,
-- que faz os aparelhos receberem a linha de novo; só não pode voltar no tempo (decisão 168).
create function tests.changed_rows() returns table (table_name text, pk jsonb)
language plpgsql
as $$
declare
  s record;
  found jsonb;
begin
  for s in select * from upgrade_check.snapshot loop
    execute format('select to_jsonb(r) from public.%I r where to_jsonb(r) @> $1', s.table_name)
      into found using s.pk;
    if found is null
       or not (found - 'updated_at') @> (s.row_data - 'updated_at')
       or (found ->> 'updated_at')::timestamptz < (s.row_data ->> 'updated_at')::timestamptz then
      table_name := s.table_name;
      pk := s.pk;
      return next;
    end if;
  end loop;
end;
$$;
select is_empty(
  'select * from tests.changed_rows()',
  'SEG-09: nenhuma linha gravada na versão anterior sumiu ou mudou'
);

-- Recebimento: cada tabela devolve para A exatamente as linhas de A que estavam na foto.
create function tests.pull_mismatches(uid uuid) returns table (table_name text, pulled int, expected int)
language plpgsql
as $$
declare
  t text;
begin
  for t in select u.table_name from upgrade_check.user_tables u loop
    table_name := t;
    pulled := jsonb_array_length(public.sync_pull(t, null, null, 100) -> 'rows');
    select count(*) into expected from upgrade_check.snapshot s
     where s.table_name = t and s.row_data ->> 'user_id' = uid::text;
    if pulled <> expected then
      return next;
    end if;
  end loop;
end;
$$;
grant select on upgrade_check.snapshot, upgrade_check.user_tables to authenticated;
grant usage on schema upgrade_check to authenticated;
select tests.as_user(:'a');
select is_empty(
  format('select * from tests.pull_mismatches(%L)', :'a'),
  'SEG-09: depois da atualização, o recebimento devolve todas as linhas de antes'
);
select is_empty(
  format($$select 1 from upgrade_check.user_tables u(t),
           jsonb_array_elements(public.sync_pull(t, null, null, 100) -> 'rows') r
           where r ->> 'user_id' is distinct from %L$$, :'a'),
  'SEG-09: o recebimento continua sem linhas de outro usuário'
);

-- Envio: ignorar a sugestão de antes, pela RPC, com as colunas que o servidor aceita.
select tests.as_owner();
select s.id as suggestion,
       (select jsonb_object_agg(k, v) from jsonb_each(to_jsonb(s)) e(k, v)
         where k in (select unnest(push_columns) from private.sync_tables
                      where table_name = 'progression_suggestions'))
       || jsonb_build_object('status', 'dismissed') as payload
  from public.progression_suggestions s where s.user_id = :'a' \gset
select tests.as_user(:'a');
select is(
  tests.push_one(tests.mutation('progression_suggestions', :'payload'::jsonb)),
  'applied',
  'SEG-09: depois da atualização, o envio grava numa linha de antes'
);
select tests.as_owner();
select is(
  (select status from public.progression_suggestions where id = :'suggestion'),
  'dismissed',
  'SEG-09: a mudança enviada ficou na linha de antes'
);

select * from finish();
rollback;
