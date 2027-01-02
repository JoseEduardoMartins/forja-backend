-- Roda no banco da versão anterior, com os construtores dela (tests/support da versão anterior,
-- copiados pelo scripts/test-upgrade.mjs ao lado deste arquivo): dois usuários com uma linha em
-- cada tabela, a foto de tudo e a lista das tabelas do usuário daquela versão.
\ir support/helpers.psql
select tests.create_user('upgrade-a@exemplo.test') as a \gset
select tests.create_user('upgrade-b@exemplo.test') as b \gset
select tests.populate_user(:'a');
select tests.populate_user(:'b');
\ir snapshot.sql
create table upgrade_check.user_tables as select unnest(tests.user_tables()) as table_name;
drop schema tests cascade;
