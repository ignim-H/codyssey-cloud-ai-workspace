#!/usr/bin/env bash
# CloudShell: 인스턴스·볼륨·보안 그룹·키페어·공인 IP 의 식별자와 생성 시각
IID="$1"; export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2
echo "\$ aws ec2 describe-instances --instance-ids $IID"
aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].{InstanceId:InstanceId,State:State.Name,Type:InstanceType,LaunchTime:LaunchTime,AZ:Placement.AvailabilityZone,PublicIp:PublicIpAddress,PrivateIp:PrivateIpAddress,KeyName:KeyName,ImageId:ImageId,CpuCredits:CpuOptions}' --output json
aws ec2 describe-instance-credit-specifications --instance-ids "$IID" --query 'InstanceCreditSpecifications[0].CpuCredits' --output text | sed 's/^/CpuCredits (unlimited 여부): /'
echo "\$ aws ec2 describe-volumes --filters Name=attachment.instance-id,Values=$IID"
aws ec2 describe-volumes --filters Name=attachment.instance-id,Values="$IID" --query 'Volumes[].{VolumeId:VolumeId,Size:Size,Type:VolumeType,CreateTime:CreateTime,DeleteOnTermination:Attachments[0].DeleteOnTermination}' --output table
SG=$(aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].SecurityGroups[0].GroupId' --output text)
echo "\$ aws ec2 describe-security-groups --group-ids $SG"
aws ec2 describe-security-groups --group-ids "$SG" --query 'SecurityGroups[0].{GroupId:GroupId,GroupName:GroupName,Inbound:IpPermissions[].{Port:FromPort,Proto:IpProtocol,From:IpRanges[].CidrIp}}' --output json
echo "\$ aws ec2 describe-security-group-rules --filters Name=group-id,Values=$SG  (인바운드만)"
aws ec2 describe-security-group-rules --filters Name=group-id,Values="$SG" --query 'SecurityGroupRules[?IsEgress==`false`].{RuleId:SecurityGroupRuleId,Port:FromPort,Cidr:CidrIpv4}' --output table
KEY=$(aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].KeyName' --output text)
echo "\$ aws ec2 describe-key-pairs --key-names $KEY"
aws ec2 describe-key-pairs --key-names "$KEY" --query 'KeyPairs[0].{KeyName:KeyName,KeyPairId:KeyPairId,KeyType:KeyType,CreateTime:CreateTime}' --output json
