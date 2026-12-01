package com.proyecto.servicios.entity.sf;

import jakarta.persistence.*;
import java.time.Instant;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/** Código enviado al correo de quien se registra (y, ya aceptado, el token que lo respalda en el alta). */
@Entity
@Table(name = "verificaciones_correo")
@Getter
@Setter
@NoArgsConstructor
public class VerificacionCorreo {
    @Id
    @Column(length = 100)
    private String correo;

    @Column(name = "codigo_hash", nullable = false, length = 64)
    private String codigoHash;

    @Column(nullable = false)
    private int intentos;

    @Column(name = "enviado_en", nullable = false)
    private Instant enviadoEn;

    @Column(name = "expira_en", nullable = false)
    private Instant expiraEn;

    @Column(name = "token_hash", length = 64)
    private String tokenHash;

    @Column(name = "token_expira_en")
    private Instant tokenExpiraEn;
}
