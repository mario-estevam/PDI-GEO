package br.com.geourbano.web;

import br.com.geourbano.service.LoteNaoEncontradoException;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class ApiExceptionHandler {

    @ExceptionHandler(LoteNaoEncontradoException.class)
    @ResponseStatus(HttpStatus.NOT_FOUND)
    public Map<String, Object> loteNaoEncontrado(LoteNaoEncontradoException excecao) {
        return corpo("lote_nao_encontrado", excecao.getMessage());
    }

    @ExceptionHandler(IllegalArgumentException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, Object> argumentoInvalido(IllegalArgumentException excecao) {
        return corpo("requisicao_invalida", excecao.getMessage());
    }

    @ExceptionHandler(IllegalStateException.class)
    @ResponseStatus(HttpStatus.UNPROCESSABLE_ENTITY)
    public Map<String, Object> estadoInvalido(IllegalStateException excecao) {
        return corpo("calculo_impossivel", excecao.getMessage());
    }

    private Map<String, Object> corpo(String erro, String mensagem) {
        Map<String, Object> corpo = new LinkedHashMap<>();
        corpo.put("erro", erro);
        corpo.put("mensagem", mensagem);
        return corpo;
    }
}
