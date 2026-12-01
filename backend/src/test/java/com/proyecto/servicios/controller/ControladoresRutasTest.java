package com.proyecto.servicios.controller;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.proyecto.servicios.controller.advice.GlobalExceptionHandler;
import com.proyecto.servicios.models.response.ListaGenericResponse;
import com.proyecto.servicios.service.ClienteService;
import com.proyecto.servicios.service.CuentaService;
import com.proyecto.servicios.service.LimiteAutenticacionService;
import com.proyecto.servicios.service.LimitePagosService;
import com.proyecto.servicios.service.PagoService;
import com.proyecto.servicios.service.VerificacionCorreoService;
import com.proyecto.servicios.service.exception.NegocioException;
import org.springframework.http.HttpStatus;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

/** Rutas de los controladores que no tenían prueba: registro, baja e historial de pagos. */
class ControladoresRutasTest {

    private static final String JSON = "application/json";
    private static final String CLIENTE = """
            {"primerNombre":"Ana","segundoNombre":"Maria","apellidoPaterno":"Perez","apellidoMaterno":"Ruiz",
             "fechaNacimiento":"1990-01-01","curp":"PERA900101MDFRZN01","rfc":"PERA900101AB1",
             "sexo":"Femenino","nacionalidad":"Mexicana","estadoCivil":"Soltero",
             "correoElectronico":"ana@example.com","telefonoMovil":"5512345678","ocupacion":"Ingeniería",
             "empresa":"Empresa","rangoIngreso":"$10,000 a $19,999",
             "domicilio":{"calle":"Reforma","numeroExterior":"10","colonia":"Centro","municipio":"Cuauhtemoc",
                          "estado":"CDMX","codigoPostal":"06000","pais":"México"},
             "password":"Segura#2026"}""";
    private final UsernamePasswordAuthenticationToken usuario =
            new UsernamePasswordAuthenticationToken("7", null, List.of());

    private MockMvc mvc(Object controlador) {
        return MockMvcBuilders.standaloneSetup(controlador).setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void registrarLimitaPorIpYResponde201() throws Exception {
        ClienteService clientes = mock(ClienteService.class);
        LimiteAutenticacionService limite = mock(LimiteAutenticacionService.class);
        VerificacionCorreoService correos = mock(VerificacionCorreoService.class);

        mvc(new ClienteController(clientes, limite, correos))
                .perform(post("/clientes").contentType(JSON).content(CLIENTE)
                        .header(VerificacionCorreoService.CABECERA_TOKEN, "token-abc").with(r -> {
                            r.setRemoteAddr("10.0.0.5");
                            return r;
                        }))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("mensaje").value("Cliente registrado"));

        verify(limite).verificarRegistro("10.0.0.5");
        verify(correos).exigirVerificado("ana@example.com", "token-abc");
        verify(clientes).registrar(any());
        verify(correos).consumir("ana@example.com");
    }

    @Test
    void registrarSinCorreoVerificadoNoCreaLaCuenta() throws Exception {
        ClienteService clientes = mock(ClienteService.class);
        VerificacionCorreoService correos = mock(VerificacionCorreoService.class);
        doThrow(new NegocioException(HttpStatus.BAD_REQUEST, "Verifica tu correo")).when(correos)
                .exigirVerificado(any(), any());

        mvc(new ClienteController(clientes, mock(LimiteAutenticacionService.class), correos))
                .perform(post("/clientes").contentType(JSON).content(CLIENTE))
                .andExpect(status().isBadRequest());

        verifyNoInteractions(clientes);
        verify(correos, never()).consumir(any());
    }

    @Test
    void correoCodigoYVerificarLimitanPorIpYEntreganElToken() throws Exception {
        VerificacionCorreoService correos = mock(VerificacionCorreoService.class);
        LimiteAutenticacionService limite = mock(LimiteAutenticacionService.class);
        when(correos.verificarCodigo("ana@example.com", "123456")).thenReturn("tok");
        MockMvc mvc = mvc(new VerificacionCorreoController(correos, limite));

        mvc.perform(post("/clientes/correo/codigo").contentType(JSON)
                        .content("{\"correoElectronico\":\"ana@example.com\"}").with(r -> {
                            r.setRemoteAddr("10.0.0.7");
                            return r;
                        }))
                .andExpect(status().isOk());
        mvc.perform(post("/clientes/correo/verificar").contentType(JSON)
                        .content("{\"correoElectronico\":\"ana@example.com\",\"codigo\":\"123456\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("datos.token").value("tok"));
        mvc.perform(post("/clientes/correo/verificar").contentType(JSON)
                        .content("{\"correoElectronico\":\"ana@example.com\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/clientes/correo/verificar").contentType(JSON)
                        .content("{\"correoElectronico\":\"ana@example.com\",\"codigo\":\"12ab\"}"))
                .andExpect(status().isBadRequest());

        verify(limite).verificarCodigoCorreo("10.0.0.7");
        verify(correos).enviarCodigo("ana@example.com");
    }

    @Test
    void disponibilidadLimitaPorIpYListaLosCamposRepetidos() throws Exception {
        ClienteService clientes = mock(ClienteService.class);
        LimiteAutenticacionService limite = mock(LimiteAutenticacionService.class);
        when(clientes.datosDuplicados(any())).thenReturn(List.of("rfc", "telefonoMovil"));

        mvc(new ClienteController(clientes, limite, mock(VerificacionCorreoService.class)))
                .perform(post("/clientes/disponibilidad").contentType(JSON)
                        .content("{\"rfc\":\"PERA900101AB1\",\"telefonoMovil\":\"5512345678\"}")
                        .with(r -> {
                            r.setRemoteAddr("10.0.0.6");
                            return r;
                        }))
                .andExpect(status().isOk())
                .andExpect(jsonPath("datos.duplicados[0]").value("rfc"))
                .andExpect(jsonPath("datos.duplicados[1]").value("telefonoMovil"));

        verify(limite).verificarDisponibilidad("10.0.0.6");
    }

    @Test
    void disponibilidadRechazaFormatosInvalidos() throws Exception {
        mvc(new ClienteController(mock(ClienteService.class), mock(LimiteAutenticacionService.class), mock(VerificacionCorreoService.class)))
                .perform(post("/clientes/disponibilidad").contentType(JSON).content("{\"telefonoMovil\":\"12\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void desactivarUsaLaIdentidadAutenticada() throws Exception {
        ClienteService clientes = mock(ClienteService.class);

        mvc(new ClienteController(clientes, mock(LimiteAutenticacionService.class), mock(VerificacionCorreoService.class)))
                .perform(post("/clientes/desactivar").principal(usuario).contentType(JSON)
                        .content("{\"rfc\":\"PERA900101AB1\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("mensaje").value("Cliente desactivado"));

        verify(clientes).desactivar(any(), eq(7));
    }

    @Test
    void activarUsaLaIdentidadAutenticada() throws Exception {
        ClienteService clientes = mock(ClienteService.class);

        mvc(new ClienteController(clientes, mock(LimiteAutenticacionService.class), mock(VerificacionCorreoService.class)))
                .perform(post("/clientes/activar").principal(usuario).contentType(JSON)
                        .content("{\"rfc\":\"PERA900101AB1\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("mensaje").value("Cliente activado"));

        verify(clientes).activar(any(), eq(7));
    }

    @Test
    void elHistorialRecibeLaPaginaEnElCuerpo() throws Exception {
        PagoService pagos = mock(PagoService.class);
        when(pagos.historial(anyInt(), anyInt(), anyInt()))
                .thenReturn(new ListaGenericResponse<>(List.of(), 0, 20, 0, 0));
        MockMvc mvc = mvc(new PagoController(pagos, mock(LimitePagosService.class)));

        mvc.perform(post("/pagos/historial").principal(usuario).contentType(JSON).content("{}"))
                .andExpect(status().isOk()).andExpect(jsonPath("mensaje").value("Historial consultado"));
        verify(pagos).historial(7, 0, 20);

        mvc.perform(post("/pagos/historial").principal(usuario).contentType(JSON)
                .content("{\"pagina\":2,\"tamanio\":100}")).andExpect(status().isOk());
        verify(pagos).historial(7, 2, 100);
    }

    @Test
    void elHistorialRechazaPaginasFueraDeRangoYCamposExtra() throws Exception {
        PagoService pagos = mock(PagoService.class);
        MockMvc mvc = mvc(new PagoController(pagos, mock(LimitePagosService.class)));

        for (String cuerpo : List.of("{\"pagina\":-1}", "{\"tamanio\":0}", "{\"tamanio\":101}",
                "{\"usuarioId\":9}")) {
            mvc.perform(post("/pagos/historial").principal(usuario).contentType(JSON).content(cuerpo))
                    .andExpect(status().isBadRequest());
        }
        mvc.perform(get("/pagos").principal(usuario)).andExpect(status().isMethodNotAllowed());
        verifyNoInteractions(pagos);
    }
}
