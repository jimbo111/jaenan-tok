# Phase 1 — BLE 코어 인프라

**목표:** BLE 스캐닝, 연결, 데이터 송수신의 기본 동작 확인
**예상 기간:** 1-2주
**우선순위:** 🔴 최우선

---

## 구현 항목

### 1.1 피어 ID 및 신원 관리
- [x] 기기별 고유 피어 ID 생성 (8바이트, hex 인코딩)
- [x] SharedPreferences 기반 영구 저장
- [x] 닉네임 설정/변경 기능
- [ ] 키 쌍 생성 (X25519 + Ed25519) — 현재 임시 랜덤 키

### 1.2 BLE 스캐닝 (Central 역할)
- [x] flutter_blue_plus를 이용한 서비스 UUID 기반 스캔
- [x] 스캔 결과에서 피어 발견 및 연결
- [x] RSSI 기반 신호 강도 추적
- [ ] 스캔 재시작 정책 (백그라운드 복귀 시)
- [ ] iOS/Android 스캔 타이밍 최적화

### 1.3 BLE 광고 (Peripheral 역할)
- [ ] GATT 서버 설정 (서비스 + 특성)
- [ ] 피어 ID를 포함한 광고 데이터 송출
- [ ] 수신 데이터 처리 (write request handler)
- [ ] flutter_blue_plus의 peripheral 모드 또는 platform channel 구현

### 1.4 연결 관리
- [x] 자동 연결 및 서비스/특성 탐색
- [x] 연결 끊김 감지 및 재연결 시도
- [x] 피어 생명주기 관리 (활성/비활성/정리)
- [ ] MTU 협상 구현
- [ ] 연결 수 제한 관리 (iOS 최대 ~7, Android ~10)

### 1.5 패킷 프로토콜
- [x] 바이너리 패킷 직렬화/역직렬화
- [x] 메시지 타입 시스템 (announce, message, keyExchange 등)
- [x] 페이로드 인코딩/디코딩 (텍스트, 알림)
- [x] 타임스탬프 검증 (±60초 미래, 5분 과거)

### 1.6 플랫폼 권한
- [x] iOS Info.plist BLE 권한 선언
- [x] Android Manifest BLE 권한 선언
- [ ] 런타임 권한 요청 UI
- [ ] 권한 거부 시 안내 화면

---

## 검증 기준

- [ ] 두 대 기기(iOS-iOS, Android-Android, iOS-Android)에서 피어 발견
- [ ] 텍스트 메시지 송수신 (1:1)
- [ ] 연결 끊김 후 자동 재연결
- [ ] 백그라운드 진입 시 연결 유지
- [ ] 30초 이상 스캔 지속 동작

---

## 의존성

- `flutter_blue_plus: ^1.35.5`
- `shared_preferences: ^2.3.4`
- `permission_handler: ^11.3.1`
- `crypto: ^3.0.6`
- `convert: ^3.1.2`

---

## 알려진 제약사항

| 플랫폼 | 제약 | 대응 |
|---|---|---|
| iOS | 백그라운드 스캔 시 서비스 UUID 필수 | 서비스 UUID 기반 스캔 구현됨 |
| iOS | 광고 데이터에 로컬 이름 백그라운드 시 제거됨 | UUID 매핑 기반 피어 식별 |
| Android | Android 12+ 새 BLE 권한 모델 | BLUETOOTH_SCAN/ADVERTISE/CONNECT 분리 선언됨 |
| Android | 백그라운드 BLE 제한 (Doze, App Standby) | Foreground Service 고려 필요 |

---

## 다음 단계 → Phase 2
