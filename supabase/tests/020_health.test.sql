-- Perfil, preferências e triagem de saúde (seções 5 e 9 do original).
begin;
\ir support/helpers.psql
select plan(20);
select tests.create_user('a@example.test') as a \gset

-- USR-03: dados de saúde só com consentimento específico e versionado.
select is(tests.sqlstate_of(format($$insert into public.health_screenings (user_id, answers, needs_clearance, consented_at)
  values (%L, '{}', false, now())$$, :'a')), '23502', 'USR-03: triagem sem versão do consentimento é recusada');
select is(tests.sqlstate_of(format($$insert into public.health_screenings (user_id, answers, needs_clearance, consent_version)
  values (%L, '{}', false, 'v1')$$, :'a')), '23502', 'USR-03: triagem sem data do consentimento é recusada');
select is(tests.sqlstate_of(format($$insert into public.health_screenings (user_id, answers, needs_clearance, consent_version, consented_at)
  values (%L, '{}', false, '   ', now())$$, :'a')), '23514', 'USR-03: versão do consentimento em branco é recusada');
select is(tests.sqlstate_of(format($$insert into public.health_screenings (user_id, answers, needs_clearance, consent_version, consented_at)
  values (%L, '{"chest_pain": true}', true, 'v1', now())$$, :'a')), null, 'USR-03: triagem com consentimento versionado é gravada');

-- USR-11: limites das preferências e do perfil.
create function tests.prefs(uid uuid, goal text, days int, minutes int, style text) returns text
language sql
as $$
  select tests.sqlstate_of(format(
    'insert into public.training_preferences (user_id, goal, days_per_week, session_minutes, training_style) values (%L, %L, %s, %s, %L)',
    uid, goal, days, minutes, style))
$$;

select is(tests.prefs(:'a', 'strength', 0, 45, 'balanced'), '23514', 'USR-11: 0 dias por semana recusado');
select is(tests.prefs(:'a', 'strength', 1, 45, 'balanced'), null, 'USR-11: 1 dia por semana aceito');
select is(tests.prefs(:'a', 'strength', 6, 45, 'balanced'), null, 'USR-11: 6 dias por semana aceitos');
select is(tests.prefs(:'a', 'strength', 7, 45, 'balanced'), '23514', 'USR-11: 7 dias por semana recusado');
select is(tests.prefs(:'a', 'strength', 3, 19, 'balanced'), '23514', 'USR-11: 19 minutos recusado');
select is(tests.prefs(:'a', 'strength', 3, 20, 'balanced'), null, 'USR-11: 20 minutos aceito');
select is(tests.prefs(:'a', 'strength', 3, 120, 'balanced'), null, 'USR-11: 120 minutos aceito');
select is(tests.prefs(:'a', 'strength', 3, 121, 'balanced'), '23514', 'USR-11: 121 minutos recusado');
select is(tests.prefs(:'a', 'flexibility', 3, 45, 'balanced'), '23514', 'USR-11: objetivo desconhecido recusado');
select is(tests.prefs(:'a', 'weight_loss', 3, 45, 'calisthenics'), null, 'USR-11: estilo calistenia aceito');
select is(tests.prefs(:'a', 'hypertrophy', 3, 45, 'weights'), null, 'USR-11: estilo pesos aceito');
select is(tests.prefs(:'a', 'strength', 3, 45, 'crossfit'), '23514', 'USR-11: estilo de treino desconhecido recusado');

create function tests.profile(uid uuid, level text) returns text
language sql
as $$
  select tests.sqlstate_of(format(
    'insert into public.profiles (user_id, name, birth_date, height_cm, experience_level) values (%L, %L, %L, 170, %L)',
    uid, 'Pessoa', '1990-01-01', level))
$$;
select is(tests.profile(:'a', 'beginner'), null, 'USR-11: nível iniciante aceito');
select is(tests.profile(:'a', 'intermediate'), null, 'USR-11: nível intermediário aceito');
select is(tests.profile(:'a', 'advanced'), null, 'USR-11: nível avançado aceito');
select is(tests.profile(:'a', 'expert'), '23514', 'USR-11: nível desconhecido recusado');
select * from finish();
rollback;
