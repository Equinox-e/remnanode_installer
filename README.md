# RemnaNode Installer

Устанавливает Remnawave Node на Linux-сервере из `docker-compose.yml`, скопированного из панели Remnawave. Требуются Bash, `curl` и доступ `root` или `sudo`. Если Docker отсутствует, установщик скачивает [официальный скрипт Docker](https://get.docker.com/).

1. В панели Remnawave откройте **Nodes → Management → +**, заполните параметры ноды и нажмите **Copy docker-compose.yml**.
2. В межсетевом экране сервера разрешите вход на `NODE_PORT` только с IP-адреса панели.
3. Выполните команду ниже в интерактивной SSH-сессии с поддержкой bracketed paste, например в Windows Terminal или iTerm2. При входе под `root` можно убрать `sudo`.

   ```bash
   installer="$(curl --proto '=https' -fsSL https://raw.githubusercontent.com/Equinox-e/remnanode_installer/33ad98bb070a336b1720730e4013359d4156f30b/install.sh)" && sudo bash -c "$installer"
   ```

4. Вставьте YAML целиком и один раз нажмите Enter. Во время вставки многострочного YAML появится сообщение `YAML поступает ...`. Ввод скрыт, поскольку в YAML есть ключ ноды. На этапах `[2/5]` и `[4/5]` точки меняются, пока Docker подготавливается и запускает контейнер. Последний статус подтверждает запуск контейнера.
5. В панели нажмите **Next**, выберите **Config Profile**, нажмите **Create** и проверьте, что нода подключилась.

Установщик сохраняет файл в `/opt/remnanode/docker-compose.yml` с правами `0600` и ждёт запуска сервиса `remnanode` в Docker Compose. Повторный запуск принимает тот же YAML. Другой YAML установщик отклоняет, если файл уже существует.

Статус и последние логи можно проверить на сервере.

```bash
sudo docker compose -f /opt/remnanode/docker-compose.yml ps
sudo docker compose -f /opt/remnanode/docker-compose.yml logs --tail 50 remnanode
```

[Официальная инструкция Remnawave](https://docs.rw/install/remnawave-node/)
