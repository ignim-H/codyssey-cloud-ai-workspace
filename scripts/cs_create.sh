#!/usr/bin/env bash
# CloudShell 에서 실행 (서울 리전): 보안 그룹(22/tcp ← 내 IP/32) + t3.micro Ubuntu 24.04 인스턴스 1대
#   bash cs_create.sh <내 공인 IP> <키페어 이름>
set -euo pipefail
MYIP="$1"; KEY="$2"; R=ap-northeast-2; NAME=codyssey-practice
export AWS_REGION=$R AWS_DEFAULT_REGION=$R
VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
echo "\$ aws ec2 create-security-group --group-name ${NAME}-sg --vpc-id $VPC ..."
SG=$(aws ec2 create-security-group --group-name ${NAME}-sg --description "codyssey 3-1 SSH from my IP only" --vpc-id "$VPC" \
     --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${NAME}-sg}]" --query GroupId --output text)
echo "$SG"
echo "\$ aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 22 --cidr ${MYIP}/32"
aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port 22 --cidr "${MYIP}/32" \
  --query 'SecurityGroupRules[].{Id:SecurityGroupRuleId,Port:FromPort,Cidr:CidrIpv4}' --output table
AMI=$(aws ssm get-parameter --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id --query Parameter.Value --output text)
echo "\$ aws ec2 run-instances --image-id $AMI (Ubuntu 24.04 LTS) --instance-type t3.micro --key-name $KEY --security-group-ids $SG \\"
echo "    --block-device-mappings 8GiB gp3 --credit-specification CpuCredits=standard --tag Name=$NAME"
IID=$(aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro --key-name "$KEY" --security-group-ids "$SG" \
  --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":8,"VolumeType":"gp3","DeleteOnTermination":true}}]' \
  --credit-specification CpuCredits=standard --metadata-options HttpTokens=required \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME}]" "ResourceType=volume,Tags=[{Key=Name,Value=${NAME}-root}]" \
  --query 'Instances[0].InstanceId' --output text)
echo "$IID"
echo "\$ aws ec2 wait instance-running --instance-ids $IID"
aws ec2 wait instance-running --instance-ids "$IID" && echo "(running)"
bash "$(dirname "$0")/cs_describe.sh" "$IID"
