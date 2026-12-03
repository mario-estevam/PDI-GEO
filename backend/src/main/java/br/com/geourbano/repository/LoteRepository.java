package br.com.geourbano.repository;

import br.com.geourbano.domain.Lote;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface LoteRepository extends JpaRepository<Lote, Long> {

    Optional<Lote> findByCodigo(String codigo);
}
