#!/usr/bin/env bash
# 인스턴스 안에서 실행 (보너스): 끄기 전/다시 켠 뒤에 같은 항목을 찍어 무엇이 남고 사라지는지 비교
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
md() { curl -s -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }
echo "instance-id   : $(md instance-id)"
echo "public-ipv4   : $(md public-ipv4)"
echo "local-ipv4    : $(md local-ipv4)"
echo "boot time     : $(uptime -s)  (uptime $(uptime -p))"
echo "home marker   : $(cat ~/marker_home.txt 2>/dev/null || echo '(없음)')"
echo "/tmp marker   : $(cat /tmp/marker_tmp.txt 2>/dev/null || echo '(없음)')"
echo "nginx         : active=$(systemctl is-active nginx) enabled=$(systemctl is-enabled nginx)"
echo "index.html    : $(head -c 60 /var/www/html/index.html 2>/dev/null | tr -d '\n')"
echo "curl -I       : $(curl -sI http://localhost | head -n 1 | tr -d '\r')"
echo "bg process    : $(pgrep -f 'sleep 99999' >/dev/null && echo '실행 중' || echo '없음')"
echo "AI_API_KEY env: $(printenv | grep -c AI_API_KEY)"
echo "root volume   : $(lsblk -no SIZE,SERIAL /dev/nvme0n1 2>/dev/null | head -n1)"
