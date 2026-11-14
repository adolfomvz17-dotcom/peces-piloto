# PECES · versión de prueba (piloto Cesar)

App web para celular donde el piscicultor registra su producción (lotes, siembra, alimentación, biometrías, mortalidad, calidad del agua, cosecha y cuentas) y el funcionario de la AUNAP consulta los datos productivos de las granjas que lo autorizan.

- `index.html`: la app completa (un solo archivo). Se publica con GitHub Pages.
- `supabase/schema.sql`: tablas, roles y permisos (RLS) del proyecto Supabase `peces-piloto`.

## Quién ve qué

| | Productor | Funcionario AUNAP |
|---|---|---|
| Granja, estanques, lotes y registros productivos | Ve y edita los suyos | Solo lectura, y solo si el productor marcó el consentimiento |
| Costos y ventas | Ve y edita los suyos | Nunca |

La llave incluida en `index.html` es la llave pública (anon) de Supabase; la seguridad la dan las políticas RLS de la base.
