#!/bin/bash
set -e

INTEGRANTE=$1
EXP_DIR="$HOME/experimento"
RES_DIR="$EXP_DIR/resultados"
CSV_FILE="$RES_DIR/dados_${INTEGRANTE}.csv"

if [[ "$INTEGRANTE" != "iago" && "$INTEGRANTE" != "ruan" ]]; then
    echo "Uso: $0 [iago|ruan]"
    exit 1
fi

cd "$EXP_DIR"

if [ "$INTEGRANTE" == "iago" ]; then
    ARQUIVO="arquivo_texto.txt"
    CEN_GZIP="Cenario_1_Texto_Gzip"
    CEN_BZIP="Cenario_2_Texto_Bzip2"
else
    ARQUIVO="arquivo_binario.bin"
    CEN_GZIP="Cenario_3_Binario_Gzip"
    CEN_BZIP="Cenario_4_Binario_Bzip2"
fi

# Cabeçalho do CSV
echo "cenario,repeticao,ferramenta,arquivo_entrada,tamanho_entrada_bytes,tamanho_saida_bytes,reducao_percentual,tempo_real_s,tempo_usuario_s,tempo_sistema_s,trocas_voluntarias,trocas_involuntarias,media_kb_rd_s,media_kb_wr_s" > "$CSV_FILE"

executar_teste() {
    local cenario=$1
    local rep=$2
    local cmd=$3
    local ext=$4
    local arquivo_saida="${ARQUIVO}.${ext}"

    echo "[$cenario] Repetição $rep/10..."

    # Inicia pidstat em segundo plano
    pidstat -d -C "^${cmd}$" 1 > "$RES_DIR/tmp_pidstat.log" 2>&1 &
    PIDSTAT_PID=$!
    sleep 0.2

    # Executa compactação com /usr/bin/time -v
    /usr/bin/time -v $cmd -k -f "$ARQUIVO" 2> "$RES_DIR/tmp_time.log"

    # Encerra pidstat
    sleep 0.2
    kill -INT $PIDSTAT_PID 2>/dev/null || true
    wait $PIDSTAT_PID 2>/dev/null || true

    # Salva logs brutos para auditoria e colagem no GPSC
    cat "$RES_DIR/tmp_time.log" >> "$RES_DIR/raw_time_${cenario}.txt"
    echo "--- Repetição $rep ---" >> "$RES_DIR/raw_pidstat_${cenario}.txt"
    cat "$RES_DIR/tmp_pidstat.log" >> "$RES_DIR/raw_pidstat_${cenario}.txt"

    # Extração das métricas do GNU Time
    TAM_IN=$(stat -c%s "$ARQUIVO")
    TAM_OUT=$(stat -c%s "$arquivo_saida")
    REDUCAO=$(python3 -c "print(round((1 - ($TAM_OUT / $TAM_IN)) * 100, 4))")
    
    T_REAL=$(grep "Elapsed (wall clock) time" "$RES_DIR/tmp_time.log" | awk '{print $NF}' | awk -F: '{ if (NF==3) print ($1*3600)+($2*60)+$3; else if (NF==2) print ($1*60)+$2; else print $1 }')
    T_USER=$(grep "User time (seconds)" "$RES_DIR/tmp_time.log" | awk '{print $NF}')
    T_SYS=$(grep "System time (seconds)" "$RES_DIR/tmp_time.log" | awk '{print $NF}')
    CTX_VOL=$(grep "Voluntary context switches" "$RES_DIR/tmp_time.log" | awk '{print $NF}')
    CTX_INV=$(grep "Involuntary context switches" "$RES_DIR/tmp_time.log" | awk '{print $NF}')

    # Extração das métricas do pidstat (média de kB_rd/s e kB_wr/s ou "Indisponivel")
    IO_STATS=$(python3 -c '
rd, wr = [], []
with open("'"$RES_DIR/tmp_pidstat.log"'") as f:
    for line in f:
        parts = line.split()
        if len(parts) >= 7 and ("gzip" in parts[-1] or "bzip2" in parts[-1]) and "Average" not in line:
            try:
                rd.append(float(parts[3].replace(",", ".")))
                wr.append(float(parts[4].replace(",", ".")))
            except ValueError:
                pass
if rd:
    print(f"{round(sum(rd)/len(rd), 2)},{round(sum(wr)/len(wr), 2)}")
else:
    print("Indisponivel,Indisponivel")
')

    echo "$cenario,$rep,$cmd,$ARQUIVO,$TAM_IN,$TAM_OUT,$REDUCAO,$T_REAL,$T_USER,$T_SYS,$CTX_VOL,$CTX_INV,$IO_STATS" >> "$CSV_FILE"
    sleep 1
}

# Alternância entre os algoritmos nas 10 repetições
for i in $(seq 1 10); do
    executar_teste "$CEN_GZIP" "$i" "gzip" "gz"
    executar_teste "$CEN_BZIP" "$i" "bzip2" "bz2"
done

rm -f "$RES_DIR/tmp_pidstat.log" "$RES_DIR/tmp_time.log"
echo "Concluído! Resultados salvos em $CSV_FILE"
