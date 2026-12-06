# Changelog

## 2.1.0 (발행 전)

설치 출처(2026-12-06). 더하기만 했다 — 2.0.0 과 호환된다.

- 첫 실행에 `AAAttribution.attributionToken()`(AdServices, iOS 14.3+)을 읽어 설치 귀속 요청에 `adServicesToken` 으로 보낸다. 못 받으면(시뮬레이터 등) 안 보내고, 2초 안에 안 오면 기다리지 않는다.
- 개인정보 매니페스트(`PrivacyInfo.xcprivacy`)에 광고 데이터(`NSPrivacyCollectedDataTypeAdvertisingData` — 추적 아님 · 분석 · SDK 혼자서는 사용자와 잇지 않음)를 신고한다.
  앱이 `installSource` 를 사용자와 함께 저장하면 App Store 개인정보 라벨에 광고 데이터(분석, 사용자에 연결됨, 추적 아님)를 더한다.
- 서버가 가른 설치 출처를 받는다: `InstallResponse.installSource`, `AppDoor.shared.getInstallSource()`(저장해 둔 값), `refreshInstallSource() async throws`(서버에서 다시 받기).
  `InstallSource` 는 iOS·안드로이드가 같은 모양이다 — `source`(invite · appdoor_link · meta · google_ads · naver_gfa · apple_search_ads ·
  play_organic · play_other · unknown), `method`(link_click · play_referrer · meta_referrer · apple_ads · none), `pending`, `engagement`(click · view),
  캠페인·광고 세트·광고 id·이름, `keywordId`, `gclid`, `publisherPlatform`, `utm`,
  링크(`linkId`·`linkCode`·`linkKind`)·클릭(`clickId`·`clickedAt`). 약속: AppDoor 레포 `docs/install-source.md`.
- 옛 서버가 `installSource` 를 안 주거나 모양이 틀리면 `null` 이고 설치 응답은 그대로 받는다.

## 2.0.0 (발행 전)

앱마다 자기 링크 도메인을 쓰는 서버(2026-11-21)에 맞춘 버전. **호환성이 깨진다** — 1.x 는 `https://appdoor.app` 을 기본 주소로 썼고,
그 주소는 2027-11-04 에 만료된다(그때까지는 1.x 도 동작한다).

- 서버 주소 `baseURL` 은 필수다. 기본값이 없다 — 앱마다 자기 링크 도메인을 넘긴다: `AppDoorConfig(baseURL: URL(string: "https://link.nelloom.app")!)`.
  한 백엔드에 앱별 커스텀 도메인이 여럿 붙고 요청 호스트로 앱을 가르기 때문이다.
  init 인자에 기본값이 없어 빠뜨리면 컴파일되지 않고, 호스트가 없거나 HTTPS 가 아니면(localhost 제외) `AppDoorError.invalidConfiguration` 으로 초기화가 실패한다.
- 링크는 `https://link.nelloom.app/<code>`(또는 `/<templateSlug>/<code>`) 꼴이다. 경로에 앱 슬러그가 없다.
- 들어온 링크는 호스트가 `baseURL` 의 호스트와 같을 때만 서버(`/api/sdk/v1/resolve/...`)에서 해석한다. 다른 도메인이나 커스텀 스킴은 로컬 파싱만 한다.

## 1.0.0 (2026-11-04)

AppDoor 첫 릴리스. 우수기술(Woosu Gisul. Inc.)이 운영하는 AppDoor(https://appdoor.app) 용 SDK 다.
Human Labs 의 HumanlabsLink SDK(MIT)를 이름·기본 주소만 바꿔 가져왔고 기능은 같다.

- 기본 서버 주소: `https://appdoor.app`
- 설치 귀속 파라미터: `apd_cid`
