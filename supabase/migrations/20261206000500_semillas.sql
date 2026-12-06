-- =====================================================================
-- Datos de configuración (no son precios): categorías, reglas y fuentes.
-- =====================================================================

insert into public.categorias (id, slug, nombre, icono, grupo, orden) values
  (1,  'almacen',              'Almacén',                  'kitchen',            'supermercado', 10),
  (2,  'bebidas',              'Bebidas',                  'local_drink',        'supermercado', 20),
  (3,  'bebidas-alcohol',      'Bebidas con alcohol',      'wine_bar',           'supermercado', 25),
  (4,  'lacteos',              'Lácteos y frescos',        'egg',                'supermercado', 30),
  (5,  'carnes-fiambres',      'Carnes y fiambres',        'set_meal',           'supermercado', 35),
  (6,  'frutas-verduras',      'Frutas y verduras',        'eco',                'supermercado', 40),
  (7,  'congelados',           'Congelados',               'ac_unit',            'supermercado', 45),
  (8,  'panaderia',            'Panadería y galletitas',   'bakery_dining',      'supermercado', 50),
  (9,  'golosinas-snacks',     'Golosinas y snacks',       'cookie',             'supermercado', 55),
  (10, 'limpieza',             'Limpieza',                 'cleaning_services',  'supermercado', 60),
  (11, 'perfumeria',           'Perfumería e higiene',     'spa',                'supermercado', 65),
  (12, 'bebes',                'Bebés',                    'child_friendly',     'supermercado', 70),
  (13, 'mascotas',             'Mascotas',                 'pets',               'supermercado', 75),
  (14, 'hogar',                'Hogar y bazar',            'home',               'hogar',        80),
  (15, 'electrodomesticos',    'Electrodomésticos',        'blender',            'tecnologia',   85),
  (16, 'televisores',          'Televisores',              'tv',                 'tecnologia',   90),
  (17, 'celulares',            'Celulares',                'smartphone',         'tecnologia',   95),
  (18, 'computacion',          'Computación',              'computer',           'tecnologia',  100),
  (19, 'tecnologia',           'Tecnología',               'devices',            'tecnologia',  105),
  (20, 'muebles',              'Muebles',                  'weekend',            'hogar',       110),
  (21, 'herramientas',         'Herramientas',             'handyman',           'hogar',       115),
  (99, 'otros',                'Otros',                    'category',           'otros',       999);

-- Reglas: expresiones regulares POSIX sobre "nombre marca ean" en minúsculas y sin tildes.
-- \m y \M marcan inicio y fin de palabra. Menor prioridad = se evalúa primero.
insert into public.categoria_reglas (categoria_id, patron, prioridad) values
  -- Frases específicas primero
  (11, '\magua oxigenada\M', 5),
  (10, '\m(agua lavandina|lavandina)\M', 5),
  (10, '\mjabon (en polvo|liquido para ropa|para ropa|blanco en pan)\M', 5),
  (10, '\m(desodorante de ambiente|desodorante para ambientes|aromatizante|papel higienico)\M', 5),
  (12, '\m(leche infantil|toallitas humedas|panales?|pañales?)\M', 5),
  (11, '\m(toallas femeninas|toallitas femeninas|protectores diarios|protector solar)\M', 5),
  (13, '\malimento (balanceado|para (perros?|gatos?))\M', 5),
  (4,  '\m(dulce de leche|crema de leche|leche (entera|descremada|parcialmente|chocolatada|en polvo|larga vida|uat))\M', 6),
  (1,  '\m(pure de tomate|tomate triturado|extracto de tomate|pulpa de tomate)\M', 6),
  -- Bebidas con alcohol
  (3,  '\m(cerveza|vino|vinos|fernet|vodka|whisky|whiskey|gin|ron|aperitivo|champagne|espumante|sidra|licor|tequila|malbec|cabernet|merlot|torrontes|chardonnay|aperol|campari|gancia|cinzano|brandy|cognac)\M', 10),
  -- Bebés y mascotas
  (12, '\m(bebe|bebes|mamadera|chupete|pampers|huggies|babysec|estrella baby|nutrilon|vital infantil)\M', 12),
  (13, '\m(perro|perros|gato|gatos|mascota|mascotas|dog chow|cat chow|pedigree|whiskas|eukanuba|royal canin|piedras sanitarias|old prince|excellent|vital can)\M', 12),
  -- Lácteos y frescos
  (4,  '\m(leche|yogur|yogurt|yoghurt|queso|quesos|manteca|ricota|postre|flan|crema|muzzarella|mozzarella|cremoso|reggianito|huevos?)\M', 20),
  -- Carnes y fiambres
  (5,  '\m(salchichas?|jamon|salame|mortadela|fiambre|paleta|carne|pollo|milanesas?|chorizos?|bondiola|panceta|matambre|cerdo|vacuno|pescado|merluza)\M', 25),
  -- Congelados
  (7,  '\m(congelad[oa]s?|helados?|hamburguesas?|patitas|bastoncitos|nuggets|pizzas?|empanadas|tapas para|vegetales congelados)\M', 25),
  -- Panadería y galletitas
  (8,  '\m(galletitas?|galletas?|pan|panes|tostadas|bizcochos|budin|vainillas|magdalenas|grisines|crackers|pan rallado|rebozador|prepizza)\M', 30),
  -- Golosinas y snacks
  (9,  '\m(alfajor|alfajores|chocolate|chocolates|caramelos?|chicles?|golosinas?|turron|mani|palitos|chizitos|snacks?|papas fritas|obleas|bombones|barritas?|gomitas)\M', 30),
  -- Almacén
  (1,  '\m(arroz|fideos?|tallarines|spaghetti|mostachol|harina|azucar|aceite|yerba|cafe|te|mate cocido|sal|pure|tomate|salsa|mayonesa|ketchup|mostaza|vinagre|lentejas|porotos|garbanzos|arvejas|choclo|atun|caballa|sardinas?|polenta|avena|cereal|cereales|mermelada|miel|caldo|sopa|condimento|especias|pimienta|oregano|levadura|premezcla|bizcochuelo|edulcorante|cacao|aceitunas|conserva|duraznos en almibar|leche de coco|semola|quinoa|copos)\M', 40),
  -- Bebidas sin alcohol
  (2,  '\m(gaseosa|agua|soda|jugo|bebida|isotonica|energizante|amargo|tonica|cola|pomelo|limonada|sprite|fanta|pepsi|coca|7up|seven up|powerade|gatorade|levite|aquarius|baggio|cepita)\M', 45),
  -- Limpieza
  (10, '\m(detergente|limpiador|desinfectante|suavizante|lavavajillas|esponjas?|trapo|rejilla|bolsas de residuos|insecticida|cif|ayudin|vim|procenex|blem|lustramuebles|quitamanchas|limpiavidrios|cera|lavarropas liquido|skip|ala|drive|magistral|lysoform|raid|fuyi|off)\M', 50),
  -- Perfumería e higiene
  (11, '\m(shampoo|champu|acondicionador|jabon|desodorante|antitranspirante|crema|dentifrico|pasta dental|cepillo dental|enjuague bucal|afeitar|maquinita|perfume|colonia|talco|algodon|hisopos|tintura|gel|maquillaje|esmalte|repelente|preservativos|toallitas desmaquillantes)\M', 55),
  -- Frutas y verduras
  (6,  '\m(banana|manzana|naranjas?|mandarinas?|limon|papa|papas|cebolla|lechuga|zanahoria|tomates|frutas?|verduras?|hortalizas)\M', 60),
  -- Tecnología y electro
  (16, '\m(televisor|smart tv|tv led|qled|oled)\M', 70),
  (17, '\m(celular|smartphone|iphone|galaxy|moto g|motorola|xiaomi|redmi)\M', 70),
  (18, '\m(notebook|laptop|monitor|teclado|mouse|impresora|tablet|pendrive|disco rigido|ssd|router|computadora)\M', 72),
  (19, '\m(auriculares?|parlantes?|consola|playstation|xbox|nintendo|smartwatch|cargador|cable usb|joystick|camara digital|pilas|bateria)\M', 74),
  (15, '\m(heladera|lavarropas|microondas|horno electrico|cocina a gas|licuadora|batidora|aspiradora|ventilador|aire acondicionado|estufa|calefactor|plancha|pava electrica|cafetera|tostadora|freidora|secarropas|termotanque|anafe|procesadora|minipimer|mixer)\M', 76),
  -- Hogar, muebles y herramientas
  (20, '\m(mueble|silla|sillas|mesa|sillon|sofa|placard|ropero|cajonera|escritorio|biblioteca|colchon|somier|banqueta)\M', 80),
  (21, '\m(taladro|destornillador|martillo|pinza|amoladora|sierra|herramientas?|atornillador|lijadora|cinta metrica|llave inglesa)\M', 80),
  (14, '\m(vasos?|platos?|olla|sarten|cubiertos|tupper|recipiente|toallas?|sabana|almohada|lampara|focos?|velas|fosforos|encendedor|servilletas|rollo de cocina|papel de aluminio|film|bolsas|balde|escoba|secador|palangana|termo|mate)\M', 85);

-- Fuentes de datos. Solo se marcan como "activa" las que funcionan sin credenciales.
insert into public.fuentes_datos (id, nombre, tipo, url, licencia, estado, descripcion, orden) values
  ('sepa', 'Precios Claros – Base SEPA', 'dataset_oficial',
   'https://datos.produccion.gob.ar/dataset/sepa-precios', 'CC BY 4.0', 'inactiva',
   'Precios diarios informados por las cadenas de supermercados (Carrefour, Coto, ChangoMás, Día, Jumbo, Disco, Vea, La Anónima, Cooperativa Obrera y otras) al Sistema Electrónico de Publicidad de Precios Argentinos. Se actualiza todos los días.',
   10),
  ('mercadolibre', 'Mercado Libre Argentina (API oficial)', 'api_oficial',
   'https://developers.mercadolibre.com.ar', 'Términos de Mercado Libre Developers', 'pendiente_credenciales',
   'Requiere una aplicación registrada en Mercado Libre Developers y autorizar un usuario (OAuth). El conector está listo para conectar.',
   20),
  ('fravega', 'Frávega', 'feed_autorizado', 'https://www.fravega.com', null, 'pendiente_autorizacion',
   'No publica una API de precios. Se conecta mediante un feed de productos autorizado (convenio o red de afiliados).', 30),
  ('musimundo', 'Musimundo', 'feed_autorizado', 'https://www.musimundo.com', null, 'pendiente_autorizacion',
   'No publica una API de precios. Se conecta mediante un feed de productos autorizado (convenio o red de afiliados).', 31),
  ('cetrogar', 'Cetrogar', 'feed_autorizado', 'https://www.cetrogar.com.ar', null, 'pendiente_autorizacion',
   'No publica una API de precios. Se conecta mediante un feed de productos autorizado (convenio o red de afiliados).', 32),
  ('naldo', 'Naldo', 'feed_autorizado', 'https://www.naldo.com.ar', null, 'pendiente_autorizacion',
   'No publica una API de precios. Se conecta mediante un feed de productos autorizado (convenio o red de afiliados).', 33),
  ('easy', 'Easy', 'feed_autorizado', 'https://www.easy.com.ar', null, 'pendiente_autorizacion',
   'No publica una API de precios. Se conecta mediante un feed de productos autorizado (convenio o red de afiliados).', 34),
  ('open_food_facts', 'Open Food Facts (imágenes de productos)', 'imagenes',
   'https://world.openfoodfacts.org', 'ODbL / imágenes CC BY-SA', 'activa',
   'Base colaborativa abierta de productos. Se usa solo para mostrar fotos por código de barras.', 50),
  ('georef', 'API Georef Argentina (localidades)', 'geodatos',
   'https://apis.datos.gob.ar/georef', 'Datos abiertos', 'activa',
   'Servicio oficial de normalización geográfica. Se usa para buscar localidades manualmente.', 60),
  ('osm', 'OpenStreetMap (mapas)', 'mapas',
   'https://www.openstreetmap.org/copyright', 'ODbL', 'activa',
   'Mapas base. Datos © colaboradores de OpenStreetMap.', 70);

insert into public.config (clave, valor, descripcion) values
  ('provincias_detalle', '["AR-X"]'::jsonb, 'Provincias con precios por sucursal (el resto usa referencia por cadena)'),
  ('historial_dias', '400'::jsonb, 'Días de historial que se conservan');
