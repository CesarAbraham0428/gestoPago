-- El ingreso mensual exacto se reemplaza por un rango de ingreso (opcional). Los montos existentes
-- se convierten al rango que los contiene (límites semiabiertos: el monto tiene 2 decimales).
ALTER TABLE clientes ADD COLUMN rango_ingreso varchar(30);

UPDATE clientes SET rango_ingreso = CASE
    WHEN ingreso_mensual IS NULL THEN NULL
    WHEN ingreso_mensual < 5000  THEN 'Menos de $5,000'
    WHEN ingreso_mensual < 10000 THEN '$5,000 a $9,999'
    WHEN ingreso_mensual < 20000 THEN '$10,000 a $19,999'
    WHEN ingreso_mensual < 40000 THEN '$20,000 a $39,999'
    WHEN ingreso_mensual < 80000 THEN '$40,000 a $79,999'
    ELSE '$80,000 o más'
END;

ALTER TABLE clientes ADD CONSTRAINT ck_clientes_rango_ingreso CHECK (rango_ingreso IN (
    'Menos de $5,000', '$5,000 a $9,999', '$10,000 a $19,999',
    '$20,000 a $39,999', '$40,000 a $79,999', '$80,000 o más'));

-- Al borrar la columna también se elimina ck_clientes_ingreso_mensual.
ALTER TABLE clientes DROP COLUMN ingreso_mensual;
