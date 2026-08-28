#!/bin/bash
set -e

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

log() {
    echo -e "${GREEN}[INFO] $1${NC}"
}

error_exit() {
    echo -e "${RED}[ERROR] $1${NC}" >&2
    exit 1
}

# Путь берем из переменной окружения, которую передает Ansible
SRC_DIR="${SRC_DIR:-/tmp/kaspersky_install}"

log "Используем SRC_DIR: $SRC_DIR"

# ---------------------------------------------------------
# 0. Установка необходимых утилит
# ---------------------------------------------------------
log "Проверка наличия утилиты expect..."
if ! command -v expect &> /dev/null; then
    log "Установка expect..."
    # Сначала обновим кэш, чтобы apt нашел пакет
    apt-get update -y > /dev/null 2>&1 || true
    apt-get install -y expect > /dev/null 2>&1
    log "Expect установлен"
else
    log "Expect уже установлен"
fi

# Функция поиска последнего RPM
find_latest_rpm() {
    local pattern=$1
    local dir=$2
    local latest=$(ls -1 "$dir"/$pattern 2>/dev/null | sort -V | tail -n 1)
    echo "$latest"
}

# ---------------------------------------------------------
# 1. Установка klnagent64
# ---------------------------------------------------------
log "Поиск и установка последней версии Kaspersky klnagent64..."

KLN_PKG=$(find_latest_rpm "klnagent64-*.rpm" "$SRC_DIR")

if [ -n "$KLN_PKG" ] && [ -f "$KLN_PKG" ]; then
    log "Найден пакет: $(basename $KLN_PKG)"
    # На всякий
    rpm -Uvh --force "$KLN_PKG"

    /usr/bin/expect << 'EOD'
    set timeout 60
    spawn /opt/kaspersky/klnagent64/lib/bin/setup/postinstall.pl

    sleep 5
    send "q\r"

    sleep 5
    send "Y\r"

    expect "DNS-name"
    send "10.38.94.5\r"

    expect "port number"
    send "\r"

    expect "ssl port number"
    send "\r"

    expect "SSL encryption"
    send "\r"

    expect "gateway mode"
    send "\r"

    expect eof
EOD
    log "Kaspersky Agent настроен"
else
    error_exit "Пакет Kaspersky klnagent64 не найден в $SRC_DIR"
fi

# ---------------------------------------------------------
# 2. Установка KESL
# ---------------------------------------------------------
log "Поиск и установка последней версии Kaspersky Endpoint Security (KESL)..."

KESL_PKG=$(find_latest_rpm "kesl-[0-9]*.rpm" "$SRC_DIR")

if [ -n "$KESL_PKG" ] && [ -f "$KESL_PKG" ]; then
    log "Найден пакет: $(basename $KESL_PKG)"
    rpm -Uvh --force "$KESL_PKG"

    log "Запуск автоматической настройки KESL..."
    /usr/bin/expect << 'EOD'
    set timeout 120
    spawn /opt/kaspersky/kesl/bin/kesl-setup.pl

    expect "Light Agent mode"
    send "\r"
    sleep 5

    expect "Response Agent mode"
    send "\r"
    sleep 5

    expect "locales"
    send "\r"
    sleep 5

    expect "License Agreement"
    send "\r"
    sleep 5

    send "q\r"
    sleep 5

    expect "License Agreement"
    send "y\r"
    sleep 5

    expect "Privacy Policy"
    send "y\r"
    sleep 5

    expect "Kaspersky Security Network Statement"
    send "y\r"
    sleep 5

    send "\r"
    sleep 30

    expect "updatable kernel"
    send "\r"

    expect eof
EOD
    log "Kaspersky Endpoint Security (KESL) успешно настроен"
else
    error_exit "Пакет KESL не найден в $SRC_DIR"
fi

# ---------------------------------------------------------
# 3. Установка KESL-GUI
# ---------------------------------------------------------
log "Поиск и установка Kaspersky Endpoint Security GUI..."

KESL_GUI_PKG=$(find_latest_rpm "kesl-gui-*.rpm" "$SRC_DIR")

if [ -n "$KESL_GUI_PKG" ] && [ -f "$KESL_GUI_PKG" ]; then
    log "Найден пакет: $(basename $KESL_GUI_PKG)"
    rpm -Uvh --force "$KESL_GUI_PKG"
    log "Kaspersky Endpoint Security GUI установлен"
else
    error_exit "Пакет KESL-GUI не найден в $SRC_DIR"
fi

# ---------------------------------------------------------
# 4. Исправление зависимостей через apt (если нужно)
# ---------------------------------------------------------
log "Проверка и установка недостающих зависимостей..."
apt-get install -f -y || true

log "Все компоненты Kaspersky успешно установлены!"
