#!/usr/bin/env bash
# CloudShell 에서 실행 (서울 리전): 보안 그룹(22/tcp ← 내 IP/32) + t3.micro Ubuntu 24.04 인스턴스 1대
#   bash cs_create.sh <내 공인 IP> <키페어 이름>
set -euo pipefail
MYIP="$1"; KEY="$2"; R=ap-northeast-2; NAME=codyssey-practice
export AWS_REGION=$R AWS_DEFAULT_REGION=$R
VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
SG=$(aws ec2 describe-security-groups --filters Name=group-name,Values=${NAME}-sg Name=vpc-id,Values="$VPC" --query 'SecurityGroups[0].GroupId' --output text)
if [ "$SG" = "None" ] || [ -z "$SG" ]; then
  echo "\$ aws ec2 create-security-group --group-name ${NAME}-sg --vpc-id $VPC ..."
  SG=$(aws ec2 create-security-group --group-name ${NAME}-sg --description "codyssey 3-1 SSH from my IP only" --vpc-id "$VPC" \
       --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${NAME}-sg}]" --query GroupId --output text)
  echo "$SG"
  echo "\$ aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 22 --cidr ${MYIP}/32"
  aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port 22 --cidr "${MYIP}/32" \
    --query 'SecurityGroupRules[].{Id:SecurityGroupRuleId,Port:FromPort,Cidr:CidrIpv4}' --output table
else
  echo "(보안 그룹 ${NAME}-sg = $SG 이미 있음 - 다시 사용)"
fi
# practice-user 에는 ssm:GetParameter 권한이 없으므로(AmazonEC2FullAccess 만 있음) EC2 API 로 Canonical 공식 이미지를 찾는다
echo "\$ aws ec2 describe-images --owners 099720109477 --filters name=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*  (최신 1개)"
AMI=$(aws ec2 describe-images --owners 099720109477 --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" "Name=state,Values=available" \
      --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
aws ec2 describe-images --image-ids "$AMI" --query 'Images[0].{ImageId:ImageId,Name:Name,Owner:OwnerId,Created:CreationDate}' --output json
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
