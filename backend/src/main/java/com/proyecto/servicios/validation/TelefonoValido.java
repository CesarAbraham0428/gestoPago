package com.proyecto.servicios.validation;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;
import java.lang.annotation.*;

/** Teléfono de 10 dígitos que parezca real: no empieza con 0 o 1 ni es repetido o consecutivo. */
@Documented
@Constraint(validatedBy = TelefonoValidator.class)
@Target({ElementType.FIELD, ElementType.PARAMETER, ElementType.RECORD_COMPONENT})
@Retention(RetentionPolicy.RUNTIME)
public @interface TelefonoValido {
    String message() default "El teléfono no es válido: no puede empezar con 0 o 1 ni tener dígitos repetidos o consecutivos";
    Class<?>[] groups() default {};
    Class<? extends Payload>[] payload() default {};
}
