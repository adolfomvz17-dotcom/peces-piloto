# PECES · versión de prueba (piloto Cesar)

App web para celular donde el piscicultor registra su producción (lotes, siembra, alimentación, biometrías, mortalidad, calidad del agua, cosecha y cuentas) y el funcionario de la AUNAP consulta los datos productivos de las granjas que lo autorizan.

- `index.html`: la app completa (un solo archivo). Se publica con GitHub Pages.
- `supabase/schema.sql`: tablas, roles y permisos (RLS) del proyecto Supabase `peces-piloto`.
- `manifest.webmanifest`, `icons/`: permiten instalar PECES en el celular como app.
- `sw.js`: service worker que guarda la app en el celular para que abra sin internet.
- `vendor/supabase.js`: copia local de supabase-js 2.45.4 (licencia MIT, `vendor/supabase-LICENSE`), para no depender del CDN sin señal.

## Sin internet

- La sesión queda guardada: la app abre sin señal con los últimos datos consultados (IndexedDB del celular).
- Los registros nuevos (granja, estanques, siembras, comida, pesajes, muertos, agua, cosecha, gastos, ventas, borrados) se guardan en una cola en el celular y se envían solos a Supabase cuando vuelve la señal. Un aviso arriba muestra cuántos faltan por enviar.
- Si el servidor rechaza un registro (por ejemplo por las reglas RLS), no se reintenta: aparece en "Registros guardados en el celular" con el motivo.
- Los ids se generan en el celular, así un lote creado sin señal ya puede recibir registros, y un reenvío no duplica datos.
- Entrar por primera vez, crear cuenta y cambiar contraseña sí necesitan internet.
- Al publicar cambios en `vendor/` o `icons/`, suba `VERSION` en `sw.js`. `index.html` se actualiza solo (red primero).

## Quién ve qué

| | Productor | Funcionario AUNAP |
|---|---|---|
| Granja, estanques, lotes y registros productivos | Ve y edita los suyos | Solo lectura, y solo si el productor marcó el consentimiento |
| Costos y ventas | Ve y edita los suyos | Nunca |

La llave incluida en `index.html` es la llave pública (anon) de Supabase; la seguridad la dan las políticas RLS de la base.
