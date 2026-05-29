#!/bin/bash
# Telegram Notification Helper
# Place this file at /usr/local/bin/telegram.sh
# Source this script from other scripts to use send_telegram_message

TELEGRAM_BOT_TOKEN="your-telegram-bot-token"
TELEGRAM_CHANNEL_ID="your-channel-or-chat-id"

send_telegram_message() {
  local message="$1"
  curl -s -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
    -d chat_id="${TELEGRAM_CHANNEL_ID}" \
    -d text="$message" \
    -d parse_mode="Markdown"
}
