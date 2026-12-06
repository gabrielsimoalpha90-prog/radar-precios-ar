-- =====================================================================
-- Radar de Precios AR — Esquema base
-- Precios en CENTAVOS (integer) para evitar errores de redondeo.
-- Provincias con código ISO 3166-2 (AR-X = Córdoba, AR-C = CABA, ...).
-- =====================================================================

create extension if not exists pg_trgm with schema extensions;
create extension if not exists unaccent with schema extensions;

-- Texto normalizado para búsquedas: minúsculas y sin tildes.
create or replace function public.normalizar_texto(p text)
returns text
language sql immutable parallel safe
set search_path = ''
as $$
  select lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(p, '')))
$$;

-- Distancia en km (fórmula de haversine).
create or replace function public.distancia_km(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision)
returns double precision
language sql immutable parallel safe
set search_path = ''
as $$
  select 2 * 6371.0 * asin(least(1.0, sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  )))
$$;

-- Total a pagar por N unidades según el tipo de promoción.
--   directo     : todas las unidades al precio promocional
--   grupo       : la promo se aplica por grupos completos (2x1, 3x2, 2da al 70 %)
--   umbral      : llevando N o más, todas las unidades al precio promocional
--   condicional : requiere un medio de pago o programa (solo si se pide incluirlas)
create or replace function public.calcular_total(
  p_lista integer, p_promo integer, p_tipo text, p_minimo integer,
  p_cantidad integer, p_condicionales boolean default false)
returns bigint
language sql immutable parallel safe
set search_path = ''
as $$
  select case
    when p_cantidad is null or p_cantidad < 1 then 0::bigint
    when p_promo is null or p_promo <= 0 or p_promo >= p_lista or p_tipo is null
      then p_lista::bigint * p_cantidad
    when p_tipo = 'condicional' and not coalesce(p_condicionales, false)
      then p_lista::bigint * p_cantidad
    when p_tipo = 'grupo'
      then ((p_cantidad / greatest(p_minimo, 1)) * greatest(p_minimo, 1))::bigint * p_promo
           + (p_cantidad % greatest(p_minimo, 1))::bigint * p_lista
    when p_tipo in ('umbral', 'condicional')
      then case when p_cantidad >= greatest(p_minimo, 1)
                then p_promo::bigint * p_cantidad
                else p_lista::bigint * p_cantidad end
    else p_promo::bigint * p_cantidad
  end
$$;

-- ---------------------------------------------------------------------
-- Fuentes de datos (cada precio muestra su fuente y fecha)
-- ---------------------------------------------------------------------
create table public.fuentes_datos (
  id text primary key,
  nombre text not null,
  tipo text not null check (tipo in ('dataset_oficial', 'api_oficial', 'feed_autorizado', 'imagenes', 'geodatos', 'mapas')),
  url text,
  licencia text,
  estado text not null default 'pendiente_credenciales'
    check (estado in ('activa', 'pendiente_credenciales', 'pendiente_autorizacion', 'inactiva', 'error')),
  descripcion text,
  ultima_actualizacion timestamptz,
  fecha_datos date,
  registros bigint,
  mensaje text,
  orden smallint not null default 100
);

create table public.config (
  clave text primary key,
  valor jsonb not null,
  descripcion text
);

-- ---------------------------------------------------------------------
-- Catálogo
-- ---------------------------------------------------------------------
create table public.categorias (
  id smallint primary key,
  slug text not null unique,
  nombre text not null,
  icono text not null default 'category',
  grupo text not null default 'supermercado' check (grupo in ('supermercado', 'tecnologia', 'hogar', 'otros')),
  orden smallint not null default 100
);

-- Reglas de clasificación por palabras clave (regex POSIX sobre texto normalizado).
create table public.categoria_reglas (
  id serial primary key,
  categoria_id smallint not null references public.categorias(id) on delete cascade,
  patron text not null,
  prioridad smallint not null default 100
);

create table public.comercios (
  id serial primary key,
  fuente_id text not null references public.fuentes_datos(id),
  id_comercio_ext text not null,
  id_bandera_ext text not null default '1',
  cuit text,
  razon_social text,
  nombre text not null,
  url text,
  tipo text not null default 'supermercado',
  actualizado date,
  unique (fuente_id, id_comercio_ext, id_bandera_ext)
);

create table public.sucursales (
  id serial primary key,
  comercio_id integer not null references public.comercios(id) on delete cascade,
  id_sucursal_ext text not null,
  nombre text,
  tipo text,
  direccion text,
  barrio text,
  codigo_postal text,
  localidad text,
  provincia text,
  lat double precision,
  lng double precision,
  horarios jsonb,
  observaciones text,
  detalle boolean not null default false,  -- true: tiene precios propios cargados
  activa boolean not null default true,
  actualizado date,
  unique (comercio_id, id_sucursal_ext)
);
create index sucursales_lat_lng_idx on public.sucursales (lat, lng) where activa;
create index sucursales_localidad_idx on public.sucursales (provincia, localidad);

create table public.productos (
  id serial primary key,
  ean text unique,
  nombre text not null,
  marca text,
  presentacion text,
  cantidad numeric(12, 3),
  unidad text,
  categoria_id smallint references public.categorias(id),
  imagen_url text,
  imagen_fuente text,
  imagen_revisada_at timestamptz,
  busqueda text generated always as (
    public.normalizar_texto(coalesce(nombre, '') || ' ' || coalesce(marca, '') || ' ' || coalesce(ean, ''))
  ) stored,
  creado timestamptz not null default now(),
  actualizado date
);
create index productos_busqueda_trgm_idx on public.productos using gin (busqueda extensions.gin_trgm_ops);
create index productos_categoria_idx on public.productos (categoria_id);

-- Diccionario de leyendas de promoción ya interpretadas.
create table public.promociones (
  id serial primary key,
  leyenda text not null unique,
  tipo text not null check (tipo in ('directo', 'grupo', 'umbral', 'condicional')),
  cantidad_minima smallint not null default 1,
  condicion text,
  creado timestamptz not null default now()
);

-- Precio vigente por sucursal (zonas con detalle por sucursal).
create table public.precios (
  producto_id integer not null references public.productos(id) on delete cascade,
  sucursal_id integer not null references public.sucursales(id) on delete cascade,
  precio_lista integer not null,
  precio_efectivo integer not null,   -- lo que se paga por 1 unidad sin condiciones
  precio_promo integer,
  promo_id integer references public.promociones(id),
  precio_promo2 integer,
  promo2_id integer references public.promociones(id),
  fecha date not null,
  primary key (producto_id, sucursal_id)
);
create index precios_sucursal_idx on public.precios (sucursal_id);
create index precios_promos_idx on public.precios (sucursal_id) where precio_promo is not null;

-- Resumen por cadena (todo el país): sirve de referencia donde no hay detalle por sucursal.
create table public.precios_cadena (
  producto_id integer not null references public.productos(id) on delete cascade,
  comercio_id integer not null references public.comercios(id) on delete cascade,
  precio_min integer not null,        -- efectivo por unidad
  precio_mediana integer not null,    -- de lista
  precio_max integer not null,        -- de lista
  promo_min integer,
  promo_id integer references public.promociones(id),
  n_sucursales integer not null,
  fecha date not null,
  primary key (producto_id, comercio_id)
);
create index precios_cadena_promos_idx on public.precios_cadena (comercio_id) where promo_min is not null;

-- Resumen nacional por producto.
create table public.precios_nacional (
  producto_id integer primary key references public.productos(id) on delete cascade,
  precio_min integer not null,
  precio_lista_min integer not null,
  precio_mediana integer not null,
  precio_max integer not null,
  comercio_id_min integer references public.comercios(id),
  sucursal_id_min integer references public.sucursales(id),
  provincia_min text,
  n_comercios integer not null,
  n_sucursales integer not null,
  n_promos integer not null default 0,
  fecha date not null
);

-- Historial: se guarda un punto solo cuando el valor cambia.
create table public.historial_precios (
  producto_id integer not null references public.productos(id) on delete cascade,
  ambito text not null,               -- 'AR' (nacional) o código de provincia
  fecha date not null,
  precio_min integer not null,
  precio_mediana integer not null,
  precio_max integer not null,
  primary key (producto_id, ambito, fecha)
);
create index historial_fecha_idx on public.historial_precios (fecha);

-- Ofertas de tiendas online / feeds autorizados (Mercado Libre, cadenas de electro, etc.).
create table public.precios_online (
  id bigserial primary key,
  fuente_id text not null references public.fuentes_datos(id),
  comercio_id integer references public.comercios(id),
  producto_id integer references public.productos(id) on delete set null,
  sku text not null,
  titulo text not null,
  marca text,
  modelo text,
  url text,
  imagen_url text,
  precio integer not null,
  precio_original integer,
  cuotas text,
  envio text,
  disponibilidad text,
  categoria_id smallint references public.categorias(id),
  actualizado timestamptz not null default now(),
  unique (fuente_id, sku)
);
create index precios_online_titulo_trgm_idx on public.precios_online
  using gin (public.normalizar_texto(titulo) extensions.gin_trgm_ops);
create index precios_online_producto_idx on public.precios_online (producto_id);

-- ---------------------------------------------------------------------
-- Usuarios
-- ---------------------------------------------------------------------
create table public.perfiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nombre text,
  provincia text,
  radio_km smallint not null default 10 check (radio_km in (5, 10, 25, 50, 100)),
  creado timestamptz not null default now()
);

create table public.favoritos (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  producto_id integer not null references public.productos(id) on delete cascade,
  creado timestamptz not null default now(),
  primary key (user_id, producto_id)
);
create index favoritos_producto_idx on public.favoritos (producto_id);

create table public.alertas (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  producto_id integer not null references public.productos(id) on delete cascade,
  tipo text not null default 'precio_objetivo' check (tipo in ('precio_objetivo', 'baja', 'minimo_historico')),
  precio_objetivo integer,
  porcentaje numeric(5, 2),
  lat double precision,
  lng double precision,
  radio_km smallint,
  activa boolean not null default true,
  ultimo_precio integer,
  ultima_notificacion timestamptz,
  creado timestamptz not null default now(),
  check (tipo <> 'precio_objetivo' or precio_objetivo is not null)
);
create index alertas_user_idx on public.alertas (user_id);
create index alertas_producto_idx on public.alertas (producto_id) where activa;

create table public.listas_compras (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nombre text not null default 'Mi lista',
  creado timestamptz not null default now(),
  actualizado timestamptz not null default now()
);
create index listas_user_idx on public.listas_compras (user_id);

create table public.lista_items (
  id uuid primary key default gen_random_uuid(),
  lista_id uuid not null references public.listas_compras(id) on delete cascade,
  producto_id integer not null references public.productos(id) on delete cascade,
  cantidad smallint not null default 1 check (cantidad between 1 and 999),
  creado timestamptz not null default now(),
  unique (lista_id, producto_id)
);
create index lista_items_producto_idx on public.lista_items (producto_id);

create table public.dispositivos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  token text not null unique,
  plataforma text not null check (plataforma in ('android', 'ios', 'web')),
  actualizado timestamptz not null default now()
);
create index dispositivos_user_idx on public.dispositivos (user_id);

create table public.notificaciones (
  id bigserial primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  alerta_id uuid references public.alertas(id) on delete set null,
  producto_id integer references public.productos(id) on delete cascade,
  titulo text not null,
  cuerpo text not null,
  datos jsonb not null default '{}'::jsonb,
  creado timestamptz not null default now(),
  enviada_at timestamptz,
  leida_at timestamptz
);
create index notificaciones_user_idx on public.notificaciones (user_id, creado desc);
create index notificaciones_pendientes_idx on public.notificaciones (creado) where enviada_at is null;

create table public.ingesta_ejecuciones (
  id bigserial primary key,
  fuente_id text not null references public.fuentes_datos(id),
  fecha_datos date,
  inicio timestamptz not null default now(),
  fin timestamptz,
  estado text not null default 'en_curso' check (estado in ('en_curso', 'ok', 'error')),
  detalle jsonb not null default '{}'::jsonb,
  mensaje text
);

-- Perfil automático al crear un usuario (también usuarios anónimos).
create or replace function public.crear_perfil_usuario()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.perfiles (id) values (new.id) on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.crear_perfil_usuario();

-- Mantener "actualizado" de las listas.
create or replace function public.tocar_lista()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  update public.listas_compras set actualizado = now()
   where id = coalesce(new.lista_id, old.lista_id);
  return null;
end;
$$;

create trigger lista_items_tocar
  after insert or update or delete on public.lista_items
  for each row execute function public.tocar_lista();
