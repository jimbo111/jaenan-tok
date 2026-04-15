# 재난톡 — 앱 스토어 가이드라인 체크리스트

**최종 업데이트:** 2026-03-26
**대상:** Apple App Store + Google Play Store
**앱 포지셔닝:** 재난/긴급 BLE 메시 통신 앱 (한국 대상)

---

## Apple App Store 가이드라인

### 1. 사용자 생성 콘텐츠 (Section 1.2 — UGC)

- [ ] **사용자 차단 기능** — 특정 피어를 차단하는 `blockPeer(peerId:)` API 및 UI
- [ ] **콘텐츠 신고 기능** — 메시지별 "신고" 버튼 + 신고 큐 (온라인 시 동기화 가능)
- [ ] **키워드 필터** — 욕설/유해 콘텐츠 자동 필터링 시스템
- [ ] **개발자 연락처 공개** — 앱 내 또는 앱스토어 페이지에 연락처 노출
- [ ] **24시간 SLA** — 신고에 대한 24시간 내 대응 체계 수립
- [ ] **EULA / 커뮤니티 가이드라인** — 온보딩 시 약관 동의 화면

### 2. BLE 사용 선언 (Section 2.5.1 / 2.5.4)

- [x] **NSBluetoothAlwaysUsageDescription** — 구체적 목적 문자열 설정 완료
- [x] **UIBackgroundModes** — `bluetooth-central` + `bluetooth-peripheral` 선언 완료
- [ ] **State Restoration Identifiers** — 백그라운드 BLE 복원 식별자 구현
- [ ] **실제 CoreBluetooth 사용 확인** — 백그라운드 모드 선언이 실제 사용과 일치하는지 검증

### 3. 최소 기능 요구사항 (Section 4.2)

- [x] **인프라 독립 통신** — 웹 브라우저로 복제 불가능한 고유 기능
- [ ] **솔로 모드 UI** — 피어 0명 상태에서도 오류/빈 화면 없이 동작
- [ ] **데모 영상** — 두 대 기기 간 통신 시연 영상 (App Review Notes용)

### 4. 개인정보 보호 (Section 5.1.1)

- [ ] **개인정보 처리방침** — BLE 전용 동작, E2E 암호화, 릴레이 동작, 서버 미수집 설명
- [ ] **Privacy Manifest (PrivacyInfo.xcprivacy)** — 2024년 5월부터 필수
- [ ] **App Privacy Nutrition Label** — App Store Connect에서 구성
- [ ] **블루투스 권한 요청** — 스캔 전에 목적 문자열과 함께 권한 요청

### 5. 연령 등급 및 검증 (2026년 1월 업데이트)

- [ ] **16+ 연령 등급 설정** — 기존 17+ 폐지, 새 16+ 티어 사용 (18+는 AU/BR/SG 차단 위험)
- [ ] **연령 등급 설문 재작성** — 2026.01.31 마감 (미완료 시 업데이트 차단)
- [ ] **Declared Age Range API** — 규제 대상 국가용 (호주, 브라질, 싱가포르, 유타, 루이지애나, 텍사스)
- [ ] **Communication Safety** — 13+ 등급 시 필수 구현

### 6. 암호화 수출 규정

- [x] **ITSAppUsesNonExemptEncryption = YES** — Info.plist에 선언 완료
- [ ] **BIS 자체 분류 보고서** — enc@bis.doc.gov에 연간 제출 (ECCN 5D002, License Exception ENC)
- [ ] **App Store Connect 암호화 설문** — "Yes, but qualifies for exemption" 선택

### 6.1 빌드 요구사항

- [ ] **iOS 26 SDK / Xcode 26** — 2026.04.28 이후 신규 업로드 필수

### 7. 릴레이 동의

- [ ] **릴레이 노드 동의** — 다른 사용자 암호화 메시지 중계 시 명시적 옵트인

### 8. 한국 시장 특수 요구사항

- [ ] **한국어 전용 UI** — 모든 UI 텍스트 한국어
- [ ] **개인정보보호법(PIPA) 준수**
  - 수집 데이터 카테고리별 개별 동의 (번들 동의 금지)
  - 데이터 이동성 기능 (내 데이터 내보내기) — 2025.03.13 시행
  - 개인정보 처리방침 한국어 작성
  - 일 100만명 이상 한국 이용자 시 국내 대리인 지정 의무 모니터링
- [ ] **정보통신망법 준수** — 서비스 이용 전 개인정보 처리방침 표시
- [ ] **전기통신사업법** — 서버 미사용 P2P 앱은 부가통신사업 신고 면제 가능 (확인 필요)
- [ ] **위치정보보호법(LIPA)** — BLE 근접 감지는 GPS 위치 아님, 서버 미전송 시 면제 적용
- [ ] **청소년보호법** — 16+/12+ 등급 + UGC 필터로 충족
- [ ] **App Store Connect 한국 법규 준수** — Business → Agreements → Korean Law 확인

---

## Google Play Store 가이드라인

### 1. 사용자 생성 콘텐츠 (UGC 정책)

- [ ] **사용자 차단 기능** — Apple과 동일
- [ ] **콘텐츠 신고 기능** — Apple과 동일
- [ ] **콘텐츠 모더레이션 시스템** — Google은 "적절한 콘텐츠 관리" 요구
- [ ] **인앱 신고 절차** — Google은 인앱 신고 메커니즘 명시 필요

### 2. BLE 권한 (Android 12+)

- [x] **BLUETOOTH_SCAN** — `neverForLocation` 플래그 포함 선언 완료
- [x] **BLUETOOTH_ADVERTISE** — 선언 완료
- [x] **BLUETOOTH_CONNECT** — 선언 완료
- [x] **Android 11 이하 호환** — `maxSdkVersion="30"` 레거시 권한 선언 완료
- [x] **BLE 기능 선언** — `android.hardware.bluetooth_le` required=true 선언 완료
- [x] **FOREGROUND_SERVICE** — 선언 완료
- [x] **FOREGROUND_SERVICE_CONNECTED_DEVICE** — 선언 완료 (Android 14+ BLE 필수)
- [ ] **런타임 권한 요청** — 앱 시작 시 BLE 권한 런타임 요청 구현
- [ ] **포그라운드 서비스 구현** — 백그라운드 BLE 스캔용 지속 알림 서비스

### 3. 데이터 안전 섹션

- [ ] **Data Safety Section** — Play Console에서 구성
  - 수집 데이터: 없음 (또는 기기 식별자만 로컬 생성)
  - 데이터 공유: 없음
  - 암호화 전송: BLE 메시를 통한 암호화 전송
  - 삭제 요청: 로컬 데이터만 존재 — 앱 삭제로 해결
- [ ] **개인정보 처리방침 URL** — Play Store 등록 시 필수

### 4. 대상 API 레벨 (2025.08.31 이후 필수)

- [ ] **Target SDK 35 (Android 15)** — 모든 신규 앱/업데이트 필수
- [ ] **Android 15 동작 변경사항 확인** — FOREGROUND_SERVICE_CONNECTED_DEVICE 강화 적용
- [ ] **compileSdkVersion 35** — build.gradle에서 설정
- [ ] **minSdkVersion 26 (Android 8.0)** — BLE 권한 모델 호환을 위한 최소 레벨

### 5. 콘텐츠 등급 (IARC)

- [ ] **IARC 등급 설문 완료** — 통신 앱 관련 질문 정확히 답변
- [ ] **한국 GRAC (게임물관리위원회)** — 게임이 아닌 앱은 GRAC 면제 확인
- [ ] **17+/성인 등급** — UGC 포함 통신 앱에 적절한 등급 선택

### 6. 한국 Play Store 요구사항

- [ ] **전기통신사업법 준수** — 통신 앱 등록/신고 의무 확인
- [ ] **개인정보보호법 준수** — Google Play 데이터 안전 섹션과 일관성
- [ ] **한국어 앱 설명** — Play Store 한국어 리스팅

### 7. 긴급 앱 포지셔닝

- [ ] **카테고리: 통신** — Social 또는 Communication 카테고리 선택
- [ ] **긴급/재난 키워드** — 앱 설명에 재난 대비, 긴급 통신 키워드 포함
- [ ] **기능 그래픽** — 재난 상황에서의 앱 사용 시나리오 스크린샷

---

## 양 스토어 공통

### 포지셔닝 전략

| 프레임 | 효과 |
|---|---|
| **재난/긴급 통신** | 가장 강력한 승인 신호 — 공익 목적 |
| **오프그리드 아웃도어 도구** | 명확한 정당한 오프라인 통신 필요 |
| **개인정보 보호 메시징** | bitchat 프레이밍 — 적절한 모더레이션 필요 |

### 피해야 할 프레이밍

| 프레임 | 위험 |
|---|---|
| "익명 채팅" | 전면적 UGC 심사, 높은 거부 위험 |
| 검열 우회 도구 | 더 긴 심사, 강제 수정 |
| 랜덤 페어링 | 명시적 금지 (Section 1.2) |

### 핵심 마일스톤

1. **Phase 1 완료 후** — 내부 테스트 (TestFlight + Internal Testing Track)
2. **Phase 3 완료 후** — 모더레이션 기능 추가 → 심사 제출 가능
3. **제출 전** — 모든 체크리스트 항목 완료 확인
4. **제출 시** — 데모 영상 + App Review Notes 첨부

---

## 참고 앱 (성공 사례)

| 앱 | 전송 방식 | 암호화 | 상태 | 카테고리 |
|---|---|---|---|---|
| Bridgefy | BLE 메시 | Signal Protocol | 운영 중 (2026.01) | Social Networking |
| bitchat mesh | BLE 메시 | Noise Protocol XX | 운영 중 (2025.07) | Social Networking |
| Meshtastic | BLE + LoRa | AES-256 | 운영 중 | Utilities |
| GoTenna Pro | BLE + Radio | 독점 | 운영 중 (B2B) | Utilities |

---

*이 체크리스트는 재난톡 개발 과정에서 지속적으로 업데이트됩니다.*
