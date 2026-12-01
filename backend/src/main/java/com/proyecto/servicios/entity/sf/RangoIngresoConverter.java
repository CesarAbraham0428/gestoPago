package com.proyecto.servicios.entity.sf;
import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;
@Converter
public class RangoIngresoConverter implements AttributeConverter<RangoIngreso, String> {
    public String convertToDatabaseColumn(RangoIngreso value) { return value == null ? null : value.getValor(); }
    public RangoIngreso convertToEntityAttribute(String value) { return value == null ? null : RangoIngreso.parse(value); }
}
