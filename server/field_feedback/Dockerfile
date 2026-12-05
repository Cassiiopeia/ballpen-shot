# 현장 피드백 업로드 서버 이미지 (#184): 파이썬 슬림 + 고정 의존성 3개
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    TZ=Asia/Seoul

WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app ./app
# 비루트 실행(compose user)에서도 읽히게 권한 정리 (원본 파일 권한과 무관)
RUN chmod -R a+rX /srv

EXPOSE 8080
# 헬스 확인 (curl 없는 슬림 이미지라 파이썬 사용)
HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8080/v1/health', timeout=4).status == 200 else 1)"
# 접근 로그 끔 (앱 미들웨어가 메서드·경로·상태만 기록)
CMD ["uvicorn", "app.main:create_app", "--factory", "--host", "0.0.0.0", "--port", "8080", "--no-access-log", "--timeout-keep-alive", "75"]
