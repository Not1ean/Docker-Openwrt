#!/bin/sh
# Чистый API вызов - ВСЕ ЛОГИ В stderr

PUBLIC_REQUEST_ID="$1"

# 🔥 ВСЕ ЛОГИ В stderr (>&2)
DEVICE_ID=$(uci get uboost-router.@uboost[0].user_id 2>/dev/null)
if [ -z "$DEVICE_ID" ]; then
    DEVICE_ID=$(uci get uboost-router.config.user_id 2>/dev/null)
fi
if [ -z "$DEVICE_ID" ]; then
    DEVICE_ID="66051e06-64e4-4269-a5b5-8d74d6e234a7"
fi

echo "Using Device ID: $DEVICE_ID" >&2  # 🔥 ЛОГ В stderr

# 🔥 ВЫПОЛНЯЕМ CURL И ВОЗВРАЩАЕМ ТОЛЬКО КОНФИГ
curl -s \
  -H "X-Device-Id: $DEVICE_ID" \
  -H "User-Agent: uboost-router/1.12.12.39" \
  --connect-timeout 10 \
  --max-time 30 \
  "https://wroubst.click/router-api/v1/download-anonymous-key?public_request_id=${PUBLIC_REQUEST_ID}&key_type=youtube"

exit $?
