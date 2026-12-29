import type { ControlCase } from './controls-cases.ts';
import type { SyncTable } from './sync-tables.ts';

const sqlText = (value: string) => `'${value.replace(/'/g, "''")}'`;

/** Inclusão psql com a tabela de casos, usada pelo teste pgTAP de controles. */
export function controlCasesPsql(cases: ControlCase[]): string {
  const rows = cases
    .map(
      (c, i) =>
        `  (${i + 1}, ${sqlText(c.rule)}, ${sqlText(c.description)}, ${c.valid}, ${sqlText(JSON.stringify(c.row))}::jsonb)`,
    )
    .join(',\n');
  return `-- Gerado por \`npm run catalog:build\` a partir de contracts/controls-cases.ts. Não edite à mão.
create table tests.control_cases (n int primary key, rule text, description text, valid boolean, row_data jsonb);
insert into tests.control_cases values
${rows};
grant select on tests.control_cases to authenticated;
`;
}

/** Inclusão psql com a lista de tabelas sincronizadas, para comparar com private.sync_tables. */
export function syncTablesPsql(tables: SyncTable[]): string {
  const arr = (values: string[]) => `array[${values.map(sqlText).join(', ')}]::text[]`;
  const rows = tables
    .map(
      (t) =>
        `  (${sqlText(t.name)}, ${t.position}, ${arr(t.key)}, ${arr(t.columns)}, ${t.push}, ${arr(t.pushColumns)}, ${t.owner === null ? 'null' : sqlText(t.owner)})`,
    )
    .join(',\n');
  return `-- Gerado por \`npm run catalog:build\` a partir de contracts/sync-tables.ts. Não edite à mão.
create table tests.expected_sync_tables (
  table_name text primary key, position int, key_columns text[], columns text[], push boolean,
  push_columns text[], owner_column text
);
insert into tests.expected_sync_tables values
${rows};
`;
}
