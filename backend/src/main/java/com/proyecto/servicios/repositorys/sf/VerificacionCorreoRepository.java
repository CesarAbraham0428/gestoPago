package com.proyecto.servicios.repositorys.sf;

import com.proyecto.servicios.entity.sf.VerificacionCorreo;
import jakarta.persistence.LockModeType;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface VerificacionCorreoRepository extends JpaRepository<VerificacionCorreo, String> {

    /** Bloquea la fila: dos verificaciones simultáneas no pueden saltarse el límite de intentos. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select v from VerificacionCorreo v where v.correo = :correo")
    Optional<VerificacionCorreo> bloquearPorCorreo(@Param("correo") String correo);
}
