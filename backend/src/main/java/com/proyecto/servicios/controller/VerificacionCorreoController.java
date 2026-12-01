package com.proyecto.servicios.controller;

import com.proyecto.servicios.models.request.CorreoVerificacionRequest;
import com.proyecto.servicios.models.response.GenericResponse;
import com.proyecto.servicios.models.response.TokenCorreoResponse;
import com.proyecto.servicios.service.LimiteAutenticacionService;
import com.proyecto.servicios.service.VerificacionCorreoService;
import com.proyecto.servicios.service.exception.NegocioException;
import com.proyecto.servicios.utils.DireccionCliente;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Rutas públicas del registro: mandar el código al correo y canjearlo por el token que exige POST /clientes. */
@RestController
@RequestMapping(value = "/clientes/correo", produces = MediaType.APPLICATION_JSON_VALUE)
public class VerificacionCorreoController {

    private final VerificacionCorreoService service;
    private final LimiteAutenticacionService limite;

    public VerificacionCorreoController(VerificacionCorreoService service, LimiteAutenticacionService limite) {
        this.service = service;
        this.limite = limite;
    }

    @PostMapping("/codigo")
    public GenericResponse<Void> enviarCodigo(@Valid @RequestBody CorreoVerificacionRequest request,
            HttpServletRequest http) {
        limite.verificarCodigoCorreo(DireccionCliente.de(http));
        service.enviarCodigo(request.correoElectronico());
        return GenericResponse.exito("Te enviamos un código a tu correo", null);
    }

    @PostMapping("/verificar")
    public GenericResponse<TokenCorreoResponse> verificar(@Valid @RequestBody CorreoVerificacionRequest request,
            HttpServletRequest http) {
        limite.verificarCodigoCorreo(DireccionCliente.de(http));
        if (request.codigo() == null) {
            throw new NegocioException(HttpStatus.BAD_REQUEST, "Escribe el código que te enviamos");
        }
        return GenericResponse.exito("Correo verificado",
                new TokenCorreoResponse(service.verificarCodigo(request.correoElectronico(), request.codigo())));
    }
}
