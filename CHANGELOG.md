# Changelog

## 2.2.3 (2026-12-18)

첫 실행에 붙여넣기 판을 어떻게 읽었는지 알린다 — 오가닉 설치에 붙여넣기 허용 창이 실제로 몇 번 뜨는지 세려고. 2.2.2 와 호환된다.
서버가 먼저 배포돼 있으면 `install_events.clipboard_result` 에 남고, 옛 서버는 이 칸을 버린다(설치는 그대로 받는다).

- 설치 요청에 `clipboardResult` — `no_url`(판이 URL 이 아니라 값을 읽지 않음, 창 없음) · `token`(값을 읽었고 클릭 토큰이 있었다) ·
  `other`(값을 읽었는데 — 창이 떴다 — 토큰이 없었다) · `denied_or_empty`(값을 읽었는데 비었다 — 거절).
  SDK 가 한 일 그대로다 — `other` 는 토큰 파서(`parseClickId`)가 클릭 id 를 못 찾았다는 뜻이고 글자를 따로 판정하지 않는다.
- 첫 실행에만 보낸다(그 뒤 실행은 판을 읽지 않는다). UIKit 이 없는 곳에서는 안 보낸다.
- 개인정보 매니페스트는 그대로다 — 판의 내용은 싣지 않는다.
- 앱이 할 일은 없다(버전만 올린다).

## 2.2.2 (2026-12-18)

붙여넣기 판 읽기가 앱을 멈추던 것을 고쳤다(Sentry NAELUM-IOS-C 「App Hang Fully Blocked」 — 낼룸 1.0.19, iOS 26.6). 2.2.1 과 호환된다. 서버는 그대로다.

- 무엇이 틀렸나: 첫 실행에 클릭 토큰을 읽는 `ClipboardToken.readClickId()` 가 `@MainActor` 였고, 붙여넣기 판에 URL 이 있으면 `UIPasteboard.string` 을 메인 스레드에서 읽었다.
  iOS 16+ 는 이때 「붙여넣기 허용」 창을 띄우고 사용자가 답할 때까지 그 읽기를 세마포어로 막으므로, 창이 떠 있는 동안 앱 화면이 멈췄다.
- 이제 값 읽기는 SDK 전용 큐(`app.appdoor.sdk.clipboard`)에서 돈다 — 메인 스레드도, Swift 동시성 스레드도 막지 않는다.
  `UIPasteboard` 는 메인 액터에 묶이지 않은 `Sendable` 클래스다(헤더 `NS_SWIFT_SENDABLE`, `NS_SWIFT_UI_ACTOR` 없음 — `UIView`·`UIPasteControl` 은 있다).
  설치 보고는 여전히 사용자의 답을 기다렸다가 토큰과 함께 간다.
- URL 이 있는지는 iOS 15+ `detectedPatterns(for: [\.probableWebURL])` 로 본다(예전 `detectPatterns(for: Set<DetectionPattern>)` 은 iOS 15 에서 폐기). 창은 띄우지 않는다.
- 알려 둘 것: 애플은 창 없이 「어느 URL 인지」 알 길을 주지 않는다(`detectValues` 도 창을 띄운다). 그래서 우리 링크와 상관없는 설치라도 붙여넣기 판에 URL 이 통째로 있으면 창이 뜬다 — 2.2.1 까지와 같다.
  글·사진·빈 판에서는 뜨지 않는다.
- 앱이 할 일은 없다(버전만 올린다).

## 2.2.1 (발행 전)

2.2.0 의 시험 빌드 거르기가 TestFlight 에서 돌지 않던 것을 고쳤다(2026-12-08). 더하기만 했다 — 2.2.0 과 호환된다.
**서버가 먼저 배포돼 있어야 한다**(`POST /api/sdk/v1/install/<installId>/app-store-environment` · `app_store_environment_error` 칸).

- 무엇이 틀렸나: TestFlight 에서 첫 실행에 `AppTransaction.shared` 가 환경을 주지 못하면(던지거나 2초를 넘김) 2.2.0 은 설치 응답 직후 StoreKit 에 곧바로 다시 물었고,
  그 두 번째 물음은 1초도 안 돼 실패했다(StoreKit 은 실패 직후의 `AppTransaction` 물음을 막는다는 보고가 있다).
  늦은 보내기는 토큰에 환경을 얹어서만 보냈으므로 환경이 없는 토큰만 갔고, 애플 시험 값으로 갈린 설치가 `apple_search_ads` 로 남았다(zero TestFlight 1.0.5).
  토큰을 못 읽은 설치는 환경도 아예 보내지 못했다.
- 한 실행에 StoreKit 에 한 번만 묻는다: 첫 실행의 설치 보고는 그 물음을 2초 기다리고, 바로 뒤의 늦은 보내기는 다시 묻지 않고 같은 물음을 10초까지 기다린다.
  그래도 못 받으면 다음 실행에 새로 묻는다.
- 환경을 토큰과 따로 보낸다: 환경만 빚진 설치는 `POST …/app-store-environment` 로 환경만 보낸다(토큰을 다시 읽지 않는다). 토큰을 못 읽어도 환경은 간다.
  토큰과 환경을 둘 다 빚졌고 둘 다 읽혔으면 지금처럼 `…/apple-ads-token` 하나로 같이 보낸다 — 그 요청이 실패하거나 응답에 환경이 없으면
  같은 실행에 환경만 따로 보낸다. 서버가 환경을 안다고 답해야 그 몫을 지운다.
- 못 읽은 까닭을 알린다: 설치 요청과 늦은 환경 요청에 `appStoreEnvironmentError` — `timeout`, `StoreKitError.<case>`, 또는 오류의 도메인·코드(메시지는 싣지 않는다, 200자까지).
  서버가 `app_store_environment_error` 에 남긴다(진단용, 분류에 쓰지 않는다).
- 빚진 몫을 따로 적는다(`deferredAppleShare` — 토큰 · 환경). 2.2.0 이 적어 둔 빚은 어느 몫인지 모르므로 둘 다 빚진 것으로 본다.
  시도는 실행 열 번까지(2.2.0 은 다섯 번). 몫마다 4xx(408·429 말고)를 받으면 그 몫만 그만둔다.

## 2.2.0 (2026-12-08)

애플 검색광고 귀속의 빈 곳 셋(2026-12-08). 더하기만 했다 — 2.1.0 과 호환된다. **서버가 먼저 배포돼 있어야 한다**(아래 엔드포인트·칸).

- 시험 빌드: 첫 실행에 StoreKit `AppTransaction.shared` 의 `environment` 원문(`Production` · `Sandbox` · `Xcode`)을 읽어 설치 귀속 요청에 `appStoreEnvironment` 로 보낸다(iOS 16+, 토큰과 같이 2초 안에, 못 읽으면 안 보낸다).
  서버는 `Production` 이 아닌 설치(TestFlight·개발 빌드)를 애플이 시험 값(`attribution: true`)을 줘도 `apple_search_ads` 로 가르지 않는다.
  애플 문서에 로그인 창을 띄운다고 적힌 것은 `AppTransaction.refresh()` 뿐이고 SDK 는 부르지 않는다(`shared` 는 로그인하지 않았으면 오류를 던진다).
- 미뤄 둔 애플 몫: 첫 실행에 AdServices 토큰이나 App Store 환경을 2초 안에 못 읽으면(오프라인·늦은 응답) 그것 없이 설치를 보내고, 설치 응답 직후와 다음 실행들에
  백그라운드에서 토큰을 새로 읽어(10초까지) 환경과 함께 `POST /api/sdk/v1/install/<installId>/apple-ads-token` 으로 보낸다. 서버는 출처가 `unknown` 인 설치만 `apple_search_ads` 로 바꾸고
  먼저 정해진 출처(링크 클릭 등)는 덮지 않는다. 늦게 온 환경이 시험 빌드면 애플 시험 값으로 갈린 `apple_search_ads` 를 `unknown` 으로 내린다.
  받은 출처는 저장해 `getInstallSource()` 가 새 값을 준다. 애플이 아직 답이 없으면(`retry`) 30초 뒤 출처를 다시 받는다.
  서버가 출처와 환경을 다 알면 그친다. 다섯 번(실행) 시도하면 그만두고, 4xx(옛 서버)면 바로 그만둔다(408·429 는 다음 실행에 다시).
- `InstallSource` 에 칸 넷: `conversionType`(애플 원문 `Download` · `Redownload` · `PreOrder` — 지웠다 다시 깐 설치는 `Redownload`), `claimType`(`Click` · `Impression`),
  `countryOrRegion`, `appStoreEnvironment`. 옛 서버면 `nil`.
- 앱이 할 일은 없다(버전만 올린다). 개인정보 매니페스트는 그대로다 — App Store 환경은 사용자 데이터가 아니다.

## 2.1.0 (2026-12-06)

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
