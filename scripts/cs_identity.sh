#!/usr/bin/env bash
# CloudShell 에서 실행: 지금 누구로, 어느 리전에서 작업하는지 확인
echo "\$ aws sts get-caller-identity"
aws sts get-caller-identity
echo "\$ echo \$AWS_REGION"
echo "$AWS_REGION"
