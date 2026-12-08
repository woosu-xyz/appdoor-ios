# AppDoor iOS SDK - API Reference

Complete API reference for the AppDoor iOS SDK.

## Table of Contents

- [AppDoor](#appdoor) - Main SDK class
- [AppDoorConfig](#appdoorconfig) - Configuration
- [DeepLinkData](#deeplinkdata) - Deep link data model
- [CreateLinkOptions](#createlinkoptions) - Link creation options
- [CreateLinkResult](#createlinkresult) - Link creation result
- [InstallResponse](#installresponse) - Attribution response
- [InstallSource](#installsource) - Where the install came from
- [AppDoorError](#appdoorerror) - Error types
- [Type Aliases](#type-aliases) - Callback types
- [SwiftUI](#swiftui) - View modifiers

---

## AppDoor

Main singleton class providing the SDK interface.

### Singleton Access

```swift
AppDoor.shared
```

### Methods

#### initialize(config:attributionWindowHours:deviceId:)

Initializes the SDK with configuration and reports the install.

```swift
func initialize(
    config: AppDoorConfig,
    attributionWindowHours: Int = 168,
    deviceId: String? = nil
) async throws -> InstallResponse
```

**Parameters:**
- `config`: SDK configuration (required)
- `attributionWindowHours`: Attribution window in hours (default: 168 = 7 days)
- `deviceId`: Optional device identifier for attribution

**Returns:** `InstallResponse` with attribution data

**Throws:** `AppDoorError` if initialization fails

**Example:**
```swift
let config = AppDoorConfig(
    baseURL: URL(string: "https://link.nelloom.app")!, // required — your app's own link domain
    appToken: "at_a1b2c3d4..."   // recommended for Cloud — enables organic-install attribution
)
let response = try await AppDoor.shared.initialize(config: config)
print("Install ID: \(response.installId)")
print("Attributed: \(response.attributed)")
```

---

#### handleDeepLink(url:)

Handles a deep link URL (Universal Link or custom scheme).

```swift
func handleDeepLink(url: URL)
```

**Parameters:**
- `url`: The deep link URL to handle

**Example:**
```swift
// In SwiftUI
.onOpenURL { url in
    AppDoor.shared.handleDeepLink(url: url)
}

// In AppDelegate
func application(_ application: UIApplication,
                continue userActivity: NSUserActivity,
                restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
    if let url = userActivity.webpageURL {
        AppDoor.shared.handleDeepLink(url: url)
    }
    return true
}
```

---

#### onDeferredDeepLink(_:)

Registers a callback for deferred deep links (install attribution).

```swift
func onDeferredDeepLink(_ callback: @escaping DeferredDeepLinkCallback)
```

**Parameters:**
- `callback`: Closure invoked with deep link data (or nil for organic installs)

**Callback Type:**
```swift
typealias DeferredDeepLinkCallback = (DeepLinkData?) -> Void
```

**Example:**
```swift
AppDoor.shared.onDeferredDeepLink { deepLinkData in
    if let data = deepLinkData {
        print("Attributed install: \(data.shortCode)")
        // Navigate to content
    } else {
        print("Organic install")
    }
}
```

---

#### onDeepLink(_:)

Registers a callback for direct deep links (when app opens from a link).

```swift
func onDeepLink(_ callback: @escaping DeepLinkCallback)
```

**Parameters:**
- `callback`: Closure invoked with URL and parsed deep link data

**Callback Type:**
```swift
typealias DeepLinkCallback = (URL, DeepLinkData?) -> Void
```

**Example:**
```swift
AppDoor.shared.onDeepLink { url, deepLinkData in
    print("Opened from: \(url)")
    if let data = deepLinkData {
        // Navigate based on deep link data
    }
}
```

---

#### createLink(options:)

Creates a short link programmatically.

```swift
func createLink(options: CreateLinkOptions) async throws -> CreateLinkResult
```

**Parameters:**
- `options`: Link creation options (see [CreateLinkOptions](#createlinkoptions))

**Returns:** `CreateLinkResult` with the shareable URL, short code, and link ID

**Throws:**
- `AppDoorError.notInitialized` if SDK not initialized
- `AppDoorError.missingApiKey` if no API key configured

**Note:** Requires an API key in `AppDoorConfig`. If `templateId` is provided, uses the dashboard endpoint (`POST /api/links`). Otherwise, uses the simplified SDK endpoint (`POST /api/sdk/v1/links`) which auto-selects the organization's most recent template.

**Example:**
```swift
let result = try await AppDoor.shared.createLink(
    options: CreateLinkOptions(
        deepLinkParameters: ["route": "VIDEO_VIEWER", "id": "vid123"],
        title: "Check this out!",
        utmParameters: UTMParameters(source: "app", campaign: "share")
    )
)

print("Share this link: \(result.url)")
print("Short code: \(result.shortCode)")
print("Link ID: \(result.linkId)")
```

---

#### trackEvent(name:properties:)

Tracks a custom event.

```swift
func trackEvent(
    name: String,
    properties: [String: Any]? = nil
) async throws
```

**Parameters:**
- `name`: Event name (e.g., "purchase", "signup")
- `properties`: Optional event properties (must be JSON-serializable)

**Throws:** `AppDoorError` if tracking fails

**Example:**
```swift
// Simple event
try await AppDoor.shared.trackEvent(name: "button_clicked")

// Event with properties
try await AppDoor.shared.trackEvent(
    name: "purchase",
    properties: [
        "product_id": "123",
        "amount": 29.99,
        "category": "electronics"
    ]
)
```

---

#### trackRevenue(amount:currency:properties:)

Tracks a revenue event.

```swift
func trackRevenue(
    amount: Decimal,
    currency: String,
    properties: [String: Any]? = nil
) async throws
```

**Parameters:**
- `amount`: Revenue amount (must be non-negative)
- `currency`: Currency code (e.g., "USD", "EUR")
- `properties`: Optional additional properties

**Throws:** `AppDoorError` if tracking fails

**Example:**
```swift
try await AppDoor.shared.trackRevenue(
    amount: 29.99,
    currency: "USD",
    properties: [
        "product_id": "123",
        "payment_method": "credit_card"
    ]
)
```

---

#### trackScreenView(name:properties:)

Reports a screen view. Emits a `screen_view` event carrying the screen name and the previously tracked screen, stamped with the active last-click attribution context, so the dashboard can build a per-link screen-flow funnel.

```swift
func trackScreenView(
    name: String,
    properties: [String: Any]? = nil
) async throws
```

**Parameters:**
- `name`: Screen name (e.g., "ProductDetail"). Must not be empty.
- `properties`: Optional additional properties

**Throws:** `AppDoorError` if tracking fails (including an empty screen name)

**Example:**
```swift
// UIKit — from viewDidAppear
override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    Task { try? await AppDoor.shared.trackScreenView(name: "ProductDetail") }
}
```

For SwiftUI, prefer the [`.appdoorScreen(_:)`](#viewappdoorscreen_properties) view modifier.

---

#### flushEvents()

Flushes the event queue, attempting to send all queued events.

```swift
func flushEvents() async
```

**Example:**
```swift
await AppDoor.shared.flushEvents()
```

---

#### clearEventQueue()

Clears the event queue without sending events.

```swift
func clearEventQueue()
```

**Example:**
```swift
AppDoor.shared.clearEventQueue()
```

---

### Properties

#### queuedEventCount

Returns the number of events currently queued.

```swift
var queuedEventCount: Int { get }
```

**Example:**
```swift
let count = AppDoor.shared.queuedEventCount
print("Queued events: \(count)")
```

---

### Attribution Data Methods

#### getInstallId()

Returns the install ID if available.

```swift
func getInstallId() -> String?
```

**Returns:** Install ID or nil if not initialized

**Example:**
```swift
if let installId = AppDoor.shared.getInstallId() {
    print("Install ID: \(installId)")
}
```

---

#### getInstallData()

Returns the install attribution data if available.

```swift
func getInstallData() -> DeepLinkData?
```

**Returns:** Deep link data or nil if organic install

**Example:**
```swift
if let data = AppDoor.shared.getInstallData() {
    print("Short code: \(data.shortCode)")
    print("UTM source: \(data.utmParameters?.source ?? "none")")
}
```

---

#### getInstallSource()

Returns where this install came from — the source the server classified on first launch (cached).

```swift
func getInstallSource() -> InstallSource?
```

**Returns:** nil before the first install report succeeds, or for an install reported by an SDK before 2.1

---

#### refreshInstallSource()

Fetches the install source from the server again (`GET /api/sdk/v1/install/{installId}/source`) and caches it.
Use it when the cached source is missing or `pending` (Apple's attribution record wasn't ready at install time).

```swift
@discardableResult
func refreshInstallSource() async throws -> InstallSource?
```

**Throws:** `AppDoorError` if not initialized, on network failure, or on an HTTP error (an older server without this endpoint answers 404)

---

#### isFirstLaunch()

Returns whether this is the first launch.

```swift
func isFirstLaunch() -> Bool
```

**Returns:** true if first launch, false otherwise

**Example:**
```swift
if AppDoor.shared.isFirstLaunch() {
    print("First launch - show onboarding")
}
```

---

### Data Management Methods

#### clearData()

Clears all stored SDK data.

```swift
func clearData()
```

**Example:**
```swift
AppDoor.shared.clearData()
```

---

#### reset()

Resets the SDK to uninitialized state.

**Note:** This does NOT clear stored data. Call `clearData()` first if needed.

```swift
func reset()
```

**Example:**
```swift
AppDoor.shared.clearData()
AppDoor.shared.reset()
```

---

## AppDoorConfig

Configuration for the AppDoor SDK.

### Initializer

```swift
init(
    baseURL: URL,
    appToken: String? = nil,
    debug: Bool = false,
    attributionWindowHours: Int = 168
)
```

**Parameters:**
- `baseURL`: **Required, no default.** Your app's own AppDoor link domain, e.g. `https://link.nelloom.app`. One AppDoor backend serves many apps, each on its own custom domain, and the request host decides the app. API calls go to `<baseURL>/api/sdk/...`, and only deep links whose host matches it are resolved on the server. Must be HTTPS (HTTP allowed for localhost only) and include a host.
- `appToken`: Public workspace token (AppDoor Cloud only). Recommended — required for organic installs (App Store discovery, social mentions, etc.) to be attributed to your workspace. Find it in the dashboard under Workspace Settings → App Token. Format: `at_<32 hex chars>`. Safe to ship in your app bundle.
- `debug`: Enable debug logging (default: false)
- `attributionWindowHours`: Attribution window in hours (default: 168 = 7 days, max: 2160 = 90 days)

**Example:**
```swift
let config = AppDoorConfig(
    baseURL: URL(string: "https://link.nelloom.app")!,
    appToken: "at_a1b2c3d4...",
    debug: true,
    attributionWindowHours: 24
)
```

### Properties

- `baseURL: URL` - Your app's link domain
- `appToken: String?` - Public workspace token (optional, recommended for Cloud)
- `debug: Bool` - Debug mode flag
- `attributionWindowHours: Int` - Attribution window

### Methods

#### validate()

Validates the configuration.

```swift
func validate() throws
```

**Throws:** `AppDoorError.invalidConfiguration` if validation fails — `baseURL` has no host (e.g. `URL(string: "link.nelloom.app")`, missing the scheme), is not HTTPS outside localhost, or the attribution window is outside 1–2160 hours.

---

## DeepLinkData

Deep link data model containing parsed link information.

### Properties

```swift
public let shortCode: String            // AppDoor short code (required)
public let iosURL: String?             // iOS deep link URL
public let androidURL: String?         // Android deep link URL
public let webURL: String?             // Fallback web URL
public let utmParameters: UTMParameters?  // UTM tracking parameters
public let customParameters: [String: String]?  // Custom query parameters
public let deepLinkPath: String?       // Deep link path for in-app routing (e.g., "/product/123")
public let appScheme: String?          // App URI scheme (e.g., "myapp")
public let clickedAt: Date?            // When the link was clicked (ISO 8601)
public let linkId: String?             // Link UUID from the backend
```

### Example

```swift
if let data = deepLinkData {
    print("Short code: \(data.shortCode)")

    // Use deep link path for in-app routing
    if let path = data.deepLinkPath {
        navigateToPath(path)
    }

    if let utm = data.utmParameters {
        print("Source: \(utm.source ?? "unknown")")
        print("Campaign: \(utm.campaign ?? "unknown")")
    }

    if let productId = data.customParameters?["product_id"] {
        navigateToProduct(id: productId)
    }
}
```

---

## InstallResponse

Response from install attribution API.

### Properties

```swift
public let installId: String           // Unique install ID
public let attributed: Bool            // Whether install was attributed
public let confidenceScore: Double     // Confidence score (0-100)
public let matchedFactors: [String]    // Matched fingerprint factors
public let deepLinkData: DeepLinkData? // Deep link data if attributed
public let installSource: InstallSource? // Where the install came from (SDK 2.1+, nil from older servers)
```

### Example

```swift
let response = try await AppDoor.shared.initialize(config: config)

print("Install ID: \(response.installId)")
print("Attributed: \(response.attributed)")

if response.attributed {
    print("Confidence: \(response.confidenceScore)%")
    print("Matched factors: \(response.matchedFactors)")

    if let data = response.deepLinkData {
        print("Short code: \(data.shortCode)")
    }
}
```

---

## InstallSource

Where this install came from, per person. The server classifies it from fixed signals only — an AppDoor link click,
the Google Play Install Referrer, Apple's AdServices token (the SDK reads `AAAttribution.attributionToken()` on first launch
and sends it; from 2.2 a token it can't read within 2 seconds is sent in the background afterwards, on this or a later launch).
Fingerprint matches never set it. From 2.2 the SDK also reports the build's App Store environment (StoreKit
`AppTransaction.environment`) — installs from TestFlight and development builds (anything but `Production`) are never `apple_search_ads`.
From 2.2.1 StoreKit is asked once per launch, and an environment it doesn't give within the install report's 2 seconds goes out
afterwards — with Apple's token when both are owed and read, on its own otherwise — on this or a later launch, whether or not the token
was read. Until it arrives, a test build's install can read `apple_search_ads` on Apple's test payload. Same shape on Android. Contract and field meanings: `docs/install-source.md` in the AppDoor repo.

### Properties

```swift
public let source: String              // invite · appdoor_link · meta · google_ads · naver_gfa ·
                                       // apple_search_ads · play_organic · play_other · unknown
public let method: String              // link_click · play_referrer · meta_referrer · apple_ads · none
public let pending: Bool               // Apple record not ready yet — call refreshInstallSource() later
public let engagement: String?         // click · view (view-through Meta / Apple impression) · nil (organic, unknown)
public let campaignId: String?         // Meta campaign · Apple campaignId
public let campaignName: String?
public let adSetId: String?            // Meta ad set · Apple adGroupId
public let adSetName: String?
public let adId: String?               // Meta ad · Apple adId
public let adName: String?
public let keywordId: String?          // Apple Search Ads keyword
public let gclid: String?              // Google Ads click id
public let publisherPlatform: String?  // Meta placement (facebook, instagram, …)
public let utm: UTMParameters?         // Link click UTM or Play referrer UTM
public let linkId: String?             // invite / appdoor_link
public let linkCode: String?           // Short code
public let linkKind: String?           // invite · campaign · share (set by the link creator)
public let clickId: String?
public let clickedAt: String?          // ISO-8601 — link click, Apple tap/impression
public let conversionType: String?     // 2.2+ Apple's raw value: Download · Redownload · PreOrder (new installs = Download)
public let claimType: String?          // 2.2+ Apple's raw value: Click · Impression
public let countryOrRegion: String?    // 2.2+ Apple campaign country or region (KR …)
public let appStoreEnvironment: String? // 2.2+ Production · Sandbox (TestFlight, dev builds) · Xcode · nil (not reported)
```

Source names are constants: `InstallSource.invite`, `InstallSource.appleSearchAds`, … (also `method*` and `engagementClick` /
`engagementView`) — values are strings, so a newer server can add a source without breaking older SDKs.

The SDK's privacy manifest declares the AdServices token as Advertising Data (not tracking, purpose Analytics, not linked by the SDK).
If your app stores `installSource` with the user's account, add **Advertising Data — Analytics — Linked to the user — Not used for tracking**
to your App Store privacy label.

### Example

```swift
var source = AppDoor.shared.getInstallSource()
if source == nil || source?.pending == true {
    source = try? await AppDoor.shared.refreshInstallSource()
}
if source?.source == InstallSource.appleSearchAds {
    print("Apple Search Ads campaign \(source?.campaignId ?? "-")")
}
```

---

## CreateLinkOptions

Options for creating a short link programmatically.

### Initializer

```swift
init(
    templateId: String? = nil,
    templateSlug: String? = nil,
    deepLinkParameters: [String: String]? = nil,
    title: String? = nil,
    description: String? = nil,
    customCode: String? = nil,
    utmParameters: UTMParameters? = nil
)
```

**Parameters:**
- `templateId`: Template UUID (auto-selected if omitted)
- `templateSlug`: Template slug (only needed with `templateId`)
- `deepLinkParameters`: Deep link parameters for in-app routing (e.g., `["route": "VIDEO_VIEWER", "id": "..."]`)
- `title`: Link title
- `description`: Link description
- `customCode`: Custom short code (auto-generated if omitted)
- `utmParameters`: UTM parameters for campaign tracking

---

## CreateLinkResult

Result of creating a short link.

### Properties

```swift
public let url: String       // Full shareable URL (e.g., "https://link.nelloom.app/tmpl/abc123")
public let shortCode: String // The generated short code
public let linkId: String    // Link UUID
```

---

## AppDoorError

Error types thrown by the SDK.

### Cases

```swift
case notInitialized
    // SDK not initialized - call initialize() first

case alreadyInitialized
    // SDK already initialized

case invalidConfiguration(String)
    // Invalid configuration

case networkError(Error)
    // Network request failed

case invalidResponse(statusCode: Int?, message: String?)
    // Invalid or unexpected server response

case decodingError(Error)
    // Failed to decode response

case encodingError(Error)
    // Failed to encode request

case invalidEventData(String)
    // Invalid event data

case invalidDeepLinkURL(String)
    // Invalid deep link URL

case missingApiKey
    // API key is required for this operation (e.g., createLink)
```

### Example

```swift
do {
    try await AppDoor.shared.trackEvent(name: "test")
} catch let error as AppDoorError {
    switch error {
    case .notInitialized:
        print("SDK not initialized")
    case .networkError(let underlyingError):
        print("Network error: \(underlyingError)")
    case .invalidEventData(let message):
        print("Invalid event: \(message)")
    default:
        print("Error: \(error)")
    }
}
```

---

## Type Aliases

### DeferredDeepLinkCallback

Callback for deferred deep links (install attribution).

```swift
typealias DeferredDeepLinkCallback = (DeepLinkData?) -> Void
```

**Parameter:** Deep link data if attributed, nil for organic installs

---

### DeepLinkCallback

Callback for direct deep links (when app opens from a link).

```swift
typealias DeepLinkCallback = (URL, DeepLinkData?) -> Void
```

**Parameters:**
- `URL`: The URL that opened the app
- `DeepLinkData?`: Parsed deep link data, nil if parsing failed

---

## SwiftUI

### View.appdoorScreen(_:properties:)

A `View` modifier that reports a `screen_view` event when the view appears. Equivalent to calling [`trackScreenView(name:properties:)`](#trackscreenviewnameproperties) from `onAppear`, including the active last-click attribution stamp.

```swift
func appdoorScreen(
    _ name: String,
    properties: [String: Any]? = nil
) -> some View
```

**Parameters:**
- `name`: Screen name (e.g., "ProductDetail")
- `properties`: Optional additional properties

**Example:**
```swift
struct ProductView: View {
    var body: some View {
        VStack { /* ... */ }
            .appdoorScreen("ProductDetail")
    }
}
```

---

## Thread Safety

All SDK methods are thread-safe and can be called from any thread. Callbacks are executed on the main thread.

## Async/Await Support

The SDK uses modern Swift concurrency (async/await) for asynchronous operations:

```swift
// All async methods can be called with await
try await AppDoor.shared.initialize(config: config)
try await AppDoor.shared.trackEvent(name: "test")
await AppDoor.shared.flushEvents()
```

## Offline Support

Events are automatically queued when offline and sent when connectivity is restored. The queue has a maximum size of 100 events.

---

For more information, see the [full documentation](README.md) or [AppDoor Docs](https://github.com/woosu-xyz/appdoor).
