-- O texto da sugestão, como foi mostrado ao criá-la (PRO-41): motivo e o que fazer. Depende de dados
-- daquele momento (séries feitas, faixa e carga do treino), então é guardado junto e vai igual para
-- todos os aparelhos.
alter table public.progression_suggestions add column message text;
-- Sugestões de antes desta coluna recebem um texto genérico, para a coluna poder ser obrigatória.
update public.progression_suggestions
  set message = 'Sugestão criada antes de o motivo ser guardado.'
  where message is null;
alter table public.progression_suggestions
  alter column message set not null,
  add constraint progression_suggestions_message check (length(message) between 1 and 500);

update private.sync_tables
  set columns = array['id', 'user_id', 'workout_exercise_id', 'session_exercise_id', 'action', 'variable', 'current_value', 'suggested_value', 'suggested_exercise_id', 'reason_code', 'message', 'status', 'algorithm_version', 'created_at', 'updated_at', 'deleted_at']::text[],
      push_columns = array['id', 'workout_exercise_id', 'session_exercise_id', 'action', 'variable', 'current_value', 'suggested_value', 'suggested_exercise_id', 'reason_code', 'message', 'status', 'algorithm_version', 'created_at', 'deleted_at']::text[]
  where table_name = 'progression_suggestions';
