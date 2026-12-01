"""Genera una migración Flyway con el Catálogo Nacional de Códigos Postales de SEPOMEX (CPdescarga.txt).

Uso: python scripts/generar_codigos_postales.py CPdescarga.txt backend/src/main/resources/db/migration/V23__codigos_postales.sql
Al actualizar el catálogo: genera una migración nueva con el número siguiente y usa --recargar para que
empiece con DELETE en lugar de CREATE TABLE.
"""
import sys

LOTE = 1000


def sql(texto):
    return "'" + texto.replace("'", "''") + "'"


def filas(origen):
    vistas = set()
    # El archivo de Correos de México viene en latin-1; la primera línea es un aviso y la segunda el encabezado.
    for linea in open(origen, encoding="latin-1").read().splitlines()[2:]:
        c = linea.split("|")
        if len(c) < 5:
            continue
        cp, colonia, municipio, estado = c[0].strip(), c[1].strip(), c[3].strip(), c[4].strip()
        # El registro exige 3+ caracteres (DomicilioRequest): una colonia de 1-2 letras no se podría guardar.
        if len(colonia) < 3 or (cp, colonia) in vistas:
            continue
        vistas.add((cp, colonia))
        yield cp, colonia, municipio, estado


def main():
    origen, destino = sys.argv[1], sys.argv[2]
    recargar = "--recargar" in sys.argv
    datos = list(filas(origen))
    with open(destino, "w", encoding="utf-8", newline="\n") as f:
        if recargar:
            f.write("-- Recarga del Catálogo Nacional de Códigos Postales (SEPOMEX / Correos de México).\nDELETE FROM codigos_postales;\n")
        else:
            f.write(
                "-- Catálogo Nacional de Códigos Postales (SEPOMEX / Correos de México) para autocompletar el domicilio.\n"
                "-- Generado con scripts/generar_codigos_postales.py; no editar a mano.\n"
                "CREATE TABLE codigos_postales (\n"
                "    codigo_postal char(5) NOT NULL,\n"
                "    colonia varchar(100) NOT NULL,\n"
                "    municipio varchar(100) NOT NULL,\n"
                "    estado varchar(100) NOT NULL,\n"
                "    PRIMARY KEY (codigo_postal, colonia)\n"
                ");\n")
        for i in range(0, len(datos), LOTE):
            valores = ",\n".join("    (%s, %s, %s, %s)" % tuple(map(sql, r)) for r in datos[i:i + LOTE])
            f.write("INSERT INTO codigos_postales (codigo_postal, colonia, municipio, estado) VALUES\n%s;\n" % valores)
    print(len(datos), "filas")


main()
