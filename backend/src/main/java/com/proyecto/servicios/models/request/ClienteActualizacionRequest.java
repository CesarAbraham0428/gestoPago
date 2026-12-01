package com.proyecto.servicios.models.request;
import com.proyecto.servicios.entity.sf.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.LocalDate;

public record ClienteActualizacionRequest(
    
    @NotBlank @com.proyecto.servicios.validation.NombreValido String primerNombre,
    @com.proyecto.servicios.validation.NombreValido String segundoNombre,
    @NotBlank @com.proyecto.servicios.validation.NombreValido String apellidoPaterno,
    @NotBlank @com.proyecto.servicios.validation.NombreValido String apellidoMaterno,
    @NotNull @Past LocalDate fechaNacimiento,
    @NotNull Sexo sexo,
    @NotBlank @Size(max=100) String nacionalidad,
    EstadoCivil estadoCivil,
    @NotBlank @Email @Size(max=100) String correoElectronico,
    @NotBlank @Pattern(regexp="[0-9]{10}") String telefonoMovil,
    @Pattern(regexp="[0-9]{10}") @com.proyecto.servicios.validation.TelefonoValido String telefonoAlternativo,
    @Size(max=50) @Pattern(regexp=com.proyecto.servicios.validation.FormatosCliente.CON_TEXTO) String ocupacion,
    @NotBlank @Size(max=50) @Pattern(regexp=com.proyecto.servicios.validation.FormatosCliente.CON_TEXTO) String empresa,
    RangoIngreso rangoIngreso,
    @Valid DomicilioRequest domicilio
) implements DatosCliente {
    @com.fasterxml.jackson.annotation.JsonAnySetter
    public void rechazarCampo(String nombre, Object valor) {
        throw new IllegalArgumentException("Campo no permitido en actualización: " + nombre);
    }
}
