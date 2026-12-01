package com.proyecto.servicios.validation;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;

/** El largo y los dígitos los revisa el {@code @Pattern} del campo; aquí solo lo que delata un número inventado. */
public class TelefonoValidator implements ConstraintValidator<TelefonoValido, String> {
    @Override
    public boolean isValid(String valor, ConstraintValidatorContext context) {
        if (valor == null || !valor.matches("[0-9]{10}")) return true;
        return valor.charAt(0) >= '2'
                && valor.chars().distinct().count() >= 3
                && !escalera(valor);
    }

    /** Todos los pasos iguales a +1 o a -1 (módulo 10): 2345678901, 9876543210. */
    private static boolean escalera(String v) {
        int paso = (v.charAt(1) - v.charAt(0) + 10) % 10;
        if (paso != 1 && paso != 9) return false;
        for (int i = 2; i < v.length(); i++) {
            if ((v.charAt(i) - v.charAt(i - 1) + 10) % 10 != paso) return false;
        }
        return true;
    }
}
