#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

project_dir=/opt/remnanode
compose_file="$project_dir/docker-compose.yml"
candidate=
docker_installer=
engine=(docker --host unix:///var/run/docker.sock)

fail() {
    printf 'Ошибка: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    if [[ -n $candidate ]]; then rm -f -- "$candidate"; fi
    if [[ -n $docker_installer ]]; then rm -f -- "$docker_installer"; fi
}

read_compose() (
    tty_settings=$(stty -g <&3) || exit 1
    trap 'stty "$tty_settings" <&3' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP

    # Noncanonical mode preserves lines longer than the TTY's canonical buffer.
    stty -echo -echonl -icanon min 1 time 0 <&3 || exit 1
    receiving=false
    printf '%s\n' \
        '[1/5] Вставьте содержимое docker-compose.yml из панели Remnawave.' \
        'После YAML введите END на отдельной строке и нажмите Enter. Ввод скрыт.' >&2
    while IFS= read -r line <&3; do
        if [[ $line == END ]]; then
            exit 0
        fi
        printf '%s\n' "$line" || exit 1
        if [[ $receiving == false && $line =~ [^[:space:]] ]]; then
            printf '%s\n' 'YAML поступает ... Завершите вставку строкой END.' >&2
            receiving=true
        fi
    done
    exit 1
)

ensure_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        printf '%s\n' 'Устанавливаю Docker Engine и Compose из официального источника Docker.'
        docker_installer=$(mktemp)
        curl --proto '=https' -fsSL --retry 3 https://get.docker.com -o "$docker_installer"
        sh "$docker_installer"
    fi

    if ! "${engine[@]}" compose version >/dev/null 2>&1; then
        command -v apt-get >/dev/null 2>&1 ||
            fail 'Для установленного Docker нужен плагин Docker Compose V2.'
        printf '%s\n' 'Устанавливаю плагин Docker Compose V2.'
        apt-get update
        if apt-cache show docker-compose-plugin >/dev/null 2>&1; then
            apt-get install -y docker-compose-plugin
        elif apt-cache show docker-compose-v2 >/dev/null 2>&1; then
            apt-get install -y docker-compose-v2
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
{ exec 3</dev/tty; } 2>/dev/null || fail 'Запустите установщик в интерактивном терминале.'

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
printf '%s\n' '[2/5] YAML получен. Проверяю Docker Engine и Docker Compose ...'
ensure_docker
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

printf '%s\n' '[4/5] YAML проверен и сохранён. Запускаю контейнер remnanode ...'
compose+=(-f "$compose_file")
if ! "${compose[@]}" up -d --wait --wait-timeout 120 remnanode; then
    fail "Запуск Docker Compose завершился ошибкой. Конфигурация сохранена в $compose_file."
fi
"${compose[@]}" ps remnanode
printf '\n%s\n' '[5/5] Контейнер remnanode запущен.'
printf '%s\n' \
    "Конфигурация сохранена в $compose_file." \
    'В панели Remnawave нажмите Next, выберите Config Profile и нажмите Create.' \
    'Разрешите вход на NODE_PORT только с IP панели Remnawave.'
