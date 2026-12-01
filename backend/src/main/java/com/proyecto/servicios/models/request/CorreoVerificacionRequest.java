package com.proyecto.servicios.models.request;

import com.fasterxml.jackson.annotation.JsonAnySetter;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Verificación del correo al registrarse. Sin {@code codigo} pide el envío; con {@code codigo} lo valida. */
public record CorreoVerificacionRequest(
        @NotBlank @Email @Size(max = 100) String correoElectronico,
        @Pattern(regexp = "\\d{6}", message = "Debe tener 6 dígitos.") String codigo) {

    @JsonAnySetter
    public void rechazarCampo(String nombre, Object valor) {
        throw new IllegalArgumentException("Campo de verificación no permitido");
    }

    @Override
    public String toString() {
        return "CorreoVerificacionRequest[]";
    }
}
