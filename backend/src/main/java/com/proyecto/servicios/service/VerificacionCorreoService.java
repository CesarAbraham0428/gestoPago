package com.proyecto.servicios.service;

import com.proyecto.servicios.entity.sf.VerificacionCorreo;
import com.proyecto.servicios.repositorys.sf.ClientesRepository;
import com.proyecto.servicios.repositorys.sf.VerificacionCorreoRepository;
import com.proyecto.servicios.service.exception.DatosDuplicadosException;
import com.proyecto.servicios.service.exception.NegocioException;
import com.proyecto.servicios.utils.Texto;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.List;
import org.apache.commons.codec.digest.DigestUtils;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Comprueba que quien se registra controla el correo que escribió. Es independiente del segundo factor del login
 * (TOTP): aquí se manda un código de 6 dígitos al correo; al acertarlo se entrega un token de un solo uso, ligado a
 * ese correo, que {@code POST /clientes} debe presentar. El código vence pronto, admite pocos intentos y no se puede
 * pedir otro hasta pasada una espera.
 *
 * {@link #enviarCodigo} no es transaccional a propósito: la llamada HTTP a Brevo no debe sostener una transacción.
 */
@Service
public class VerificacionCorreoService {

    public static final String CABECERA_TOKEN = "X-Verificacion-Correo";

    private static final SecureRandom ALEATORIO = new SecureRandom();
    private static final String ASUNTO = "Tu código de verificación de GestoPago";

    private final VerificacionCorreoRepository verificaciones;
    private final ClientesRepository clientes;
    private final EnviadorCorreo enviador;
    private final Clock clock;
    private final Duration vigencia;
    private final Duration vigenciaToken;
    private final Duration espera;
    private final int maximoIntentos;

    @Autowired
    public VerificacionCorreoService(VerificacionCorreoRepository verificaciones, ClientesRepository clientes,
            EnviadorCorreo enviador,
            @Value("${gestopago.app.correo.vigencia-minutos:10}") long vigenciaMinutos,
            @Value("${gestopago.app.correo.vigencia-token-minutos:30}") long vigenciaTokenMinutos,
            @Value("${gestopago.app.correo.espera-reenvio-segundos:60}") long esperaSegundos,
            @Value("${gestopago.app.correo.max-intentos:5}") int maximoIntentos) {
        this(verificaciones, clientes, enviador, Clock.systemUTC(), Duration.ofMinutes(vigenciaMinutos),
                Duration.ofMinutes(vigenciaTokenMinutos), Duration.ofSeconds(esperaSegundos), maximoIntentos);
    }

    VerificacionCorreoService(VerificacionCorreoRepository verificaciones, ClientesRepository clientes,
            EnviadorCorreo enviador, Clock clock, Duration vigencia, Duration vigenciaToken, Duration espera,
            int maximoIntentos) {
        this.verificaciones = verificaciones;
        this.clientes = clientes;
        this.enviador = enviador;
        this.clock = clock;
        this.vigencia = vigencia;
        this.vigenciaToken = vigenciaToken;
        this.espera = espera;
        this.maximoIntentos = maximoIntentos;
    }

    public void enviarCodigo(String correoEscrito) {
        String correo = Texto.correo(correoEscrito);
        if (clientes.existsByCorreoElectronicoIgnoreCase(correo)) {
            throw new DatosDuplicadosException(List.of(DatosDuplicadosException.CORREO));
        }
        Instant ahora = clock.instant();
        VerificacionCorreo v = verificaciones.findById(correo).orElseGet(VerificacionCorreo::new);
        if (v.getEnviadoEn() != null && ahora.isBefore(v.getEnviadoEn().plus(espera))) {
            long segundos = Duration.between(ahora, v.getEnviadoEn().plus(espera)).toSeconds() + 1;
            throw new NegocioException(HttpStatus.TOO_MANY_REQUESTS,
                    "Espera un momento antes de pedir otro código", segundos);
        }
        String codigo = "%06d".formatted(ALEATORIO.nextInt(1_000_000));
        v.setCorreo(correo);
        v.setCodigoHash(hash(correo, codigo));
        v.setIntentos(0);
        v.setEnviadoEn(ahora);
        v.setExpiraEn(ahora.plus(vigencia));
        v.setTokenHash(null);
        v.setTokenExpiraEn(null);
        verificaciones.save(v);
        try {
            enviador.enviar(correo, ASUNTO, html(codigo), texto(codigo));
        } catch (RuntimeException e) {
            verificaciones.deleteById(correo); // sin código entregado no hay por qué hacer esperar al usuario
            throw e;
        }
    }

    /** Valida el código y devuelve el token que {@code POST /clientes} presentará. Un intento fallido queda contado. */
    @Transactional(noRollbackFor = NegocioException.class)
    public String verificarCodigo(String correoEscrito, String codigo) {
        String correo = Texto.correo(correoEscrito);
        VerificacionCorreo v = verificaciones.bloquearPorCorreo(correo).orElseThrow(this::codigoInvalido);
        Instant ahora = clock.instant();
        if (v.getTokenHash() != null) {
            throw codigoInvalido(); // ya canjeado; se conserva la fila para no invalidar el token emitido
        }
        if (!ahora.isBefore(v.getExpiraEn())) {
            verificaciones.delete(v);
            throw codigoInvalido();
        }
        if (!iguales(v.getCodigoHash(), hash(correo, codigo))) {
            v.setIntentos(v.getIntentos() + 1);
            if (v.getIntentos() >= maximoIntentos) {
                verificaciones.delete(v);
                throw new NegocioException(HttpStatus.UNAUTHORIZED,
                        "Demasiados códigos incorrectos; pide uno nuevo");
            }
            throw new NegocioException(HttpStatus.UNAUTHORIZED, "Código de verificación incorrecto");
        }
        String token = aleatorioUrl();
        v.setTokenHash(hash(correo, token));
        v.setTokenExpiraEn(ahora.plus(vigenciaToken));
        return token;
    }

    /** Falla si el token no corresponde a un código aceptado, vigente y de este mismo correo. */
    @Transactional(readOnly = true)
    public void exigirVerificado(String correoEscrito, String token) {
        String correo = Texto.correo(correoEscrito);
        VerificacionCorreo v = token == null ? null : verificaciones.findById(correo).orElse(null);
        if (v == null || v.getTokenHash() == null || !clock.instant().isBefore(v.getTokenExpiraEn())
                || !iguales(v.getTokenHash(), hash(correo, token))) {
            throw new NegocioException(HttpStatus.BAD_REQUEST,
                    "Verifica tu correo electrónico para crear la cuenta");
        }
    }

    /** Se invoca solo tras crear la cuenta: si el alta falla (p. ej. un dato repetido) el token sigue sirviendo. */
    @Transactional
    public void consumir(String correoEscrito) {
        verificaciones.deleteById(Texto.correo(correoEscrito));
    }

    private NegocioException codigoInvalido() {
        return new NegocioException(HttpStatus.UNAUTHORIZED, "Código de verificación incorrecto o vencido");
    }

    private static String hash(String correo, String secreto) {
        return DigestUtils.sha256Hex(correo + ":" + secreto);
    }

    private static boolean iguales(String a, String b) {
        return MessageDigest.isEqual(a.getBytes(StandardCharsets.UTF_8), b.getBytes(StandardCharsets.UTF_8));
    }

    private static String aleatorioUrl() {
        byte[] bytes = new byte[32];
        ALEATORIO.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    /**
     * Correo con cabecera de marca, tarjeta con una casilla blanca por dígito, vigencia y consejo de seguridad.
     * Solo tablas y estilos en línea (lo que los clientes de correo respetan); los íconos son entidades HTML.
     */
    private String html(String codigo) {
        String celdas = codigo.chars().mapToObj(d -> "<td align=\"center\" style=\"background:#ffffff;border-radius:8px;"
                + "width:40px;height:52px;font-family:Arial,Helvetica,sans-serif;font-size:26px;font-weight:bold;"
                + "color:#1f1f1f\">" + (char) d + "</td>").collect(java.util.stream.Collectors.joining());
        String fuente = "font-family:Arial,Helvetica,sans-serif;";
        return "<table role=\"presentation\" width=\"100%\" cellpadding=\"0\" cellspacing=\"0\" "
                + "style=\"max-width:480px;margin:0 auto;border:1px solid #e3e7ee;border-radius:16px;"
                + "border-collapse:separate;overflow:hidden;" + fuente + "color:#1f1f1f\">"
                // Cabecera de marca
                + "<tr><td style=\"background:#0f5c47;padding:18px 24px;color:#ffffff;font-size:20px;"
                + "font-weight:bold\">&#128274;&nbsp; GestoPago</td></tr>"
                + "<tr><td style=\"padding:24px\">"
                + "<p style=\"margin:0 0 8px;font-size:22px;font-weight:bold\">Verifica tu correo</p>"
                + "<p style=\"margin:0 0 20px;font-size:14px;line-height:1.5;color:#3c4043\">Usa este código para "
                + "continuar con tu registro en GestoPago.</p>"
                // Tarjeta del código
                + "<table role=\"presentation\" width=\"100%\" cellpadding=\"0\" cellspacing=\"0\" "
                + "style=\"background:#eff2f8;border-radius:16px\"><tr><td style=\"padding:20px 22px\">"
                + "<p style=\"margin:0 0 14px;font-size:14px;color:#3c4043\">Código de verificación:</p>"
                + "<table role=\"presentation\" cellpadding=\"0\" cellspacing=\"6\" "
                + "style=\"border-collapse:separate;margin:0 0 0 -6px\"><tr>" + celdas + "</tr></table>"
                + "<p style=\"margin:16px 0 0;font-size:13px;color:#3c4043\">&#9203;&nbsp; Vence en "
                + vigencia.toMinutes() + " minutos</p>"
                + "</td></tr></table>"
                // Consejo de seguridad
                + "<table role=\"presentation\" width=\"100%\" cellpadding=\"0\" cellspacing=\"0\" "
                + "style=\"margin-top:18px;background:#fff8e6;border-left:4px solid #f4b400;border-radius:8px\">"
                + "<tr><td style=\"padding:12px 14px;font-size:13px;line-height:1.5;color:#3c4043\">"
                + "<b>Por tu seguridad</b>, no compartas este código con nadie. GestoPago nunca te lo pedirá por "
                + "teléfono, mensaje ni redes sociales.</td></tr></table>"
                + "<p style=\"margin:18px 0 0;font-size:13px;line-height:1.5;color:#5f6368\">&#10067; ¿No fuiste tú? "
                + "Ignora este correo con tranquilidad: no se creará ninguna cuenta ni se hará ningún cambio.</p>"
                + "</td></tr>"
                + "<tr><td style=\"background:#f7f8fa;padding:14px 24px;font-size:12px;color:#80868b\">"
                + "Mensaje automático de GestoPago. Por favor, no respondas a este correo.</td></tr>"
                + "</table>";
    }

    private String texto(String codigo) {
        return ("Tu código de verificación de GestoPago es %s. Vence en %d minutos. "
                + "Por tu seguridad, no lo compartas con nadie. "
                + "Si no fuiste tú, ignora este correo: no se creará ninguna cuenta ni se hará ningún cambio.")
                .formatted(codigo, vigencia.toMinutes());
    }
}
