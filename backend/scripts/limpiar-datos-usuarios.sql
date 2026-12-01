-- Deja la base "como nueva": borra TODOS los datos de usuarios, cuentas y pagos.
-- Conserva catalogos (paises, nacionalidades, ocupaciones, codigos_postales), producto,
-- gestopago_tokens y flyway_schema_history. NO borra tablas ni esquema.
--
-- Se usa TRUNCATE y no DELETE porque los triggers trg_no_eliminar_* (clientes, cuentas,
-- domicilios, usuarios, pagos) rechazan cualquier DELETE; TRUNCATE no dispara triggers de fila.
-- Uso: psql -d gestopago -f limpiar-datos-usuarios.sql   (verifica a que base te conectas)

BEGIN;

TRUNCATE TABLE
    pagos,
    notificaciones,
    sesiones_usuario,
    desafios_autenticacion,
    verificaciones_correo,
    usuarios,
    cuentas,
    domicilios,
    clientes,
    registro,
    personas
RESTART IDENTITY;

COMMIT;
