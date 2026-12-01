package com.proyecto.servicios.service;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.*;

import com.proyecto.servicios.entity.sf.VerificacionCorreo;
import com.proyecto.servicios.repositorys.sf.ClientesRepository;
import com.proyecto.servicios.repositorys.sf.VerificacionCorreoRepository;
import com.proyecto.servicios.service.exception.DatosDuplicadosException;
import com.proyecto.servicios.service.exception.NegocioException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpStatus;

class VerificacionCorreoServiceTest {

    private static final Instant AHORA = Instant.parse("2026-01-01T12:00:00Z");
    private static final String CORREO = "ana@example.com";

    private final Map<String, VerificacionCorreo> tabla = new HashMap<>();
    private final VerificacionCorreoRepository verificaciones = mock(VerificacionCorreoRepository.class);
    private final ClientesRepository clientes = mock(ClientesRepository.class);
    private final EnviadorCorreo enviador = mock(EnviadorCorreo.class);

    @BeforeEach
    void preparar() {
        when(verificaciones.findById(anyString())).thenAnswer(i -> Optional.ofNullable(tabla.get(i.getArgument(0))));
        when(verificaciones.bloquearPorCorreo(anyString()))
                .thenAnswer(i -> Optional.ofNullable(tabla.get(i.getArgument(0))));
        when(verificaciones.save(any())).thenAnswer(i -> {
            VerificacionCorreo v = i.getArgument(0);
            tabla.put(v.getCorreo(), v);
            return v;
        });
        doAnswer(i -> tabla.remove(i.<String>getArgument(0))).when(verificaciones).deleteById(anyString());
        doAnswer(i -> tabla.remove(i.<VerificacionCorreo>getArgument(0).getCorreo())).when(verificaciones)
                .delete(any());
    }

    private VerificacionCorreoService servicioA(Instant instante) {
        return new VerificacionCorreoService(verificaciones, clientes, enviador,
                Clock.fixed(instante, ZoneOffset.UTC), Duration.ofMinutes(10), Duration.ofMinutes(30),
                Duration.ofSeconds(60), 3);
    }

    /** Envía el código y lo recupera del cuerpo del correo, como lo leería el usuario. */
    private String enviarYLeerCodigo(VerificacionCorreoService servicio) {
        servicio.enviarCodigo("  ANA@Example.com ");
        ArgumentCaptor<String> texto = ArgumentCaptor.forClass(String.class);
        verify(enviador, atLeastOnce()).enviar(eq(CORREO), anyString(), anyString(), texto.capture());
        Matcher m = Pattern.compile("\\b(\\d{6})\\b").matcher(texto.getValue());
        assertTrue(m.find());
        return m.group(1);
    }

    private static NegocioException falla(Runnable accion) {
        return assertThrows(NegocioException.class, accion::run);
    }

    @Test
    void enviaUnCodigoDeSeisDigitosGuardandoSoloSuHash() {
        String codigo = enviarYLeerCodigo(servicioA(AHORA));

        VerificacionCorreo v = tabla.get(CORREO);
        assertEquals(6, codigo.length());
        assertNotEquals(codigo, v.getCodigoHash());
        assertEquals(64, v.getCodigoHash().length());
        assertEquals(AHORA.plus(Duration.ofMinutes(10)), v.getExpiraEn());
    }

    @Test
    void elCorreoHtmlMuestraUnaCasillaPorDigito() {
        String codigo = enviarYLeerCodigo(servicioA(AHORA));
        ArgumentCaptor<String> html = ArgumentCaptor.forClass(String.class);
        verify(enviador).enviar(eq(CORREO), anyString(), html.capture(), anyString());

        for (char digito : codigo.toCharArray()) {
            assertTrue(html.getValue().contains("color:#1f1f1f\">" + digito + "</td>"));
        }
        assertEquals(6, html.getValue().split("<td align=\"center\"", -1).length - 1);
        assertTrue(html.getValue().contains("Vence en 10 minutos"));
    }

    @Test
    void noMandaCodigoAUnCorreoQueYaTieneCuenta() {
        when(clientes.existsByCorreoElectronicoIgnoreCase(CORREO)).thenReturn(true);

        assertThrows(DatosDuplicadosException.class, () -> servicioA(AHORA).enviarCodigo(CORREO));
        verifyNoInteractions(enviador);
    }

    @Test
    void elReenvioRespetaLaEsperaYDespuesReemplazaElCodigo() {
        enviarYLeerCodigo(servicioA(AHORA));

        NegocioException espera = falla(() -> servicioA(AHORA.plusSeconds(10)).enviarCodigo(CORREO));
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, espera.getStatus());
        assertEquals(51L, espera.getReintentarEnSegundos());

        servicioA(AHORA.plusSeconds(61)).enviarCodigo(CORREO);
        verify(enviador, times(2)).enviar(eq(CORREO), anyString(), anyString(), anyString());
    }

    @Test
    void siElProveedorFallaNoQuedaCodigoNiEspera() {
        doThrow(new NegocioException(HttpStatus.BAD_GATEWAY, "x")).when(enviador)
                .enviar(anyString(), anyString(), anyString(), anyString());

        assertEquals(HttpStatus.BAD_GATEWAY, falla(() -> servicioA(AHORA).enviarCodigo(CORREO)).getStatus());
        assertTrue(tabla.isEmpty());
    }

    @Test
    void elCodigoCorrectoEntregaUnTokenLigadoAlCorreo() {
        VerificacionCorreoService servicio = servicioA(AHORA.plusSeconds(120));
        String codigo = enviarYLeerCodigo(servicioA(AHORA));

        String token = servicio.verificarCodigo(CORREO, codigo);

        assertDoesNotThrow(() -> servicio.exigirVerificado(CORREO, token));
        assertEquals(HttpStatus.BAD_REQUEST, falla(() -> servicio.exigirVerificado(CORREO, "otro")).getStatus());
        assertEquals(HttpStatus.BAD_REQUEST, falla(() -> servicio.exigirVerificado(CORREO, null)).getStatus());
        // El token de un correo no sirve para otro.
        assertEquals(HttpStatus.BAD_REQUEST,
                falla(() -> servicio.exigirVerificado("otra@example.com", token)).getStatus());
    }

    @Test
    void elCodigoSoloSirveUnaVezYElTokenEmitidoSobrevive() {
        VerificacionCorreoService servicio = servicioA(AHORA);
        String codigo = enviarYLeerCodigo(servicio);
        String token = servicio.verificarCodigo(CORREO, codigo);

        assertEquals(HttpStatus.UNAUTHORIZED, falla(() -> servicio.verificarCodigo(CORREO, codigo)).getStatus());
        assertDoesNotThrow(() -> servicio.exigirVerificado(CORREO, token));
    }

    @Test
    void unCodigoIncorrectoSumaIntentosYAlLlegarAlMaximoSeBorra() {
        VerificacionCorreoService servicio = servicioA(AHORA);
        String codigo = enviarYLeerCodigo(servicio);
        String malo = codigo.equals("000000") ? "111111" : "000000";

        assertEquals("Código de verificación incorrecto", falla(() -> servicio.verificarCodigo(CORREO, malo)).getMessage());
        assertEquals(1, tabla.get(CORREO).getIntentos());
        falla(() -> servicio.verificarCodigo(CORREO, malo));
        NegocioException tope = falla(() -> servicio.verificarCodigo(CORREO, malo));

        assertTrue(tope.getMessage().startsWith("Demasiados"));
        assertTrue(tabla.isEmpty());
        // Ya con el código borrado, ni el correcto sirve: hay que pedir otro.
        assertEquals(HttpStatus.UNAUTHORIZED, falla(() -> servicio.verificarCodigo(CORREO, codigo)).getStatus());
    }

    @Test
    void unCodigoVencidoSeRechazaYSeBorra() {
        String codigo = enviarYLeerCodigo(servicioA(AHORA));

        NegocioException vencido = falla(() -> servicioA(AHORA.plus(Duration.ofMinutes(10)))
                .verificarCodigo(CORREO, codigo));

        assertEquals(HttpStatus.UNAUTHORIZED, vencido.getStatus());
        assertTrue(tabla.isEmpty());
    }

    @Test
    void elTokenVenceYConsumirLoElimina() {
        String codigo = enviarYLeerCodigo(servicioA(AHORA));
        String token = servicioA(AHORA).verificarCodigo(CORREO, codigo);

        assertEquals(HttpStatus.BAD_REQUEST,
                falla(() -> servicioA(AHORA.plus(Duration.ofMinutes(30))).exigirVerificado(CORREO, token)).getStatus());

        servicioA(AHORA).consumir(CORREO);
        assertEquals(HttpStatus.BAD_REQUEST, falla(() -> servicioA(AHORA).exigirVerificado(CORREO, token)).getStatus());
    }
}
