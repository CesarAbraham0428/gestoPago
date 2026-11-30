package com.proyecto.servicios.models.request;
import com.fasterxml.jackson.annotation.JsonAnySetter;
import com.proyecto.servicios.validation.FormatosCliente;
import jakarta.validation.constraints.*;
public record DomicilioRequest(
    @NotBlank @Size(min=3,max=100) String calle,
    @NotBlank @Size(min=1,max=10) String numeroExterior,
    @Size(min=1,max=10) @Pattern(regexp=FormatosCliente.CON_TEXTO) String numeroInterior,
    @NotBlank @Size(min=3,max=100) String colonia,
    @NotBlank @Size(min=3,max=100) String municipio,
    @NotBlank @Size(min=3,max=100) String estado,
    @NotBlank @Pattern(regexp="[0-9]{5}") String codigoPostal,
    @NotBlank @Size(max=100) String pais
) {
    @JsonAnySetter
    public void rechazarCampo(String nombre, Object valor) {
        throw new IllegalArgumentException("Campo de domicilio no permitido");
    }
}
