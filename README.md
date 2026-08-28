# 사내 메신저 — Mattermost 자체 호스팅

오픈소스 메신저 [Mattermost](https://mattermost.com) Team Edition을 Docker Compose로 자체 호스팅하는 구성입니다.

## 왜 Mattermost인가

- **무료 Team Edition에 인원 제한 없음** — 핵심 메신저 기능(채널, DM, 스레드, 파일 공유, 검색, 알림)이 모두 포함
- **가벼움** — Go 단일 서버 + PostgreSQL. 수백 명 규모도 2 vCPU / 4GB RAM 서버 한 대면 충분
- **한국어 UI 지원**, Slack과 유사한 UX라 적응 비용이 낮음
- **공식 데스크톱(Windows/macOS/Linux)·모바일(iOS/Android) 앱** 제공
- 데이터가 전부 사내 서버에 남음 (외부 SaaS 의존 없음)

비교했던 대안: Rocket.Chat은 MongoDB 필요 + 무료 버전의 푸시 알림 제한이 있어 제외했습니다.

## 빠른 시작

사전 요구: Docker + Docker Compose v2

```bash
# 1. 데이터 폴더 초기화 + .env 생성 (최초 1회, root 권한 필요)
sudo sh setup.sh

# 2. .env에서 비밀번호와 SITEURL 반드시 수정

# 3. 실행
docker compose up -d

# 4. 브라우저에서 접속
#    http://<서버주소>:8065
```

**사내 NAS(시놀로지/QNAP)에 배포한다면 [docs/NAS-DEPLOY.md](docs/NAS-DEPLOY.md)를 따라가세요** — 리버스 프록시(WebSocket 헤더), Hyper Backup, 업그레이드까지 정리되어 있습니다.

**첫 접속에서 만드는 계정이 시스템 관리자**가 됩니다. 가입 후 좌측 상단 메뉴 → **시스템 콘솔**에서 전체 설정을 관리할 수 있습니다.

### 초기 설정 체크리스트 (시스템 콘솔)

1. **사이트 URL** 확인 — `.env`의 `MM_SERVICESETTINGS_SITEURL`과 일치해야 알림·링크가 정상 동작
2. **가입 제한** — `인증 → 가입` 에서 회사 이메일 도메인만 가입 허용 (`제한된 도메인`에 예: `company.co.kr`)
3. **공개 가입 링크 비활성화** 여부 결정 — 초대 방식만 허용하면 더 안전
4. 언어 기본값을 한국어로: `사이트 구성 → 현지화`

## 운영에 필요한 것들

### HTTPS (운영 배포 시 필수)

실서비스에서는 리버스 프록시 뒤에 두고 TLS를 적용하세요. 가장 간단한 방법은 [Caddy](https://caddyserver.com):

```
# Caddyfile — 인증서 자동 발급/갱신
chat.company.co.kr {
    reverse_proxy localhost:8065
}
```

nginx를 쓴다면 WebSocket 업그레이드 헤더(`Upgrade`, `Connection`)를 반드시 전달해야 합니다. 적용 후 `.env`의 `MM_SERVICESETTINGS_SITEURL`을 `https://...`로 바꾸고 `docker compose up -d`로 재적용하세요.

### 백업

모든 데이터는 `./volumes/` 아래 바인드 마운트로 저장되므로 폴더째 백업하면 됩니다. 단, 실행 중에는 DB 파일 복사가 깨질 수 있으니 DB는 덤프로 백업하세요:

```bash
# DB 백업
docker exec mattermost-postgres pg_dump -U mmuser mattermost | gzip > backup-$(date +%F).sql.gz

# 업로드 파일 백업
tar czf files-$(date +%F).tar.gz -C volumes/app data
```

cron으로 매일 실행하고 백업 파일은 다른 서버/스토리지로 복사해 두는 것을 권장합니다. NAS라면 Hyper Backup 연동 방법이 [docs/NAS-DEPLOY.md](docs/NAS-DEPLOY.md)에 있습니다.

### 업그레이드

```bash
# .env의 MATTERMOST_VERSION 을 올린 뒤
docker compose pull && docker compose up -d
```

안정성이 중요하면 ESR(장기 지원) 라인(현재 11.7)을 유지하고, ESR 간 업그레이드는 [공식 업그레이드 가이드](https://docs.mattermost.com/administration-guide/upgrade/upgrading-mattermost-server.html)의 경로를 따르세요. 업그레이드 전 백업은 필수입니다.

## 확장 (필요해질 때)

- **사내 SSO 연동**: Team Edition은 GitLab OAuth를 기본 지원. SAML/LDAP(AD) 연동은 유료 에디션 기능이므로, 무료로 SSO가 필요하면 Keycloak을 GitLab OAuth 인터페이스로 흉내 내는 방법이 커뮤니티에서 널리 쓰입니다.
- **화상회의**: 유료 기능 대신 Jitsi Meet 플러그인(오픈소스)으로 연동 가능
- **알림 봇/자동화**: Incoming/Outgoing Webhook과 REST API 기본 제공 — CI 알림, 배포 알림 연동이 쉬움
- **대용량 파일 저장**: 파일이 많아지면 시스템 콘솔에서 저장소를 로컬 → S3 호환(MinIO)으로 전환 가능

## 구성 파일

| 파일 | 설명 |
|---|---|
| `docker-compose.yml` | Mattermost + PostgreSQL 16 실행 정의 (데이터는 `./volumes/` 바인드 마운트) |
| `setup.sh` | 최초 1회 실행 — 데이터 폴더 생성, 권한 설정, `.env` 생성 |
| `.env.example` | 환경변수 템플릿 |
| `docs/NAS-DEPLOY.md` | 시놀로지/QNAP NAS 배포 가이드 |
