# Zabehaty AI Chat SDK 1.0.0: iOS and Android integration guide

The Zabehaty AI chat is a full-screen chat screen that you embed in your native app. It is built with Flutter, but you don't need Flutter installed: you get prebuilt binaries through **Swift Package Manager** (iOS) or **Gradle** (Android).

Your app owns login. You pass the user's access token to the SDK, and the SDK calls the Zabehaty AI backend directly with it.

| | |
|---|---|
| Version | 1.0.0 (release build) |
| iOS | iOS 15.0+, Xcode 15+, **real devices only** (see [the simulator note](#simulator)) |
| Android | minSdk 24; ABIs `arm64-v8a`, `armeabi-v7a`, `x86_64` (emulators work) |
| Backend | `https://svomqgfynv0ds7-4000.proxy.runpod.net` (compiled in) |
| Language | Follows the device language when the chat starts: Arabic (RTL) or English |
| Download host | `https://sdk.zabehaty.com` |

**Contents**
1. [How it works](#how-it-works)
2. [iOS](#ios)
3. [Android](#android)
4. [Cart events](#cart-events) (from the release after 1.0.0)
5. [Offline integration (zip package)](#offline-integration-zip-package)
6. [Upgrading](#upgrading)
7. [Troubleshooting](#troubleshooting)

---

## How it works

The integration has the same four steps on both platforms:

1. **Start the chat engine once**, when your app launches. Starting takes a moment, so doing it early makes the chat open instantly. You reuse the same engine every time you open the chat.
2. **Give it the user's access token.** Call this again whenever your app refreshes the token.
3. **Open the chat screen** when the user taps your "AI assistant" entry point.
4. **Clear the token** when the user logs out.

Under the hood, the token goes over one method channel, `com.zabehaty.ai/auth`:

| Method | Argument | Purpose |
|---|---|---|
| `setBearerToken` | the raw access token (`String`, non-empty) | Sets the token. The SDK sends `Authorization: Bearer <token>` on every request. |
| `clearBearerToken` | none | Clears the token (logout). |

The chat also talks back to your app over a second channel, `com.zabehaty.ai/events`. For example, it tells you when the user adds something to the cart. See [Cart events](#cart-events).

On iOS, the Swift package wraps the auth channel for you (`ZabehatyAI.shared`). On Android, you copy a small helper class (below). Without a token, every chat request fails with "Authentication required".

**Closing the chat:** the chat has its own back button.
- **iOS:** it pops the chat from your navigation controller, or dismisses it if it was presented modally.
- **Android:** it finishes the chat activity.

You don't need to add a close button.

**One chat at a time:** the engine drives a single screen, so don't open a second chat while one is showing.

---

## iOS

### 1. Add the Swift package

**In Xcode:**
1. **File → Add Package Dependencies…**
2. Enter the package URL: `<zabehaty-ai-sdk-ios repo URL>`
3. Dependency rule: **Exact Version** `1.0.0`.
4. Add the **`ZabehatyAI`** library to your app target.

**Or, in a `Package.swift`:**
```swift
dependencies: [
    .package(url: "<zabehaty-ai-sdk-ios repo URL>", exact: "1.0.0"),
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [.product(name: "ZabehatyAI", package: "zabehaty-ai-sdk-ios")]
    ),
]
```

Xcode downloads the frameworks (about 80 MB) from `sdk.zabehaty.com`, checks each one against the checksum in the package, and embeds them in your app. You don't need to change any build settings or framework search paths.

### 2. Info.plist

The chat has a microphone button for voice input, so add both usage descriptions. iOS stops the app if they are missing.
```xml
<key>NSMicrophoneUsageDescription</key>
<string>This app uses the microphone to convert your voice into text for chat input.</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>This app uses speech recognition to understand spoken questions and commands.</string>
```

### 3. Start the engine at launch

```swift
import UIKit
import ZabehatyAI

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        ZabehatyAI.shared.start()
        return true
    }
}
```
For a SwiftUI app, use `@UIApplicationDelegateAdaptor(AppDelegate.self)` with the same `AppDelegate`, or call `ZabehatyAI.shared.start()` in your `App` initializer.

`start()` is safe to call more than once. If you skip it, `open` starts the engine for you, but the first open is then slower.

### 4. Open the chat (UIKit)

```swift
import ZabehatyAI

final class HomeViewController: UIViewController {
    @objc private func openAssistant() {
        guard let token = Session.current.accessToken else { return } // your app's token
        ZabehatyAI.shared.open(from: self, token: token)
    }
}
```
- If `self` is inside a `UINavigationController`, the chat is **pushed**, and its back button pops it.
- Otherwise it is **presented full screen**, and its back button dismisses it.

### 5. Open the chat (SwiftUI)

`open` needs a `UIViewController` to present from. In SwiftUI, use the top-most view controller:
```swift
import SwiftUI
import ZabehatyAI

struct AssistantButton: View {
    let token: String

    var body: some View {
        Button("Ask Zabehaty AI") {
            guard let presenter = UIApplication.shared.topViewController else { return }
            ZabehatyAI.shared.open(from: presenter, token: token)
        }
    }
}

extension UIApplication {
    var topViewController: UIViewController? {
        let scene = connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
```

### 6. Keep the token current, and log out

```swift
// After your app refreshes the access token:
ZabehatyAI.shared.setToken(newToken)

// When the user logs out:
ZabehatyAI.shared.logout()
```

### iOS API reference

| Member | Description |
|---|---|
| `ZabehatyAI.shared` | The single SDK instance. |
| `start()` | Starts the engine and registers its plugins. Call once at launch; repeat calls do nothing. |
| `setToken(_ token: String)` | Passes the access token. Starts the engine if needed. |
| `logout()` | Clears the token. |
| `open(from: UIViewController, token: String)` | Sets the token and shows the chat (push or full-screen present). |
| `engine` | The underlying `FlutterEngine`, for advanced use only. |

<a id="simulator"></a>
> **Real devices only.** The package contains Flutter *release* frameworks, which don't run on the iOS Simulator. Your app still **builds** for the simulator, so your team's simulator workflow keeps working. But opening the chat on a simulator shows a blank screen or crashes. Test the chat on a physical iPhone.

---

## Android

### 1. Add the repositories

`settings.gradle.kts`:
```kotlin
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
    repositories {
        google()
        mavenCentral()
        // Zabehaty AI chat SDK
        maven { url = uri("https://sdk.zabehaty.com/android/maven") }
        // Flutter engine, which the SDK depends on
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
    }
}
```
<details><summary>Groovy (<code>settings.gradle</code>)</summary>

```groovy
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
    repositories {
        google()
        mavenCentral()
        maven { url 'https://sdk.zabehaty.com/android/maven' }
        maven { url 'https://storage.googleapis.com/download.flutter.io' }
    }
}
```
</details>

If your project uses `RepositoriesMode.FAIL_ON_PROJECT_REPOS`, that's fine: the repositories above are declared in settings. If your project still declares repositories in the root `build.gradle` (`allprojects { repositories { … } }`), add the two `maven` lines there instead.

### 2. Add the dependency

`app/build.gradle.kts`:
```kotlin
dependencies {
    implementation("com.Zabehaty.chatbot:flutter_release:1.0.0")
}
```
Groovy: `implementation 'com.Zabehaty.chatbot:flutter_release:1.0.0'`

The SDK is a release build, and it works in both your **debug** and **release** variants.

If Gradle reports a missing `profile` build type, add one to `android { buildTypes { … } }`:
```kotlin
create("profile") { initWith(getByName("debug")) }
```

### 3. AndroidManifest.xml

Add the microphone permission, the speech-recognition query, and the chat activity:
```xml
<manifest ...>
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />

    <queries>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
    </queries>

    <application ...>
        <activity
            android:name="io.flutter.embedding.android.FlutterActivity"
            android:theme="@style/Theme.AppCompat.Light.NoActionBar"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize" />
    </application>
</manifest>
```
The theme only shows while the chat loads. Any `NoActionBar` theme from your app works.

### 4. Add the helper class

Copy this into your app (for example `ZabehatyAi.kt`). It owns the engine and the token channel:
```kotlin
import android.app.Activity
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

object ZabehatyAi {
    private const val ENGINE_ID = "zabehaty_ai"
    private const val CHANNEL = "com.zabehaty.ai/auth"

    /** Starts the chat engine. Call once, in Application.onCreate(). */
    fun init(context: Context) {
        if (FlutterEngineCache.getInstance().contains(ENGINE_ID)) return
        val engine = FlutterEngine(context.applicationContext)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
    }

    private fun channel(): MethodChannel {
        val engine = checkNotNull(FlutterEngineCache.getInstance().get(ENGINE_ID)) {
            "Call ZabehatyAi.init(context) first"
        }
        return MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
    }

    /** Passes the user's access token. Call again whenever it refreshes. */
    fun setToken(token: String) = channel().invokeMethod("setBearerToken", token)

    /** Clears the token. Call when the user logs out. */
    fun logout() = channel().invokeMethod("clearBearerToken", null)

    /** Sets the token and opens the chat full screen. */
    fun open(activity: Activity, token: String) {
        setToken(token)
        activity.startActivity(FlutterActivity.withCachedEngine(ENGINE_ID).build(activity))
    }
}
```

### 5. Start the engine at launch

```kotlin
class MyApp : Application() {
    override fun onCreate() {
        super.onCreate()
        ZabehatyAi.init(this)
    }
}
```
Make sure your `Application` class is registered in the manifest (`<application android:name=".MyApp" …>`).

### 6. Open the chat

From an Activity:
```kotlin
assistantButton.setOnClickListener {
    val token = session.accessToken ?: return@setOnClickListener // your app's token
    ZabehatyAi.open(this, token)
}
```
From Jetpack Compose:
```kotlin
val activity = LocalContext.current as Activity
Button(onClick = { ZabehatyAi.open(activity, token) }) { Text("Ask Zabehaty AI") }
```
The chat opens as a new activity. Its back button (and the system back gesture) returns to your screen.

### 7. Keep the token current, and log out

```kotlin
ZabehatyAi.setToken(newToken)   // after your app refreshes the token
ZabehatyAi.logout()             // when the user logs out
```

### Microphone permission

The chat asks for the microphone permission itself the first time the user taps the mic button. You only need the manifest entries from step 3.

---

## Cart events

> **Availability:** not in SDK 1.0.0. These events ship in the next SDK release, and the handlers below are harmless with 1.0.0 (they never fire).

The user can add products to the Zabehaty cart from inside the chat. The cart lives on the Zabehaty backend, so your app's own cart screen and badge go stale. The chat tells your app when this happens, so it can refetch its cart.

The events come over the method channel **`com.zabehaty.ai/events`**, on the same engine that runs the chat. Handling them is **optional**: if your app registers no handler, the chat works the same and drops the event silently.

### `onCartUpdated`

Sent after items were added to the cart.

| Key | Type | Always present | Meaning |
|---|---|---|---|
| `source` | `String` | yes | `"chat"`: the AI assistant added items while answering a message. `"sheet"`: the user added a product from a product card's add-to-cart sheet. |
| `productId` | integer | `sheet` only | The product that was added. |
| `quantity` | integer | `sheet` only | The quantity that was added. |
| `itemCount` | integer | when known | Number of cart lines in the backend's response. |
| `total` | decimal | when known | Total of those lines. |
| `currency` | `String` | yes | Currency of `total`, currently always `"AED"`. |

Keys that have no value are left out of the map, not sent as null.

**Treat the event as a signal to refetch, not as cart data.** `itemCount` and `total` describe what the backend returned for this one action, which isn't necessarily your full cart. Reload the cart from your own API when you get the event, and use the values only for logging or analytics if you like.

The event can arrive while the chat is still on screen. Update your cart state (for example the badge on the tab bar) so it's correct when the user closes the chat. You don't have to reply: your handler's result is ignored.

### iOS

Register the handler once, right after `start()`, on the SDK's engine:
```swift
import Flutter
import ZabehatyAI

// In application(_:didFinishLaunchingWithOptions:), after ZabehatyAI.shared.start()
let events = FlutterMethodChannel(
    name: "com.zabehaty.ai/events",
    binaryMessenger: ZabehatyAI.shared.engine.binaryMessenger)

events.setMethodCallHandler { call, result in
    guard call.method == "onCartUpdated" else {
        result(FlutterMethodNotImplemented)
        return
    }
    let args = call.arguments as? [String: Any] ?? [:]
    let source = args["source"] as? String          // "chat" or "sheet"
    let productId = (args["productId"] as? NSNumber)?.intValue
    let total = (args["total"] as? NSNumber)?.doubleValue

    CartStore.shared.refresh()                      // your app: reload the cart, update the badge
    result(nil)
}
```
Keep a strong reference to `events`, for example as a property of your `AppDelegate`. The handler runs on the main thread.

### Android

Add this to the `ZabehatyAi` helper object, and call it in `Application.onCreate()` right after `init`:
```kotlin
private const val EVENTS_CHANNEL = "com.zabehaty.ai/events"

/** Calls [onCartUpdated] whenever the chat adds items to the cart. */
fun setOnCartUpdated(onCartUpdated: (CartUpdate) -> Unit) {
    val engine = checkNotNull(FlutterEngineCache.getInstance().get(ENGINE_ID)) {
        "Call ZabehatyAi.init(context) first"
    }
    MethodChannel(engine.dartExecutor.binaryMessenger, EVENTS_CHANNEL)
        .setMethodCallHandler { call, result ->
            if (call.method != "onCartUpdated") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
            onCartUpdated(
                CartUpdate(
                    source = args["source"] as? String ?: "chat",
                    productId = (args["productId"] as? Number)?.toInt(),
                    quantity = (args["quantity"] as? Number)?.toInt(),
                    itemCount = (args["itemCount"] as? Number)?.toInt(),
                    total = (args["total"] as? Number)?.toDouble(),
                    currency = args["currency"] as? String ?: "AED",
                )
            )
            result.success(null)
        }
}

data class CartUpdate(
    val source: String,      // "chat" or "sheet"
    val productId: Int?,
    val quantity: Int?,
    val itemCount: Int?,
    val total: Double?,
    val currency: String,
)
```
```kotlin
class MyApp : Application() {
    override fun onCreate() {
        super.onCreate()
        ZabehatyAi.init(this)
        ZabehatyAi.setOnCartUpdated { update ->
            cartRepository.refresh()   // your app: reload the cart, update the badge
        }
    }
}
```
The callback runs on the main thread. Read numbers as `Number`: whole numbers can arrive as `Int` or `Long`.

---

## Offline integration (zip package)

Use this only if your build machines can't reach `sdk.zabehaty.com`. You'll get the zip files `zabehaty-ai-sdk-ios-<version>.zip` and `zabehaty-ai-sdk-android-<version>.zip`.

**iOS:**
1. Copy the `ios/Release` folder into your project.
2. In Xcode, open your target's **General → Frameworks, Libraries, and Embedded Content**.
3. Add **every** `.xcframework` in that folder and set each to **Embed & Sign**:
   `App`, `Flutter`, `FlutterPluginRegistrant`, `record_ios`, `speech_to_text`, `url_launcher_ios`, `CwlCatchException`, `CwlCatchExceptionSupport`.
4. If the folder isn't at the project root, point **Build Settings → Framework Search Paths** at it.
5. Without the package, there's no `ZabehatyAI` class, so add this one to your app:
```swift
import Flutter
import FlutterPluginRegistrant

final class ZabehatyAi {
    static let shared = ZabehatyAi()
    private let engine = FlutterEngine(name: "zabehaty_ai")
    private lazy var channel = FlutterMethodChannel(
        name: "com.zabehaty.ai/auth", binaryMessenger: engine.binaryMessenger)

    func start() {                       // once, at launch
        engine.run()
        GeneratedPluginRegistrant.register(with: engine)
    }

    func setToken(_ token: String) { channel.invokeMethod("setBearerToken", arguments: token) }
    func logout() { channel.invokeMethod("clearBearerToken", arguments: nil) }

    func open(from presenter: UIViewController, token: String) {
        setToken(token)
        let chat = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
        chat.modalPresentationStyle = .fullScreen
        if let nav = presenter.navigationController {
            nav.pushViewController(chat, animated: true)
        } else {
            presenter.present(chat, animated: true)
        }
    }
}
```
Steps 2 to 6 of the iOS section apply as written, using `ZabehatyAi.shared` in place of `ZabehatyAI.shared`.

**Android:**
1. Copy the `android/repo` folder into your project, for example `<project>/zabehaty-ai/repo`.
2. In step 1 of the Android section, replace the `sdk.zabehaty.com` line with:
```kotlin
maven { url = uri("${rootDir}/zabehaty-ai/repo") }
```
Everything else is the same.

---

## Upgrading

Each SDK version is published once and never changed.

- **iOS:** in Xcode, open **Package Dependencies**, select `zabehaty-ai-sdk-ios`, and change the exact version. Or change `exact: "x.y.z"` in `Package.swift`.
- **Android:** change the version in `implementation("com.Zabehaty.chatbot:flutter_release:x.y.z")`.

Read the release notes for each version: a new version can add Info.plist keys, manifest entries or channel methods. For example, [cart events](#cart-events) start in the release after 1.0.0.

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| "Authentication required", or the chat stays empty | No token was set, or it has expired. Call `setToken` / `open(…, token:)` with a fresh token. |
| "Request failed (404)" or "Can't reach the server" | The AI backend is down. Check `https://svomqgfynv0ds7-4000.proxy.runpod.net/health` and tell the Zabehaty team. |
| iOS: blank screen or crash when opening the chat on the simulator | Expected: release frameworks only run on real devices. |
| iOS: app crashes when tapping the mic | `NSMicrophoneUsageDescription` or `NSSpeechRecognitionUsageDescription` is missing from Info.plist. |
| iOS: "checksum mismatch" when resolving the package | The download was corrupted or blocked by a proxy. Run **File → Packages → Reset Package Caches** and try again. |
| iOS: "No such module 'ZabehatyAI'" | The `ZabehatyAI` library isn't added to this target. Add it under the target's **Frameworks, Libraries, and Embedded Content**. |
| Android: `Could not find com.Zabehaty.chatbot:flutter_release` | The `sdk.zabehaty.com` repository is missing, or it's declared in a place Gradle ignores (see step 1). |
| Android: `Could not find io.flutter:flutter_embedding_release` | The `storage.googleapis.com/download.flutter.io` repository is missing. |
| Android: `ActivityNotFoundException` for `FlutterActivity` | The `<activity>` entry from step 3 is missing from the manifest. |
| Android: `Call ZabehatyAi.init(context) first` | `init` wasn't called in `Application.onCreate()`, or the `Application` class isn't registered in the manifest. |
| Microphone button does nothing | Android: `RECORD_AUDIO` or the `<queries>` entry is missing. Both platforms: the user denied the permission, so they need to enable it in Settings. |
| Your cart badge doesn't update after adding items in the chat | Your SDK version is 1.0.0, which has no cart events. Or the `com.zabehaty.ai/events` handler isn't registered: register it on the SDK's engine, after `start()` / `init()`. |
| The chat opens slowly the first time | The engine wasn't started at launch. Call `start()` / `init()` in your app or application delegate. |
