-- =====================================================================
-- Seguridad: Row Level Security en todas las tablas
--   * Catálogo y precios: lectura pública, escritura solo por la ingesta.
--   * Datos de usuario: cada usuario ve y modifica solo lo suyo.
-- =====================================================================

alter table public.fuentes_datos      enable row level security;
alter table public.config             enable row level security;
alter table public.categorias         enable row level security;
alter table public.categoria_reglas   enable row level security;
alter table public.comercios          enable row level security;
alter table public.sucursales         enable row level security;
alter table public.productos          enable row level security;
alter table public.promociones        enable row level security;
alter table public.precios            enable row level security;
alter table public.precios_cadena     enable row level security;
alter table public.precios_nacional   enable row level security;
alter table public.historial_precios  enable row level security;
alter table public.precios_online     enable row level security;
alter table public.perfiles           enable row level security;
alter table public.favoritos          enable row level security;
alter table public.alertas            enable row level security;
alter table public.listas_compras     enable row level security;
alter table public.lista_items        enable row level security;
alter table public.dispositivos       enable row level security;
alter table public.notificaciones     enable row level security;
alter table public.ingesta_ejecuciones enable row level security;

-- Lectura pública del catálogo
create policy "lectura publica" on public.fuentes_datos     for select to anon, authenticated using (true);
create policy "lectura publica" on public.categorias        for select to anon, authenticated using (true);
create policy "lectura publica" on public.comercios         for select to anon, authenticated using (true);
create policy "lectura publica" on public.sucursales        for select to anon, authenticated using (true);
create policy "lectura publica" on public.productos         for select to anon, authenticated using (true);
create policy "lectura publica" on public.promociones       for select to anon, authenticated using (true);
create policy "lectura publica" on public.precios           for select to anon, authenticated using (true);
create policy "lectura publica" on public.precios_cadena    for select to anon, authenticated using (true);
create policy "lectura publica" on public.precios_nacional  for select to anon, authenticated using (true);
create policy "lectura publica" on public.historial_precios for select to anon, authenticated using (true);
create policy "lectura publica" on public.precios_online    for select to anon, authenticated using (true);
-- config, categoria_reglas e ingesta_ejecuciones: sin políticas => sin acceso desde la API.

-- Perfil propio
create policy "perfil propio: ver" on public.perfiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "perfil propio: crear" on public.perfiles
  for insert to authenticated with check ((select auth.uid()) = id);
create policy "perfil propio: editar" on public.perfiles
  for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- Favoritos propios
create policy "favoritos propios: ver" on public.favoritos
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "favoritos propios: crear" on public.favoritos
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "favoritos propios: borrar" on public.favoritos
  for delete to authenticated using ((select auth.uid()) = user_id);

-- Alertas propias
create policy "alertas propias: ver" on public.alertas
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "alertas propias: crear" on public.alertas
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "alertas propias: editar" on public.alertas
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "alertas propias: borrar" on public.alertas
  for delete to authenticated using ((select auth.uid()) = user_id);

-- Listas de compras propias
create policy "listas propias: ver" on public.listas_compras
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "listas propias: crear" on public.listas_compras
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "listas propias: editar" on public.listas_compras
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "listas propias: borrar" on public.listas_compras
  for delete to authenticated using ((select auth.uid()) = user_id);

-- Ítems de listas propias
create policy "items de listas propias: ver" on public.lista_items
  for select to authenticated using (exists (
    select 1 from public.listas_compras l where l.id = lista_id and l.user_id = (select auth.uid())));
create policy "items de listas propias: crear" on public.lista_items
  for insert to authenticated with check (exists (
    select 1 from public.listas_compras l where l.id = lista_id and l.user_id = (select auth.uid())));
create policy "items de listas propias: editar" on public.lista_items
  for update to authenticated
  using (exists (select 1 from public.listas_compras l where l.id = lista_id and l.user_id = (select auth.uid())))
  with check (exists (select 1 from public.listas_compras l where l.id = lista_id and l.user_id = (select auth.uid())));
create policy "items de listas propias: borrar" on public.lista_items
  for delete to authenticated using (exists (
    select 1 from public.listas_compras l where l.id = lista_id and l.user_id = (select auth.uid())));

-- Dispositivos (tokens push) propios
create policy "dispositivos propios: ver" on public.dispositivos
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "dispositivos propios: borrar" on public.dispositivos
  for delete to authenticated using ((select auth.uid()) = user_id);
-- El alta se hace con la función registrar_dispositivo().

-- Notificaciones propias
create policy "notificaciones propias: ver" on public.notificaciones
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "notificaciones propias: marcar leida" on public.notificaciones
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Los usuarios anónimos no pueden escribir en tablas de catálogo: no hay políticas de escritura.
-- Revocamos permisos de escritura igualmente (defensa en profundidad).
revoke insert, update, delete, truncate on
  public.fuentes_datos, public.config, public.categorias, public.categoria_reglas, public.comercios,
  public.sucursales, public.productos, public.promociones, public.precios, public.precios_cadena,
  public.precios_nacional, public.historial_precios, public.precios_online, public.ingesta_ejecuciones
  from anon, authenticated;
revoke all on public.config, public.categoria_reglas, public.ingesta_ejecuciones from anon, authenticated;
revoke insert, update, delete, truncate on public.favoritos, public.alertas, public.listas_compras,
  public.lista_items, public.dispositivos, public.notificaciones, public.perfiles from anon;
