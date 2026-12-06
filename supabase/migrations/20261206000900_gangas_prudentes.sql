-- =====================================================================
-- Gangas más prudentes:
-- * Precios Claros: el descuento real se mide contra el mejor precio efectivo de al menos tres
--   cadenas más (no contra su precio de lista) y se descartan las comparaciones en las que el precio
--   de lista de la propia cadena ya es sospechosamente bajo (otro producto con el mismo código).
-- * Tiendas online: contra al menos dos tiendas más con el mismo código, o contra su propio precio
--   del último mes. "Mejor precio" solo si se comparó con dos tiendas o más.
-- =====================================================================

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

  -- A) Precios oficiales (SEPA): el más barato del país contra lo que se paga en las OTRAS cadenas
  --    (mediana de su mejor precio efectivo; hacen falta al menos tres) y contra el precio anterior
  --    (el mínimo nacional de hace una semana, o el primero registrado si todavía no hay una semana).
  --    Se usa la referencia más baja, para no inflar el descuento. Si el precio de lista de la propia
  --    cadena ya es mucho más bajo que el de las demás, suele ser otro producto con el mismo código
  --    o un dato erróneo: esa comparación se descarta.
  insert into _cand
  select 'sepa', p.ean, n.producto_id, null, null, coalesce(cat.rubro, 'otros'), n.precio_min,
         least(ro.ref_otras, a.ayer),
         case when a.ayer is not null and (ro.ref_otras is null or a.ayer <= ro.ref_otras)
              then 'precio_anterior' else 'otras_tiendas' end,
         n.comercio_id_min, n.sucursal_id_min, coalesce(pr.promo_id, pc.promo_id),
         coalesce(pr.precio_lista, pc.precio_mediana), n.n_comercios, n.n_sucursales, null, false
    from public.precios_nacional n
    join public.productos p on p.id = n.producto_id
    left join public.categorias cat on cat.id = p.categoria_id
    left join public.precios pr on pr.producto_id = n.producto_id and pr.sucursal_id = n.sucursal_id_min
    left join public.precios_cadena pc on pc.producto_id = n.producto_id and pc.comercio_id = n.comercio_id_min
    left join lateral (
      select (percentile_cont(0.5) within group (order by x.precio_min))::integer as otras,
             (percentile_cont(0.5) within group (order by x.precio_mediana))::integer as otras_lista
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
    cross join lateral (
      select case when n.n_comercios >= 4 and coalesce(pc.precio_mediana >= 0.6 * o.otras_lista, false)
                  then o.otras end as ref_otras
    ) ro
   where n.n_sucursales >= 5 and n.precio_min > 0;

  -- B) Tiendas online: contra la mediana de al menos DOS otras tiendas online con el mismo código de
  --    barras y contra la mediana del propio precio de los últimos 30 días. No se compara contra
  --    precios de lista de Precios Claros (suelen ser de la misma cadena y no reflejan promociones).
  insert into _cand
  select 'online', o.ean, o.producto_id, o.tienda_id, o.sku, o.rubro, o.precio,
         least(r.otras_online, r.historia),
         case when r.historia is not null and (r.otras_online is null or r.historia <= r.otras_online)
              then 'historial' else 'otras_tiendas' end,
         null, null, null, o.precio_lista, r.n_tiendas, null, o.cuotas_sin_interes,
         coalesce(cardinality(o.descuentos), 0) > 0
    from public.ofertas_online o
    left join lateral (
      select
        (select case when count(distinct o2.tienda_id) >= 2
                     then (percentile_cont(0.5) within group (order by o2.precio))::integer end
           from public.ofertas_online o2 where o2.ean = o.ean and o2.tienda_id <> o.tienda_id) as otras_online,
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
    select * from c where d between 5 and 60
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
  -- (solo si se pudo comparar con al menos dos tiendas más).
  update public.gangas g
     set mejor_del_rubro = true
    from (select distinct on (g2.rubro) g2.rubro, g2.posicion
            from public.gangas g2
           where g2.base = 'otras_tiendas' and coalesce(g2.n_comercios, 0) >= 3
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

-- Ropa: "zapatilla" también es una zapatilla eléctrica y "bikini" aparece en cremas depilatorias.
update public.categoria_reglas
   set patron = '^(?!.*\m(platos?|vasos?|tazas?|jarras?|bowls?|percha\w*|esponja\w*|limpia\w*|cepillo\w*|pomada|betun|guantes?|bolsas?|para calzado|depilat\w*|cera|tomas|prolongador\w*|alargue\w*|electric\w*|\d+ ?mts?)\M).*\m(remeras?|camisetas?|pantalon\w*|jeans?|joggers?|camperas?|camperon\w*|buzos?|camisas?|vestidos?|polleras?|zapatillas?|zapatos?|calzado\w*|ojotas?|medias|soquetes?|boxer\w*|calzoncillo\w*|bombacha\w*|corpi\w+|pijamas?|shorts?|musculosas?|calzas?|leggings?|babucha\w*|chombas?|sweaters?|sueter\w*|bermudas?|chalecos?|bufandas?|sandalias?|botines|pantuflas?|mallas? de bano|bikinis?|ropa interior)\M'
 where categoria_id = 23 and prioridad = 4;

update public.productos p
   set categoria_id = r.categoria_id
  from (
    select distinct on (p2.id) p2.id, cr.categoria_id
      from public.productos p2
      join public.categoria_reglas cr on p2.busqueda ~ cr.patron
     where p2.categoria_id = 23
     order by p2.id, cr.prioridad, cr.id
  ) r
 where p.id = r.id and p.categoria_id is distinct from r.categoria_id;

update public.productos p
   set categoria_id = null
 where p.categoria_id = 23
   and not exists (select 1 from public.categoria_reglas cr where cr.categoria_id = 23 and p.busqueda ~ cr.patron);
