package com.proyecto.servicios.models.response;

/** Prueba de que el correo es del solicitante: se envía en la cabecera X-Verificacion-Correo de POST /clientes. */
public record TokenCorreoResponse(String token) {

    @Override
    public String toString() {
        return "TokenCorreoResponse[]";
    }
}
