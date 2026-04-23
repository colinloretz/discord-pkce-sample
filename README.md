# Discord OAuth Sample — iOS

An iOS sample app demonstrating Discord OAuth 2.0 with PKCE. If the Discord app is installed it
opens the authorization flow natively inside Discord; otherwise it falls back to
`ASWebAuthenticationSession` (in-app browser).

| App                 | Oauth Modal           | Callback to App           |
|---------------------|-----------------------|---------------------------|
| ![game home](1.PNG) | ![oauth modal](2.PNG) | ![callback to app](3.PNG) |

## Prerequisites

- Xcode 16+
- iOS 18.1+ deployment target
- A Discord application — create one at [discord.com/developers/applications](https://discord.com/developers/applications)

---

## 1. Configure your Discord application

In the [Developer Portal](https://discord.com/developers/applications):

1. Select your application (or create a new one).
2. Go to **OAuth2** in the left sidebar.
3. Under **Redirects**, click **Add Redirect** and add:
   ```
   discord-<YOUR_CLIENT_ID>://authorize/callback
   ```
   For example, if your Client ID is `123456789`, add:
   ```
   discord-123456789://authorize/callback
   ```
4. Click **Save Changes**.
5. Note your **Client ID** and **Client Secret** from the OAuth2 page.

---

## 2. Add your credentials to the app

Open `oauth-sample/DiscordOAuth.swift` and replace the placeholders:

```swift
static let clientID     = "YOUR_CLIENT_ID"
static let clientSecret = "YOUR_CLIENT_SECRET"
```

Then open `oauth-sample/Info.plist` and replace the URL scheme placeholder with your actual Client ID:

```xml
<string>discord-YOUR_CLIENT_ID</string>
```

For example, if your Client ID is `123456789`, it should read `discord-123456789`.

> [!CAUTION]
> The client secret is embedded here for sample purposes only. In a production app the token
> exchange (`/api/oauth2/token`) must happen on a backend server — your client secret should
> never ship inside an iOS binary.

---

## 3. Build and run

Open `oauth-sample.xcodeproj` in Xcode, select a simulator or device, and press **Run**.

- **Discord app installed** — tapping "Sign in with Discord" opens the Discord app directly for authorization, then redirects back via the custom URL scheme.
- **Discord app not installed** — an in-app `ASWebAuthenticationSession` browser sheet opens instead.

After authorizing, the app displays your Discord avatar, display name, username, and email.

---

## How it works

### OAuth 2.0 + PKCE

Discord requires [PKCE](https://www.rfc-editor.org/rfc/rfc7636) when using custom URI schemes.
The app implements the full S256 flow:

1. **Code verifier** — 32 random bytes, base64url-encoded.
2. **Code challenge** — `BASE64URL(SHA256(code_verifier))`, sent in the authorization request.
3. **Token exchange** — `code_verifier` is sent alongside the authorization code; Discord verifies
   it matches the original challenge before issuing tokens.

### Custom URL scheme

The redirect URI `discord-<CLIENT_ID>://authorize/callback` is registered in `Info.plist` as a
`CFBundleURLTypes` entry so iOS routes the callback back to the app after authorization.

### Discord app detection

`LSApplicationQueriesSchemes` in `Info.plist` includes `discord`, enabling `canOpenURL("discord://")`
to check whether the Discord iOS app is installed before choosing which flow to use.

---

## Project structure

| File                    | Purpose                                                                            |
|-------------------------|------------------------------------------------------------------------------------|
| `DiscordOAuth.swift`    | OAuth config, PKCE helpers, models, `ASWebAuthenticationSession` service           |
| `AuthViewModel.swift`   | `ObservableObject` driving auth state; routes between native-app and browser flows |
| `ContentView.swift`     | Login, loading, profile, and error screens                                         |
| `oauth_sampleApp.swift` | App entry point; injects `AuthViewModel` and handles incoming URLs via `onOpenURL` |
| `Info.plist`            | Registers the custom URL scheme and `LSApplicationQueriesSchemes`                  |
