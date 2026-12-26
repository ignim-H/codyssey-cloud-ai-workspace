#!/usr/bin/env bash
# CloudShell (보너스): 인스턴스 끄기 → 다시 켜기, 전후의 공인/사설 IP·볼륨 비교
IID="$1"; export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2
q() { aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].{State:State.Name,PublicIp:PublicIpAddress,PrivateIp:PrivateIpAddress,Volume:BlockDeviceMappings[0].Ebs.VolumeId}' --output json; }
echo "[끄기 전]"; q
echo "\$ aws ec2 stop-instances --instance-ids $IID"; aws ec2 stop-instances --instance-ids "$IID" --query 'StoppingInstances[0].CurrentState.Name' --output text
aws ec2 wait instance-stopped --instance-ids "$IID"; echo "[꺼진 상태]"; q
echo "\$ aws ec2 start-instances --instance-ids $IID"; aws ec2 start-instances --instance-ids "$IID" --query 'StartingInstances[0].CurrentState.Name' --output text
aws ec2 wait instance-running --instance-ids "$IID"; echo "[다시 켠 뒤]"; q
