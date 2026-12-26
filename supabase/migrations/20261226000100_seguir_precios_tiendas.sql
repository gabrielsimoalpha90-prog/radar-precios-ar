-- Precios que siguen a las páginas de las tiendas online.
--
-- * ingesta.skus_a_seguir: productos ya guardados de cada tienda, para que `ingest/tiendas.py`
--   los vuelva a leer de la página de la tienda en cada corrida (aunque no salgan en la muestra
--   del día). Primero los que están en el catálogo de Precios Claros (los que se ven en la ficha).
-- * public.producto_detalle: la ficha del producto suma, en "Tiendas online", el precio que
--   publica cada tienda para ese código de barras (con tienda, SKU y fecha de lectura, para que la
--   app pueda volver a consultarlo en vivo al abrir la ficha).

create or replace function ingesta.skus_a_seguir(p_por_tienda integer default 600)
returns table (tienda_id text, sku text, url text)
language sql stable security definer
set search_path = ''
as $$
  select x.tienda_id, x.sku, x.url
    from (
      select o.tienda_id, o.sku, o.url,
             row_number() over (partition by o.tienda_id
                                order by (o.producto_id is not null) desc, (o.ean is not null) desc,
                                         o.actualizado desc, o.sku) as n
        from public.ofertas_online o
        join public.tiendas t on t.id = o.tienda_id
       where t.activa and t.ingesta
    ) x
   where x.n <= least(greatest(coalesce(p_por_tienda, 600), 0), 2000)
$$;

revoke execute on function ingesta.skus_a_seguir(integer) from public;
grant execute on function ingesta.skus_a_seguir(integer) to sepa_ingestor;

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
    'online', coalesce((
      select jsonb_agg(z.j order by z.precio)
        from (
          select to_jsonb(o) || jsonb_build_object('fuente', f.nombre) as j, o.precio
            from public.precios_online o
            join public.fuentes_datos f on f.id = o.fuente_id
           where o.producto_id = p.id
          union all
          -- Una fila por tienda: la más barata si la tienda tiene el mismo código en varias publicaciones.
          (select distinct on (t.id)
                 jsonb_build_object(
                   'titulo', o.nombre,
                   'precio', o.precio,
                   'precio_original', o.precio_lista,
                   'url', o.url,
                   'imagen_url', o.imagen_url,
                   'cuotas', case when o.cuotas_sin_interes > 1
                                  then o.cuotas_sin_interes || ' cuotas sin interés' end,
                   'fuente', t.nombre,
                   'tienda_id', t.id,
                   'sku', o.sku,
                   'ean', o.ean,
                   'actualizado', o.actualizado),
                 o.precio
            from public.ofertas_online o
            join public.tiendas t on t.id = o.tienda_id
           where t.activa
             and (o.producto_id = p.id or (p.ean is not null and o.ean = p.ean))
           order by t.id, o.precio)
        ) z), '[]'::jsonb)
  )
  from public.productos p
  where p.id = p_producto_id
$$;
