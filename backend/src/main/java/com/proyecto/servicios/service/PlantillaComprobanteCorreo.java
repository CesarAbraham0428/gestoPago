package com.proyecto.servicios.service;

import com.proyecto.servicios.service.ComprobantePdf.DatosComprobante;
import org.springframework.web.util.HtmlUtils;

/**
 * Cuerpo del correo que acompaña al comprobante en PDF: la misma banda de color del ticket con el resultado y el
 * total, y debajo lo esencial (servicio, costo y referencia) para no tener que abrir el adjunto. Usa tablas y
 * estilos en línea porque los clientes de correo no entienden CSS externo.
 */
final class PlantillaComprobanteCorreo {

    private PlantillaComprobanteCorreo() { }

    static String resumen(DatosComprobante d) {
        return d.estado().equals("APROBADO")
                ? "Tu pago de " + ComprobantePdf.dinero(d.total()) + " se aplicó correctamente."
                : "No se pudo aplicar tu pago de " + ComprobantePdf.dinero(d.monto())
                        + "; no se realizó ningún cargo y el importe ya está de vuelta en tu saldo.";
    }

    static String html(DatosComprobante d) {
        boolean aprobado = d.estado().equals("APROBADO");
        String color = aprobado ? "#0f5c47" : "#a6261c";
        String oscuro = aprobado ? "#0a4435" : "#7a1b13";
        String tenue = aprobado ? "#ddebe5" : "#fbe3e0";
        String titulo = aprobado ? "Pago confirmado" : "Pago rechazado";
        String servicio = d.servicio() == null ? e(d.titulo()) : e(d.titulo()) + "<br><span style=\"font-weight:400;"
                + "font-size:13px;color:#55625b\">" + e(d.servicio()) + "</span>";
        String aviso = aprobado ? "" : """
                <tr><td style="padding:0 32px 8px">
                  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:%s;border-radius:12px">
                    <tr>
                      <td width="34" valign="top" style="padding:15px 0 16px 16px;font-size:18px;color:%s">&#9432;</td>
                      <td style="padding:16px 16px 16px 8px;font-size:14px;line-height:1.5;color:%s">
                        <strong>No se realizó ningún cargo.</strong> El importe ya está de vuelta en tu saldo, así
                        que puedes intentarlo de nuevo cuando quieras.
                      </td>
                    </tr>
                  </table>
                </td></tr>""".formatted(tenue, color, color);
        return """
                <div style="background:#f3f5f2;padding:28px 12px;font-family:Arial,Helvetica,sans-serif;color:#15201b">
                <table role="presentation" align="center" width="100%%" cellpadding="0" cellspacing="0" style="max-width:520px;margin:auto">
                  <tr><td style="padding:0 4px 14px;font-size:17px;font-weight:700;color:#0f5c47;letter-spacing:.2px">GestoPago</td></tr>
                  <tr><td style="background:#ffffff;border-radius:18px;border:1px solid #d8dfd9;overflow:hidden">
                    <table role="presentation" width="100%%" cellpadding="0" cellspacing="0">
                      <tr><td bgcolor="%1$s" style="background:%1$s;background-image:linear-gradient(135deg,%1$s,%2$s);padding:30px 32px 28px;border-radius:18px 18px 0 0">
                        <table role="presentation" cellpadding="0" cellspacing="0"><tr>
                          <td width="34" height="34" align="center" style="background:rgba(255,255,255,.22);border-radius:17px;color:#ffffff;font-size:18px;font-weight:700;line-height:34px">%3$s</td>
                          <td style="padding-left:12px;color:#ffffff;font-size:17px;font-weight:700">%4$s</td>
                        </tr></table>
                        <div style="margin-top:22px;color:#ffffff;font-size:42px;font-weight:800;letter-spacing:-1px">%5$s</div>
                        <div style="margin-top:6px;color:rgba(255,255,255,.8);font-size:13px">%6$s</div>
                      </td></tr>
                      <tr><td style="padding:26px 32px 18px">
                        <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="border:1px solid #e8ece8;border-radius:12px;background:#f9fbf9">
                          <tr><td style="padding:16px 18px;border-bottom:1px solid #e8ece8">
                            <div style="font-size:12px;color:#55625b;text-transform:uppercase;letter-spacing:.6px">Servicio</div>
                            <div style="margin-top:4px;font-size:16px;font-weight:700">%7$s</div>
                          </td></tr>
                          <tr><td style="padding:16px 18px;border-bottom:1px solid #e8ece8">
                            <div style="font-size:12px;color:#55625b;text-transform:uppercase;letter-spacing:.6px">Costo</div>
                            <div style="margin-top:4px;font-size:16px;font-weight:700">%5$s</div>
                          </td></tr>
                          <tr><td style="padding:16px 18px">
                            <div style="font-size:12px;color:#55625b;text-transform:uppercase;letter-spacing:.6px">Referencia (UPC)</div>
                            <div style="margin-top:4px;font-size:19px;font-weight:700;letter-spacing:1.5px;font-family:Consolas,'Courier New',monospace;color:%1$s">%8$s</div>
                          </td></tr>
                        </table>
                      </td></tr>
                      %9$s
                      <tr><td style="padding:12px 32px 30px;font-size:13px;line-height:1.6;color:#55625b">
                        &#128206; Adjuntamos tu comprobante en PDF con todos los detalles. Conserva la referencia
                        para cualquier aclaración.
                      </td></tr>
                    </table>
                  </td></tr>
                  <tr><td align="center" style="padding:16px 8px 0;font-size:12px;color:#55625b">GestoPago · Este es un correo automático, no respondas a este mensaje.</td></tr>
                </table>
                </div>""".formatted(color, oscuro, aprobado ? "&#10003;" : "&#10005;", titulo,
                ComprobantePdf.dinero(d.total()), ComprobantePdf.fecha(d.fecha()), servicio, e(d.upc()), aviso);
    }

    private static String e(String texto) {
        return HtmlUtils.htmlEscape(texto);
    }
}
