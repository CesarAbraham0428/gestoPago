package com.proyecto.servicios.service;

/** Puerto de salida para mandar un correo transaccional; falla con una excepción si no se pudo entregar al proveedor. */
public interface EnviadorCorreo {

    void enviar(String para, String asunto, String html, String texto);

    /** Igual que {@link #enviar(String, String, String, String)}, con un archivo adjunto (p. ej. un PDF). */
    void enviar(String para, String asunto, String html, String texto, String nombreAdjunto, byte[] adjunto);
}
