#!/bin/bash
set -e

echo "=== 1. Instalando ferramentas ==="
sudo apt update && sudo apt install -y gzip bzip2 time sysstat python3-pandas python3-matplotlib

EXP_DIR="$HOME/experimento"
mkdir -p "$EXP_DIR/resultados"
cd "$EXP_DIR"

echo "=== 2. Registrando ambiente e versões ==="
{
    echo "Data: $(date)"
    echo "--- Sistema Operacional ---"
    cat /etc/os-release
    echo "--- Kernel ---"
    uname -a
    echo "--- CPU ---"
    lscpu | grep -E "Model name|CPU\(s\)|Thread|Core"
    echo "--- Memória ---"
    free -h
    echo "--- Versões das Ferramentas ---"
    gzip --version | head -n 1
    bzip2 --version 2>&1 | head -n 1
    /usr/bin/time --version | head -n 1
    pidstat -V | head -n 1
} > "$EXP_DIR/resultados/ambiente.txt"

echo "=== 3. Gerando arquivo_binario.bin (500.000.000 bytes) ==="
if [ ! -f "arquivo_binario.bin" ]; then
    dd if=/dev/urandom of=arquivo_binario.bin bs=1000000 count=500 status=progress
fi

echo "=== 4. Gerando arquivo_texto.txt (500.000.000 bytes) ==="
if [ ! -f "arquivo_texto.txt" ]; then
    python3 -c '
linha = "Sistemas Operacionais Debian - Analise comparativa de desempenho entre Gzip e Bzip2 em linha de comando.\n"
bloco = linha * 10000
alvo = 500_000_000
escrito = 0
with open("arquivo_texto.txt", "wb") as f:
    while escrito < alvo:
        chunk = bloco.encode("utf-8")
        if escrito + len(chunk) > alvo:
            chunk = chunk[:alvo - escrito]
        f.write(chunk)
        escrito += len(chunk)
'
fi

echo "=== 5. Calculando Hashes SHA-256 e Tamanhos ==="
{
    ls -la arquivo_texto.txt arquivo_binario.bin
    sha256sum arquivo_texto.txt arquivo_binario.bin
} | tee "$EXP_DIR/resultados/hashes_entrada.txt"

echo "Preparação concluída com sucesso em $EXP_DIR!"
