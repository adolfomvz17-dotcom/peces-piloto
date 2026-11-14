-- PECES piloto real: esquema, roles y permisos (RLS)
-- Roles: productor (dueño de su granja), aunap (solo lectura de datos productivos con consentimiento), admin (soporte)

create table public.perfiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nombre text not null default '',
  rol text not null default 'productor' check (rol in ('productor','aunap','admin')),
  creado timestamptz not null default now()
);

create or replace function public.crear_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.perfiles (id, nombre) values (new.id, coalesce(new.raw_user_meta_data->>'nombre',''));
  return new;
end $$;
create trigger al_crear_usuario after insert on auth.users for each row execute function public.crear_perfil();

create table public.granjas (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nombre text not null,
  departamento text not null default 'Cesar',
  municipio text not null,
  vereda text,
  latitud numeric, longitud numeric,
  fuente_agua text,
  sistema text,               -- estanque en tierra, geomembrana, jaula, RAS, biofloc
  permiso_aunap text,         -- número de permiso de cultivo, si tiene
  categoria text,             -- subsistencia, pequeño, mediano, grande
  consentimiento_aunap boolean not null default false,
  consentimiento_fecha timestamptz,
  creado timestamptz not null default now()
);

create table public.estanques (
  id uuid primary key default gen_random_uuid(),
  granja_id uuid not null references public.granjas(id) on delete cascade,
  nombre text not null,
  tipo text,
  area_m2 numeric check (area_m2 > 0),
  profundidad_m numeric,
  creado timestamptz not null default now()
);

create table public.lotes (
  id uuid primary key default gen_random_uuid(),
  granja_id uuid not null references public.granjas(id) on delete cascade,
  estanque_id uuid references public.estanques(id) on delete set null,
  codigo text not null,
  especie text not null,
  fecha_siembra date not null,
  cantidad_sembrada integer not null check (cantidad_sembrada > 0),
  peso_inicial_g numeric not null default 1,
  origen_semilla text,
  estado text not null default 'activo' check (estado in ('activo','cosechado')),
  fecha_cierre date,
  creado timestamptz not null default now()
);

create table public.alimentaciones (
  id uuid primary key default gen_random_uuid(),
  lote_id uuid not null references public.lotes(id) on delete cascade,
  fecha date not null default current_date,
  kg numeric not null check (kg >= 0),
  alimento text,
  proteina_pct numeric,
  creado timestamptz not null default now()
);

create table public.biometrias (
  id uuid primary key default gen_random_uuid(),
  lote_id uuid not null references public.lotes(id) on delete cascade,
  fecha date not null default current_date,
  peso_prom_g numeric not null check (peso_prom_g > 0),
  talla_cm numeric,
  n_muestra integer,
  creado timestamptz not null default now()
);

create table public.mortalidades (
  id uuid primary key default gen_random_uuid(),
  lote_id uuid not null references public.lotes(id) on delete cascade,
  fecha date not null default current_date,
  cantidad integer not null check (cantidad >= 0),
  causa text,
  creado timestamptz not null default now()
);

create table public.calidad_agua (
  id uuid primary key default gen_random_uuid(),
  lote_id uuid not null references public.lotes(id) on delete cascade,
  fecha date not null default current_date,
  temperatura_c numeric, oxigeno_mgl numeric, ph numeric,
  amonio_mgl numeric, nitritos_mgl numeric, transparencia_cm numeric,
  creado timestamptz not null default now()
);

create table public.cosechas (
  id uuid primary key default gen_random_uuid(),
  lote_id uuid not null references public.lotes(id) on delete cascade,
  fecha date not null default current_date,
  kg numeric not null check (kg >= 0),
  n_peces integer,
  destino text,
  creado timestamptz not null default now()
);

-- Datos financieros: solo el productor
create table public.costos (
  id uuid primary key default gen_random_uuid(),
  granja_id uuid not null references public.granjas(id) on delete cascade,
  lote_id uuid references public.lotes(id) on delete set null,
  fecha date not null default current_date,
  categoria text not null,
  descripcion text,
  valor_cop numeric not null check (valor_cop >= 0),
  creado timestamptz not null default now()
);

create table public.ventas (
  id uuid primary key default gen_random_uuid(),
  granja_id uuid not null references public.granjas(id) on delete cascade,
  lote_id uuid references public.lotes(id) on delete set null,
  fecha date not null default current_date,
  kg numeric not null check (kg >= 0),
  precio_kg_cop numeric not null check (precio_kg_cop >= 0),
  comprador text,
  creado timestamptz not null default now()
);

create index on public.granjas(owner);
create index on public.estanques(granja_id);
create index on public.lotes(granja_id);
create index on public.lotes(estanque_id);
create index on public.alimentaciones(lote_id);
create index on public.biometrias(lote_id);
create index on public.mortalidades(lote_id);
create index on public.calidad_agua(lote_id);
create index on public.cosechas(lote_id);
create index on public.costos(granja_id);
create index on public.costos(lote_id);
create index on public.ventas(granja_id);
create index on public.ventas(lote_id);

-- Funciones de permiso
create or replace function public.mi_rol() returns text
language sql stable security definer set search_path = '' as $$
  select rol from public.perfiles where id = (select auth.uid())
$$;

create or replace function public.es_mi_granja(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.granjas where id = g and owner = (select auth.uid()))
$$;

create or replace function public.puedo_ver_granja(g uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.granjas gr
    where gr.id = g and (
      gr.owner = (select auth.uid())
      or (gr.consentimiento_aunap and (select rol from public.perfiles where id = (select auth.uid())) in ('aunap','admin'))
    ))
$$;

create or replace function public.granja_de_lote(l uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select granja_id from public.lotes where id = l
$$;

-- Lote y estanque deben ser de la misma granja
create or replace function public.validar_lote() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.estanque_id is not null and not exists (
    select 1 from public.estanques where id = new.estanque_id and granja_id = new.granja_id) then
    raise exception 'El estanque no pertenece a esta granja';
  end if;
  return new;
end $$;
create trigger validar_lote before insert or update on public.lotes for each row execute function public.validar_lote();

create or replace function public.validar_lote_granja() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.lote_id is not null and not exists (
    select 1 from public.lotes where id = new.lote_id and granja_id = new.granja_id) then
    raise exception 'El lote no pertenece a esta granja';
  end if;
  return new;
end $$;
create trigger validar_costo before insert or update on public.costos for each row execute function public.validar_lote_granja();
create trigger validar_venta before insert or update on public.ventas for each row execute function public.validar_lote_granja();

-- Fecha del consentimiento
create or replace function public.fecha_consentimiento() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.consentimiento_aunap is distinct from coalesce(old.consentimiento_aunap, false) then
    new.consentimiento_fecha := case when new.consentimiento_aunap then now() else null end;
  end if;
  return new;
end $$;
create trigger fecha_consentimiento before insert or update on public.granjas for each row execute function public.fecha_consentimiento();

-- RLS
alter table public.perfiles enable row level security;
alter table public.granjas enable row level security;
alter table public.estanques enable row level security;
alter table public.lotes enable row level security;
alter table public.alimentaciones enable row level security;
alter table public.biometrias enable row level security;
alter table public.mortalidades enable row level security;
alter table public.calidad_agua enable row level security;
alter table public.cosechas enable row level security;
alter table public.costos enable row level security;
alter table public.ventas enable row level security;

-- Perfiles: cada uno ve el suyo; el rol no se puede cambiar desde la app
create policy perfiles_ver on public.perfiles for select to authenticated using (id = (select auth.uid()));
create policy perfiles_editar on public.perfiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
revoke update on public.perfiles from authenticated, anon;
grant update (nombre) on public.perfiles to authenticated;

-- Granjas
create policy granjas_ver on public.granjas for select to authenticated using (public.puedo_ver_granja(id));
create policy granjas_crear on public.granjas for insert to authenticated with check (owner = (select auth.uid()) and public.mi_rol() = 'productor');
create policy granjas_editar on public.granjas for update to authenticated using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy granjas_borrar on public.granjas for delete to authenticated using (owner = (select auth.uid()));

-- Estanques y lotes (por granja)
create policy estanques_ver on public.estanques for select to authenticated using (public.puedo_ver_granja(granja_id));
create policy estanques_escribir on public.estanques for all to authenticated using (public.es_mi_granja(granja_id)) with check (public.es_mi_granja(granja_id));
create policy lotes_ver on public.lotes for select to authenticated using (public.puedo_ver_granja(granja_id));
create policy lotes_escribir on public.lotes for all to authenticated using (public.es_mi_granja(granja_id)) with check (public.es_mi_granja(granja_id));

-- Registros productivos (por lote): el productor escribe; AUNAP lee con consentimiento
do $$
declare t text;
begin
  foreach t in array array['alimentaciones','biometrias','mortalidades','calidad_agua','cosechas'] loop
    execute format('create policy %1$s_ver on public.%1$s for select to authenticated using (public.puedo_ver_granja(public.granja_de_lote(lote_id)))', t);
    execute format('create policy %1$s_escribir on public.%1$s for all to authenticated using (public.es_mi_granja(public.granja_de_lote(lote_id))) with check (public.es_mi_granja(public.granja_de_lote(lote_id)))', t);
  end loop;
end $$;

-- Financieros: solo el dueño de la granja
create policy costos_dueno on public.costos for all to authenticated using (public.es_mi_granja(granja_id)) with check (public.es_mi_granja(granja_id));
create policy ventas_dueno on public.ventas for all to authenticated using (public.es_mi_granja(granja_id)) with check (public.es_mi_granja(granja_id));

revoke all on all tables in schema public from anon;
revoke execute on function public.crear_perfil() from public, anon, authenticated;

-- Ajuste de seguridad (advisor de Supabase): funciones de permiso fuera del API público
create schema if not exists privado;
alter function public.mi_rol() set schema privado;
alter function public.es_mi_granja(uuid) set schema privado;
alter function public.puedo_ver_granja(uuid) set schema privado;
alter function public.granja_de_lote(uuid) set schema privado;
revoke all on schema privado from public, anon;
grant usage on schema privado to authenticated;
revoke execute on all functions in schema privado from public, anon;
grant execute on all functions in schema privado to authenticated;
revoke execute on function public.validar_lote(), public.validar_lote_granja(), public.fecha_consentimiento() from public, anon, authenticated;
