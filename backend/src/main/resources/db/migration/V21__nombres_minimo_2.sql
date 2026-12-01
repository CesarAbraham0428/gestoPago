-- Nombres y apellidos: de 2 a 50 caracteres (antes 3). Se relaja, así que las filas existentes siguen cumpliendo.
ALTER TABLE clientes DROP CONSTRAINT ck_clientes_primer_nombre;
ALTER TABLE clientes DROP CONSTRAINT ck_clientes_segundo_nombre;
ALTER TABLE clientes DROP CONSTRAINT ck_clientes_apellido_paterno;
ALTER TABLE clientes DROP CONSTRAINT ck_clientes_apellido_materno;
ALTER TABLE clientes ADD CONSTRAINT ck_clientes_primer_nombre
    CHECK (char_length(primer_nombre) BETWEEN 2 AND 50);
ALTER TABLE clientes ADD CONSTRAINT ck_clientes_segundo_nombre
    CHECK (segundo_nombre IS NULL OR char_length(segundo_nombre) BETWEEN 2 AND 50);
ALTER TABLE clientes ADD CONSTRAINT ck_clientes_apellido_paterno
    CHECK (char_length(apellido_paterno) BETWEEN 2 AND 50);
ALTER TABLE clientes ADD CONSTRAINT ck_clientes_apellido_materno
    CHECK (char_length(apellido_materno) BETWEEN 2 AND 50);
