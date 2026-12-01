package com.proyecto.servicios.models.response;

import java.util.List;

/** Lo que el formulario de domicilio autocompleta a partir de un código postal: estado, municipio y colonias. */
public record CodigoPostalResponse(String codigoPostal, String estado, String municipio, List<String> colonias) {
}
