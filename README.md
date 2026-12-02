# RemnaNode Installer

Устанавливает Remnawave Node на Linux-сервере из `docker-compose.yml`, скопированного из панели Remnawave. Требуются Bash, `curl` и доступ `root` или `sudo`. Если Docker отсутствует, установщик скачивает [официальный скрипт Docker](https://get.docker.com/).

1. В панели Remnawave откройте **Nodes → Management → +**, заполните параметры ноды и нажмите **Copy docker-compose.yml**.
2. В межсетевом экране сервера разрешите вход на `NODE_PORT` только с IP-адреса панели.
3. Выполните команду ниже в интерактивной SSH-сессии. При входе под `root` можно убрать `sudo`.

   ```bash
   installer="$(curl --proto '=https' -fsSL https://raw.githubusercontent.com/Equinox-e/remnanode_installer/55c77024fd4200ca4cbd7cd0c78f5f5866fa79b2/install.sh)" && sudo bash -c "$installer"
   ```

4. Вставьте YAML целиком и нажмите Enter. Если терминал передаёт вставку обычным текстом, дождитесь сообщения «Если вставка закончилась, нажмите Enter». Ввод YAML скрыт. На этапах `[2/5]` и `[4/5]` точки меняются, пока скрипт подготавливает Docker и запускает контейнер. Последний статус подтверждает запуск контейнера.
5. В панели нажмите **Next**, выберите **Config Profile**, нажмите **Create** и проверьте, что нода подключилась.

Установщик сохраняет файл в `/opt/remnanode/docker-compose.yml` с правами `0600` и ждёт запуска сервиса `remnanode` в Docker Compose. Повторный запуск принимает тот же YAML. Другой YAML установщик отклоняет, если файл уже существует.

Статус и последние логи можно проверить на сервере.

```bash
sudo docker compose -f /opt/remnanode/docker-compose.yml ps
sudo docker compose -f /opt/remnanode/docker-compose.yml logs --tail 50 remnanode
```

[Официальная инструкция Remnawave](https://docs.rw/install/remnawave-node/)
