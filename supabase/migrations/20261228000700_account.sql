-- Excluir a própria conta sem a chave de serviço no app (resolução 12 do original, SEG-11).
-- Apaga auth.users de quem chama; as chaves estrangeiras levam todos os dados junto.
create function public.delete_my_account() returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'é preciso estar autenticado' using errcode = '42501';
  end if;
  delete from auth.users where id = me;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
