-- =====================================================================
-- Radar de Precios AR — Bóveda de credenciales para GitHub Actions
-- La usa la Edge Function `boveda` (supabase/functions/boveda), que verifica
-- el token OIDC de cada workflow antes de entregar nada.
-- =====================================================================

create table if not exists ingesta.boveda (
  clave text primary key,
  valor text not null,
  actualizado timestamptz not null default now()
);
revoke all on ingesta.boveda from public, anon, authenticated, sepa_ingestor;

-- Genera una contraseña nueva para sepa_ingestor en cada corrida de la ingesta.
create or replace function public.rotar_credencial_ingesta()
returns text
language plpgsql security definer
set search_path = ''
as $$
declare
  v_pw text := encode(extensions.gen_random_bytes(24), 'hex');
begin
  execute format('alter role sepa_ingestor with password %L', v_pw);
  return v_pw;
end;
$$;

create or replace function public.boveda_obtener(p_clave text)
returns text
language sql stable security definer
set search_path = ''
as $$
  select b.valor from ingesta.boveda b where b.clave = p_clave
$$;

create or replace function public.boveda_guardar_si_falta(p_clave text, p_valor text)
returns boolean
language plpgsql security definer
set search_path = ''
as $$
begin
  if p_clave !~ '^[a-z0-9_]{3,60}$' or p_valor is null or length(p_valor) > 200000 then
    raise exception 'Datos inválidos';
  end if;
  insert into ingesta.boveda (clave, valor) values (p_clave, p_valor) on conflict (clave) do nothing;
  return found;
end;
$$;

revoke execute on function public.rotar_credencial_ingesta() from public, anon, authenticated;
revoke execute on function public.boveda_obtener(text) from public, anon, authenticated;
revoke execute on function public.boveda_guardar_si_falta(text, text) from public, anon, authenticated;
grant execute on function public.rotar_credencial_ingesta() to service_role;
grant execute on function public.boveda_obtener(text) to service_role;
grant execute on function public.boveda_guardar_si_falta(text, text) to service_role;
