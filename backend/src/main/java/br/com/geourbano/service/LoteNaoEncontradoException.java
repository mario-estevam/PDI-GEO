package br.com.geourbano.service;

public class LoteNaoEncontradoException extends RuntimeException {

    public LoteNaoEncontradoException(String codigo) {
        super("Lote nao encontrado: " + codigo);
    }
}
