package com.proyecto.servicios.controller;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.proyecto.servicios.models.response.CatalogosResponse;
import com.proyecto.servicios.service.CatalogoService;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

class CatalogoControllerTest {

    private final CatalogoService service = mock(CatalogoService.class);
    private final MockMvc mvc = MockMvcBuilders.standaloneSetup(new CatalogoController(service)).build();

    @Test
    void catalogosDevuelveLasListasEnElFormatoComun() throws Exception {
        when(service.obtener()).thenReturn(new CatalogosResponse(List.of("México"), List.of("Mexicana"), List.of("Docente")));

        mvc.perform(get("/catalogos")).andExpect(status().isOk())
                .andExpect(jsonPath("codigo").value(0))
                .andExpect(jsonPath("datos.paises[0]").value("México"))
                .andExpect(jsonPath("datos.nacionalidades[0]").value("Mexicana"))
                .andExpect(jsonPath("datos.ocupaciones[0]").value("Docente"));
    }
}
