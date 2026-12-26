#!/usr/bin/env bash
# CloudShell: 정리 (인스턴스 종료 → 키페어 삭제 → 보안 그룹 삭제) 후 다시 조회해 남은 것 확인
IID="$1"; KEY="$2"; SG="$3"; export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2
VOL=$(aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId' --output text)
echo "\$ aws ec2 terminate-instances --instance-ids $IID"
aws ec2 terminate-instances --instance-ids "$IID" --query 'TerminatingInstances[0].{Id:InstanceId,From:PreviousState.Name,To:CurrentState.Name}' --output table
echo "\$ aws ec2 wait instance-terminated --instance-ids $IID"; aws ec2 wait instance-terminated --instance-ids "$IID" && echo "(terminated)"
echo "\$ aws ec2 delete-key-pair --key-name $KEY"; aws ec2 delete-key-pair --key-name "$KEY" --output json
echo "\$ aws ec2 delete-security-group --group-id $SG"; aws ec2 delete-security-group --group-id "$SG" --output json
echo; echo "===== 정리 후 다시 조회 ====="
echo "\$ aws ec2 describe-instances --instance-ids $IID"
aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].{InstanceId:InstanceId,State:State.Name,PublicIp:PublicIpAddress}' --output table
echo "\$ aws ec2 describe-volumes --volume-ids $VOL"
aws ec2 describe-volumes --volume-ids "$VOL" 2>&1 | tail -n 2
echo "\$ aws ec2 describe-volumes --query 'length(Volumes)'"; aws ec2 describe-volumes --query 'length(Volumes)'
echo "\$ aws ec2 describe-key-pairs --query 'length(KeyPairs)'"; aws ec2 describe-key-pairs --query 'length(KeyPairs)'
echo "\$ aws ec2 describe-security-groups --query 'SecurityGroups[].GroupName'"; aws ec2 describe-security-groups --query 'SecurityGroups[].GroupName' --output text
echo "\$ aws ec2 describe-addresses --query 'length(Addresses)'   # Elastic IP"; aws ec2 describe-addresses --query 'length(Addresses)'
