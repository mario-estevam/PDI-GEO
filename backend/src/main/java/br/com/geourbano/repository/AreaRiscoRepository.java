package br.com.geourbano.repository;

import br.com.geourbano.domain.AreaRisco;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

public interface AreaRiscoRepository extends JpaRepository<AreaRisco, Long>, JpaSpecificationExecutor<AreaRisco> {
}
