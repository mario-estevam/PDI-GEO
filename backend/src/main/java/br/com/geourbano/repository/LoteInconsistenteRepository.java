package br.com.geourbano.repository;

import br.com.geourbano.domain.LoteInconsistente;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;

public interface LoteInconsistenteRepository extends JpaRepository<LoteInconsistente, Long> {

    List<LoteInconsistente> findByLoteReferenciaIdAndTipoInconsistencia(Long loteReferenciaId, String tipoInconsistencia);
}
