-- =====================================================================
-- Radar de Precios AR — Tiendas online, rubros y gangas
--
-- * public.tiendas: registro de tiendas online por rubro. Sumar una tienda
--   es insertar una fila (si usa VTEX, alcanza con el dominio).
-- * Rubros: supermercado, ropa, cosmética, perfumes, tecnología y hogar.
-- * public.ofertas_online / historial_online: ofertas que publica cada tienda
--   (las carga ingest/tiendas.py una vez por día).
-- * public.gangas: ranking diario por rubro + Top 10, con descuento REAL:
--   se compara contra el precio en otras tiendas o contra el precio anterior,
--   nunca solo contra el "antes" que anuncia la tienda.
-- =====================================================================

-- ---------------------------------------------------------------- Tiendas
-- plataforma: cómo se consulta la búsqueda pública de la tienda.
--   vtex / vtex_is (catálogo o Intelligent Search de VTEX), magento (GraphQL), shopify (search/suggest),
--   mercadolibre (API oficial con aplicación registrada), sin_api (no tiene una búsqueda pública estable).
-- ingesta: si el servidor puede leer sus ofertas una vez por día (false = solo desde el celular).
create table public.tiendas (
  id text primary key check (id ~ '^[a-z0-9_]{2,30}$'),
  nombre text not null,
  rubros text[] not null,
  plataforma text not null check (plataforma in ('vtex', 'vtex_is', 'magento', 'shopify', 'mercadolibre', 'sin_api')),
  dominio text not null,
  activa boolean not null default true,
  experimental boolean not null default false,
  ingesta boolean not null default true,
  orden smallint not null default 100,
  comercios_sepa text[],
  nota text,
  check (cardinality(rubros) > 0
     and rubros <@ array['supermercado', 'ropa', 'cosmetica', 'perfumes', 'tecnologia', 'hogar']::text[])
);
alter table public.tiendas enable row level security;
create policy "lectura publica" on public.tiendas for select to anon, authenticated using (true);

insert into public.tiendas (id, nombre, rubros, plataforma, dominio, orden, comercios_sepa, nota) values
  -- Supermercados
  ('carrefour',   'Carrefour',          '{supermercado,tecnologia,hogar,ropa}', 'vtex',    'www.carrefour.com.ar',               10, '{Hipermercado Carrefour,Express,Market,Maxi}', null),
  ('disco',       'Disco',              '{supermercado}',                       'vtex',    'www.disco.com.ar',                   11, '{Disco}', null),
  ('jumbo',       'Jumbo',              '{supermercado,hogar}',                 'vtex',    'www.jumbo.com.ar',                   12, '{Jumbo}', null),
  ('vea',         'Vea',                '{supermercado}',                       'vtex',    'www.vea.com.ar',                     13, '{Vea}', null),
  ('dia',         'Día',                '{supermercado}',                       'vtex',    'diaonline.supermercadosdia.com.ar',  14, '{Supermercados DIA}', null),
  ('changomas',   'ChangoMás',          '{supermercado,tecnologia,hogar,ropa}', 'vtex',    'www.masonline.com.ar',               15, '{Changomas,HiperChangomas,SuperChangomas}', null),
  ('cordiez',     'Cordiez',            '{supermercado}',                       'vtex',    'www.cordiez.com.ar',                 16, null, null),
  ('toledo',      'Toledo',             '{supermercado}',                       'vtex',    'www.toledodigital.com.ar',           17, '{Toledo}', null),
  ('josimar',     'Josimar',            '{supermercado}',                       'vtex',    'www.josimar.com.ar',                 18, null, null),
  ('maxiconsumo', 'Maxiconsumo',        '{supermercado}',                       'magento', 'www.maxiconsumo.com',                19, null, 'Mayorista: algunos precios son por bulto.'),
  -- Tecnología y hogar
  ('cetrogar',    'Cetrogar',           '{tecnologia,hogar}',                   'vtex',    'www.cetrogar.com.ar',                30, null, null),
  ('naldo',       'Naldo',              '{tecnologia,hogar}',                   'vtex_is', 'www.naldo.com.ar',                   31, null, null),
  ('oncity',      'On City',            '{tecnologia,hogar}',                   'vtex',    'www.oncity.com',                     32, null, null),
  ('pardo',       'Pardo',              '{tecnologia,hogar}',                   'vtex',    'www.pardo.com.ar',                   33, null, null),
  ('castillo',    'Castillo',           '{tecnologia,hogar}',                   'vtex',    'www.castillo.com.ar',                34, null, null),
  ('saturno',     'Saturno Hogar',      '{tecnologia,hogar}',                   'vtex',    'www.saturnohogar.com.ar',            35, null, null),
  ('bringeri',    'Bringeri',           '{tecnologia,hogar}',                   'vtex',    'www.bringeri.com.ar',                36, null, null),
  ('authogar',    'Authogar',           '{tecnologia,hogar}',                   'vtex',    'www.authogar.com',                   37, null, null),
  ('rodo',        'Rodó',               '{tecnologia,hogar}',                   'magento', 'www.rodo.com.ar',                    38, null, null),
  ('barbieri',    'Oscar Barbieri',     '{tecnologia,hogar}',                   'magento', 'www.oscarbarbieri.com',              39, null, null),
  ('tiomusa',     'Tío Musa',           '{tecnologia,hogar}',                   'shopify', 'www.tiomusa.com.ar',                 40, null, null),
  ('electrolux',  'Electrolux',         '{hogar}',                              'vtex',    'www.tienda.electrolux.com.ar',       41, null, 'Tienda oficial de la marca.'),
  ('easy',        'Easy',               '{hogar}',                              'vtex',    'www.easy.com.ar',                    42, null, null),
  ('blaisten',    'Blaisten',           '{hogar}',                              'vtex',    'www.blaisten.com.ar',                43, null, null),
  -- Ropa y deporte
  ('dash',        'Dash',               '{ropa}',                               'vtex',    'www.dash.com.ar',                    50, null, null),
  ('sportline',   'Sportline',          '{ropa}',                               'vtex',    'www.sportline.com.ar',               51, null, null),
  ('street47',    '47 Street',          '{ropa}',                               'vtex_is', 'www.47street.com.ar',                52, null, null),
  ('mimo',        'Mimo',               '{ropa}',                               'vtex',    'www.mimo.com.ar',                    53, null, null),
  ('topper',      'Topper',             '{ropa}',                               'vtex',    'www.topper.com.ar',                  54, null, null),
  -- Farmacias y cosmética
  ('farmacity',   'Farmacity',          '{cosmetica,perfumes}',                 'vtex',    'www.farmacity.com',                  60, '{FARMACITY}', null),
  ('simplicity',  'Simplicity',         '{cosmetica,perfumes}',                 'vtex_is', 'www.simplicity.com.ar',              61, '{SIMPLICITY}', null),
  ('farmaonline', 'Farmaonline',        '{cosmetica,perfumes}',                 'vtex_is', 'www.farmaonline.com',                62, null, null),
  ('delpueblo',   'Farmacias del Pueblo', '{cosmetica,perfumes}',               'vtex',    'www.farmaciasdelpueblo.com.ar',      63, null, null),
  ('farmaplus',   'Farmaplus',          '{cosmetica,perfumes}',                 'vtex',    'www.farmaplus.com.ar',               64, null, null),
  -- Perfumerías
  ('juleriaque',  'Juleriaque',         '{perfumes,cosmetica}',                 'vtex',    'www.juleriaque.com.ar',              70, null, null),
  ('rouge',       'Perfumerías Rouge',  '{perfumes,cosmetica}',                 'vtex',    'www.perfumeriasrouge.com',           71, null, null),
  ('beauty24',    'Beauty24',           '{perfumes,cosmetica}',                 'vtex',    'www.beauty24.com.ar',                72, null, null),
  ('pigmento',    'Pigmento',           '{perfumes,cosmetica}',                 'vtex',    'www.perfumeriaspigmento.com.ar',     73, null, null),
  ('lafranco',    'La Franco',          '{perfumes,cosmetica}',                 'vtex',    'www.lafranco.com.ar',                74, null, null),
  ('getthelook',  'Get The Look',       '{perfumes,cosmetica}',                 'vtex',    'www.getthelook.com.ar',              75, null, null);

-- Fava responde la búsqueda, pero su portada rechaza servidores: se consulta solo desde el celular.
insert into public.tiendas (id, nombre, rubros, plataforma, dominio, orden, ingesta, nota) values
  ('fava', 'Fava', '{tecnologia,hogar}', 'magento', 'www.fava.com.ar', 44, false, null);

-- No disponibles (quedan visibles con el motivo; experimental = se puede probar desde el celular).
insert into public.tiendas (id, nombre, rubros, plataforma, dominio, orden, activa, experimental, ingesta, nota) values
  ('mercadolibre', 'Mercado Libre', '{supermercado,ropa,cosmetica,perfumes,tecnologia,hogar}', 'mercadolibre',
   'api.mercadolibre.com', 5, false, false, false,
   'API oficial: hace falta registrar una aplicación gratuita en Mercado Libre Developers.'),
  ('fravega',   'Frávega',      '{tecnologia,hogar}',  'vtex',    'www.fravega.com',         90, false, true,  false, 'Rechaza consultas automáticas desde servidores.'),
  ('novogar',   'Novogar',      '{tecnologia,hogar}',  'vtex',    'www.novogar.com.ar',      91, false, true,  false, 'Rechaza consultas automáticas desde servidores.'),
  ('supermami', 'Super Mami',   '{supermercado}',      'vtex',    'www.dinoonline.com.ar',   92, false, true,  false, 'Rechaza consultas automáticas desde servidores.'),
  ('dafiti',    'Dafiti',       '{ropa}',              'vtex',    'www.dafiti.com.ar',       93, false, true,  false, 'Rechaza consultas automáticas.'),
  ('megatone',  'Megatone',     '{tecnologia,hogar}',  'sin_api', 'www.megatone.net',        95, false, false, false, 'No tiene una búsqueda pública para otras apps.'),
  ('musimundo', 'Musimundo',    '{tecnologia,hogar}',  'sin_api', 'www.musimundo.com',       96, false, false, false, 'No tiene una búsqueda pública para otras apps.'),
  ('coto',      'Coto Digital', '{supermercado}',      'sin_api', 'www.cotodigital.com.ar',  97, false, false, false, 'Sin búsqueda pública; sus precios de góndola llegan por Precios Claros.'),
  ('laanonima', 'La Anónima',   '{supermercado}',      'sin_api', 'supermercado.laanonimaonline.com', 98, false, false, false, 'Rechaza consultas automáticas; sus precios de góndola llegan por Precios Claros.'),
  ('parfumerie','Parfumerie',   '{perfumes,cosmetica}','sin_api', 'www.parfumerie.com.ar',   99, false, false, false, 'Rechaza consultas automáticas.');

-- ---------------------------------------------------------------- Rubros
alter table public.categorias add column if not exists rubro text;

insert into public.categorias (id, slug, nombre, icono, grupo, orden) values
  (22, 'perfumes', 'Perfumes y fragancias', 'local_florist', 'supermercado', 66),
  (23, 'ropa',     'Ropa y calzado',        'checkroom',     'otros',        78)
on conflict (id) do nothing;

update public.categorias set rubro = case
  when id = 11 then 'cosmetica'
  when id = 22 then 'perfumes'
  when id = 23 then 'ropa'
  when grupo = 'tecnologia' then 'tecnologia'
  when grupo = 'hogar' then 'hogar'
  when grupo = 'supermercado' then 'supermercado'
  else 'otros' end;
alter table public.categorias alter column rubro set not null;
alter table public.categorias add constraint categorias_rubro_check
  check (rubro in ('supermercado', 'ropa', 'cosmetica', 'perfumes', 'tecnologia', 'hogar', 'otros'));

insert into public.categoria_reglas (categoria_id, patron, prioridad) values
  -- Aromatizantes de ropa, ambiente o auto: son de limpieza aunque digan "perfume".
  (10, '\m(perfume textil|perfumina\w*|perfumes? para (ropa|ambientes?|autos?)|perfumes? (automotor|de auto)|aromatizante\w*|desodorante de ambiente)\M', 1),
  -- Perfumes: la marca "Perfumería" de algunos productos no cuenta (por eso perfumes?\M y no perfume\w*).
  (22, '^(?!.*\m(limpiador|detergente|desinfectante|lavandina|suavizante|automotor|ambientes?|textil|perros?|gatos?|mascotas?|sin perfumes?|sin fragancias?)\M).*\m(perfumes?|colonia|agua (de )?colonia|eau de (toilette|parfum|cologne)|edt|edp|body splash|body mist|extracto de perfume)\M', 13),
  -- Ropa y calzado (antes que bebidas, golosinas, etc.: "Short Agua", "Zapatilla Caramelo").
  -- No cuentan los artículos de hogar o limpieza que solo nombran una prenda ("Plato Jeans", "Percha Pollera").
  (23, '^(?!.*\m(platos?|vasos?|tazas?|jarras?|bowls?|percha\w*|esponja\w*|limpia\w*|cepillo\w*|pomada|betun|guantes?|bolsas?|para calzado)\M).*\m(remeras?|camisetas?|pantalon\w*|jeans?|joggers?|camperas?|camperon\w*|buzos?|camisas?|vestidos?|polleras?|zapatillas?|zapatos?|calzado\w*|ojotas?|medias|soquetes?|boxer\w*|calzoncillo\w*|bombacha\w*|corpi\w+|pijamas?|shorts?|musculosas?|calzas?|leggings?|babucha\w*|chombas?|sweaters?|sueter\w*|bermudas?|chalecos?|bufandas?|sandalias?|botines|pantuflas?|mallas? de bano|bikinis?|ropa interior)\M', 4);

update public.productos p
   set categoria_id = r.categoria_id
  from (
    select distinct on (p2.id) p2.id, cr.categoria_id
      from public.productos p2
      join public.categoria_reglas cr on p2.busqueda ~ cr.patron
     order by p2.id, cr.prioridad, cr.id
  ) r
 where p.id = r.id and p.categoria_id is distinct from r.categoria_id
   and r.categoria_id in (10, 22, 23);

-- ---------------------------------------------------------- Ofertas online
create table public.ofertas_online (
  tienda_id text not null references public.tiendas(id) on delete cascade,
  sku text not null,
  ean text,
  nombre text not null,
  marca text,
  imagen_url text,
  url text not null,
  precio integer not null check (precio > 0),
  precio_lista integer,
  cuotas_sin_interes smallint,
  tarjetas_csi text[],
  medios text[],
  descuentos text[],
  categoria_id smallint references public.categorias(id),
  rubro text not null,
  producto_id integer references public.productos(id) on delete set null,
  fecha date not null,
  actualizado timestamptz not null default now(),
  primary key (tienda_id, sku)
);
create index ofertas_online_ean_idx on public.ofertas_online (ean) where ean is not null;
create index ofertas_online_producto_idx on public.ofertas_online (producto_id) where producto_id is not null;
alter table public.ofertas_online enable row level security;
create policy "lectura publica" on public.ofertas_online for select to anon, authenticated using (true);

create table public.historial_online (
  tienda_id text not null references public.tiendas(id) on delete cascade,
  sku text not null,
  fecha date not null,
  precio integer not null,
  primary key (tienda_id, sku, fecha)
);
alter table public.historial_online enable row level security;

create or replace function ingesta.guardar_ofertas_online(p_tienda text, p_items jsonb)
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
  v integer;
begin
  if not exists (select 1 from public.tiendas t where t.id = p_tienda) then
    raise exception 'Tienda desconocida: %', p_tienda;
  end if;
  delete from public.ofertas_online where tienda_id = p_tienda;
  insert into public.ofertas_online (tienda_id, sku, ean, nombre, marca, imagen_url, url, precio, precio_lista,
                                     cuotas_sin_interes, tarjetas_csi, medios, descuentos, categoria_id, rubro,
                                     producto_id, fecha)
  select distinct on (x.sku)
         p_tienda, x.sku, nullif(x.ean, ''), left(x.nombre, 300), left(nullif(x.marca, ''), 120), x.imagen_url, x.url,
         x.precio,
         case when x.precio_lista > x.precio and x.precio_lista::bigint <= x.precio::bigint * 3 then x.precio_lista end,
         case when x.cuotas_sin_interes > 1 then least(x.cuotas_sin_interes, 48)::smallint end,
         x.tarjetas_csi, x.medios, x.descuentos,
         coalesce(pr.categoria_id, cat.categoria_id),
         coalesce(nullif(cr.rubro, 'otros'), t.rubros[1]),
         pr.id, current_date
    from jsonb_to_recordset(p_items) as x(sku text, ean text, nombre text, marca text, imagen_url text, url text,
                                          precio integer, precio_lista integer, cuotas_sin_interes integer,
                                          tarjetas_csi text[], medios text[], descuentos text[])
    join public.tiendas t on t.id = p_tienda
    left join public.productos pr on pr.ean = nullif(x.ean, '')
    left join lateral (
      select r.categoria_id from public.categoria_reglas r
       where public.normalizar_texto(coalesce(x.nombre, '') || ' ' || coalesce(x.marca, '')) ~ r.patron
       order by r.prioridad, r.id limit 1
    ) cat on pr.categoria_id is null
    left join public.categorias cr on cr.id = coalesce(pr.categoria_id, cat.categoria_id)
   where x.sku is not null and x.nombre is not null and x.precio > 0 and x.precio < 2000000000
     and x.url ~ '^https://' and (x.imagen_url is null or x.imagen_url ~ '^https://')
   order by x.sku;
  get diagnostics v = row_count;

  insert into public.historial_online (tienda_id, sku, fecha, precio)
  select o.tienda_id, o.sku, o.fecha, o.precio from public.ofertas_online o where o.tienda_id = p_tienda
  on conflict (tienda_id, sku, fecha) do update set precio = excluded.precio;

  -- Foto de respaldo: si el producto de Precios Claros no tiene foto, se usa la de esta tienda.
  update public.productos p
     set imagen_url = o.imagen_url, imagen_fuente = t.nombre, imagen_revisada_at = now()
    from public.ofertas_online o
    join public.tiendas t on t.id = o.tienda_id
   where o.tienda_id = p_tienda and o.producto_id = p.id and p.imagen_url is null
     and o.imagen_url ~ '^https://([a-z0-9-]+\.)*(vteximg\.com\.br|vtexassets\.com|cdn\.shopify\.com)/';
  delete from public.historial_online h where h.tienda_id = p_tienda and h.fecha < current_date - 60;
  return v;
end;
$$;

-- ----------------------------------------------------------------- Gangas
create table public.gangas (
  rubro text not null,
  posicion smallint not null,
  origen text not null check (origen in ('sepa', 'online')),
  producto_id integer references public.productos(id) on delete cascade,
  tienda_id text references public.tiendas(id) on delete cascade,
  sku text,
  comercio_id integer references public.comercios(id) on delete set null,
  sucursal_id integer references public.sucursales(id) on delete set null,
  precio_actual integer not null,
  precio_anterior integer not null,
  base text not null check (base in ('otras_tiendas', 'precio_anterior', 'historial')),
  descuento_real numeric(5, 1) not null,
  descuento_tienda numeric(5, 1),
  promo_id integer references public.promociones(id) on delete set null,
  n_comercios integer,
  n_sucursales integer,
  mejor_del_rubro boolean not null default false,
  fecha date not null,
  primary key (rubro, posicion)
);
alter table public.gangas enable row level security;
create policy "lectura publica" on public.gangas for select to anon, authenticated using (true);

create or replace function ingesta.calcular_gangas(p_fecha date default current_date)
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
  v integer;
begin
  create temp table _cand (
    origen text, ean text, producto_id integer, tienda_id text, sku text, rubro text,
    actual integer, ref integer, base text, comercio_id integer, sucursal_id integer, promo_id integer,
    lista_tienda integer, n_comercios integer, n_sucursales integer, cuotas smallint, con_descuentos boolean
  ) on commit drop;

  -- A) Precios oficiales (SEPA): el más barato del país contra la mediana de las OTRAS cadenas
  --    (hacen falta al menos dos más) y contra el precio anterior (el mínimo nacional de hace una
  --    semana, o el primero registrado si todavía no hay una semana de datos). Se usa la referencia
  --    más baja de las dos, para no inflar el descuento.
  insert into _cand
  select 'sepa', p.ean, n.producto_id, null, null, coalesce(cat.rubro, 'otros'), n.precio_min,
         least(case when n.n_comercios >= 3 then o.otras end, a.ayer),
         case when a.ayer is not null and (o.otras is null or n.n_comercios < 3 or a.ayer <= o.otras)
              then 'precio_anterior' else 'otras_tiendas' end,
         n.comercio_id_min, n.sucursal_id_min, coalesce(pr.promo_id, pc.promo_id),
         coalesce(pr.precio_lista, pc.precio_mediana), n.n_comercios, n.n_sucursales, null, false
    from public.precios_nacional n
    join public.productos p on p.id = n.producto_id
    left join public.categorias cat on cat.id = p.categoria_id
    left join public.precios pr on pr.producto_id = n.producto_id and pr.sucursal_id = n.sucursal_id_min
    left join public.precios_cadena pc on pc.producto_id = n.producto_id and pc.comercio_id = n.comercio_id_min
    left join lateral (
      select (percentile_cont(0.5) within group (order by x.precio_mediana))::integer as otras
        from public.precios_cadena x
       where x.producto_id = n.producto_id and x.comercio_id is distinct from n.comercio_id_min
    ) o on true
    left join lateral (
      select coalesce(
        (select h.precio_min from public.historial_precios h
          where h.producto_id = n.producto_id and h.ambito = 'AR' and h.fecha <= n.fecha - 7
          order by h.fecha desc limit 1),
        (select h.precio_min from public.historial_precios h
          where h.producto_id = n.producto_id and h.ambito = 'AR' and h.fecha < n.fecha
          order by h.fecha limit 1)) as ayer
    ) a on true
   where n.n_sucursales >= 5 and n.precio_min > 0;

  -- B) Tiendas online: contra otras tiendas con el mismo código de barras (online u oficiales)
  --    y contra la mediana del propio precio de los últimos 30 días.
  insert into _cand
  select 'online', o.ean, o.producto_id, o.tienda_id, o.sku, o.rubro, o.precio,
         least(r.otras_online, r.oficial, r.historia),
         case when r.historia is not null and r.historia <= coalesce(least(r.otras_online, r.oficial), r.historia)
              then 'historial' else 'otras_tiendas' end,
         null, null, null, o.precio_lista, r.n_tiendas, null, o.cuotas_sin_interes,
         coalesce(cardinality(o.descuentos), 0) > 0
    from public.ofertas_online o
    left join lateral (
      select
        (select (percentile_cont(0.5) within group (order by o2.precio))::integer
           from public.ofertas_online o2 where o2.ean = o.ean and o2.tienda_id <> o.tienda_id) as otras_online,
        (select n.precio_mediana from public.precios_nacional n
          where n.producto_id = o.producto_id and n.n_comercios >= 2) as oficial,
        (select (percentile_cont(0.5) within group (order by h.precio))::integer
           from public.historial_online h
          where h.tienda_id = o.tienda_id and h.sku = o.sku and h.fecha < o.fecha and h.fecha >= o.fecha - 30
         having count(*) >= 1) as historia,
        (select count(distinct o3.tienda_id) + 1 from public.ofertas_online o3
          where o3.ean = o.ean and o3.tienda_id <> o.tienda_id)::integer as n_tiendas
    ) r on true
   where o.fecha >= p_fecha - 1;

  delete from public.gangas;

  with c as (
    select *, round(100.0 * (ref - actual) / ref, 1) as d
      from _cand
     where ref is not null and ref > actual and actual > 0
       and rubro in ('supermercado', 'ropa', 'cosmetica', 'perfumes', 'tecnologia', 'hogar')
  ), f as (
    select * from c where d between 5 and 65
  ), unico as (
    -- Un mismo producto aparece una sola vez: en la tienda donde está más barato.
    select distinct on (coalesce(f.ean, f.tienda_id || ':' || f.sku, 'p' || f.producto_id::text)) f.*
      from f
     order by coalesce(f.ean, f.tienda_id || ':' || f.sku, 'p' || f.producto_id::text), f.actual, f.d desc
  ), r as (
    select u.*, row_number() over (partition by u.rubro
                                   order by u.d desc, coalesce(u.n_sucursales, 0) desc, u.actual) as pos
      from unico u
  )
  insert into public.gangas (rubro, posicion, origen, producto_id, tienda_id, sku, comercio_id, sucursal_id,
                             precio_actual, precio_anterior, base, descuento_real, descuento_tienda, promo_id,
                             n_comercios, n_sucursales, mejor_del_rubro, fecha)
  select r.rubro, r.pos, r.origen, r.producto_id, r.tienda_id, r.sku, r.comercio_id, r.sucursal_id,
         r.actual, r.ref, r.base, r.d,
         case when r.lista_tienda > r.actual then round(100.0 * (r.lista_tienda - r.actual) / r.lista_tienda, 1) end,
         r.promo_id, r.n_comercios, r.n_sucursales, false, p_fecha
    from r
   where r.pos <= 20;
  get diagnostics v = row_count;

  -- "Mejor precio" del rubro: el precio más bajo entre todas las tiendas que más ahorra frente a ellas
  -- (solo si se pudo comparar con al menos otra tienda).
  update public.gangas g
     set mejor_del_rubro = true
    from (select distinct on (g2.rubro) g2.rubro, g2.posicion
            from public.gangas g2
           where g2.base = 'otras_tiendas' and coalesce(g2.n_comercios, 0) >= 2
           order by g2.rubro, g2.descuento_real desc, g2.posicion) m
   where g.rubro = m.rubro and g.posicion = m.posicion;

  -- Top 10 del día: los descuentos reales más grandes en productos que se venden en muchos lugares,
  -- con prioridad para los que además tienen cuotas sin interés o descuentos de la tienda.
  insert into public.gangas (rubro, posicion, origen, producto_id, tienda_id, sku, comercio_id, sucursal_id,
                             precio_actual, precio_anterior, base, descuento_real, descuento_tienda, promo_id,
                             n_comercios, n_sucursales, mejor_del_rubro, fecha)
  select 'top', row_number() over (order by t.orden_top desc), t.origen, t.producto_id, t.tienda_id, t.sku,
         t.comercio_id, t.sucursal_id, t.precio_actual, t.precio_anterior, t.base, t.descuento_real,
         t.descuento_tienda, t.promo_id, t.n_comercios, t.n_sucursales, false, p_fecha
    from (
      select g.*, g.descuento_real + case when coalesce(cu.cuotas, 0) >= 3 or cu.con_descuentos then 3 else 0 end as orden_top
        from public.gangas g
        left join lateral (select c.cuotas, c.con_descuentos from _cand c
                            where c.origen = 'online' and c.tienda_id = g.tienda_id and c.sku = g.sku limit 1) cu
          on g.origen = 'online'
       where g.rubro <> 'top' and (g.origen = 'online' or g.n_sucursales >= 20)
       order by orden_top desc
       limit 10
    ) t;

  return v;
end;
$$;

create or replace function public.gangas_del_dia(p_por_rubro integer default 12)
returns jsonb
language sql stable
set search_path = ''
as $$
  select jsonb_build_object(
    'fecha', (select max(g.fecha) from public.gangas g),
    'actualizado', (select max(f.ultima_actualizacion) from public.fuentes_datos f where f.id = 'sepa'),
    'items', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.rubro, x.posicion)
        from (
          select g.rubro, g.posicion, g.origen, g.producto_id, g.tienda_id, g.sku,
                 coalesce(o.nombre, p.nombre) as nombre,
                 coalesce(o.marca, p.marca) as marca,
                 p.presentacion,
                 coalesce(o.ean, p.ean) as ean,
                 coalesce(o.imagen_url, p.imagen_url,
                          (select o2.imagen_url from public.ofertas_online o2
                            where o2.ean = coalesce(o.ean, p.ean) and o2.imagen_url is not null limit 1)) as imagen_url,
                 coalesce(t.nombre, c.nombre) as tienda,
                 coalesce(t.dominio, ts.dominio) as tienda_dominio,
                 o.url,
                 c.url as comercio_url,
                 s.nombre as sucursal, s.localidad,
                 g.precio_actual, g.precio_anterior, g.base, g.descuento_real, g.descuento_tienda,
                 o.cuotas_sin_interes, o.tarjetas_csi, o.medios, o.descuentos,
                 pm.leyenda as promo_leyenda, pm.tipo as promo_tipo, pm.condicion as promo_condicion,
                 g.n_comercios, g.n_sucursales, g.mejor_del_rubro, g.fecha
            from public.gangas g
            left join public.productos p on p.id = g.producto_id
            left join public.ofertas_online o on o.tienda_id = g.tienda_id and o.sku = g.sku
            left join public.tiendas t on t.id = g.tienda_id
            left join public.comercios c on c.id = g.comercio_id
            left join lateral (
              select t2.dominio from public.tiendas t2
               where t2.activa and c.nombre = any(t2.comercios_sepa) limit 1
            ) ts on true
            left join public.sucursales s on s.id = g.sucursal_id
            left join public.promociones pm on pm.id = g.promo_id
           where g.rubro = 'top' or g.posicion <= greatest(least(coalesce(p_por_rubro, 12), 20), 1)
        ) x), '[]'::jsonb)
  )
$$;

-- Fotos: además de Open Food Facts, se aceptan las de las tiendas (CDN de VTEX).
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
         imagen_fuente = case when x.imagen_url is not null
                              then coalesce(x.fuente, 'Open Food Facts (CC BY-SA)') else p.imagen_fuente end,
         imagen_revisada_at = now()
    from jsonb_to_recordset(p_datos) as x(producto_id integer, imagen_url text, fuente text)
   where p.id = x.producto_id
     and (x.imagen_url is null
          or x.imagen_url ~ '^https://([a-z0-9-]+\.)*(openfoodfacts\.org|vteximg\.com\.br|vtexassets\.com)/');
  get diagnostics v = row_count;
  update public.fuentes_datos set ultima_actualizacion = now(), estado = 'activa' where id = 'open_food_facts';
  return v;
end;
$$;

-- Fotos pendientes: primero las de las gangas y del radar, después las más vendidas.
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
   order by (exists (select 1 from public.gangas g where g.producto_id = p.id)) desc,
            (exists (select 1 from public.destacados d where d.producto_id = p.id)) desc,
            n.n_sucursales desc, p.id
   limit least(greatest(coalesce(p_limite, 500), 1), 5000)
$$;

-- Promociones bancarias y de billeteras de hoy: las que publican las tiendas online en sus productos
-- y las condicionales de Precios Claros. Se descartan las que nombran otro día de la semana.
create or replace function public.promos_del_dia(p_limite integer default 30)
returns table (tienda text, texto text, productos integer, origen text)
language sql stable
set search_path = ''
as $$
  with hoy as (
    select (array['lunes','martes','miercoles','jueves','viernes','sabado','domingo'])
             [extract(isodow from now() at time zone 'America/Argentina/Buenos_Aires')::int] as dia
  ), crudas as (
    select t.nombre as tienda, d.texto, count(*)::integer as productos, 'online'::text as origen
      from public.ofertas_online o
      join public.tiendas t on t.id = o.tienda_id
      cross join lateral unnest(o.descuentos) as d(texto)
     where o.fecha >= current_date - 1
     group by 1, 2
    union all
    select c.nombre, coalesce(pm.condicion, pm.leyenda), count(*)::integer, 'sepa'
      from public.precios_cadena pc
      join public.promociones pm on pm.id = pc.promo_id and pm.tipo = 'condicional'
      join public.comercios c on c.id = pc.comercio_id
     group by 1, 2
  )
  select x.tienda, x.texto, x.productos, x.origen
    from crudas x, hoy
   where public.normalizar_texto(x.texto) ~ '\m(banco|bancos|tarjetas?|visa|master\w*|amex|american|cabal|naranja|cencosud|mercado ?pago|modo|cuenta ?dni|bna|galicia|santander|macro|bbva|frances|patagonia|ciudad|provincia|hsbc|icbc|supervielle|credicoop|nacion|uala|naranja ?x|debito|credito|billetera)\M'
     and not (public.normalizar_texto(x.texto) ~ '\m(lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)\M'
              and public.normalizar_texto(x.texto) !~ ('\m' || hoy.dia || 's?\M'))
   order by x.productos desc, x.tienda
   limit least(greatest(coalesce(p_limite, 30), 1), 100)
$$;

-- Tiendas que el servidor lee una vez por día.
create or replace function ingesta.tiendas_para_ingesta()
returns table (id text, nombre text, plataforma text, dominio text, rubros text[])
language sql stable security definer
set search_path = ''
as $$
  select t.id, t.nombre, t.plataforma, t.dominio, t.rubros
    from public.tiendas t
   where t.activa and t.ingesta and t.plataforma in ('vtex', 'vtex_is', 'magento', 'shopify')
   order by t.orden
$$;

revoke execute on function ingesta.tiendas_para_ingesta() from public;
grant execute on function ingesta.tiendas_para_ingesta() to sepa_ingestor;
revoke execute on function ingesta.guardar_ofertas_online(text, jsonb) from public;
revoke execute on function ingesta.calcular_gangas(date) from public;
grant execute on function ingesta.guardar_ofertas_online(text, jsonb) to sepa_ingestor;
grant execute on function ingesta.calcular_gangas(date) to sepa_ingestor;
grant execute on function public.gangas_del_dia(integer) to anon, authenticated;
grant execute on function public.promos_del_dia(integer) to anon, authenticated;

revoke insert, update, delete, truncate on public.tiendas, public.ofertas_online, public.historial_online, public.gangas
  from anon, authenticated;
revoke select on public.historial_online from anon, authenticated;
