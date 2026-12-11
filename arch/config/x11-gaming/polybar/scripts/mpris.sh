#!/usr/bin/env bash
# mpris module: "<icon> title - artist", dimmed when paused
playerctl --follow metadata --format '{{status}}|{{title}} - {{artist}}' 2>/dev/null |
while IFS='|' read -r status text; do
  text=${text//%\{/(}                   # "%{" would start a polybar tag
  case $status in
    Playing) echo "󰐊 $text" ;;
    Paused)  echo "%{F#a6adc8}󰏤 $text%{F-}" ;;
    *)       echo ;;
  esac
done
