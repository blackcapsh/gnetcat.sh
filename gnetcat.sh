#!/usr/bin/env bash
# ==============================================================================
# TCPPing - Monitor visual e interactivo de puertos TCP (Estilo gping)
# ==============================================================================

# Requiere Bash 4.0+ para arrays asociativos
if ((BASH_VERSINFO[0] < 4)); then
    echo "Error: Este script requiere Bash versión 4.0 o superior." >&2
    exit 1
fi

# ================= Variables y Configuración =================
INTERVAL=1
GRAPH_WIDTH=40
BLOCKS=(" " "▂" "▃" "▄" "▅" "▆" "▇" "█")

# Arrays para la lógica
declare -a TARGETS_IP
declare -a TARGETS_PORT
declare -a TARGET_LIST
declare -A HIST_MS
declare -A HIST_STATE
declare -A TOTAL_PINGS
declare -A SUCCESS_PINGS

# Códigos de color ANSI
C_RESET="\033[0m"
C_RED="\033[1;31m"
C_GREEN="\033[1;32m"
C_CYAN="\033[1;36m"
C_YELLOW="\033[1;33m"
C_MAGENTA="\033[1;35m"
C_GRAY="\033[1;30m"
C_BOLD="\033[1m"

# ================= Funciones de Ayuda =================
show_usage() {
    echo -e "${C_BOLD}Uso:${C_RESET} $0 -i <IPs> -p <Puertos> [-t <Intervalo>]"
    echo ""
    echo -e "${C_BOLD}Opciones:${C_RESET}"
    echo "  -i  Lista de IPs separadas por comas (Ej: 192.168.1.1,10.0.0.1)"
    echo "  -p  Lista de puertos separados por comas (Ej: 22,80,443)"
    echo "  -t  Intervalo de sondeo en segundos (Defecto: 1)"
    echo ""
    echo -e "${C_BOLD}Ejemplos:${C_RESET}"
    echo "  $0 -i 1.1.1.1 -p 443,80"
    echo "  $0 -i 10.0.0.5,10.0.0.6 -p 22"
    exit 1
}

# Verificación de dependencias necesarias
check_dependencies() {
    local deps=("timeout" "tput" "date")
    for cmd in "${deps[@]}"; do
        if ! command -v "$cmd" &> /dev/null; then
            echo -e "${C_RED}Error:${C_RESET} El comando '$cmd' no está instalado o no está en el PATH."   
            exit 1
        fi
    done
}

# Manejo de la salida limpia (Ctrl+C)
cleanup() {
    tput cnorm # Restaurar cursor
    tput ed    # Limpiar pantalla final
    echo -e "\n${C_BOLD}--- Resumen de Monitoreo ---${C_RESET}"

    for t_idx in "${!TARGET_LIST[@]}"; do
        local target="${TARGET_LIST[$t_idx]}"
        local total="${TOTAL_PINGS[$t_idx]:-0}"
        local success="${SUCCESS_PINGS[$t_idx]:-0}"

        if (( total > 0 )); then
            local pct=$(( success * 100 / total ))
        else
            local pct=0
        fi

        # Colorear el porcentaje
        local pct_color=$C_GREEN
        if (( pct < 50 )); then pct_color=$C_RED
        elif (( pct < 100 )); then pct_color=$C_CYAN; fi

        echo -e "Objetivo ${C_BOLD}$target${C_RESET} -> Uptime: ${pct_color}${pct}%${C_RESET} (${success}/${total} pings exitosos)"
    done
    echo ""
    exit 0
}
trap cleanup SIGINT

# ================= Procesamiento de Argumentos =================
while getopts "i:p:t:h" opt; do
    case $opt in
        i) IFS=',' read -r -a TARGETS_IP <<< "$OPTARG" ;;
        p) IFS=',' read -r -a TARGETS_PORT <<< "$OPTARG" ;;
        t) INTERVAL="$OPTARG" ;;
        h|*) show_usage ;;
    esac
done

if [[ ${#TARGETS_IP[@]} -eq 0 || ${#TARGETS_PORT[@]} -eq 0 ]]; then
    show_usage
fi

check_dependencies

# Mapeo de N x M (Todos contra todos)
for ip in "${TARGETS_IP[@]}"; do
    for port in "${TARGETS_PORT[@]}"; do
        TARGET_LIST+=("$ip:$port")
    done
done

# Inicializar historiales para la gráfica
for t_idx in "${!TARGET_LIST[@]}"; do
    TOTAL_PINGS[$t_idx]=0
    SUCCESS_PINGS[$t_idx]=0
    for (( i=0; i<GRAPH_WIDTH; i++ )); do
        HIST_MS["${t_idx}_${i}"]=-1
        HIST_STATE["${t_idx}_${i}"]=0 # 0=DOWN, 1=UP
    done
done

# ================= Lógica Principal =================

tput civis # Ocultar el cursor para evitar parpadeos
tput clear # Limpieza inicial

while true; do
    # Reposicionar el cursor arriba a la izquierda (smoother clear)
    tput cup 0 0

    echo -e "${C_BOLD}TCPPing - Monitoreo Visual${C_RESET} (Presiona Ctrl+C para salir)"
    echo -e "Intervalo: ${INTERVAL}s | Objetivos: ${#TARGET_LIST[@]}\n"

    for t_idx in "${!TARGET_LIST[@]}"; do
        target="${TARGET_LIST[$t_idx]}"
        ip="${target%%:*}"
        port="${target##*:}"

        # 1. Medir latencia usando /dev/tcp y timeout
        start_ts=$(date +%s%3N)
        # Hacemos una redirección de bash silenciosa. 1 segundo de timeout por defecto.
        timeout 1 bash -c "echo >/dev/tcp/$ip/$port" 2>/dev/null
        exit_code=$?
        end_ts=$(date +%s%3N)

        elapsed=$((end_ts - start_ts))

        # 2. Registrar datos
        TOTAL_PINGS[$t_idx]=$((TOTAL_PINGS[$t_idx] + 1))

        if [[ $exit_code -eq 0 ]]; then
            is_up=1
            SUCCESS_PINGS[$t_idx]=$((SUCCESS_PINGS[$t_idx] + 1))
            status_text="${C_GREEN}[UP]${C_RESET} ${elapsed}ms"
        else
            is_up=0
            # Si falla por timeout, fijar en 1000ms para consistencia
            elapsed=1000
            status_text="${C_RED}[DOWN]${C_RESET} timeout"
        fi

        # 3. Desplazar array de historia simulada
        for (( i=0; i<GRAPH_WIDTH-1; i++ )); do
            HIST_MS["${t_idx}_${i}"]=${HIST_MS["${t_idx}_$((i+1))"]}
            HIST_STATE["${t_idx}_${i}"]=${HIST_STATE["${t_idx}_$((i+1))"]}
        done
        # Agregar el último valor a la derecha
        HIST_MS["${t_idx}_$((GRAPH_WIDTH-1))"]=$elapsed
        HIST_STATE["${t_idx}_$((GRAPH_WIDTH-1))"]=$is_up

        # 4. Dibujar la cabecera del objetivo
        # $(tput el) limpia desde el cursor hasta el final de la línea
        echo -e "${C_BOLD}► $target${C_RESET} : $status_text$(tput el)"

        # 5. Dibujar la gráfica
        graph_line=""
        for (( i=0; i<GRAPH_WIDTH; i++ )); do
            state=${HIST_STATE["${t_idx}_${i}"]}
            ms=${HIST_MS["${t_idx}_${i}"]}

            if [[ $ms -eq -1 ]]; then
                graph_line+="${C_GRAY}·${C_RESET}" # Vacío (historial aún no llenado)
            elif [[ $state -eq 0 ]]; then
                graph_line+="${C_RED}x${C_RESET}" # DOWN
            else
                # 1. Calcular la altura del bloque (tope en ~70ms para la altura máxima '█')
                block_idx=$(( ms / 10 ))
                if (( block_idx > 7 )); then block_idx=7; fi
                if (( block_idx < 0 )); then block_idx=0; fi

                # 2. Semáforo de colores ampliado (5 niveles de sensibilidad)
                if (( ms < 10 )); then
                    bar_color=$C_CYAN      # < 10ms: Excelente (Celeste)
                elif (( ms < 30 )); then
                    bar_color=$C_GREEN     # 10 - 30ms: Bueno (Verde)
                elif (( ms < 60 )); then
                    bar_color=$C_YELLOW    # 30 - 60ms: Aceptable (Amarillo)
                elif (( ms < 100 )); then
                    bar_color=$C_MAGENTA   # 60 - 100ms: Peligro (Magenta)
                else
                    bar_color=$C_RED       # > 100ms: Crítico (Rojo)
                fi

                graph_line+="${bar_color}${BLOCKS[$block_idx]}${C_RESET}"
            fi
        done

        echo -e "  [$graph_line]$(tput el)"
        echo -e "$(tput el)" # Espaciado limpio entre gráficas
    done

    # Borrar cualquier remanente de texto si la ventana cambia de tamaño
    tput ed

    sleep "$INTERVAL"
done