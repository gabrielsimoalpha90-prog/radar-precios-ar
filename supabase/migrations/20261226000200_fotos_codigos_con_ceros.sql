-- Fotos: los productos con código de barras completado con ceros ("0040008650593") se buscaban
-- con los ceros y las tiendas los tienen sin ellos. `ingest/imagenes.py` ahora prueba las dos
-- formas; acá se marcan para volver a revisar los que ya se habían dado por "sin foto".
update public.productos
   set imagen_revisada_at = null
 where imagen_url is null
   and imagen_revisada_at is not null
   and ean like '0%';
