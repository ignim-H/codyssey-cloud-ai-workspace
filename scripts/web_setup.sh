#!/usr/bin/env bash
# 인스턴스 안에서 실행: Nginx 설치 → 응답 페이지 작성 → 실행 확인 → HTTP 200 확인
set -u
echo "\$ sudo apt-get update -qq && sudo apt-get install -y -qq nginx"
sudo apt-get update -qq && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nginx > /tmp/nginx_install.log 2>&1 && echo "(설치 완료: $(nginx -v 2>&1))"
echo
echo "\$ systemctl is-active nginx && systemctl is-enabled nginx"
systemctl is-active nginx; systemctl is-enabled nginx
echo
echo "\$ echo '<h1>Codyssey 3-1 ...</h1>' | sudo tee /var/www/html/index.html"
printf '<!doctype html>\n<html lang="ko"><meta charset="utf-8"><title>codyssey 3-1</title>\n<h1>Codyssey 3-1: 클라우드 작업 공간</h1>\n<p>host=%s, written at %s</p>\n</html>\n' "$(hostname)" "$(date -u +%FT%TZ)" | sudo tee /var/www/html/index.html
echo
echo "\$ curl -I http://localhost"
curl -sI http://localhost
echo "\$ curl -s http://localhost"
curl -s http://localhost
