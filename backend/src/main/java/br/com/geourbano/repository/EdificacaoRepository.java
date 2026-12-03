package br.com.geourbano.repository;

import br.com.geourbano.domain.Edificacao;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;

public interface EdificacaoRepository extends JpaRepository<Edificacao, Long> {

    List<Edificacao> findByLoteId(Long loteId);
}
