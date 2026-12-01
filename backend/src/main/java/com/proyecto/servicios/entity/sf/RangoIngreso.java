package com.proyecto.servicios.entity.sf;
import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

/** Rango de ingreso mensual en pesos. El valor de texto es el que viaja en la API y se guarda en la base de datos. */
public enum RangoIngreso {
    Menos_5mil("Menos de $5,000"), De_5mil_a_10mil("$5,000 a $9,999"),
    De_10mil_a_20mil("$10,000 a $19,999"), De_20mil_a_40mil("$20,000 a $39,999"),
    De_40mil_a_80mil("$40,000 a $79,999"), Desde_80mil("$80,000 o más");
    private final String valor;
    RangoIngreso(String valor) { this.valor = valor; }
    @JsonValue public String getValor() { return valor; }
    @JsonCreator public static RangoIngreso parse(String valor) {
        for (RangoIngreso rango : values()) if (rango.valor.equals(valor)) return rango;
        throw new IllegalArgumentException("Rango de ingreso inválido");
    }
}
