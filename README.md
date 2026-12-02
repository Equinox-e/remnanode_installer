# RemnaNode Installer

Устанавливает Remnawave Node на Linux-сервере из `docker-compose.yml`, скопированного из панели Remnawave. Требуются Bash, `curl` и доступ `root` или `sudo`. Если Docker отсутствует, установщик скачивает [официальный скрипт Docker](https://get.docker.com/).

1. В панели Remnawave откройте **Nodes → Management → +**, заполните параметры ноды и нажмите **Copy docker-compose.yml**.
2. В межсетевом экране сервера разрешите вход на `NODE_PORT` только с IP-адреса панели.
3. Выполните в интерактивной SSH-сессии команду ниже. При входе под `root` можно убрать `sudo`.

   ```bash
   installer="$(curl --proto '=https' -fsSL https://raw.githubusercontent.com/Equinox-e/remnanode_installer/0cc22dbb12d61d27acfdeec27ad4848a99b78b49/install.sh)" && sudo bash -c "$installer"
   ```

4. Вставьте YAML. С новой строки введите `END` и нажмите Enter. Терминал скрывает ввод, поскольку в YAML есть секретный ключ ноды.
5. В панели нажмите **Next**, выберите **Config Profile**, нажмите **Create** и проверьте, что нода подключилась.

Установщик сохраняет файл в `/opt/remnanode/docker-compose.yml` с правами `0600` и ждёт запуска сервиса `remnanode` в Docker Compose. Повторный запуск принимает тот же YAML. Другой YAML установщик отклоняет, если файл уже существует.

Статус и последние логи можно проверить на сервере.

```bash
sudo docker compose -f /opt/remnanode/docker-compose.yml ps
sudo docker compose -f /opt/remnanode/docker-compose.yml logs --tail 50 remnanode
```

[Официальная инструкция Remnawave](https://docs.rw/install/remnawave-node/)
