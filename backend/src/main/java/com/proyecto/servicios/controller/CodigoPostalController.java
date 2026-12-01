package com.proyecto.servicios.controller;

import com.proyecto.servicios.models.response.CodigoPostalResponse;
import com.proyecto.servicios.models.response.GenericResponse;
import com.proyecto.servicios.service.CodigoPostalService;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class CodigoPostalController {

    private final CodigoPostalService service;

    public CodigoPostalController(CodigoPostalService service) {
        this.service = service;
    }

    /** Pública: el registro autocompleta el domicilio antes de que exista una sesión. */
    @GetMapping(value = "/codigos-postales/{codigoPostal}", produces = MediaType.APPLICATION_JSON_VALUE)
    public GenericResponse<CodigoPostalResponse> consultar(@PathVariable String codigoPostal) {
        return GenericResponse.exito("Código postal consultado", service.consultar(codigoPostal));
    }
}
