package com.proyecto.servicios.service.Impl;

import com.proyecto.servicios.service.EnviadorCorreo;
import com.proyecto.servicios.service.exception.NegocioException;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * Envío por la API HTTP transaccional de Brevo (POST /v3/smtp/email, cabecera api-key). Se usa HTTPS y no SMTP
 * porque varias plataformas de despliegue (Railway, Render) bloquean los puertos SMTP salientes.
 */
@Component
@Slf4j
public class BrevoEnviadorCorreo implements EnviadorCorreo {

    private final RestClient http;
    private final String apiKey;
    private final String remitenteCorreo;
    private final String remitenteNombre;

    public BrevoEnviadorCorreo(
            @Value("${gestopago.correo.brevo.url:https://api.brevo.com}") String url,
            @Value("${gestopago.correo.brevo.api-key:}") String apiKey,
            @Value("${gestopago.correo.remitente-correo:}") String remitenteCorreo,
            @Value("${gestopago.correo.remitente-nombre:GestoPago}") String remitenteNombre,
            @Value("${gestopago.correo.timeout-ms:10000}") int timeoutMs) {
        SimpleClientHttpRequestFactory fabrica = new SimpleClientHttpRequestFactory();
        fabrica.setConnectTimeout(5000);
        fabrica.setReadTimeout(timeoutMs);
        this.http = RestClient.builder().baseUrl(url).requestFactory(fabrica).build();
        this.apiKey = apiKey;
        this.remitenteCorreo = remitenteCorreo;
        this.remitenteNombre = remitenteNombre;
    }

    @Override
    public void enviar(String para, String asunto, String html, String texto) {
        enviar(para, asunto, html, texto, null, null);
    }

    @Override
    public void enviar(String para, String asunto, String html, String texto, String nombreAdjunto,
            byte[] adjunto) {
        if (apiKey.isBlank() || remitenteCorreo.isBlank()) {
            log.error("Envío de correo sin configurar: faltan BREVO_API_KEY o CORREO_REMITENTE");
            throw new NegocioException(HttpStatus.SERVICE_UNAVAILABLE, "No es posible enviar correos por ahora");
        }
        Map<String, Object> cuerpo = new HashMap<>(Map.of(
                "sender", Map.of("name", remitenteNombre, "email", remitenteCorreo),
                "to", List.of(Map.of("email", para)),
                "subject", asunto,
                "htmlContent", html,
                "textContent", texto));
        if (adjunto != null) {
            cuerpo.put("attachment", List.of(Map.of("name", nombreAdjunto,
                    "content", Base64.getEncoder().encodeToString(adjunto))));
        }
        try {
            http.post().uri("/v3/smtp/email")
                    .header("api-key", apiKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(cuerpo)
                    .retrieve()
                    .toBodilessEntity();
        } catch (RestClientException e) {
            log.error("Brevo no aceptó el envío: {}", e.getMessage());
            throw new NegocioException(HttpStatus.BAD_GATEWAY, "No pudimos enviar el correo; inténtalo de nuevo");
        }
    }
}
