#!/usr/bin/env bash
# 인스턴스 안에서 실행: 접속한 곳이 인스턴스 안인지 확인
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
md() { curl -s -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }
for c in hostname whoami "uname -r" "grep PRETTY_NAME /etc/os-release" "python3 --version"; do echo "\$ $c"; eval "$c"; done
echo "\$ curl http://169.254.169.254/latest/meta-data/instance-id   # 인스턴스 메타데이터 (IMDSv2)"
md instance-id; echo
echo "\$ curl .../meta-data/instance-type ; .../placement/region ; .../local-ipv4"
md instance-type; echo; md placement/region; echo; md local-ipv4; echo
