-- Verificación del correo al registrarse (antes de que exista el usuario, por eso se liga al correo y no a un usuario).
-- Solo se guardan hashes: del código de 6 dígitos enviado por correo y, una vez aceptado, del token con que
-- POST /clientes demuestra que el correo es del solicitante. Una fila por correo.
CREATE TABLE IF NOT EXISTS verificaciones_correo (
    correo           varchar(100) PRIMARY KEY,
    codigo_hash      varchar(64) NOT NULL,
    intentos         smallint NOT NULL DEFAULT 0,
    enviado_en       timestamp with time zone NOT NULL,
    expira_en        timestamp with time zone NOT NULL,
    token_hash       varchar(64),
    token_expira_en  timestamp with time zone,
    CONSTRAINT ck_verificaciones_correo_intentos CHECK (intentos >= 0)
);

CREATE INDEX IF NOT EXISTS ix_verificaciones_correo_expira_en ON verificaciones_correo (expira_en);
