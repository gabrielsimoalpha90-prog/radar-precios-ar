-- =====================================================================
-- Ingesta diaria (SEPA / Precios Claros) y conectores
-- Esquema "ingesta": NO expuesto por la API. Lo usa el rol sepa_ingestor
-- desde GitHub Actions. Las funciones son SECURITY DEFINER y validan datos.
-- =====================================================================

create schema if not exists ingesta;
revoke all on schema ingesta from public;

create unlogged table ingesta.stg_comercios (
  id_comercio text, id_bandera text, cuit text, razon_social text, nombre text, url text,
  tipo text, actualizado date);

create unlogged table ingesta.stg_sucursales (
  id_comercio text, id_bandera text, id_sucursal text, nombre text, tipo text, direccion text,
  barrio text, codigo_postal text, localidad text, provincia text,
  lat double precision, lng double precision, horarios jsonb, observaciones text, detalle boolean);

create unlogged table ingesta.stg_productos (
  ean text, nombre text, marca text, presentacion text, cantidad numeric, unidad text);

create unlogged table ingesta.stg_promociones (
  leyenda text, tipo text, cantidad_minima smallint, condicion text);

create unlogged table ingesta.stg_precios (
  ean text, id_comercio text, id_bandera text, id_sucursal text,
  precio_lista integer, precio_efectivo integer,
  precio_promo integer, leyenda1 text, precio_promo2 integer, leyenda2 text);

create unlogged table ingesta.stg_precios_cadena (
  ean text, id_comercio text, id_bandera text,
  precio_min integer, precio_mediana integer, precio_max integer,
  promo_min integer, leyenda text, n_sucursales integer);

create unlogged table ingesta.stg_precios_nacional (
  ean text, precio_min integer, precio_lista_min integer, precio_mediana integer, precio_max integer,
  id_comercio_min text, id_bandera_min text, id_sucursal_min text, provincia_min text,
  n_comercios integer, n_sucursales integer, n_promos integer);

create unlogged table ingesta.stg_historial (
  ean text, ambito text, precio_min integer, precio_mediana integer, precio_max integer);

-- Tokens de integraciones con OAuth (p. ej. Mercado Libre: el refresh token rota en cada uso)
create table ingesta.tokens_integracion (
  fuente_id text primary key references public.fuentes_datos(id),
  access_token text,
  refresh_token text,
  expira timestamptz,
  actualizado timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Destacados del radar (nacional)
-- ---------------------------------------------------------------------
create or replace function ingesta.calcular_destacados(p_fecha date)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  delete from public.destacados;

  -- Bajas de precio: mínimo nacional de hoy vs. el punto anterior del historial
  insert into public.destacados (seccion, posicion, producto_id, valor_actual, valor_anterior, variacion_pct, comercio_id, fecha)
  select 'bajas', row_number() over (order by x.var desc, x.producto_id), x.producto_id, x.actual, x.anterior, x.var, x.comercio_id, p_fecha
    from (
      select n.producto_id, n.precio_min as actual, u.precio_min as anterior,
             round(100.0 * (u.precio_min - n.precio_min) / u.precio_min, 1) as var,
             n.comercio_id_min as comercio_id
        from public.precios_nacional n
        join lateral (
          select h.precio_min from public.historial_precios h
           where h.producto_id = n.producto_id and h.ambito = 'AR' and h.fecha < p_fecha
           order by h.fecha desc limit 1) u on true
       where n.n_sucursales >= 5
         and n.precio_min < u.precio_min * 0.95
         and n.precio_min > u.precio_min * 0.30
       order by var desc
       limit 40
    ) x;

  -- Mínimos históricos: hoy por debajo del mínimo de los 90 días previos (con al menos 14 días de historial)
  insert into public.destacados (seccion, posicion, producto_id, valor_actual, valor_anterior, variacion_pct, comercio_id, fecha)
  select 'minimos', row_number() over (order by x.var desc, x.producto_id), x.producto_id, x.actual, x.anterior, x.var, x.comercio_id, p_fecha
    from (
      select n.producto_id, n.precio_min as actual, prev.min90 as anterior,
             round(100.0 * (prev.min90 - n.precio_min) / prev.min90, 1) as var,
             n.comercio_id_min as comercio_id
        from public.precios_nacional n
        join lateral (
          select min(h.precio_min) as min90, min(h.fecha) as desde
            from public.historial_precios h
           where h.producto_id = n.producto_id and h.ambito = 'AR'
             and h.fecha < p_fecha and h.fecha >= p_fecha - 90) prev on true
       where n.n_sucursales >= 5
         and prev.min90 is not null
         and prev.desde <= p_fecha - 14
         and n.precio_min < prev.min90
         and n.precio_min > prev.min90 * 0.30
       order by var desc
       limit 40
    ) x;

  -- Diferencias entre comercios: el mismo producto con mayor dispersión de precios
  insert into public.destacados (seccion, posicion, producto_id, valor_actual, valor_anterior, variacion_pct, comercio_id, fecha)
  select 'diferencias', row_number() over (order by x.var desc, x.producto_id), x.producto_id, x.precio_min, x.precio_max, x.var, x.comercio_id, p_fecha
    from (
      select n.producto_id, n.precio_min, n.precio_max,
             round(100.0 * (n.precio_max - n.precio_min) / n.precio_min, 1) as var,
             n.comercio_id_min as comercio_id
        from public.precios_nacional n
       where n.n_comercios >= 4 and n.n_sucursales >= 30
         and n.precio_max <= n.precio_min * 3
       order by var desc
       limit 40
    ) x;

  -- Ofertas reales a nivel nacional (por debajo del precio típico de los últimos 30 días)
  insert into public.destacados (seccion, posicion, producto_id, valor_actual, valor_anterior, variacion_pct, comercio_id, fecha)
  select 'promos', row_number() over (order by x.var desc, x.producto_id), x.producto_id, x.actual, x.anterior, x.var, x.comercio_id, p_fecha
    from (
      select distinct on (pc.producto_id)
             pc.producto_id, pc.promo_min as actual, coalesce(n.precio_referencia, n.precio_mediana) as anterior,
             round(100.0 * (coalesce(n.precio_referencia, n.precio_mediana) - pc.promo_min)
                   / coalesce(n.precio_referencia, n.precio_mediana), 1) as var,
             pc.comercio_id
        from public.precios_cadena pc
        join public.precios_nacional n on n.producto_id = pc.producto_id
        left join public.promociones pm on pm.id = pc.promo_id
       where pc.promo_min is not null
         and coalesce(pm.tipo, 'directo') <> 'condicional'
         and n.n_sucursales >= 20
         and pc.promo_min < coalesce(n.precio_referencia, n.precio_mediana) * 0.97
       order by pc.producto_id, pc.promo_min
    ) x
   order by x.var desc
   limit 40;
end;
$$;

-- ---------------------------------------------------------------------
-- Evaluación de alertas -> notificaciones pendientes
-- ---------------------------------------------------------------------
create or replace function ingesta.evaluar_alertas()
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
  r record;
  v_n integer := 0;
  v_precio integer;
  v_comercio text;
  v_cumplida boolean;
begin
  for r in
    select a.*, p.nombre as producto_nombre
      from public.alertas a
      join public.productos p on p.id = a.producto_id
     where a.activa
  loop
    v_precio := null;
    v_comercio := null;
    select m.precio, m.comercio into v_precio, v_comercio
      from public.mejor_precio_para(r.producto_id, r.lat, r.lng, r.radio_km) m;
    continue when v_precio is null;

    v_cumplida := case r.tipo
      when 'precio_objetivo' then v_precio <= r.precio_objetivo
      when 'baja' then r.ultimo_precio is not null
           and v_precio <= r.ultimo_precio * (1 - coalesce(r.porcentaje, 10) / 100.0)
      when 'minimo_historico' then v_precio < coalesce((
           select min(h.precio_min) from public.historial_precios h
            where h.producto_id = r.producto_id and h.ambito = 'AR'
              and h.fecha >= current_date - 90 and h.fecha < current_date), 0)
      else false
    end;

    if v_cumplida
       and (r.ultima_notificacion is null or r.ultima_notificacion < now() - interval '20 hours')
       and (r.ultimo_precio is null or v_precio <> r.ultimo_precio or r.ultima_notificacion is null) then
      insert into public.notificaciones (user_id, alerta_id, producto_id, titulo, cuerpo, datos)
      values (
        r.user_id, r.id, r.producto_id,
        'Radar de Precios: ' || left(r.producto_nombre, 60),
        'Ahora a ' || public.formatear_pesos(v_precio) || coalesce(' en ' || v_comercio, '') || '.',
        jsonb_build_object('producto_id', r.producto_id, 'precio', v_precio, 'tipo', r.tipo));
      update public.alertas set ultimo_precio = v_precio, ultima_notificacion = now() where id = r.id;
      v_n := v_n + 1;
    elsif r.ultimo_precio is null then
      update public.alertas set ultimo_precio = v_precio where id = r.id;
    end if;
  end loop;
  return v_n;
end;
$$;

-- ---------------------------------------------------------------------
-- Aplicar el snapshot diario cargado en las tablas stg_*
-- ---------------------------------------------------------------------
create or replace function ingesta.aplicar_snapshot(p_fecha date, p_provincias_detalle text[] default array['AR-X'])
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_ejecucion bigint;
  v_stats jsonb := '{}'::jsonb;
  v_n bigint;
  v_retencion integer;
begin
  set local statement_timeout = '20min';

  if p_fecha is null or p_fecha > current_date + 1 then
    raise exception 'Fecha de datos inválida: %', p_fecha;
  end if;
  if (select count(*) from ingesta.stg_precios_nacional) < 1000 then
    raise exception 'El snapshot tiene muy pocos productos (%): se cancela para no borrar datos buenos',
      (select count(*) from ingesta.stg_precios_nacional);
  end if;

  insert into public.ingesta_ejecuciones (fuente_id, fecha_datos)
  values ('sepa', p_fecha) returning id into v_ejecucion;

  -- 1) Comercios (una fila por bandera)
  insert into public.comercios (fuente_id, id_comercio_ext, id_bandera_ext, cuit, razon_social, nombre, url, tipo, actualizado)
  select distinct on (s.id_comercio, s.id_bandera)
         'sepa', s.id_comercio, s.id_bandera, s.cuit, s.razon_social, s.nombre, s.url,
         coalesce(s.tipo, 'supermercado'), coalesce(s.actualizado, p_fecha)
    from ingesta.stg_comercios s
   where s.id_comercio is not null and s.id_bandera is not null and s.nombre is not null
   order by s.id_comercio, s.id_bandera
  on conflict (fuente_id, id_comercio_ext, id_bandera_ext) do update
     set cuit = excluded.cuit, razon_social = excluded.razon_social, nombre = excluded.nombre,
         url = excluded.url, actualizado = excluded.actualizado;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('comercios', v_n);

  -- 2) Sucursales
  insert into public.sucursales (comercio_id, id_sucursal_ext, nombre, tipo, direccion, barrio, codigo_postal,
                                 localidad, provincia, lat, lng, horarios, observaciones, detalle, activa, actualizado)
  select distinct on (c.id, s.id_sucursal)
         c.id, s.id_sucursal, s.nombre, s.tipo, s.direccion, s.barrio, s.codigo_postal,
         s.localidad, s.provincia, s.lat, s.lng, s.horarios, s.observaciones, coalesce(s.detalle, false), true, p_fecha
    from ingesta.stg_sucursales s
    join public.comercios c
      on c.fuente_id = 'sepa' and c.id_comercio_ext = s.id_comercio and c.id_bandera_ext = s.id_bandera
   where s.id_sucursal is not null
   order by c.id, s.id_sucursal
  on conflict (comercio_id, id_sucursal_ext) do update
     set nombre = excluded.nombre, tipo = excluded.tipo, direccion = excluded.direccion,
         barrio = excluded.barrio, codigo_postal = excluded.codigo_postal, localidad = excluded.localidad,
         provincia = excluded.provincia, lat = excluded.lat, lng = excluded.lng, horarios = excluded.horarios,
         observaciones = excluded.observaciones, detalle = excluded.detalle, activa = true,
         actualizado = excluded.actualizado;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('sucursales', v_n);

  update public.sucursales s set detalle = false
   where s.detalle and s.actualizado < p_fecha
     and s.comercio_id in (select c.id from public.comercios c where c.fuente_id = 'sepa');
  update public.sucursales s set activa = false
   where s.activa and s.actualizado < p_fecha - 7
     and s.comercio_id in (select c.id from public.comercios c where c.fuente_id = 'sepa');

  -- 3) Productos (alta de nuevos y actualización si cambió la descripción)
  insert into public.productos (ean, nombre, marca, presentacion, cantidad, unidad, actualizado)
  select distinct on (s.ean) s.ean, s.nombre, s.marca, s.presentacion, s.cantidad, s.unidad, p_fecha
    from ingesta.stg_productos s
   where s.ean is not null and s.nombre is not null
   order by s.ean
  on conflict (ean) do update
     set nombre = excluded.nombre, marca = excluded.marca, presentacion = excluded.presentacion,
         cantidad = excluded.cantidad, unidad = excluded.unidad, actualizado = excluded.actualizado
   where (public.productos.nombre, public.productos.marca, public.productos.presentacion)
         is distinct from (excluded.nombre, excluded.marca, excluded.presentacion);
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('productos_nuevos_o_cambiados', v_n);

  -- 3b) Clasificación por reglas de palabras clave (solo productos sin categoría)
  update public.productos p
     set categoria_id = r.categoria_id
    from (
      select distinct on (p2.id) p2.id, cr.categoria_id
        from public.productos p2
        join public.categoria_reglas cr on p2.busqueda ~ cr.patron
       where p2.categoria_id is null
       order by p2.id, cr.prioridad, cr.id
    ) r
   where p.id = r.id;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('productos_clasificados', v_n);

  -- 4) Promociones (diccionario de leyendas)
  insert into public.promociones (leyenda, tipo, cantidad_minima, condicion)
  select distinct on (s.leyenda) s.leyenda, s.tipo, greatest(coalesce(s.cantidad_minima, 1), 1), s.condicion
    from ingesta.stg_promociones s
   where s.leyenda is not null and s.tipo in ('directo', 'grupo', 'umbral', 'condicional')
   order by s.leyenda
  on conflict (leyenda) do update
     set tipo = excluded.tipo, cantidad_minima = excluded.cantidad_minima, condicion = excluded.condicion;

  -- 5) Precios por sucursal (reemplazo completo)
  truncate public.precios;
  insert into public.precios (producto_id, sucursal_id, precio_lista, precio_efectivo, precio_promo, promo_id,
                              precio_promo2, promo2_id, fecha)
  select distinct on (p.id, su.id)
         p.id, su.id, s.precio_lista, s.precio_efectivo,
         case when pm1.id is not null then s.precio_promo end, pm1.id,
         case when pm2.id is not null then s.precio_promo2 end, pm2.id, p_fecha
    from ingesta.stg_precios s
    join public.productos p on p.ean = s.ean
    join public.comercios c
      on c.fuente_id = 'sepa' and c.id_comercio_ext = s.id_comercio and c.id_bandera_ext = s.id_bandera
    join public.sucursales su on su.comercio_id = c.id and su.id_sucursal_ext = s.id_sucursal
    left join public.promociones pm1 on pm1.leyenda = s.leyenda1
    left join public.promociones pm2 on pm2.leyenda = s.leyenda2
   where s.precio_lista > 0 and s.precio_efectivo > 0
   order by p.id, su.id, s.precio_efectivo;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('precios_sucursal', v_n);

  -- 6) Precios por cadena
  truncate public.precios_cadena;
  insert into public.precios_cadena (producto_id, comercio_id, precio_min, precio_mediana, precio_max,
                                     promo_min, promo_id, n_sucursales, fecha)
  select distinct on (p.id, c.id)
         p.id, c.id, s.precio_min, s.precio_mediana, s.precio_max,
         case when pm.id is not null then s.promo_min end, pm.id, s.n_sucursales, p_fecha
    from ingesta.stg_precios_cadena s
    join public.productos p on p.ean = s.ean
    join public.comercios c
      on c.fuente_id = 'sepa' and c.id_comercio_ext = s.id_comercio and c.id_bandera_ext = s.id_bandera
    left join public.promociones pm on pm.leyenda = s.leyenda
   where s.precio_min > 0
   order by p.id, c.id;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('precios_cadena', v_n);

  -- 7) Resumen nacional (+ precio típico de los últimos 30 días)
  truncate public.precios_nacional;
  insert into public.precios_nacional (producto_id, precio_min, precio_lista_min, precio_mediana, precio_max,
                                       comercio_id_min, sucursal_id_min, provincia_min, n_comercios,
                                       n_sucursales, n_promos, precio_referencia, fecha)
  select distinct on (p.id)
         p.id, s.precio_min, s.precio_lista_min, s.precio_mediana, s.precio_max,
         c.id, su.id, s.provincia_min, s.n_comercios, s.n_sucursales, s.n_promos,
         coalesce(ref.mediana, s.precio_mediana), p_fecha
    from ingesta.stg_precios_nacional s
    join public.productos p on p.ean = s.ean
    left join public.comercios c
      on c.fuente_id = 'sepa' and c.id_comercio_ext = s.id_comercio_min and c.id_bandera_ext = s.id_bandera_min
    left join public.sucursales su on su.comercio_id = c.id and su.id_sucursal_ext = s.id_sucursal_min
    left join lateral (
      select (percentile_cont(0.5) within group (order by h.precio_mediana))::integer as mediana
        from public.historial_precios h
       where h.producto_id = p.id and h.ambito = 'AR' and h.fecha >= p_fecha - 30 and h.fecha < p_fecha
    ) ref on true
   where s.precio_min > 0
   order by p.id;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('productos_con_precio', v_n);

  -- 8) Historial: un punto nuevo solo si cambió
  insert into public.historial_precios (producto_id, ambito, fecha, precio_min, precio_mediana, precio_max)
  select distinct on (p.id, s.ambito) p.id, s.ambito, p_fecha, s.precio_min, s.precio_mediana, s.precio_max
    from ingesta.stg_historial s
    join public.productos p on p.ean = s.ean
    left join lateral (
      select h.precio_min, h.precio_mediana, h.precio_max
        from public.historial_precios h
       where h.producto_id = p.id and h.ambito = s.ambito and h.fecha < p_fecha
       order by h.fecha desc
       limit 1
    ) u on true
   where s.precio_min > 0
     and (u.precio_min is null
          or (u.precio_min, u.precio_mediana, u.precio_max)
             is distinct from (s.precio_min, s.precio_mediana, s.precio_max))
   order by p.id, s.ambito
  on conflict (producto_id, ambito, fecha) do update
     set precio_min = excluded.precio_min, precio_mediana = excluded.precio_mediana,
         precio_max = excluded.precio_max;
  get diagnostics v_n = row_count;
  v_stats := v_stats || jsonb_build_object('historial_puntos', v_n);

  select coalesce((select (c.valor #>> '{}')::integer from public.config c where c.clave = 'historial_dias'), 400)
    into v_retencion;
  delete from public.historial_precios where fecha < p_fecha - v_retencion;

  -- 9) Destacados y alertas
  perform ingesta.calcular_destacados(p_fecha);
  v_stats := v_stats || jsonb_build_object('notificaciones', ingesta.evaluar_alertas());

  -- 10) Estado de la fuente
  update public.fuentes_datos
     set estado = 'activa', ultima_actualizacion = now(), fecha_datos = p_fecha, mensaje = null,
         registros = (select count(*) from public.precios_nacional)
   where id = 'sepa';
  insert into public.config (clave, valor, descripcion)
  values ('provincias_detalle', to_jsonb(p_provincias_detalle), 'Provincias con precios por sucursal')
  on conflict (clave) do update set valor = excluded.valor;

  truncate ingesta.stg_comercios, ingesta.stg_sucursales, ingesta.stg_productos, ingesta.stg_promociones,
           ingesta.stg_precios, ingesta.stg_precios_cadena, ingesta.stg_precios_nacional, ingesta.stg_historial;

  update public.ingesta_ejecuciones
     set fin = now(), estado = 'ok', detalle = v_stats
   where id = v_ejecucion;
  return v_stats;
end;
$$;

create or replace function ingesta.registrar_error(p_fuente text, p_fecha date, p_mensaje text)
returns void
language sql security definer
set search_path = ''
as $$
  insert into public.ingesta_ejecuciones (fuente_id, fecha_datos, fin, estado, mensaje)
  values (p_fuente, p_fecha, now(), 'error', left(p_mensaje, 2000));
  update public.fuentes_datos set mensaje = left(p_mensaje, 500) where id = p_fuente;
$$;

create or replace function ingesta.tamano_base_mb()
returns numeric
language sql stable security definer
set search_path = ''
as $$
  select round(pg_database_size(current_database()) / 1024.0 / 1024.0, 1)
$$;

-- ---------------------------------------------------------------------
-- Imágenes (Open Food Facts)
-- ---------------------------------------------------------------------
create or replace function ingesta.productos_sin_imagen(p_limite integer default 500)
returns table (producto_id integer, ean text)
language sql stable security definer
set search_path = ''
as $$
  select p.id, p.ean
    from public.productos p
    join public.precios_nacional n on n.producto_id = p.id
   where p.imagen_url is null and p.ean is not null
     and (p.imagen_revisada_at is null or p.imagen_revisada_at < now() - interval '30 days')
   order by n.n_sucursales desc, p.id
   limit least(greatest(coalesce(p_limite, 500), 1), 5000)
$$;

-- p_datos: [{"producto_id": 1, "imagen_url": "https://..." | null}]
create or replace function ingesta.guardar_imagenes(p_datos jsonb)
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
  v integer;
begin
  update public.productos p
     set imagen_url = coalesce(x.imagen_url, p.imagen_url),
         imagen_fuente = case when x.imagen_url is not null then 'Open Food Facts (CC BY-SA)' else p.imagen_fuente end,
         imagen_revisada_at = now()
    from jsonb_to_recordset(p_datos) as x(producto_id integer, imagen_url text)
   where p.id = x.producto_id
     and (x.imagen_url is null or x.imagen_url ~ '^https://(images|static)\.openfoodfacts\.org/');
  get diagnostics v = row_count;
  update public.fuentes_datos set ultima_actualizacion = now(), estado = 'activa' where id = 'open_food_facts';
  return v;
end;
$$;

-- ---------------------------------------------------------------------
-- Feeds autorizados de comercios / tiendas online -> precios_online
-- p_items: [{"sku","titulo","marca","modelo","url","imagen_url","precio","precio_original",
--            "cuotas","envio","disponibilidad","ean"}]  (precios en centavos)
-- ---------------------------------------------------------------------
create or replace function ingesta.reemplazar_online(p_fuente text, p_comercio text, p_items jsonb)
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
  v_comercio integer;
  v integer;
begin
  if not exists (select 1 from public.fuentes_datos f where f.id = p_fuente) then
    raise exception 'Fuente desconocida: %', p_fuente;
  end if;
  insert into public.comercios (fuente_id, id_comercio_ext, id_bandera_ext, nombre, tipo, actualizado)
  values (p_fuente, p_fuente, '1', p_comercio, 'online', current_date)
  on conflict (fuente_id, id_comercio_ext, id_bandera_ext) do update set nombre = excluded.nombre, actualizado = current_date
  returning id into v_comercio;

  delete from public.precios_online where fuente_id = p_fuente;
  insert into public.precios_online (fuente_id, comercio_id, producto_id, sku, titulo, marca, modelo, url,
                                     imagen_url, precio, precio_original, cuotas, envio, disponibilidad, actualizado)
  select distinct on (x.sku)
         p_fuente, v_comercio, p.id, x.sku, left(x.titulo, 300), x.marca, x.modelo, x.url, x.imagen_url,
         x.precio, x.precio_original, x.cuotas, x.envio, x.disponibilidad, now()
    from jsonb_to_recordset(p_items) as x(sku text, titulo text, marca text, modelo text, url text, imagen_url text,
                                          precio integer, precio_original integer, cuotas text, envio text,
                                          disponibilidad text, ean text)
    left join public.productos p on p.ean = x.ean
   where x.sku is not null and x.titulo is not null and x.precio > 0
     and (x.url is null or x.url ~ '^https://')
   order by x.sku;
  get diagnostics v = row_count;
  update public.fuentes_datos
     set estado = 'activa', ultima_actualizacion = now(), fecha_datos = current_date, registros = v, mensaje = null
   where id = p_fuente;
  return v;
end;
$$;

-- ---------------------------------------------------------------------
-- Rol de carga (la contraseña se define fuera del repositorio)
-- ---------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_catalog.pg_roles where rolname = 'sepa_ingestor') then
    create role sepa_ingestor with login noinherit nocreatedb nocreaterole;
  end if;
end
$$;

revoke execute on all functions in schema ingesta from public;
grant usage on schema ingesta to sepa_ingestor;
grant select, insert, delete, truncate on
  ingesta.stg_comercios, ingesta.stg_sucursales, ingesta.stg_productos, ingesta.stg_promociones,
  ingesta.stg_precios, ingesta.stg_precios_cadena, ingesta.stg_precios_nacional, ingesta.stg_historial
  to sepa_ingestor;
grant execute on function ingesta.aplicar_snapshot(date, text[]) to sepa_ingestor;
grant execute on function ingesta.registrar_error(text, date, text) to sepa_ingestor;
grant execute on function ingesta.tamano_base_mb() to sepa_ingestor;
grant execute on function ingesta.productos_sin_imagen(integer) to sepa_ingestor;
grant execute on function ingesta.guardar_imagenes(jsonb) to sepa_ingestor;
grant execute on function ingesta.reemplazar_online(text, text, jsonb) to sepa_ingestor;
alter role sepa_ingestor set statement_timeout = '25min';
