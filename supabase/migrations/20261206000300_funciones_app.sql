-- =====================================================================
-- Funciones que consume la app (PostgREST /rpc). Todas con search_path vacío.
-- =====================================================================

-- Destacados del radar (calculados una vez por día en la ingesta)
create table public.destacados (
  seccion text not null,
  posicion integer not null,
  producto_id integer not null references public.productos(id) on delete cascade,
  valor_actual integer,
  valor_anterior integer,
  variacion_pct numeric(6, 1),
  comercio_id integer references public.comercios(id) on delete set null,
  fecha date not null,
  primary key (seccion, posicion)
);
alter table public.destacados enable row level security;
create policy "lectura publica" on public.destacados for select to anon, authenticated using (true);
revoke insert, update, delete, truncate on public.destacados from anon, authenticated;

-- Precio "típico" del mercado (mediana de los últimos 30 días) para detectar ofertas reales
alter table public.precios_nacional add column precio_referencia integer;

-- Vista resumida de productos con su mejor precio nacional
create view public.productos_resumen with (security_invoker = true) as
select p.id as producto_id, p.ean, p.nombre, p.marca, p.presentacion, p.categoria_id, p.imagen_url,
       n.precio_min, n.precio_mediana, n.precio_max, n.n_comercios, n.n_sucursales, n.n_promos,
       n.fecha, cm.nombre as comercio_min
  from public.productos p
  left join public.precios_nacional n on n.producto_id = p.id
  left join public.comercios cm on cm.id = n.comercio_id_min;

-- Pesos con formato argentino: $ 1.234,50
create or replace function public.formatear_pesos(p_centavos integer)
returns text
language sql immutable parallel safe
set search_path = ''
as $$
  select '$ ' || replace(replace(replace(
           to_char(p_centavos / 100.0, 'FM999,999,999,990.00'), ',', '#'), '.', ','), '#', '.')
$$;

-- Sucursales dentro de un radio (prefiltro por caja + haversine)
create or replace function public.sucursales_en_radio(
  p_lat double precision, p_lng double precision, p_radio_km double precision)
returns table (sucursal_id integer, distancia_km double precision)
language sql stable parallel safe
set search_path = ''
as $$
  select s.id, public.distancia_km(p_lat, p_lng, s.lat, s.lng)
    from public.sucursales s
   where p_lat is not null and p_lng is not null
     and s.activa and s.lat is not null and s.lng is not null
     and s.lat between p_lat - p_radio_km / 111.0 and p_lat + p_radio_km / 111.0
     and s.lng between p_lng - p_radio_km / (111.0 * greatest(cos(radians(p_lat)), 0.05))
                   and p_lng + p_radio_km / (111.0 * greatest(cos(radians(p_lat)), 0.05))
     and public.distancia_km(p_lat, p_lng, s.lat, s.lng) <= p_radio_km
$$;

-- Estado de los datos y fuentes (pantalla "Fuentes de datos")
create or replace function public.estado_datos()
returns jsonb
language sql stable security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'fecha_datos', (select f.fecha_datos from public.fuentes_datos f where f.id = 'sepa'),
    'ultima_actualizacion', (select f.ultima_actualizacion from public.fuentes_datos f where f.id = 'sepa'),
    'provincias_detalle', coalesce((select c.valor from public.config c where c.clave = 'provincias_detalle'), '[]'::jsonb),
    'productos', (select count(*) from public.precios_nacional),
    'sucursales', (select count(*) from public.sucursales s where s.activa),
    'sucursales_detalle', (select count(*) from public.sucursales s where s.activa and s.detalle),
    'comercios', (select count(*) from public.comercios c where c.fuente_id = 'sepa'),
    'fuentes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', f.id, 'nombre', f.nombre, 'tipo', f.tipo, 'url', f.url, 'licencia', f.licencia,
               'estado', f.estado, 'descripcion', f.descripcion, 'ultima_actualizacion', f.ultima_actualizacion,
               'fecha_datos', f.fecha_datos, 'registros', f.registros) order by f.orden, f.id)
        from public.fuentes_datos f), '[]'::jsonb)
  )
$$;

-- ---------------------------------------------------------------------
-- Buscador de productos
-- ---------------------------------------------------------------------
create or replace function public.buscar_productos(
  p_q text default null,
  p_categoria smallint default null,
  p_lat double precision default null,
  p_lng double precision default null,
  p_radio_km double precision default 10,
  p_orden text default 'relevancia',
  p_limite integer default 30,
  p_offset integer default 0)
returns table (
  producto_id integer, ean text, nombre text, marca text, presentacion text,
  categoria_id smallint, imagen_url text,
  precio_min integer, precio_mediana integer, precio_max integer,
  n_comercios integer, n_sucursales integer, n_promos integer,
  comercio_min text, fecha date,
  cerca_precio integer, cerca_comercio text, cerca_sucursal_id integer,
  cerca_distancia_km double precision, cerca_ofertas integer, cerca_estimado boolean,
  relevancia real)
language plpgsql stable
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(public.normalizar_texto(p_q)), '');
  v_ean text;
  v_patrones text[];
begin
  if v_q is not null and v_q ~ '^[0-9]{8,14}$' then
    v_ean := case when length(v_q) = 12 then '0' || v_q else v_q end;
  elsif v_q is not null then
    select array_agg('%' || t || '%') into v_patrones
      from unnest(regexp_split_to_array(v_q, '\s+')) as t
     where length(t) >= 2;
  end if;

  return query
  with cand as (
    select p.id, p.ean, p.nombre, p.marca, p.presentacion, p.categoria_id, p.imagen_url,
           n.precio_min, n.precio_mediana, n.precio_max, n.n_comercios, n.n_sucursales, n.n_promos,
           n.comercio_id_min, n.fecha,
           (case when v_q is null or v_ean is not null then 1.0
                 else extensions.similarity(p.busqueda, v_q) end)::real as sim
      from public.productos p
      join public.precios_nacional n on n.producto_id = p.id
     where (v_ean is null or p.ean = v_ean)
       and (v_patrones is null or p.busqueda ilike all (v_patrones))
       and (p_categoria is null or p.categoria_id = p_categoria)
     order by sim desc, n.n_sucursales desc
     limit 300
  ),
  cerca as (
    select r.sucursal_id, r.distancia_km, s.comercio_id, s.detalle
      from public.sucursales_en_radio(p_lat, p_lng, coalesce(p_radio_km, 10)) r
      join public.sucursales s on s.id = r.sucursal_id
  ),
  cerca_detalle as (
    select ce.* from cerca ce where ce.detalle
  ),
  cerca_cadena as (
    select distinct on (ce.comercio_id) ce.* from cerca ce where not ce.detalle
     order by ce.comercio_id, ce.distancia_km
  ),
  res as (
    select c.*, cm.nombre as comercio_min_nombre,
           b.precio as b_precio, b.comercio as b_comercio, b.sucursal_id as b_sucursal,
           b.distancia_km as b_dist, b.ofertas as b_ofertas, b.estimado as b_estimado
      from cand c
      left join public.comercios cm on cm.id = c.comercio_id_min
      left join lateral (
        select o.precio, o.comercio, o.sucursal_id, o.distancia_km, o.estimado,
               (count(*) over ())::integer as ofertas
          from (
            select pr.precio_efectivo as precio, com.nombre as comercio, cd.sucursal_id,
                   cd.distancia_km, false as estimado
              from cerca_detalle cd
              join public.precios pr on pr.sucursal_id = cd.sucursal_id and pr.producto_id = c.id
              join public.comercios com on com.id = cd.comercio_id
            union all
            select pc.precio_min, com.nombre, cc.sucursal_id, cc.distancia_km, true
              from cerca_cadena cc
              join public.precios_cadena pc on pc.comercio_id = cc.comercio_id and pc.producto_id = c.id
              join public.comercios com on com.id = cc.comercio_id
          ) o
         order by o.precio, o.distancia_km
         limit 1
      ) b on true
  )
  select r.id, r.ean, r.nombre, r.marca, r.presentacion, r.categoria_id, r.imagen_url,
         r.precio_min, r.precio_mediana, r.precio_max, r.n_comercios, r.n_sucursales, r.n_promos,
         r.comercio_min_nombre, r.fecha,
         r.b_precio, r.b_comercio, r.b_sucursal, r.b_dist, r.b_ofertas, r.b_estimado, r.sim
    from res r
   order by
     case when p_orden = 'precio' then coalesce(r.b_precio, r.precio_min) end asc nulls last,
     case when p_orden = 'cercania' then r.b_dist end asc nulls last,
     r.sim desc, r.n_sucursales desc, r.id
   limit least(greatest(coalesce(p_limite, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- Producto por código de barras (EAN-8/13, UPC-A)
create or replace function public.producto_por_ean(p_ean text)
returns table (producto_id integer, ean text, nombre text, marca text, presentacion text,
               imagen_url text, tiene_precios boolean)
language sql stable
set search_path = ''
as $$
  with e as (select regexp_replace(coalesce(p_ean, ''), '[^0-9]', '', 'g') as v)
  select p.id, p.ean, p.nombre, p.marca, p.presentacion, p.imagen_url,
         exists (select 1 from public.precios_nacional n where n.producto_id = p.id)
    from public.productos p, e
   where p.ean = case when length(e.v) = 12 then '0' || e.v else e.v end
   limit 1
$$;

-- Ficha de producto
create or replace function public.producto_detalle(p_producto_id integer)
returns jsonb
language sql stable
set search_path = ''
as $$
  select jsonb_build_object(
    'producto', to_jsonb(p) - 'busqueda',
    'categoria', (select to_jsonb(c) from public.categorias c where c.id = p.categoria_id),
    'nacional', (select to_jsonb(n) || jsonb_build_object('comercio_min', cm.nombre)
                   from public.precios_nacional n
                   left join public.comercios cm on cm.id = n.comercio_id_min
                  where n.producto_id = p.id),
    'online', coalesce((select jsonb_agg(to_jsonb(o) || jsonb_build_object('fuente', f.nombre) order by o.precio)
                          from public.precios_online o
                          join public.fuentes_datos f on f.id = o.fuente_id
                         where o.producto_id = p.id), '[]'::jsonb)
  )
  from public.productos p
  where p.id = p_producto_id
$$;

-- Precios en comercios cercanos con cálculo por cantidad y promociones
create or replace function public.precios_cercanos(
  p_producto_id integer,
  p_lat double precision default null,
  p_lng double precision default null,
  p_radio_km double precision default 10,
  p_cantidad integer default 1,
  p_condicionales boolean default false,
  p_limite integer default 60)
returns table (
  sucursal_id integer, comercio_id integer, comercio text, sucursal text,
  direccion text, localidad text, provincia text, lat double precision, lng double precision,
  distancia_km double precision, horarios jsonb,
  precio_lista integer, precio_efectivo integer,
  precio_promo integer, promo_leyenda text, promo_tipo text, promo_minimo smallint, promo_condicion text,
  precio_promo2 integer, promo2_leyenda text, promo2_tipo text, promo2_minimo smallint, promo2_condicion text,
  total bigint, ahorro bigint, estimado boolean,
  precio_min_cadena integer, precio_max_cadena integer, n_sucursales_cadena integer, fecha date)
language sql stable
set search_path = ''
as $$
  with cerca as (
    select r.sucursal_id as suc_id, r.distancia_km, s.comercio_id, s.detalle
      from public.sucursales_en_radio(p_lat, p_lng, coalesce(p_radio_km, 10)) r
      join public.sucursales s on s.id = r.sucursal_id
  ),
  detalle as (
    select ce.suc_id, ce.comercio_id, ce.distancia_km, pr.precio_lista, pr.precio_efectivo,
           pr.precio_promo, pr.promo_id, pr.precio_promo2, pr.promo2_id, pr.fecha, false as estimado,
           null::integer as pmin, null::integer as pmax, null::integer as nsuc
      from cerca ce
      join public.precios pr on pr.sucursal_id = ce.suc_id and pr.producto_id = p_producto_id
     where ce.detalle
  ),
  cadena as (
    select distinct on (ce.comercio_id)
           ce.suc_id, ce.comercio_id, ce.distancia_km, pc.precio_mediana as precio_lista,
           pc.precio_min as precio_efectivo, pc.promo_min as precio_promo, pc.promo_id,
           null::integer as precio_promo2, null::integer as promo2_id, pc.fecha, true as estimado,
           pc.precio_min as pmin, pc.precio_max as pmax, pc.n_sucursales as nsuc
      from cerca ce
      join public.precios_cadena pc on pc.comercio_id = ce.comercio_id and pc.producto_id = p_producto_id
     where not ce.detalle
     order by ce.comercio_id, ce.distancia_km
  ),
  todo as (
    select * from detalle
    union all
    select * from cadena
  )
  select s.id, s.comercio_id, cm.nombre, s.nombre, s.direccion, s.localidad, s.provincia, s.lat, s.lng,
         t.distancia_km, s.horarios,
         t.precio_lista, t.precio_efectivo,
         t.precio_promo, p1.leyenda, p1.tipo, p1.cantidad_minima, p1.condicion,
         t.precio_promo2, p2.leyenda, p2.tipo, p2.cantidad_minima, p2.condicion,
         x.total,
         t.precio_lista::bigint * greatest(coalesce(p_cantidad, 1), 1) - x.total,
         t.estimado, t.pmin, t.pmax, t.nsuc, t.fecha
    from todo t
    join public.sucursales s on s.id = t.suc_id
    join public.comercios cm on cm.id = t.comercio_id
    left join public.promociones p1 on p1.id = t.promo_id
    left join public.promociones p2 on p2.id = t.promo2_id
    cross join lateral (
      select least(
        public.calcular_total(t.precio_lista, t.precio_promo, p1.tipo, p1.cantidad_minima,
                              greatest(coalesce(p_cantidad, 1), 1), p_condicionales),
        public.calcular_total(t.precio_lista, t.precio_promo2, p2.tipo, p2.cantidad_minima,
                              greatest(coalesce(p_cantidad, 1), 1), p_condicionales)
      ) as total
    ) x
   order by x.total, t.distancia_km
   limit least(greatest(coalesce(p_limite, 60), 1), 200)
$$;

-- Precios por cadena a nivel nacional (con cálculo por cantidad)
create or replace function public.precios_por_cadena(
  p_producto_id integer, p_cantidad integer default 1, p_condicionales boolean default false)
returns table (
  comercio_id integer, comercio text, comercio_tipo text,
  precio_min integer, precio_mediana integer, precio_max integer,
  promo_min integer, promo_leyenda text, promo_tipo text, promo_minimo smallint, promo_condicion text,
  n_sucursales integer, total bigint, fecha date)
language sql stable
set search_path = ''
as $$
  select cm.id, cm.nombre, cm.tipo, pc.precio_min, pc.precio_mediana, pc.precio_max,
         pc.promo_min, pm.leyenda, pm.tipo, pm.cantidad_minima, pm.condicion, pc.n_sucursales,
         public.calcular_total(pc.precio_mediana, pc.promo_min, pm.tipo, pm.cantidad_minima,
                               greatest(coalesce(p_cantidad, 1), 1), p_condicionales),
         pc.fecha
    from public.precios_cadena pc
    join public.comercios cm on cm.id = pc.comercio_id
    left join public.promociones pm on pm.id = pc.promo_id
   where pc.producto_id = p_producto_id
   order by 13, pc.precio_min
$$;

-- Mejor precio disponible (cerca si hay ubicación; si no, nacional)
create or replace function public.mejor_precio_para(
  p_producto_id integer, p_lat double precision, p_lng double precision, p_radio_km double precision)
returns table (precio integer, comercio text, sucursal_id integer, distancia_km double precision, estimado boolean)
language sql stable
set search_path = ''
as $$
  select x.precio, x.comercio, x.sucursal_id, x.distancia_km, x.estimado
    from (
      select pc.total::integer as precio, pc.comercio, pc.sucursal_id, pc.distancia_km, pc.estimado, 1 as prio
        from public.precios_cercanos(p_producto_id, p_lat, p_lng, coalesce(p_radio_km, 10), 1, false, 1) pc
       where p_lat is not null and p_lng is not null
      union all
      select n.precio_min, cm.nombre, n.sucursal_id_min, null::double precision, false, 2
        from public.precios_nacional n
        left join public.comercios cm on cm.id = n.comercio_id_min
       where n.producto_id = p_producto_id
    ) x
   order by x.prio, x.precio
   limit 1
$$;

-- Historial de precios (un punto por cambio)
create or replace function public.historial_producto(
  p_producto_id integer, p_ambito text default 'AR', p_dias integer default 180)
returns table (fecha date, precio_min integer, precio_mediana integer, precio_max integer)
language sql stable
set search_path = ''
as $$
  select q.fecha, q.precio_min, q.precio_mediana, q.precio_max
    from (
      select h.fecha, h.precio_min, h.precio_mediana, h.precio_max
        from public.historial_precios h
       where h.producto_id = p_producto_id and h.ambito = coalesce(p_ambito, 'AR')
         and h.fecha >= current_date - least(greatest(coalesce(p_dias, 180), 7), 730)
      union
      select prev.fecha, prev.precio_min, prev.precio_mediana, prev.precio_max
        from (
          select h.fecha, h.precio_min, h.precio_mediana, h.precio_max
            from public.historial_precios h
           where h.producto_id = p_producto_id and h.ambito = coalesce(p_ambito, 'AR')
             and h.fecha < current_date - least(greatest(coalesce(p_dias, 180), 7), 730)
           order by h.fecha desc
           limit 1
        ) prev
    ) q
   order by q.fecha
$$;

-- Sucursales cercanas (mapa)
create or replace function public.sucursales_cercanas(
  p_lat double precision, p_lng double precision, p_radio_km double precision default 10,
  p_comercio_id integer default null, p_limite integer default 300)
returns table (
  sucursal_id integer, comercio_id integer, comercio text, comercio_tipo text, nombre text, tipo text,
  direccion text, barrio text, localidad text, provincia text, lat double precision, lng double precision,
  distancia_km double precision, horarios jsonb, detalle boolean, actualizado date)
language sql stable
set search_path = ''
as $$
  select s.id, s.comercio_id, cm.nombre, cm.tipo, s.nombre, s.tipo, s.direccion, s.barrio, s.localidad,
         s.provincia, s.lat, s.lng, r.distancia_km, s.horarios, s.detalle, s.actualizado
    from public.sucursales_en_radio(p_lat, p_lng, coalesce(p_radio_km, 10)) r
    join public.sucursales s on s.id = r.sucursal_id
    join public.comercios cm on cm.id = s.comercio_id
   where p_comercio_id is null or s.comercio_id = p_comercio_id
   order by r.distancia_km
   limit least(greatest(coalesce(p_limite, 300), 1), 1000)
$$;

-- Ofertas de una sucursal (o de su cadena si no hay detalle)
create or replace function public.sucursal_ofertas(p_sucursal_id integer, p_limite integer default 30)
returns table (
  producto_id integer, nombre text, marca text, presentacion text, imagen_url text,
  precio_lista integer, precio_promo integer, descuento_pct numeric,
  leyenda text, tipo text, cantidad_minima smallint, condicion text, estimado boolean)
language sql stable
set search_path = ''
as $$
  select p.id, p.nombre, p.marca, p.presentacion, p.imagen_url, x.lista, x.promo,
         round(100.0 * (x.lista - x.promo) / nullif(x.lista, 0), 1),
         pm.leyenda, pm.tipo, pm.cantidad_minima, pm.condicion, x.estimado
    from (
      select pr.producto_id, pr.precio_lista as lista, pr.precio_promo as promo, pr.promo_id, false as estimado
        from public.precios pr
        join public.sucursales s on s.id = pr.sucursal_id
       where pr.sucursal_id = p_sucursal_id and s.detalle and pr.precio_promo is not null
      union all
      select pc.producto_id, pc.precio_mediana, pc.promo_min, pc.promo_id, true
        from public.precios_cadena pc
        join public.sucursales s on s.comercio_id = pc.comercio_id
       where s.id = p_sucursal_id and not s.detalle and pc.promo_min is not null
    ) x
    join public.productos p on p.id = x.producto_id
    left join public.promociones pm on pm.id = x.promo_id
   order by (x.lista - x.promo)::numeric / nullif(x.lista, 0) desc nulls last
   limit least(greatest(coalesce(p_limite, 30), 1), 100)
$$;

-- ---------------------------------------------------------------------
-- Buscador de ofertas
-- ---------------------------------------------------------------------
create or replace function public.buscar_ofertas(
  p_q text default null,
  p_categoria smallint default null,
  p_comercio_id integer default null,
  p_lat double precision default null,
  p_lng double precision default null,
  p_radio_km double precision default 10,
  p_descuento_min numeric default 0,
  p_tipo text default null,
  p_solo_reales boolean default false,
  p_condicionales boolean default true,
  p_orden text default 'descuento',
  p_limite integer default 40,
  p_offset integer default 0)
returns table (
  producto_id integer, ean text, nombre text, marca text, presentacion text, imagen_url text,
  categoria_id smallint, comercio_id integer, comercio text, sucursal_id integer, sucursal text,
  localidad text, distancia_km double precision, n_sucursales integer,
  precio_lista integer, precio_promo integer, descuento_pct numeric,
  leyenda text, tipo text, cantidad_minima smallint, condicion text,
  precio_referencia integer, es_real boolean, estimado boolean, fecha date)
language plpgsql stable
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_q text := nullif(btrim(public.normalizar_texto(p_q)), '');
  v_patrones text[];
  v_con_ubicacion boolean := p_lat is not null and p_lng is not null;
begin
  if v_q is not null then
    select array_agg('%' || t || '%') into v_patrones
      from unnest(regexp_split_to_array(v_q, '\s+')) as t
     where length(t) >= 2;
  end if;

  return query
  with cerca as (
    select r.sucursal_id, r.distancia_km, s.comercio_id, s.detalle, s.nombre as suc_nombre, s.localidad
      from public.sucursales_en_radio(p_lat, p_lng, coalesce(p_radio_km, 10)) r
      join public.sucursales s on s.id = r.sucursal_id
     where p_comercio_id is null or s.comercio_id = p_comercio_id
  ),
  cadena_cerca as (
    select distinct on (ce.comercio_id) ce.*
      from cerca ce
     where not ce.detalle
     order by ce.comercio_id, ce.distancia_km
  ),
  base as (
    (select distinct on (pr.producto_id, ce.comercio_id, pr.precio_promo)
            pr.producto_id, ce.comercio_id, ce.sucursal_id, ce.suc_nombre, ce.localidad, ce.distancia_km,
            (count(*) over (partition by pr.producto_id, ce.comercio_id, pr.precio_promo))::integer as n_suc,
            pr.precio_lista, pr.precio_promo, pr.promo_id, false as estimado, pr.fecha
       from cerca ce
       join public.precios pr on pr.sucursal_id = ce.sucursal_id and pr.precio_promo is not null
      where ce.detalle
      order by pr.producto_id, ce.comercio_id, pr.precio_promo, ce.distancia_km)
    union all
    (select pc.producto_id, cc.comercio_id, cc.sucursal_id, cc.suc_nombre, cc.localidad, cc.distancia_km,
            pc.n_sucursales, pc.precio_mediana, pc.promo_min, pc.promo_id, true, pc.fecha
       from cadena_cerca cc
       join public.precios_cadena pc on pc.comercio_id = cc.comercio_id and pc.promo_min is not null)
    union all
    (select pc.producto_id, pc.comercio_id, null::integer, null::text, null::text, null::double precision,
            pc.n_sucursales, pc.precio_mediana, pc.promo_min, pc.promo_id, true, pc.fecha
       from public.precios_cadena pc
      where not v_con_ubicacion and pc.promo_min is not null
        and (p_comercio_id is null or pc.comercio_id = p_comercio_id))
  ),
  enriquecido as (
    select b.*, p.ean, p.nombre, p.marca, p.presentacion, p.imagen_url, p.categoria_id,
           cm.nombre as comercio_nombre, pm.leyenda, pm.tipo, pm.cantidad_minima, pm.condicion,
           round(100.0 * (b.precio_lista - b.precio_promo) / nullif(b.precio_lista, 0), 1) as dto,
           coalesce(n.precio_referencia, n.precio_mediana, b.precio_lista) as ref
      from base b
      join public.productos p on p.id = b.producto_id
      join public.comercios cm on cm.id = b.comercio_id
      left join public.promociones pm on pm.id = b.promo_id
      left join public.precios_nacional n on n.producto_id = b.producto_id
     where (v_patrones is null or p.busqueda ilike all (v_patrones))
       and (p_categoria is null or p.categoria_id = p_categoria)
       and (p_tipo is null or pm.tipo = p_tipo)
       and (coalesce(p_condicionales, true) or coalesce(pm.tipo, 'directo') <> 'condicional')
  )
  select e.producto_id, e.ean, e.nombre, e.marca, e.presentacion, e.imagen_url, e.categoria_id,
         e.comercio_id, e.comercio_nombre, e.sucursal_id, e.suc_nombre, e.localidad, e.distancia_km, e.n_suc,
         e.precio_lista, e.precio_promo, e.dto, e.leyenda, e.tipo, e.cantidad_minima, e.condicion,
         e.ref, (e.precio_promo < e.ref * 0.97), e.estimado, e.fecha
    from enriquecido e
   where e.dto >= coalesce(p_descuento_min, 0)
     and (not coalesce(p_solo_reales, false) or e.precio_promo < e.ref * 0.97)
   order by
     case when p_orden = 'precio' then e.precio_promo end asc nulls last,
     case when p_orden = 'cercania' then e.distancia_km end asc nulls last,
     case when p_orden = 'ahorro' then e.precio_lista - e.precio_promo end desc nulls last,
     e.dto desc, e.producto_id
   limit least(greatest(coalesce(p_limite, 40), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- ---------------------------------------------------------------------
-- Comparador de canasta
-- p_items: [{"producto_id": 123, "cantidad": 2}, ...]
-- ---------------------------------------------------------------------
create or replace function public.comparar_canasta(
  p_items jsonb,
  p_lat double precision default null,
  p_lng double precision default null,
  p_radio_km double precision default 10,
  p_condicionales boolean default false,
  p_limite integer default 30)
returns jsonb
language sql stable
set search_path = ''
as $$
  with items as (
    select (e->>'producto_id')::integer as producto_id,
           greatest(coalesce((e->>'cantidad')::integer, 1), 1) as cantidad
      from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) e
     where (e->>'producto_id') is not null
     limit 200
  ),
  cerca as (
    select r.sucursal_id, r.distancia_km, s.comercio_id, s.detalle
      from public.sucursales_en_radio(p_lat, p_lng, coalesce(p_radio_km, 10)) r
      join public.sucursales s on s.id = r.sucursal_id
  ),
  lugares as (
    select ce.sucursal_id, ce.comercio_id, ce.distancia_km, false as estimado
      from cerca ce where ce.detalle
    union all
    (select distinct on (ce.comercio_id) ce.sucursal_id, ce.comercio_id, ce.distancia_km, true
       from cerca ce where not ce.detalle
      order by ce.comercio_id, ce.distancia_km)
    union all
    select null::integer, c.id, null::double precision, true
      from public.comercios c
     where (p_lat is null or p_lng is null) and c.fuente_id = 'sepa'
  ),
  precios_lugar as (
    select l.sucursal_id, l.comercio_id, l.distancia_km, l.estimado, i.producto_id, i.cantidad,
           coalesce(pr.precio_lista, pc.precio_mediana) as precio_lista,
           coalesce(pr.precio_promo, pc.promo_min) as precio_promo,
           coalesce(pr.promo_id, pc.promo_id) as promo_id,
           pr.precio_promo2, pr.promo2_id
      from lugares l
      cross join items i
      left join public.precios pr
        on not l.estimado and pr.sucursal_id = l.sucursal_id and pr.producto_id = i.producto_id
      left join public.precios_cadena pc
        on l.estimado and pc.comercio_id = l.comercio_id and pc.producto_id = i.producto_id
  ),
  calc as (
    select pl.*, p1.leyenda,
           case when pl.precio_lista is null then null else least(
             public.calcular_total(pl.precio_lista, pl.precio_promo, p1.tipo, p1.cantidad_minima, pl.cantidad, p_condicionales),
             public.calcular_total(pl.precio_lista, pl.precio_promo2, p2.tipo, p2.cantidad_minima, pl.cantidad, p_condicionales)
           ) end as total
      from precios_lugar pl
      left join public.promociones p1 on p1.id = pl.promo_id
      left join public.promociones p2 on p2.id = pl.promo2_id
  ),
  por_lugar as (
    select c.sucursal_id, c.comercio_id, c.distancia_km, c.estimado,
           sum(c.total)::bigint as total,
           count(c.total)::integer as encontrados,
           coalesce(jsonb_agg(c.producto_id) filter (where c.total is null), '[]'::jsonb) as faltantes,
           jsonb_agg(jsonb_build_object(
             'producto_id', c.producto_id, 'cantidad', c.cantidad, 'precio_lista', c.precio_lista,
             'precio_promo', c.precio_promo, 'leyenda', c.leyenda, 'total', c.total)
             order by c.producto_id) as detalle
      from calc c
     group by c.sucursal_id, c.comercio_id, c.distancia_km, c.estimado
    having count(c.total) > 0
  ),
  n as (select count(*)::integer as n_items from items),
  ranking as (
    select pl.sucursal_id, pl.comercio_id, pl.distancia_km, pl.estimado, pl.total, pl.encontrados,
           pl.faltantes, pl.detalle, (pl.encontrados = n.n_items) as completa,
           cm.nombre as comercio, s.nombre as sucursal, s.direccion, s.localidad, s.lat, s.lng
      from por_lugar pl
      cross join n
      join public.comercios cm on cm.id = pl.comercio_id
      left join public.sucursales s on s.id = pl.sucursal_id
  ),
  mejor_item as (
    select c.producto_id, min(c.total) as total
      from calc c
     where c.total is not null
     group by c.producto_id
  )
  select jsonb_build_object(
    'items', (select n_items from n),
    'resultados', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.completa desc, r.encontrados desc, r.total, r.distancia_km nulls last)
        from (select * from ranking
               order by completa desc, encontrados desc, total, distancia_km nulls last
               limit least(greatest(coalesce(p_limite, 30), 1), 100)) r
    ), '[]'::jsonb),
    'mejor_combinacion', jsonb_build_object(
      'total', (select sum(total) from mejor_item),
      'items_con_precio', (select count(*) from mejor_item)),
    'total_min_completa', (select min(total) from ranking where completa),
    'total_max_completa', (select max(total) from ranking where completa)
  )
$$;

-- ---------------------------------------------------------------------
-- Radar: destacados del día + oportunidades cercanas
-- ---------------------------------------------------------------------
create or replace function public.radar_oportunidades(
  p_lat double precision default null,
  p_lng double precision default null,
  p_radio_km double precision default 10,
  p_limite integer default 10)
returns jsonb
language sql stable
set search_path = ''
as $$
  select jsonb_build_object(
    'fecha', (select f.fecha_datos from public.fuentes_datos f where f.id = 'sepa'),
    'secciones', coalesce((
      select jsonb_object_agg(sec.seccion, sec.items)
        from (
          select d.seccion,
                 jsonb_agg(jsonb_build_object(
                   'producto_id', p.id, 'ean', p.ean, 'nombre', p.nombre, 'marca', p.marca,
                   'presentacion', p.presentacion, 'imagen_url', p.imagen_url,
                   'valor_actual', d.valor_actual, 'valor_anterior', d.valor_anterior,
                   'variacion_pct', d.variacion_pct, 'comercio', cm.nombre, 'fecha', d.fecha)
                   order by d.posicion) as items
            from public.destacados d
            join public.productos p on p.id = d.producto_id
            left join public.comercios cm on cm.id = d.comercio_id
           where d.posicion <= least(greatest(coalesce(p_limite, 10), 1), 40)
           group by d.seccion
        ) sec
    ), '{}'::jsonb),
    'cerca', case when p_lat is null or p_lng is null then '[]'::jsonb else coalesce((
      select jsonb_agg(to_jsonb(o))
        from public.buscar_ofertas(null, null, null, p_lat, p_lng, p_radio_km, 10, null, true, false,
                                   'descuento', least(greatest(coalesce(p_limite, 10), 1), 40), 0) o
    ), '[]'::jsonb) end
  )
$$;

-- ---------------------------------------------------------------------
-- Alertas del usuario con su estado actual
-- ---------------------------------------------------------------------
create or replace function public.alertas_estado()
returns table (
  alerta_id uuid, producto_id integer, nombre text, marca text, presentacion text, imagen_url text,
  tipo text, precio_objetivo integer, porcentaje numeric, activa boolean, creado timestamptz,
  precio_actual integer, comercio text, distancia_km double precision, cumplida boolean)
language sql stable
set search_path = ''
as $$
  select a.id, a.producto_id, p.nombre, p.marca, p.presentacion, p.imagen_url, a.tipo,
         a.precio_objetivo, a.porcentaje, a.activa, a.creado,
         m.precio, m.comercio, m.distancia_km,
         case
           when m.precio is null then false
           when a.tipo = 'precio_objetivo' then m.precio <= a.precio_objetivo
           when a.tipo = 'baja' then a.ultimo_precio is not null
                and m.precio <= a.ultimo_precio * (1 - coalesce(a.porcentaje, 10) / 100.0)
           when a.tipo = 'minimo_historico' then m.precio < coalesce((
                select min(h.precio_min) from public.historial_precios h
                 where h.producto_id = a.producto_id and h.ambito = 'AR'
                   and h.fecha >= current_date - 90 and h.fecha < current_date), 0)
           else false
         end
    from public.alertas a
    join public.productos p on p.id = a.producto_id
    left join lateral public.mejor_precio_para(a.producto_id, a.lat, a.lng, a.radio_km) m on true
   where a.user_id = (select auth.uid())
   order by a.creado desc
$$;

-- Registrar el token push del dispositivo
create or replace function public.registrar_dispositivo(p_token text, p_plataforma text)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Se necesita una sesión para registrar el dispositivo';
  end if;
  if p_plataforma not in ('android', 'ios', 'web') then
    raise exception 'Plataforma inválida';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'Token inválido';
  end if;
  insert into public.dispositivos (user_id, token, plataforma, actualizado)
  values ((select auth.uid()), p_token, p_plataforma, now())
  on conflict (token) do update
     set user_id = excluded.user_id, plataforma = excluded.plataforma, actualizado = now();
end;
$$;

revoke execute on function public.registrar_dispositivo(text, text) from public, anon;
grant execute on function public.registrar_dispositivo(text, text) to authenticated;
revoke execute on function public.alertas_estado() from public, anon;
grant execute on function public.alertas_estado() to authenticated;
revoke execute on function public.crear_perfil_usuario() from public, anon, authenticated;
