# 실행 기록 (run-log)

- 실행일: 2026-12-26 (KST, 로그 시각은 대부분 UTC)
- 리전: 서울 `ap-northeast-2` · 작업 계정: IAM 사용자 `practice-user` (AmazonEC2FullAccess, AWSCloudShellFullAccess, AWSCloudTrail_ReadOnlyAccess)
- 내 PC: Windows 노트북(`DESKTOP-0CC0OQH`), Windows OpenSSH 9.5, Git Bash
- 모든 블록은 **실제로 실행한 명령의 출력 원문**이다. 공개 저장소이므로 계정 ID 가운데 4자리(`7755****5421`)와 집 공인 IP 뒤 두 자리(`211.234.x.x`)만 가렸다.
- AWS 쪽 명령은 CloudShell 에서 `scripts/cs_*.sh` 로, 인스턴스 쪽 명령은 내 PC 에서 `ssh ... 'bash -s' < scripts/*.sh` 로 실행했다.

## 0. 시간 순서 요약

| 시각 (UTC) | 한 일 | 결과 |
| --- | --- | --- |
| 06:32 | 내 PC 에서 키 쌍 생성 (`ssh-keygen -t ed25519`), 개인 키 권한 제한 | 개인 키는 PC 에만 |
| 08:10:12 | CloudShell: 공개 키만 키 페어로 가져오기 | `key-0b9016b1d6c72e0e7` |
| 08:11 | 보안 그룹(22 ← 내 IP/32) + t3.micro 생성 → **첫 시도 실패**(SSM 권한) → 수정 후 재실행 | `i-08dddf289b7d8b2a3` |
| 08:13~08:24 | 내 PC → SSH 접속 **시간 초과** → 원인(통신사 공유 IP) 확인 → 규칙 보정 | 접속 성공 |
| 08:24:55 | Nginx 설치, `curl -I http://localhost` | **HTTP/1.1 200 OK** |
| 08:25 | 인스턴스 안에서 Gemini API 호출 (키는 표준입력 → 환경변수) | **상태 코드 200** |
| 08:25~08:27 | 키 흔적 검사 → 검사 명령이 sudo 로그에 키를 남긴 것 발견 → 정리·재검사 | 0건 |
| 08:28~08:30 | (보너스) 중지 → 시작 비교 | 공인 IP 변경 |
| 08:31:28 | 종료·키 페어·보안 그룹 삭제 → 다시 조회 | 남은 자원 0 |
| 08:33 | CloudTrail 조회 | Run/Stop/Start/Terminate 4건 |

## 1. 지금 누구로, 어느 리전에서 작업하는지 (CloudShell)

```text
$ aws sts get-caller-identity
{
    "UserId": "AIDA3JEGYXCO4XSU77RE5",
    "Account": "7755****5421",
    "Arn": "arn:aws:iam::7755****5421:user/practice-user"
}
$ echo $AWS_REGION
ap-northeast-2
```

## 2. 키 쌍: 내 PC 에서 만들고 권한 제한 (내 PC, Git Bash)

AWS 콘솔에서 키를 만들어 `.pem` 을 내려받는 대신, **내 PC 에서 직접 만들고 공개 키만 AWS 에 올렸다.** 개인 키가 네트워크를 한 번도 타지 않는다.

```text
$ /c/Windows/System32/OpenSSH/ssh.exe -V
OpenSSH_for_Windows_9.5p1, LibreSSL 3.8.2
(exit 0)

$ /c/Windows/System32/OpenSSH/ssh-keygen.exe -t ed25519 -N  -C codyssey-3-1 2026-12-26 -f C:\Users\CEO\.ssh\codyssey-practice-key
Generating public/private ed25519 key pair.
Your identification has been saved in C:\Users\CEO\.ssh\codyssey-practice-key
Your public key has been saved in C:\Users\CEO\.ssh\codyssey-practice-key.pub
The key fingerprint is:
SHA256:sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q codyssey-3-1 2026-12-26
The key's randomart image is:
+--[ED25519 256]--+
|    . .... . oo +|
|     =    . + E=*|
|  . + =    o & *=|
|   o o +  o B *.=|
|      o S  B o o+|
|     .    o B  . |
|           = .   |
|            +    |
|          .o     |
+----[SHA256]-----+
(exit 0)

[제한 전]
$ icacls.exe C:\Users\CEO\.ssh\codyssey-practice-key
C:\Users\CEO\.ssh\codyssey-practice-key BUILTIN\Administrators:(F)
                                        NT AUTHORITY\SYSTEM:(F)
                                        DESKTOP-0CC0OQH\CEO:(M)

1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
(exit 0)

$ icacls.exe C:\Users\CEO\.ssh\codyssey-practice-key /inheritance:r /grant:r CEO:R
처리된 파일: C:\Users\CEO\.ssh\codyssey-practice-key
1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
(exit 0)

[제한 후]
$ icacls.exe C:\Users\CEO\.ssh\codyssey-practice-key
C:\Users\CEO\.ssh\codyssey-practice-key BUILTIN\Administrators:(F)
                                        NT AUTHORITY\SYSTEM:(F)
                                        DESKTOP-0CC0OQH\CEO:(R)

1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
(exit 0)

키 이름     : codyssey-practice-key
개인 키 위치: ~/.ssh/codyssey-practice-key   (Windows: %USERPROFILE%\.ssh\codyssey-practice-key, 저장소·클라우드에 올리지 않음)
공개 키 위치: ~/.ssh/codyssey-practice-key.pub (AWS 에 가져오기(import)할 것)
생성 시각   : 2026-12-26 15:32:44 +09:00
$ /c/Windows/System32/OpenSSH/ssh-keygen.exe -lf C:\Users\CEO\.ssh\codyssey-practice-key.pub
256 SHA256:sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q codyssey-3-1 2026-12-26 (ED25519)
(exit 0)
```

- 키 이름 `codyssey-practice-key`, 위치 `~/.ssh/codyssey-practice-key`, 생성 시각 2026-12-26 15:32:44 +09:00
- 권한: 상속 제거 후 내 계정(`CEO`)은 **읽기(R)만**. SYSTEM·Administrators 는 Windows 기본 관리 계정이라 OpenSSH 가 허용한다. (권한이 열린 키로 접속하면 어떻게 되는지는 6장에서 직접 재현)

## 3. 공개 키 가져오기 (CloudShell)

```text
$ aws ec2 import-key-pair --key-name codyssey-practice-key --public-key-material fileb:///home/cloudshell-user/key.pub
{
    "KeyName": "codyssey-practice-key",
    "KeyPairId": "key-0b9016b1d6c72e0e7",
    "KeyFingerprint": "sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q="
}
$ aws ec2 describe-key-pairs --key-names codyssey-practice-key
{
    "KeyName": "codyssey-practice-key",
    "KeyPairId": "key-0b9016b1d6c72e0e7",
    "KeyType": "ed25519",
    "CreateTime": "2026-12-26T08:10:12.024000+00:00"
}
```

지문 `sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q` 이 2장의 `ssh-keygen -lf` 결과와 같다 → 같은 키다.

## 4. 보안 그룹 + 인스턴스 생성 (CloudShell)

### 4-1. 첫 시도: AMI 조회에서 권한 오류 (보안 그룹만 만들어지고 멈춤)

```text
$ aws ec2 create-security-group --group-name codyssey-practice-sg --vpc-id vpc-0479715f42545fb0b ...
sg-0b6ef5b60f7b00ce6
$ aws ec2 authorize-security-group-ingress --group-id sg-0b6ef5b60f7b00ce6 --protocol tcp --port 22 --cidr 211.234.x.x/32
-------------------------------------------------------
|            AuthorizeSecurityGroupIngress            |
+-------------------+-------------------------+-------+
|       Cidr        |           Id            | Port  |
+-------------------+-------------------------+-------+
|  211.234.x.x/32 |  sgr-0931c9410dc81bb37  |  22   |
+-------------------+-------------------------+-------+

aws: [ERROR]: An error occurred (AccessDeniedException) when calling the GetParameter operation: User: arn:aws:iam::7755****5421:user/practice-user is not authorized to perform: ssm:GetParameter on resource: arn:aws:ssm:ap-northeast-2::parameter/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id because no identity-based policy allows the ssm:GetParameter action
```

→ `troubleshooting.md` 1번. Ubuntu 이미지 ID 를 SSM 공개 파라미터 대신 EC2 `describe-images`(Canonical 소유자 `099720109477`)로 찾도록 고치고, 이미 만든 보안 그룹은 다시 쓰게 해서 재실행했다.

### 4-2. 재실행: t3.micro · Ubuntu 24.04 LTS · gp3 8GiB · CPU 크레딧 standard

```text
(보안 그룹 codyssey-practice-sg = sg-0b6ef5b60f7b00ce6 이미 있음 - 다시 사용)
$ aws ec2 describe-images --owners 099720109477 --filters name=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*  (최신 1개)
{
    "ImageId": "ami-02b1f54355f068a87",
    "Name": "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-20261218",
    "Owner": "099720109477",
    "Created": "2026-12-18T12:53:48.000Z"
}
$ aws ec2 run-instances --image-id ami-02b1f54355f068a87 (Ubuntu 24.04 LTS) --instance-type t3.micro --key-name codyssey-practice-key --security-group-ids sg-0b6ef5b60f7b00ce6 \
    --block-device-mappings 8GiB gp3 --credit-specification CpuCredits=standard --tag Name=codyssey-practice
i-08dddf289b7d8b2a3
$ aws ec2 wait instance-running --instance-ids i-08dddf289b7d8b2a3
(running)
$ aws ec2 describe-instances --instance-ids i-08dddf289b7d8b2a3
{
    "InstanceId": "i-08dddf289b7d8b2a3",
    "State": "running",
    "Type": "t3.micro",
    "LaunchTime": "2026-12-26T08:11:59+00:00",
    "AZ": "ap-northeast-2c",
    "PublicIp": "54.117.157.131",
    "PrivateIp": "172.31.39.21",
    "KeyName": "codyssey-practice-key",
    "ImageId": "ami-02b1f54355f068a87",
    "CpuCredits": {
        "CoreCount": 1,
        "ThreadsPerCore": 2
    }
}
CpuCredits (unlimited 여부): standard
$ aws ec2 describe-volumes --filters Name=attachment.instance-id,Values=i-08dddf289b7d8b2a3
-------------------------------------------------------------
|                      DescribeVolumes                      |
+----------------------+------------------------------------+
|  CreateTime          |  2026-12-26T08:11:59.859000+00:00  |
|  DeleteOnTermination |  True                              |
|  Size                |  8                                 |
|  Type                |  gp3                               |
|  VolumeId            |  vol-00bc8d0c5ce98c3b3             |
+----------------------+------------------------------------+
```

```text
$ aws ec2 describe-security-groups --group-ids sg-0b6ef5b60f7b00ce6
{
    "GroupId": "sg-0b6ef5b60f7b00ce6",
    "GroupName": "codyssey-practice-sg",
    "Inbound": [
        {
            "Port": 22,
            "Proto": "tcp",
            "From": [
                "211.234.x.x/32"
            ]
        }
    ]
}
$ aws ec2 describe-security-group-rules --filters Name=group-id,Values=sg-0b6ef5b60f7b00ce6  (인바운드만)
-------------------------------------------------------
|             DescribeSecurityGroupRules              |
+-------------------+-------+-------------------------+
|       Cidr        | Port  |         RuleId          |
+-------------------+-------+-------------------------+
|  211.234.x.x/32 |  22   |  sgr-0931c9410dc81bb37  |
+-------------------+-------+-------------------------+
$ aws ec2 describe-key-pairs --key-names codyssey-practice-key
{
    "KeyName": "codyssey-practice-key",
    "KeyPairId": "key-0b9016b1d6c72e0e7",
    "KeyType": "ed25519",
    "CreateTime": "2026-12-26T08:10:12.024000+00:00"
}
```

> 이미지 소유자 확인 (CloudShell 의 출력 가리기 필터가 12자리 숫자를 모두 계정 ID 로 가려 버려서, 소유자만 가리지 않고 다시 조회한 원문):

```text
$ aws ec2 describe-images --image-ids ami-02b1f54355f068a87 --query 'Images[0].{ImageId:ImageId,Owner:OwnerId,OwnerAlias:ImageOwnerAlias,Name:Name}'
{
    "ImageId": "ami-02b1f54355f068a87",
    "Owner": "099720109477",
    "OwnerAlias": "amazon",
    "Name": "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-20261218"
}
```

- `CpuCredits = standard` → t3 의 **무제한(unlimited) 모드가 아니라서** CPU 를 많이 써도 추가 요금이 붙지 않는다.
- 22번은 내 IP `/32` 하나만, 80번 등 다른 포트는 열지 않았다.

## 5. SSH 접속 → 인스턴스 안인지 확인 (내 PC → 인스턴스)

처음에는 접속이 2분 동안 계속 **시간 초과**였다 (`troubleshooting.md` 2번). 원인을 찾고 규칙을 보정한 뒤의 결과:

```text
$ ssh -i ~/.ssh/codyssey-practice-key ubuntu@54.117.157.131 'bash -s' < scripts/whoami_check.sh
$ hostname
ip-172-31-39-21
$ whoami
ubuntu
$ uname -r
7.0.0-1021-aws
$ grep PRETTY_NAME /etc/os-release
PRETTY_NAME="Ubuntu 24.04.5 LTS"
$ python3 --version
Python 3.12.3
$ curl http://169.254.169.254/latest/meta-data/instance-id   # 인스턴스 메타데이터 (IMDSv2)
i-08dddf289b7d8b2a3
$ curl .../meta-data/instance-type ; .../placement/region ; .../local-ipv4
t3.micro
ap-northeast-2
172.31.39.21
```

`hostname` 이 `ip-172-31-39-21`, 메타데이터의 instance-id 가 CloudShell 에서 만든 `i-08dddf289b7d8b2a3` 와 같다 → 내 PC 가 아니라 **인스턴스 안**이다.

이 SSH 접속이 실제로 어느 공인 IP 에서 왔는지 (통신사 공유 IP 확인용):

```text
$ ssh ubuntu@54.117.157.131 'echo $SSH_CLIENT'   # 이 SSH 접속이 어느 공인 IP 에서 왔는지 (통신사 공유 IP 확인용)
211.234.x.x 60949 22
```

## 6. 웹 서버 (인스턴스 안)

```text
$ ssh ubuntu@54.117.157.131 'bash -s' < scripts/web_setup.sh
$ sudo apt-get update -qq && sudo apt-get install -y -qq nginx
(설치 완료: nginx version: nginx/1.24.0 (Ubuntu))

$ systemctl is-active nginx && systemctl is-enabled nginx
active
enabled

$ echo '<h1>Codyssey 3-1 ...</h1>' | sudo tee /var/www/html/index.html
<!doctype html>
<html lang="ko"><meta charset="utf-8"><title>codyssey 3-1</title>
<h1>Codyssey 3-1: 클라우드 작업 공간</h1>
<p>host=ip-172-31-39-21, written at 2026-12-26T08:24:55Z</p>
</html>

$ curl -I http://localhost
HTTP/1.1 200 OK
Server: nginx/1.24.0 (Ubuntu)
Date: Sat, 26 Dec 2026 08:24:55 GMT
Content-Type: text/html
Content-Length: 201
Last-Modified: Sat, 26 Dec 2026 08:24:55 GMT
Connection: keep-alive
ETag: "6b2f79d7-c9"
Accept-Ranges: bytes

$ curl -s http://localhost
<!doctype html>
<html lang="ko"><meta charset="utf-8"><title>codyssey 3-1</title>
<h1>Codyssey 3-1: 클라우드 작업 공간</h1>
<p>host=ip-172-31-39-21, written at 2026-12-26T08:24:55Z</p>
</html>
```

**`curl -I http://localhost` → `HTTP/1.1 200 OK`**, nginx 는 `active` + `enabled`(재부팅해도 자동 시작).

### 관찰·재현 (내 PC)

```text
[실험] 같은 키를 복사해 Users 그룹에도 읽기를 허용한 뒤 접속
$ icacls ~/.ssh/codyssey-practice-key-loose-test
C:\Users\CEO\.ssh\codyssey-practice-key-loose-test BUILTIN\Users:(R)
                                                   NT AUTHORITY\SYSTEM:(I)(F)
                                                   BUILTIN\Administrators:(I)(F)
                                                   DESKTOP-0CC0OQH\CEO:(I)(F)

1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
$ ssh -i ~/.ssh/codyssey-practice-key-loose-test ubuntu@54.117.157.131 hostname
Bad permissions. Try removing permissions for user: BUILTIN\\Users (S-1-5-32-545) on file C:/Users/CEO/.ssh/codyssey-practice-key-loose-test.
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
@         WARNING: UNPROTECTED PRIVATE KEY FILE!          @
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
Permissions for 'C:\\Users\\CEO\\.ssh\\codyssey-practice-key-loose-test' are too open.
It is required that your private key files are NOT accessible by others.
This private key will be ignored.
Load key "C:\\Users\\CEO\\.ssh\\codyssey-practice-key-loose-test": bad permissions
ubuntu@54.117.157.131: Permission denied (publickey).
(exit 255)
(실험용 복사본은 바로 삭제함)

$ curl -sS -m 8 -o /dev/null -w '%{http_code}' http://54.117.157.131   # 내 PC 에서
curl: (28) Connection timed out after 8005 milliseconds
000
(exit 28)
```

- 키 파일에 다른 사용자(Users 그룹) 읽기 권한이 있으면 OpenSSH 가 **키를 무시**하고 `Permission denied (publickey)` 로 끝난다 → 2장의 권한 제한이 필요한 이유.
- 내 PC 에서 `http://<공인 IP>` 는 **시간 초과**: 보안 그룹에서 80번을 열지 않았기 때문 (3-1 범위는 인스턴스 안 `localhost` 확인까지). 실험용 키 복사본은 바로 삭제했다.

## 7. 인스턴스 안에서 AI API 호출

- 키는 내 PC 의 Windows 사용자 환경변수에만 있고, `printf '%s\n' "$AI_API_KEY" | ssh ... 'read -rs AI_API_KEY; export AI_API_KEY; python3 call_once.py; unset AI_API_KEY'` 로 **표준입력**을 통해 넘겼다. 키가 SSH 명령줄·인스턴스 디스크·셸 기록에 남지 않는다.
- 모델: `gemini-3.5-flash-lite` (같은 날 `gemini-2.5-flash` 는 신규 사용자에게 404 → `troubleshooting.md` 5번)

```text
$ /c/Windows/System32/OpenSSH/scp.exe -i C:\Users\CEO\.ssh\codyssey-practice-key -o UserKnownHostsFile=C:\Users\CEO\Documents\aws31-kit\logs\known_hosts C:\Users\CEO\Documents\codyssey-cloud-ai-workspace\scripts\call_once.py ubuntu@54.117.157.131:call_once.py
(exit 0)

$ curl -sS -o /dev/null -w '%{http_code}' https://generativelanguage.googleapis.com/   # 인스턴스 안
404

$ ssh ubuntu@54.117.157.131 '<표준입력으로 키를 읽어 export → python3 call_once.py → unset>'   # 키는 printf | ssh 로 전달
[확인] AI_API_KEY 길이=53자, 앞 4글자=AQ.A****
[요청] POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent
[요청 본문] {"contents": [{"role": "user", "parts": [{"text": "클라우드 서버(EC2) 안에서 AI API 를 호출하는 중입니다. 한국어 한 문장으로 인사해 주세요."}]}], "generationConfig": {"temperature": 0.7, "maxOutputTokens": 256, "thinkingConfig": {"thinkingLevel": "minimal"}}}
[응답 상태 코드] 200
[응답 본문 원문]
{
  "candidates": [
    {
      "content": {
        "parts": [
          {
            "text": "클라우드 서버에서 AI API를 호출하며 개발하시느라 수고가 많으십니다! 오늘 하루도 원하시는 결과를 멋지게 얻으시길 응원합니다.",
            "thoughtSignature": "EqMBCqABAVjVB3vqqiIJNZ1ft1NW6oUEMTbZs/sF7rn57SMLJsZJHeJutvPYvu5wD7OVNZc4XWkj+GJ6o+lUkDaBHUIx5fjELNeJtH574gPyqxwghqChVXz/ZnNQ0ubKpEVnhUZPw9/4f74dIli5OqC49unUxGnUWJcvG7egkPiceMlF4t4m53IeXTAii/w1xRboW6/u+HXuj0FT2RlZOt5ZbhaYgA=="
          }
        ],
        "role": "model"
      },
      "finishReason": "STOP",
      "index": 0
    }
  ],
  "usageMetadata": {
    "promptTokenCount": 29,
    "candidatesTokenCount": 39,
    "totalTokenCount": 68,
    "promptTokensDetails": [
      {
        "modality": "TEXT",
        "tokenCount": 29
      }
    ],
    "serviceTier": "standard"
  },
  "modelVersion": "gemini-3.5-flash-lite",
  "responseId": "AHova6ykL7mWosUPr82mqAw"
}
[응답 글] 클라우드 서버에서 AI API를 호출하며 개발하시느라 수고가 많으십니다! 오늘 하루도 원하시는 결과를 멋지게 얻으시길 응원합니다.
[모델] gemini-3.5-flash-lite / [사용량] 입력 29 · 출력 39 · 합계 68 토큰
(exit 0)
```

### 잘못된 키로 호출하면 (재현)

```text
$ (잘못된 키 'invalid-key-for-test' 로 같은 호출)
[확인] AI_API_KEY 길이=20자, 앞 4글자=inva****
[요청] POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent
[요청 본문] {"contents": [{"role": "user", "parts": [{"text": "클라우드 서버(EC2) 안에서 AI API 를 호출하는 중입니다. 한국어 한 문장으로 인사해 주세요."}]}], "generationConfig": {"temperature": 0.7, "maxOutputTokens": 256, "thinkingConfig": {"thinkingLevel": "minimal"}}}
[응답 상태 코드] 400
[응답 본문 원문]
{
  "error": {
    "code": 400,
    "message": "API key not valid. Please pass a valid API key.",
    "status": "INVALID_ARGUMENT",
    "details": [
      {
        "@type": "type.googleapis.com/google.rpc.ErrorInfo",
        "reason": "API_KEY_INVALID",
        "domain": "googleapis.com",
        "metadata": {
          "service": "generativelanguage.googleapis.com"
        }
      },
      {
        "@type": "type.googleapis.com/google.rpc.LocalizedMessage",
        "locale": "en-US",
        "message": "API key not valid. Please pass a valid API key."
      }
    ]
  }
}
(exit 1)
```

## 8. 키가 인스턴스에 남지 않았는지 확인 → 문제 발견 → 정리

### 8-1. 첫 검사 (문제 있는 방식)

```text
$ printenv | grep -c AI_API_KEY      # 새 접속의 환경변수
0
$ ls -la ~ ; wc -l ~/.bash_history 2>/dev/null
total 32
drwxr-x--- 4 ubuntu ubuntu 4096 Dec 26 08:25 .
drwxr-xr-x 3 root   root   4096 Dec 26 08:12 ..
-rw-r--r-- 1 ubuntu ubuntu  220 Mar 31  2024 .bash_logout
-rw-r--r-- 1 ubuntu ubuntu 3771 Mar 31  2024 .bashrc
drwx------ 2 ubuntu ubuntu 4096 Dec 26 08:24 .cache
-rw-r--r-- 1 ubuntu ubuntu  807 Mar 31  2024 .profile
drwx------ 2 ubuntu ubuntu 4096 Dec 26 08:12 .ssh
-rw-r--r-- 1 ubuntu ubuntu    0 Dec 26 08:24 .sudo_as_admin_successful
-rw-rw-r-- 1 ubuntu ubuntu 3071 Dec 26 08:25 call_once.py
(~/.bash_history 없음: 대화형 셸을 쓰지 않아 기록 파일 자체가 없음)
$ grep -c AI_API_KEY ~/.bash_history ~/.bashrc ~/.profile 2>/dev/null
/home/ubuntu/.bashrc:0
/home/ubuntu/.profile:0
$ grep -rlF -- "<키 값>" ~ /tmp /etc 2>/dev/null | wc -l   # 키 값 자체로 파일 전체 검색
2
$ sudo journalctl --since -1h | grep -cF -- "<키 값>"   # 시스템 로그
1
```

`~/.bash_history` 는 없고 새 접속 환경변수에도 키가 없지만, **파일 2개·저널 1건에서 키가 발견**됐다. 원인은 검사 명령 자체였다: `sudo grep -rlF -- "<키>"` 처럼 키를 sudo 명령줄에 넣었고, sudo 는 실행한 명령줄을 `/var/log/auth.log` 와 저널에 남긴다 (`troubleshooting.md` 4번).

### 8-2. 정리 + 안전한 방식으로 재검사

```text
[원인] 앞 단계 검사에서 sudo grep 명령줄에 키를 그대로 넣어, sudo 가 그 명령줄을 로그에 남김
$ sudo grep -rlF -f <메모리의 키 파일> /home /root /tmp /etc /var/log   # 키가 들어 있는 파일 목록
/var/log/auth.log
/var/log/journal/ec2e73eaba50aec7f1d3225da6715b83/user-1000.journal
$ sudo grep -F -f <키 파일> /var/log/auth.log | sed 키→[KEY]   # 어떤 줄인지 (키는 가림)
2026-12-26T08:25:40.265134+00:00 ip-172-31-39-21 sudo:   ubuntu : PWD=/home/ubuntu ; USER=root ; COMMAND=/usr/bin/grep -rlF -- [KEY] /home /root /tmp /etc /var/log
$ (텍스트 로그) 키 문자열을 [REDACTED] 로 바꾸기
  정리: /var/log/auth.log
$ sudo journalctl --rotate && sudo journalctl --vacuum-time=1s   # 이진 저널은 회전 후 지난 기록 삭제
Vacuuming done, freed 0B of archived journals from /run/log/journal.

===== 다시 확인 (명령줄에 키 없음) =====
$ sudo grep -rlF -f <키 파일> /home /root /tmp /etc /var/log | wc -l
0
$ sudo journalctl | grep -cF -f <키 파일>
0
$ sudo grep -c "grep -rlF --" /var/log/auth.log   # 예전 검사 명령 흔적(키는 가려짐)
2
$ ls /dev/shm/.k.* 2>/dev/null | wc -l
0
```

키는 RAM 위 임시 파일(`/dev/shm`, 권한 600)로만 넘기고 `grep -f <파일>` 로 찾아서 **명령줄에 키가 나타나지 않게** 했다. 정리 후 파일 0개, 저널 0건, 임시 파일도 삭제(`shred -u`). `auth.log` 에 남은 예전 검사 명령 2줄은 키 자리가 `[REDACTED]` 로 바뀐 상태다.

## 9. (보너스) 중지 → 시작 비교

### 9-1. 끄기 전 (인스턴스 안)

```text
$ echo saved-in-home > ~/marker_home.txt; echo saved-in-tmp > /tmp/marker_tmp.txt; nohup sleep 99999 &
ok
$ ssh ubuntu@54.117.157.131 'bash -s' < scripts/stop_start_probe.sh
instance-id   : i-08dddf289b7d8b2a3
public-ipv4   : 54.117.157.131
local-ipv4    : 172.31.39.21
boot time     : 2026-12-26 08:12:04  (uptime up 16 minutes)
home marker   : saved-in-home 08:28:22
/tmp marker   : saved-in-tmp 08:28:22
nginx         : active=active enabled=enabled
index.html    : <!doctype html><html lang="ko"><meta charset="utf-8"><title
curl -I       : HTTP/1.1 200 OK
bg process    : 실행 중
AI_API_KEY env: 0
root volume   :    8G vol00bc8d0c5ce98c3b3
```

### 9-2. 중지·시작 (CloudShell)

```text
[끄기 전]
{
    "State": "running",
    "PublicIp": "54.117.157.131",
    "PrivateIp": "172.31.39.21",
    "Volume": "vol-00bc8d0c5ce98c3b3"
}
$ aws ec2 stop-instances --instance-ids i-08dddf289b7d8b2a3
stopping
[꺼진 상태]
{
    "State": "stopped",
    "PublicIp": null,
    "PrivateIp": "172.31.39.21",
    "Volume": "vol-00bc8d0c5ce98c3b3"
}
$ aws ec2 start-instances --instance-ids i-08dddf289b7d8b2a3
pending
[다시 켠 뒤]
{
    "State": "running",
    "PublicIp": "52.78.158.99",
    "PrivateIp": "172.31.39.21",
    "Volume": "vol-00bc8d0c5ce98c3b3"
}
```

### 9-3. 다시 켠 뒤 (인스턴스 안)

```text
$ ssh ubuntu@52.78.158.99 'bash -s' < scripts/stop_start_probe.sh
instance-id   : i-08dddf289b7d8b2a3
public-ipv4   : 52.78.158.99
local-ipv4    : 172.31.39.21
boot time     : 2026-12-26 08:29:08  (uptime up 1 minute)
home marker   : saved-in-home 08:28:22
/tmp marker   : (없음)
nginx         : active=active enabled=enabled
index.html    : <!doctype html><html lang="ko"><meta charset="utf-8"><title
curl -I       : HTTP/1.1 200 OK
bg process    : 없음
AI_API_KEY env: 0
root volume   :    8G vol00bc8d0c5ce98c3b3
```

| 항목 | 중지 전 | 다시 시작 후 | 이유 |
| --- | --- | --- | --- |
| 인스턴스 ID | i-08dddf289b7d8b2a3 | i-08dddf289b7d8b2a3 (같음) | 같은 인스턴스를 껐다 켬 |
| **공인 IPv4** | 54.117.157.131 | **52.78.158.99 (바뀜)** | 자동 할당 공인 IP 는 중지 때 반납, 시작 때 새로 받음 (중지 중에는 `null`) |
| 사설 IPv4 | 172.31.39.21 | 172.31.39.21 (같음) | 네트워크 인터페이스가 그대로 붙어 있음 |
| 루트 볼륨 | vol-00bc8d0c5ce98c3b3 | 같음 | EBS 는 중지해도 남음 (보관 요금은 계속) |
| `~/marker_home.txt` | 있음 | **있음** | EBS 에 저장된 파일 |
| `/tmp/marker_tmp.txt` | 있음 | **없음** | Ubuntu 는 부팅 때 `/tmp` 를 비움 |
| 백그라운드 프로세스 | 실행 중 | **없음** | 메모리 상태는 재부팅으로 사라짐 |
| Nginx | active/enabled | active/enabled | `enabled` 라서 부팅 때 자동 시작 |
| `curl -I localhost` | 200 OK | 200 OK | |
| 부팅 시각 | 08:12:04 | 08:29:08 | 새로 부팅됨 |

→ 고정 주소가 필요하면 Elastic IP 를 붙여야 한다 (대신 붙어 있지 않으면 요금). SSH 접속 주소도 새 IP(52.78.158.99)로 바꿔서 접속했다.

## 10. 정리와 확인 (CloudShell)

```text
$ aws ec2 terminate-instances --instance-ids i-08dddf289b7d8b2a3
-----------------------------------------------------
|                TerminateInstances                 |
+---------+-----------------------+-----------------+
|  From   |          Id           |       To        |
+---------+-----------------------+-----------------+
|  running|  i-08dddf289b7d8b2a3  |  shutting-down  |
+---------+-----------------------+-----------------+
$ aws ec2 wait instance-terminated --instance-ids i-08dddf289b7d8b2a3
(terminated)
$ aws ec2 delete-key-pair --key-name codyssey-practice-key
{
    "Return": true,
    "KeyPairId": "key-0b9016b1d6c72e0e7"
}
$ aws ec2 delete-security-group --group-id sg-0b6ef5b60f7b00ce6
{
    "Return": true,
    "GroupId": "sg-0b6ef5b60f7b00ce6"
}

===== 정리 후 다시 조회 =====
$ aws ec2 describe-instances --instance-ids i-08dddf289b7d8b2a3
---------------------------------------------------
|                DescribeInstances                |
+----------------------+-----------+--------------+
|      InstanceId      | PublicIp  |    State     |
+----------------------+-----------+--------------+
|  i-08dddf289b7d8b2a3 |  None     |  terminated  |
+----------------------+-----------+--------------+
$ aws ec2 describe-volumes --volume-ids vol-00bc8d0c5ce98c3b3

aws: [ERROR]: An error occurred (InvalidVolume.NotFound) when calling the DescribeVolumes operation: The volume 'vol-00bc8d0c5ce98c3b3' does not exist.
$ aws ec2 describe-volumes --query 'length(Volumes)'
0
$ aws ec2 describe-key-pairs --query 'length(KeyPairs)'
0
$ aws ec2 describe-security-groups --query 'SecurityGroups[].GroupName'
default
$ aws ec2 describe-addresses --query 'length(Addresses)'   # Elastic IP
0
```

남은 자원: 인스턴스 `terminated`, 볼륨 0, 키 페어 0, Elastic IP 0, 보안 그룹은 기본(`default`)만. 자원별 표는 `cleanup-checklist.md`.

## 11. CloudTrail: 생성과 종료 기록 (CloudShell)

```text
$ aws cloudtrail lookup-events --lookup-attributes AttributeKey=ResourceName,AttributeValue=i-08dddf289b7d8b2a3
---------------------------------------------------------------------------------------------
|                                       LookupEvents                                        |
+--------------------+-----------------------+-----------------------------+----------------+
|        Event       |       Resource        |            Time             |     User       |
+--------------------+-----------------------+-----------------------------+----------------+
|  TerminateInstances|  i-08dddf289b7d8b2a3  |  2026-12-26T08:31:28+00:00  |  practice-user |
|  StartInstances    |  i-08dddf289b7d8b2a3  |  2026-12-26T08:29:03+00:00  |  practice-user |
|  StopInstances     |  i-08dddf289b7d8b2a3  |  2026-12-26T08:28:45+00:00  |  practice-user |
|  RunInstances      |  i-08dddf289b7d8b2a3  |  2026-12-26T08:11:59+00:00  |  practice-user |
+--------------------+-----------------------+-----------------------------+----------------+
```

`RunInstances`(08:11:59) 와 `TerminateInstances`(08:31:28) 가 모두 `practice-user` 로 기록됐다. 4장의 LaunchTime, 10장의 종료 시점과 같다.
