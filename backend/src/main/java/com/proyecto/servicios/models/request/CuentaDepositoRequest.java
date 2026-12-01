package com.proyecto.servicios.models.request;

import com.fasterxml.jackson.annotation.JsonAnySetter;
import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.math.BigDecimal;

public record CuentaDepositoRequest(
        @NotBlank @Pattern(regexp = "[0-9]{18}", message = "debe contener 18 dígitos") String numeroCuenta,
        @NotNull @DecimalMin(value = "0.01", message = "debe ser mayor que cero")
        @DecimalMax(value = "100000", message = "no puede superar 100,000")
        @Digits(integer = 6, fraction = 2, message = "admite hasta 2 decimales") BigDecimal monto) {

    @JsonAnySetter
    public void rechazarCampo(String nombre, Object valor) {
        throw new IllegalArgumentException("Campo de depósito no permitido: " + nombre);
    }
}
