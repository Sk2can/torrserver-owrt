# === НАСТРОЙКИ (проверьте ваши пути) ===
PROG_PATH="/opt/torrserver/TorrServer-linux-arm64"
CONF_PATH="/opt/torrserver/config"
RAM_CACHE_PATH="/tmp/torrserver_cache"
SERVER_PORT="8090"

# === 1. Создание init-скрипта службы с кэшем в RAM ===
cat << EOF > /etc/init.d/torrserver
#!/bin/sh /etc/rc.common

START=99
STOP=10
USE_PROCD=1

PROG="$PROG_PATH"
CONF_DIR="$CONF_PATH"
CACHE_DIR="$RAM_CACHE_PATH"
PORT="$SERVER_PORT"

start_service() {
    # Создаём папку настроек во флеше и папку кэша в RAM (/tmp)
    mkdir -p "\$CONF_DIR"
    mkdir -p "\$CACHE_DIR"

    # Если файла настроек ещё нет, создаём базовый конфиг с кэшем в ОЗУ (32 МБ для 256 МБ RAM)
    if [ ! -f "\$CONF_DIR/settings.json" ]; then
        cat << 'JSON' > "\$CONF_DIR/settings.json"
{
  "BitTorr": {
    "CacheSize": 33554432,
    "ReaderReadAHead": 60,
    "PreloadCache": 25,
    "UseDisk": false,
    "TorrentsSavePath": "$RAM_CACHE_PATH",
    "RemoveCacheOnDrop": true,
    "ConnectionsLimit": 40
  }
}
JSON
    fi

    procd_open_instance
    procd_set_param command "\$PROG" -p "\$PORT" -d "\$CONF_DIR"
    procd_set_param respawn
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}

stop_service() {
    # Очищаем кэш в RAM при остановке службы
    rm -rf "\$CACHE_DIR"/*
}
EOF

chmod +x "$PROG_PATH" 2>/dev/null
chmod +x /etc/init.d/torrserver
/etc/init.d/torrserver enable
/etc/init.d/torrserver restart

# === 2. Интеграция в меню LuCI (Сервисы -> TorrServer) ===
mkdir -p /usr/share/luci/menu.d
cat << 'EOF' > /usr/share/luci/menu.d/luci-app-torrserver.json
{
    "admin/services/torrserver": {
        "title": "TorrServer",
        "order": 90,
        "action": {
            "type": "view",
            "path": "torrserver/main"
        }
    }
}
EOF

# === 3. Создание страницы с переходом в вебку и встроенным фреймом ===
mkdir -p /www/luci-static/resources/view/torrserver
cat << EOF > /www/luci-static/resources/view/torrserver/main.js
'use strict';
'require view';

return view.extend({
    render: function() {
        var url = window.location.protocol + '//' + window.location.hostname + ':$SERVER_PORT';
        return E('div', { 'class': 'cbi-map' }, [
            E('h2', {}, 'TorrServer'),
            E('div', { 'class': 'cbi-section' }, [
                E('p', {}, 'Служба запущена, кэш работает в оперативной памяти (RAM).'),
                E('a', {
                    'class': 'btn cbi-button cbi-button-apply',
                    'href': url,
                    'target': '_blank',
                    'style': 'margin-right: 10px;'
                }, '↗ Открыть веб-интерфейс в новой вкладке (' + url + ')')
            ]),
            E('iframe', {
                'src': url,
                'style': 'width: 100%; height: 75vh; border: 1px solid #ccc; margin-top: 15px; border-radius: 4px;'
            })
        ]);
    },
    handleSaveApply: null,
    handleSave: null,
    handleReset: null
});
EOF

# === 4. Сброс кэша LuCI и перезапуск веб-сервера ===
rm -rf /tmp/luci-*
/etc/init.d/rpcd restart
/etc/init.d/uhttpd restart

echo "Готово! Обновите страницу LuCI (F5) и откройте Сервисы -> TorrServer."