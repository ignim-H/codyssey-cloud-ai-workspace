#!/usr/bin/env bash
# CloudShell: 내 PC 에서 만든 '공개 키'만 AWS 키 페어로 가져온다 (개인 키는 PC 밖으로 나가지 않음)
#   bash cs_import_key.sh <키 이름> <공개 키 파일>
set -euo pipefail
KEY="$1"; PUB="$2"; export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2
echo "\$ aws ec2 import-key-pair --key-name $KEY --public-key-material fileb://$PUB"
aws ec2 import-key-pair --key-name "$KEY" --public-key-material "fileb://$PUB" \
  --tag-specifications "ResourceType=key-pair,Tags=[{Key=Name,Value=$KEY}]" \
  --query '{KeyName:KeyName,KeyPairId:KeyPairId,KeyFingerprint:KeyFingerprint}' --output json
echo "\$ aws ec2 describe-key-pairs --key-names $KEY"
aws ec2 describe-key-pairs --key-names "$KEY" --query 'KeyPairs[0].{KeyName:KeyName,KeyPairId:KeyPairId,KeyType:KeyType,CreateTime:CreateTime}' --output json
