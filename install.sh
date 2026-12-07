#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

project_dir=/opt/remnanode
compose_file="$project_dir/docker-compose.yml"
candidate=
progress_log=
animation_pid=
animation_label=
engine=(docker --host unix:///var/run/docker.sock)

fail() {
    printf 'Ошибка: %s\n' "$*" >&2
    exit 1
}

stop_animation() {
    if [[ -n $animation_pid ]]; then
        kill "$animation_pid" 2>/dev/null || true
        wait "$animation_pid" 2>/dev/null || true
        animation_pid=
        printf '\r%s...\n' "$animation_label" >&2
    fi
}

run_animated() {
    animation_label=$1
    shift
    if [[ ! -t 2 ]]; then
        printf '%s...\n' "$animation_label" >&2
        ( "$@" )
        return
    fi

    (
        while :; do
            for dots in . .. ...; do
                printf '\r%s%-3s' "$animation_label" "$dots" >&2
                sleep 0.35
            done
        done
    ) &
    animation_pid=$!

    local result=0
    ( "$@" ) >"$progress_log" 2>&1 || result=$?
    stop_animation
    if (( result != 0 )); then
        cat -- "$progress_log" >&2
    fi
    return "$result"
}

cleanup() {
    stop_animation
    if [[ -n $candidate ]]; then rm -f -- "$candidate"; fi
    if [[ -n $progress_log ]]; then rm -f -- "$progress_log"; fi
}

read_plain_compose() {
    local pending=$1 line status state=receiving
    printf '%s\n' 'YAML поступает ...' >&2
    # Without paste markers, Enter counts only after an idle prompt and a quiet line.
    while :; do
        if IFS= read -r -t 0.8 line <&3; then
            if [[ $state == ready && -z $line ]]; then
                state=confirming
                continue
            fi
            if [[ $state == confirming ]]; then
                printf '%s\n' "$pending" || return 1
                pending=
            fi
            printf '%s\n' "$pending$line" || return 1
            pending=
            state=receiving
        else
            status=$?
            (( status > 128 )) || return 1
            if [[ $state == confirming ]]; then
                if [[ -z $line ]]; then
                    if [[ -n $pending ]]; then printf '%s\n' "$pending" || return 1; fi
                    return 0
                fi
                printf '%s\n' "$pending" || return 1
                pending=
                state=receiving
            fi
            pending+=$line
            if [[ $state == receiving ]]; then
                printf '%s\n' 'Если вставка закончилась, нажмите Enter.' >&2
                state=ready
            fi
        fi
    done
}

read_compose() (
    tty_settings=$(stty -g <&3) || exit 1
    trap 'printf "\e[?2004l" >&3; stty "$tty_settings" <&3' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP

    stty -echo -echonl -icanon icrnl -igncr -inlcr min 1 time 0 <&3 || exit 1
    printf '\e[?2004h' >&3
    paste_start=$'\e[200~'
    paste_end=$'\e[201~'
    receiving=false
    printf '%s\n' \
        '[1/5] Вставьте содержимое docker-compose.yml из панели Remnawave.' \
        'После вставки нажмите Enter. Ввод скрыт.' >&2

    IFS= read -r -n 1 first <&3 || exit 1
    [[ -n $first ]] || exit 0
    if [[ $first != $'\e' ]]; then
        read_plain_compose "$first"
        exit $?
    fi

    # Bracketed paste distinguishes Enter from newlines inside the pasted YAML.
    while IFS= read -r line <&3; do
        if [[ -n $first ]]; then
            line=$first$line
            if [[ $line != "$paste_start"* ]]; then
                printf '%s\n' "$line" || exit 1
                read_plain_compose ''
                exit $?
            fi
            line=${line#"$paste_start"}
            first=
        fi
        if [[ $line == *"$paste_end" ]]; then
            line=${line%"$paste_end"}
            if [[ -n $line ]]; then printf '%s\n' "$line" || exit 1; fi
            exit 0
        fi
        printf '%s\n' "$line" || exit 1
        if [[ $receiving == false && $line =~ [^[:space:]] ]]; then
            printf '%s\n' 'YAML поступает ...' >&2
            receiving=true
        fi
    done
    exit 1
)

with_apt_lock_retry() {
    local output result remaining
    local deadline=$((SECONDS + 300))
    local lock_error='Could not get lock /var/(lib/(dpkg|apt)|cache/apt)/[^[:space:]]+.*(held by process|Resource temporarily unavailable)|dpkg (frontend|database|status database) lock (was locked|is locked) by another process'

    while :; do
        if output=$(LC_ALL=C "$@" 2>&1); then
            if [[ -n $output ]]; then printf '%s\n' "$output"; fi
            return 0
        else
            result=$?
        fi

        if ! grep -Eq "$lock_error" <<<"$output"; then
            printf '%s\n' "$output" >&2
            return "$result"
        fi
        remaining=$((deadline - SECONDS))
        if (( remaining <= 0 )); then
            printf '%s\n' "$output" 'APT занят другим процессом спустя 5 минут ожидания.' >&2
            return "$result"
        fi
        sleep "$((remaining < 5 ? remaining : 5))" || return "$result"
    done
}

ensure_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        printf '%s\n' 'Устанавливаю Docker Engine и Compose из официального источника Docker.'
        docker_installer=$(mktemp) || return 1
        trap 'rm -f -- "$docker_installer"' EXIT
        curl --proto '=https' -fsSL --retry 3 https://get.docker.com -o "$docker_installer" || return 1
        with_apt_lock_retry sh "$docker_installer" || return 1
    fi

    if ! "${engine[@]}" compose version >/dev/null 2>&1; then
        command -v apt-get >/dev/null 2>&1 ||
            fail 'Для установленного Docker нужен плагин Docker Compose V2.'
        printf '%s\n' 'Устанавливаю плагин Docker Compose V2.'
        with_apt_lock_retry apt-get update || return 1
        if apt-cache show docker-compose-plugin >/dev/null 2>&1; then
            with_apt_lock_retry apt-get install -y docker-compose-plugin || return 1
        elif apt-cache show docker-compose-v2 >/dev/null 2>&1; then
            with_apt_lock_retry apt-get install -y docker-compose-v2 || return 1
        fi
        "${engine[@]}" compose version >/dev/null 2>&1 ||
            fail 'Для установленного Docker нужен плагин Docker Compose V2.'
    fi

    if ! "${engine[@]}" info >/dev/null 2>&1; then
        printf '%s\n' 'Запускаю службу Docker.'
        command -v systemctl >/dev/null 2>&1 && systemctl start docker ||
            fail 'Не удалось запустить локальный Docker.'
    fi
    "${engine[@]}" info >/dev/null 2>&1 || fail 'Локальный Docker недоступен.'
}

[[ $(uname -s) == Linux ]] || fail 'Запустите установщик на Linux-сервере.'
(( EUID == 0 )) || fail 'Запустите установщик от root или через sudo.'
{ exec 3<>/dev/tty; } 2>/dev/null || fail 'Запустите установщик в интерактивном терминале.'

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

[[ ! -L $project_dir ]] || fail "Каталог $project_dir должен быть обычным каталогом."
mkdir -p -m 700 -- "$project_dir"
[[ $(stat -c '%u' -- "$project_dir") == 0 ]] ||
    fail "Владельцем $project_dir должен быть root."
if (( 8#$(stat -c '%a' -- "$project_dir") & 0022 )); then
    fail "Каталог $project_dir доступен для записи другим пользователям."
fi
exec 9<"$project_dir"
flock -n 9 || fail 'В этом каталоге уже запущен другой установщик.'
[[ ! -L $compose_file && ( ! -e $compose_file || -f $compose_file ) ]] ||
    fail "$compose_file должен быть обычным файлом."

candidate=$(mktemp "$project_dir/.docker-compose.XXXXXX.yml")
read_compose >"$candidate" || fail 'Ввод прерван. Запустите установщик повторно.'
[[ -s $candidate ]] || fail 'Получен пустой docker-compose.yml.'

if [[ -f $compose_file ]] && ! cmp -s -- "$compose_file" "$candidate"; then
    fail "В $compose_file уже сохранена другая конфигурация."
fi

cd -- "$project_dir"
unset DOCKER_CONTEXT DOCKER_HOST
progress_log=$(mktemp "$project_dir/.install-progress.XXXXXX")
run_animated '[2/5] YAML получен. Подготавливаю Docker ' ensure_docker ||
    fail 'Не удалось подготовить Docker.'
printf '%s\n' '[3/5] Проверяю конфигурацию Compose ...'
compose=("${engine[@]}" compose --project-directory "$project_dir")
if ! services=$("${compose[@]}" -f "$candidate" config --services 2>/dev/null); then
    fail 'Docker Compose не смог прочитать YAML. Скопируйте конфигурацию заново из панели.'
fi
if ! grep -Fxq remnanode <<<"$services"; then
    fail 'В YAML отсутствует сервис remnanode. Скопируйте конфигурацию ноды из панели.'
fi

if [[ ! -e $compose_file ]]; then
    mv -T -- "$candidate" "$compose_file"
    candidate=
fi
chmod 600 -- "$compose_file"

compose+=(-f "$compose_file")
if ! run_animated '[4/5] YAML сохранён. Запускаю контейнер remnanode ' \
    "${compose[@]}" up -d --wait --wait-timeout 120 remnanode; then
    fail "Запуск Docker Compose завершился ошибкой. Конфигурация сохранена в $compose_file."
fi
"${compose[@]}" ps remnanode
printf '\n%s\n' '[5/5] Контейнер remnanode запущен.'
printf '%s\n' \
    "Конфигурация сохранена в $compose_file." \
    'В панели Remnawave нажмите Next, выберите Config Profile и нажмите Create.' \
    'Разрешите вход на NODE_PORT только с IP панели Remnawave.'
