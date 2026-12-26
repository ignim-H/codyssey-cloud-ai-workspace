"""AI API(Gemini) 를 한 번 호출하고, 응답 상태 코드와 본문 원문을 그대로 출력한다.

    export AI_API_KEY=...        # 키는 환경변수로만 받는다 (이 파일에 키 없음)
    python3 call_once.py ["요청 문장"]

표준 라이브러리만 사용 (Python 3.10+).
"""

from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.request

# gemini-2.5-flash 는 2026-12 기준 신규 사용자에게 404 (no longer available to new users) → 후속 모델 사용
MODEL = os.environ.get("AI_MODEL", "gemini-3.5-flash-lite")
API_BASE = os.environ.get("AI_API_BASE", "https://generativelanguage.googleapis.com")
URL = f"{API_BASE}/v1beta/models/{MODEL}:generateContent"


def main() -> int:
    key = os.environ.get("AI_API_KEY", "")
    if not key:
        print("[오류] AI_API_KEY 환경변수가 없습니다. 예: read -rs AI_API_KEY && export AI_API_KEY", file=sys.stderr)
        return 2
    prompt = sys.argv[1] if len(sys.argv) > 1 else "한 문장으로 자기소개를 써 주세요"
    body = {"contents": [{"role": "user", "parts": [{"text": prompt}]}],
            "generationConfig": {"temperature": 0.7, "maxOutputTokens": 256}}
    if MODEL.startswith("gemini-2.5-flash"):
        body["generationConfig"]["thinkingConfig"] = {"thinkingBudget": 0}
    elif MODEL.startswith("gemini-3") and "flash-lite" in MODEL:
        body["generationConfig"]["thinkingConfig"] = {"thinkingLevel": "minimal"}  # 3.x 는 thinkingBudget 대신 thinkingLevel
    req = urllib.request.Request(URL, data=json.dumps(body, ensure_ascii=False).encode("utf-8"), method="POST", headers={
        "Content-Type": "application/json; charset=utf-8",
        "x-goog-api-key": key,                      # 키는 헤더로만 (URL·로그에 남지 않게)
        "User-Agent": "codyssey-call-once/1.0",     # 기본 Python User-Agent 를 막는 서비스 대비
    })
    print(f"[요청] POST {URL}")
    print(f"[요청 본문] {json.dumps(body, ensure_ascii=False)}")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            status, raw = resp.status, resp.read().decode("utf-8")
    except urllib.error.HTTPError as e:
        status, raw = e.code, e.read().decode("utf-8", "replace")
    except urllib.error.URLError as e:
        print(f"[오류] 연결 실패 또는 타임아웃: {e.reason}", file=sys.stderr)
        return 3
    print(f"[응답 상태 코드] {status}")
    print("[응답 본문 원문]")
    print(raw.rstrip())
    if status == 200:
        data = json.loads(raw)
        text = "".join(p.get("text", "") for p in data["candidates"][0]["content"]["parts"])
        usage = data.get("usageMetadata", {})
        print(f"[응답 글] {text.strip()}")
        print(f"[모델] {data.get('modelVersion', MODEL)} / [사용량] 입력 {usage.get('promptTokenCount')} · 출력 {usage.get('candidatesTokenCount')} · 합계 {usage.get('totalTokenCount')} 토큰")
    return 0 if status == 200 else 1


if __name__ == "__main__":
    sys.exit(main())
