#!/usr/bin/env bash
# CloudShell: CloudTrail 이벤트 기록에서 이 인스턴스의 생성(RunInstances)·종료(TerminateInstances) 찾기
IID="$1"; export AWS_REGION=ap-northeast-2 AWS_DEFAULT_REGION=ap-northeast-2
echo "\$ aws cloudtrail lookup-events --lookup-attributes AttributeKey=ResourceName,AttributeValue=$IID"
aws cloudtrail lookup-events --lookup-attributes AttributeKey=ResourceName,AttributeValue="$IID" --max-results 50 \
  --query "Events[?EventName=='RunInstances' || EventName=='TerminateInstances' || EventName=='StopInstances' || EventName=='StartInstances'].{Time:EventTime,Event:EventName,User:Username,Resource:Resources[?ResourceType=='AWS::EC2::Instance'].ResourceName|[0]}" \
  --output table
