# CHANGELOG of OmiKit

## [1.12.12] - 2026-12-31

### Fix — RTP quality log reported under the wrong call

- **Situation:** during an answered call, a second call came in and was declined, missed or ended. The second call was reported with the first call's quality data (MOS, jitter, latency, packet loss), and the first call lost that part of its own data. Present since November 2023.
- **Now:** every call keeps its own data and is reported once, under its own call id.
  - A call that was never answered sends nothing.
  - A measurement that arrives after its call ended is dropped. It could be added to the next call before.
- The upload runs in the background. It used to hold up the end of the call for up to 30 s when the server was slow.
- `network_type` now reports `5G`. On a phone with two SIMs, it is the type of the SIM used for data.
- Safeguard: an ended call can no longer pass its call id to a new call, or take the id of the new one.
- **New log entries:** `[RTP-LOG] Sending`, `[RTP-LOG] Reply`, `[RTP-LOG] Not sent`.
- Call handling is unchanged. No change is needed in the app.

## [1.12.11] - 2026-12-31

### Improvement — a slow or blocked STUN server no longer delays or fails calls

- **Before:** the SDK waited for the STUN server while starting, up to about 13 s when it did not answer. A call made or received in that state waited up to 12.8 s and could then fail.
- **Now:** the SDK starts without waiting. The STUN server is looked up and contacted in the background, and its last known address is reused when DNS is slow.
  - If the STUN server does not answer, a call waits for it at most 1.5 s, then goes on through TURN. Calls in the next 60 s normally do not wait again.
  - With a working STUN server, calls connect as before.
- Not covered: a slow DNS lookup of the **TURN** server still delays a call.
- **New log entries:** `[ENDPOINT-INIT] Started in … ms` (time per step), `[ENDPOINT-INIT] Slow start`, `[STUN] Server ready`, `[STUN] Server not reachable`, `[STUN] Slow DNS`.
- No API change.

### Fix — possible crash or missing video when one media line starts slowly

- **Situation:** in a video call, OMISIP prepares audio first, then video. If audio was ready while video was still being prepared, the call was set up without video and the app then crashed.
- **Now:** the call goes on only when all media lines are prepared.
- Also fixed: a call could hang during setup when preparing it took longer than 2 s.

### Fix — app froze after answering a video call from the lock screen

- **Situation:** a video call is answered on the lock screen or while the app is in the background. About 1 s after the answer the app could freeze: no video screen, no touch response until the call ended. Audio could still be heard. It depended on timing, so most calls were not affected.
- **Cause:** the main thread and the video renderer waited for each other. Present since 1.10.12.
- **Now:** neither waits for the other. This also covers other SDK calls made on the main thread while the video picture is being shown or hidden.

### Fix — screen froze when starting an outgoing video call

- **Before:** the main thread waited until OMISIP had prepared the call, which took 1–3 s on a slow network.
- **Now:** the main thread does not wait.

## [1.12.10] - 2026-12-30

### Fix — a declined second call now shows its number in iPhone Recents

- **Situation:** a call push arrives while another incoming call is still ringing. The SDK keeps the ringing call and declines the new one (180, then 486).
- **Before:** the declined call was listed in the Phone app's Recents without a number ("Unknown").
- **Now:** it is listed with the caller's number and name, the same as any other missed call. With phone masking on, the masked number is shown.
- Calls the user declines (486 or 603, depending on your decline setting) already kept their number in Recents and are unchanged.
- **New log entry:** `Push reported to CallKit and ended (number=…)`.
- No API change.

### Fix — `[OmiClient dropCall:]` did nothing

- **Before:** the method failed internally on every call, so 603 Decline was never sent and the call kept ringing.
- **Now:** it sends 603 Decline, as documented. The React Native and Flutter plugins decline through the call object instead, so they were not affected.

## [1.12.9] - 2026-12-29

### Change — a second incoming call now rings before it is declined

- **Situation:** a call arrives while another incoming call is still ringing on the phone. The SDK keeps the ringing call and declines the new one.
- **Before:** the SDK answered the new call with 486 Busy Here at once, so the PBX recorded it as busy, with no ring time.
- **Now:** the SDK sends 180 Ringing, then 486 Busy Here, as the Android SDK does since 2.9.11. The PBX records that the call rang on this phone (ring time in reports, hunt groups). If the 180 cannot be sent, the 486 is still sent.
- The ringing call is not affected: no state change, CallKit screen, audio or notification for it.
- A call that arrives while you are **talking** (not ringing) is unchanged: CallKit shows it as a waiting call.

### New — the app is told about the declined call

- The declined call is delivered to the missed-call block (`setMissedCallBlock:`) with the new reason **`OMICallTerminateReasonBusyOnAnotherCall`** (Swift: `.busyOnAnotherCall`), so the app can show a "you had another call" notification. It carries the caller number, name, `isVideo` and `omiId` (when the PBX sent one).
- Reported once per call, even if the PBX sends several pushes for it. It is delivered on the main thread.
- The call object is only a carrier: it never appears in the call list or call-state notifications.
- **What to do:** if your missed-call handler filters on `terminateReason`, add the new value. A `switch` that ignores unknown reasons skips it until updated.
  - `omiId` can be empty for this call. If your handler calls `checkHasShowMissedCall:` and your tenant has call-event sending on, that check returns NO for an empty `omiId`: skip the check for this reason, or accept an empty `omiId`.
  - **React Native plugin:** `showMissedCall` drops this reason today (`default: return`) and runs `checkHasShowMissedCall` first. It needs OmiKit 1.12.9, a `.busyOnAnotherCall` case that shows the notification, and the `omiId` handling above.
  - **Flutter plugin:** shows a notification for every missed-call event, so this call is already shown.
- API change: one new value at the end of `OMICallTerminateReason`. Existing values keep their numbers.
- **New log entries:** `[BUSY-RING] Rejected INVITE … with 180 + 486` and `[BUSY-RING] Declined call reported to the app`.

## [1.12.8] - 2026-12-28

### Fix — device record kept across app reinstall

- **Before:** `device_id` came straight from `identifierForVendor`, which usually changes when the app is deleted and installed again. Each reinstall left the old device record on the server.
- **Now:** the SDK keeps `device_id` in the Keychain, so it stays the same after a reinstall. On the first launch with 1.12.8 it stores the `device_id` the device already uses, so upgrading devices keep their existing record.
  - Stored on this device only: not synced to iCloud and not moved to a new iPhone, so two phones never share a `device_id`.
  - Logout does not remove it.
  - Before the first unlock after a reboot the Keychain cannot be read. The SDK then sends no `device_id` and registers the device again later.
- Device registration, device removal and `getDeviceId` all use this same value.
- No API change.

### Fix — device registration retried when it fails

- **Before:** if `devices/add` failed, the SDK only logged it and login still reported success, so after a user change the phone received no call push until the next init. A server error reply (not 2xx) also counted as success.
- **Now:** a failed `devices/add` is retried in the background after 5 s, 15 s, 45 s, 2 min and 5 min. Login does not wait longer than before.
  - A rejected account (HTTP 401/403) is not retried.
  - A retry stops when the user logs out, logs in again, or uses `isSkipDevices`, or when a newer registration was sent.
  - While a logout is in progress, no registration for that user is sent, so the device cannot be registered again after its removal.
- **Fewer duplicate requests:** one init could send the same `devices/add` up to 3 times. An identical request that is in progress, or succeeded less than 10 s ago, is not sent again.
- **Push token updates off the main thread:** each call added another listener for push-token updates, so after many calls one token update sent many registration requests on the main thread, each able to block it up to 30 s. There is now one listener, and the request runs in the background.
- **New log entries:** `[DEVICE] devices/add OK`, `failed (HTTP …) — retry n/5`, `retry cancelled`, `giving up after 5 retries`, and `device_id saved to Keychain (first run)`. No tokens or passwords are logged.
- No API change.

## [1.12.7] - 2026-12-28

### Breaking — minimum iOS is now 15.0

- OmiKit now requires **iOS 15.0 or later** (was iOS 13.0). Xcode 27, used to build the SDK, no longer builds for iOS 13 or 14.
- **What to do:** set `platform :ios, '15.0'` (or higher) in your Podfile and an iOS Deployment Target of 15.0 or higher in your app. Apps that must still support iOS 13 or 14 should stay on 1.12.6.
- **Xcode on your side:** OmiKit is a prebuilt Objective-C framework, so you do not need Xcode 27. Any Xcode that can build for iOS 15 (Xcode 13 or later) works.
- No API change.

### Fix — incoming call stuck on "connecting" after answering

- An incoming call from a VoIP push could ring, be answered, and then stay on "connecting" with no audio. The SIP account was never registered, so the call never reached the phone. Two timing cases caused it:
  - **App closed, `preWarmEndpointWithCompletion:` called at launch.** The push arrived while that endpoint was still starting. The SDK destroyed it and started a new one, and the push skipped account registration in between. Now the SDK waits for the starting endpoint (up to 5 s) and reuses it.
  - **Push right after the previous call.** About 8 s after a call ends the SDK shuts its endpoint down. A push that arrived during that shutdown skipped account registration. Now the push waits for the new endpoint (up to 8 s; about 3 s in practice), then registers. The wait stops early if the call ends or the user logs out.
- Calls where the endpoint is already ready are not delayed.
- `VoIPPushHandler establishConnection:` now also registers the account (and calls its completion) when the endpoint was still restarting; before, it did neither.
- **New log entries:** `[ENDPOINT-INIT] Waited for pre-warm endpoint` and `[PUSH-WAIT] … ready after X s`.
- No API change.

### Fix — no video for the whole call when it came right after an audio call

- **Symptom:** a video call placed or received a few seconds after an audio call (typically an incoming audio call from a VoIP push) connected with audio, but neither side had video for the whole call: no remote picture and our camera was not sent. Seen on 6 of 14 video calls in three days on one device (OmiKit 1.12.6).
- **Cause:** the SDK keeps its call engine running for a few seconds after a call ends. An audio call set it up without video devices, and the next call reused that setup, so the video stream could not start (`Invalid video device`).
- **Fix:** when the app declares camera access (`NSCameraUsageDescription` in Info.plist), the SDK always sets up its video devices and the iOS built-in camera preview, whatever type the first call was. Before, a video call on that reused setup also showed our own camera through a different renderer than every other video call. Audio calls do not open the camera or the video system, so they are unchanged.
  - Apps without `NSCameraUsageDescription` keep the previous behavior. iOS terminates an app that opens the camera without it.
  - Audio calls now always stay audio when the SDK renegotiates them: resuming from hold, a network change, or a media refresh. Before, these requests used the stack's default of one video stream, so on a setup that already had video devices an audio call could offer video, and the camera could start if the PBX accepted.
- **New log entry:** the uploaded SDK log records whether video devices are set up for the account: `[VIDEO] account video devices ON` / `OFF`.
- No API change.

### Change — shorter video freezes, no loading spinner for short stalls

- **Background:** in some video calls the remote picture froze for 1–3 seconds at a time and then resumed. During a freeze the decoder waits for a full picture (keyframe) from the other side. The analyzed calls showed no packet loss on the app side, so the missing data most likely did not reach the PBX from the other party.
- **Faster recovery:** at the first decoding failure of a freeze, the SDK now asks the other side for a new keyframe over both RTCP and SIP INFO (`picture_fast_update`). Before, the SIP INFO request went out only after about 15 failed frames (about 1 second). Switchboard peers that ignore RTCP requests now get the request up to about 1 second earlier. Requests stay rate-limited (SIP INFO at most every 2 s), and none is sent in the 1.5 s after a resolution change.
- **Loading spinner:** when no video arrives, the remote view keeps the last picture and shows the loading spinner after 2.5 seconds instead of 1 second. The keyframe request is still sent at 1 second. Short stalls now look like a brief pause instead of a loading screen. Recovery steps for longer freezes run at the same times as before.
- **New log entry:** `[KF-1]` when a keyframe is requested at the start of a freeze.
- No API change.

### Fix — logging in right after logout could lose the new login or its push registration

- **Symptom:** an app that logs out and logs in again shortly after (for example the React Native plugin, which waits at most 3 seconds for logout) could end up logged out, or logged in but no longer receiving incoming-call pushes.
- **Cause:** `logoutWithCompletion:` sends `devices/remove` and waits for it (up to 30 seconds) before clearing the local SIP account. When the new login happened during that wait, the late logout cleared the new account, and the server could process the late remove after the new `devices/add`.
- **Fix:**
  - A logout now clears the local account only if no login has started since the logout began. Otherwise it keeps the new login and registers the device again.
  - The same applies to `logoutAgent:` and `logoutCustomer:`.
  - When the device has no VoIP or FCM token yet, `logoutWithCompletion:` now really logs out. Before, it reported success without clearing the account.

### Fix — the check that removes a stale push token

- When iOS delivers a VoIP token and no SIP account is logged in, the SDK asks the server to remove that token from old device records (`devices/removeDeviceInfo`). Three changes:
  - The request no longer runs on the main thread (it blocked the UI while waiting for the network).
  - It is skipped right after a reboot, before the phone is unlocked for the first time. At that point the logged-in account cannot be read yet, so a logged-in phone could remove its own push token.
  - If a login happens while the request is in flight, the device is registered again afterwards.
- **New log entries:** each device add/remove decision is written to the uploaded log as `[DEVICE]`.
- No API change.

### Fix — the SDK log file lost lines and mixed up their order

- Log lines were written from several threads at once. When two lines were written at the same moment, one could overwrite the other, and lines often landed out of time order. On a test device, 12–20% of the lines were out of order and some lines were missing.
- All log-file writes now go through one queue, in order, and reuse one open file. Writing is also lighter: the file is no longer opened and closed for every line.
- Lines written while a log upload is in progress are now kept for the next upload. Before, they were deleted together with the uploaded file.
- No API change. `LogFileManager` methods behave as before.

## [1.12.6] - 2026-12-09

### Fix — answered call with no audio in either direction

- **Symptom:** an incoming call from a VoIP push was answered and the SIP signaling completed (200 OK, ACK), but neither side heard anything. The SDK never opened the sound device for the call, so it sent and received no RTP. The agent hung up after a few seconds. Seen on iOS 27.2.1 with OmiKit 1.12.5, 4 of 14 calls on one device.
- **Cause:** not yet confirmed. The sound device only opens after CallKit activates the audio session. The open was either never started, cancelled by a close request, or dropped because the SDK's call engine was not marked as started. The uploaded log did not record which.
- **Fix:**
  - About 4 seconds after a call connects, the SDK checks that the sound device is open. If it is not, the SDK writes the reason into the log, configures the audio session (and activates it if CallKit has not), then opens the sound device again.
  - Calls whose sound device opened normally are not affected.
- **New log entries:** the uploaded SDK log now records each audio step as `[AUDIO]`: CallKit answer, audio session activated and deactivated, each sound device open request with its result or the reason it was skipped, close requests, audio interruptions, and `[SND-2]` when the check above reopens the device.
- No API change.

### Faster login and device registration

- **Problem:** login and the `devices/add` call felt slow. Before each authenticated API request was even sent, the SDK spent 2–8 seconds reloading the logged-in user, which read the SIP password from the Keychain again each time (about 0.5 s per read on device). Each request read it 4 times, and requests made in parallel waited for each other.
- **Fix:** the SIP password is kept in memory after the first read and updated whenever it is saved or removed (login, password change, logout). Each request reads the user once.
- **Result (measured on device):** the SDK no longer adds any delay before sending a request (it added 2–8 seconds before). In the sample app, `getOmiDevices` now takes 0.05 s instead of 12.85 s. The server's own response time is unchanged.
- No API change.

### Security — no secrets in logs

- **SIP authentication:** in `Authorization` / `Proxy-Authorization` headers, the `response` and `cnonce` values are replaced with `***` in the console and in the uploaded log file. Together they were enough to guess the SIP password offline.
- **Media encryption keys:** for accounts using TLS and SRTP, the key after `inline:` in `a=crypto` lines is replaced with `***`.
- **API logging** (`setAPILogBodyEnabled:`, and the device list logged by `getOmiDevices`): values of `token`, `voip_token`, `credential`, `password`, `access_token`, `refresh_token`, `api_key` and `secret` fields are replaced with `***`. These included other devices' push tokens and the TURN password.
- **Console in Release builds:** the SDK now prints only warnings and errors to the device console. Debug builds still print everything. The uploaded log file and a log handler set with `setLogCallBackBlock:` still receive every message.
- Phone numbers, extensions, SIP domains, IP addresses and device IDs are still logged, because they are needed for debugging.
- **Internal keys:** the log upload key and the SDK's internal API credentials are no longer stored as plain text in the SDK binary. This only stops them from being read straight out of the binary; the app still sends them, so the server must treat them as public (write-only upload key, separate access for reading logs).
- No API change.

### Note for apps — showing the caller's number

- The PBX can now send the caller's number masked, for example `096****005`. The SDK handles it: the call rings, CallKit and Recents show `096****005`, and `OMICall.callerNumber` is `096****005`.
- `OMICall.remoteURI` is the raw SIP address (`<sip:096****005@domain>`), meant for debugging. To show the number, use `callerNumber` for incoming calls and `numberToCall` for outgoing calls. The sample app now does this.

## [1.12.5] - 2026-11-19

### Fix — the real phone number leaked through the iPhone Recents list when phone masking was on

- **Symptom:** with `setIsPartialPhoneNumber:YES`, incoming calls showed a masked number (`090*******`), but their Recents entries still kept the real number:
  - on iOS 17/18 the call detail page showed it in the line above the masked name (`090 2863556 · <app> audio`);
  - on every iOS version the entry's Message, Create New Contact and Share Contact actions used it, and Recents syncs through iCloud to the user's other devices.
- **Cause:** CallKit stores each call's handle in Recents. For incoming calls, masking only changed the displayed name; the handle stayed the real number. Outgoing calls already used the masked number.
- **Fix:**
  - With masking on, incoming calls now report the masked number as the handle too, in the same masking style. Calls still appear in Recents, with the masked number everywhere.
  - The short call shown for a duplicate VoIP push now also uses the masked number.
  - Calls with masking off are unchanged.
- **Behavior change for apps:** with masking on, calling back from Recents gives the app the masked number (`090*******`) instead of the real one, so the call-back cannot reach the caller. Outgoing calls already behaved this way. Users should call back from the app's own call history. Also, iOS can no longer match a masked incoming call to a contact saved on the phone, so the call shows the masked number instead of the contact's name.

### Fix — less personal data in logs

- The full VoIP push payload (caller number, name) is no longer printed to the system console.
- The SDK log file is excluded from iCloud and computer backups.

## [1.12.4] - 2026-11-09

### Change — clearer push log entries

- **Problem:** in 1.12.3 every push call that ended before its INVITE arrived was logged as `[GHOST-PUSH]`. The name suggested a bad push, while most of these pushes were valid. The log also did not say who ended the call, and several pushes rejected by the SDK left no trace.
- **Now:**
  - `[GHOST-PUSH]` is renamed `[PUSH-NO-INVITE]`. The entry gains `cause=`, which says who ended the call:
    - `spam-check`: the SIP account was registered and no INVITE arrived;
    - `answer-timeout`: the user answered and no INVITE arrived within 20 s;
    - `end-action`: the user declined, or the app sent a `CXEndCallAction`.
  - Every VoIP push is written to the log on arrival (`[PUSH] received`), with its payload and the account check.
  - A push the SDK rejects before showing a call is logged as `[PUSH-REJECTED]` with the reason, then the log is uploaded. Reasons: callId missing or not a UUID, missing fields, push for another account or from the user's own number, a second call while one is still ringing, CallKit not ready. These pushes show in Recents as an unknown caller.
  - A `voip_cancel` push is logged with its payload. It is not uploaded.
  - Upload rate limit is unchanged: at most one upload every 10 minutes per device.
- No API change. Call handling is unchanged.

## [1.12.3] - 2026-11-04

### Fix — no audio after switching network (Wi-Fi ↔ cellular) during an incoming call

- **Symptom:** an incoming call was answered on Wi-Fi. A few seconds later the phone moved to 4G/5G, the SDK sent its network-change re-INVITE, and from then on neither side heard anything. Outgoing calls survived the same switch.
- **Cause:**
  - The PBX offers incoming calls without ICE, so the call runs without ICE over the TURN relay.
  - On a network change, the SDK re-creates the media.
  - The new offer in the re-INVITE then carried ICE, as if it were a new call.
  - The PBX accepted it and switched the running audio stream to ICE mid-call, and the audio was lost.
- **Fix (OMISIP):**
  - When media is re-created during a call that never used ICE, the re-INVITE offer carries no ICE: only the new relay address. The PBX keeps the stream exactly as it was set up.
  - Calls that use ICE (outgoing calls) are unchanged.
  - No API change.

### New — the SDK log is uploaded when a push rings without a call

- **Problem:** when a VoIP push showed an incoming call but no SIP INVITE ever followed (a "ghost push"), the call ended without any log reaching the server, so these cases could not be traced.
- **Now:** when a call created from a push ends and its INVITE never arrived, the SDK uploads its log. This covers both cases: the SDK ends the call itself, or the user declines it.
  - Before uploading, the SDK writes a `[GHOST-PUSH]` entry into the log with:
    - the full push payload;
    - the user: SIP account, domain, login type;
    - the device: SDK and app version, model, iOS version, device id, and the last 12 characters of the VoIP and FCM tokens;
    - the network: type, public IP, carrier, SIP proxy;
    - how long the push waited, and whether the SIP account was registered.
  - At most one upload every 10 minutes per device. The log keeps growing in between, so nothing is lost; it goes with the next upload.
- New property `OMICall.pushPayload`: the push payload a call was created from.

### New — `setLogWhitelist`: always upload the log for chosen accounts or domains (same as Android SDK)

- `[OmiClient setLogWhitelist:]`: the SDK uploads its log after **every** call of the listed accounts, including calls that end normally (no audio, frozen video). Each entry is case-insensitive:
  - `sip_domain` or `domain_sip` (for example `it51_101`) for one account, as on Android;
  - `domain` (for example `it51`) for every account of that domain. This form is iOS-only for now.
- The app decides where the list comes from. With Firebase Remote Config, fetch it once per launch with the default 12-hour cache. Pass nil or an empty array to turn it off; the list is kept across launches.
- `[OmiClient isLogWhitelisted]`: whether the logged-in account matches the list.
- Privacy: the log contains the other party's number. Enable it only for internal accounts or customers who agreed.

No change to the call flow: uploads run in the background after the call has ended.

### Change — log upload fields now match the Android SDK

The fields sent with an uploaded log (`POST /internal/log/add`) were partly hard-coded. They are now filled the same way as on Android:

| Field | Before | Now |
|---|---|---|
| `keyword` | `<sip>_<domain>_<SIP password>` | `<sip>_<domain>`. The SIP password is no longer sent |
| `refId` | `"1"` | The other party's number for the call the log is about; `"a"` when there is no call |
| `subType` | `"1"` | `"Apple <model>"`, for example `Apple iPhone 15` |
| `tenantId` | `"1"` | The SIP domain; `"a"` before login |

- Headers are unchanged: `X-Key` / `X-Value`.
- `[OmiClient getSipInfo]` is unchanged.
- New method `[LogFileManager uploadLogFileWithRefId:completion:]`. `uploadLogFileWithCompletion:` still works as before.
- Log server: iOS logs are now searched by `keyword` = `sip_domain` and `tenantId` = domain, like Android logs.

## [1.12.2] - 2026-10-22

### Fix — consult transfer: no final transfer status when the PBX ends the transfer with BYE

- **Symptom:** after `completeConsultTransfer`, the PBX accepted the REFER (202) and then hung up the customer call (BYE) without sending a final NOTIFY. `OMITransferStatusNotification` never came with `isFinal = YES`, so an app waiting for it kept its consult screen open. The customer was in fact transferred.
- **Fix:** when the transferred customer call ends while the transfer result is still pending, the SDK posts the final status itself:
  - **200** if the PBX had accepted the REFER;
  - **0** if the customer hung up before that.
  No duplicate is posted when a final NOTIFY already arrived. No API change.

### Fix — consult transfer refused (404) on incoming calls answered from a push

- **Symptom:** on an incoming call that arrived by VoIP push, `startConsultCall` always returned `SwitchboardNotConnected` (404) and no consult call was placed. Outgoing calls worked.
- **Cause:** a call created from a push has no SIP account attached, and the consult start required one.
- **Fix:** the consult uses the registered SIP account when the customer call has none, the same account outgoing calls use. No other flow changes.

### Fix — the answered call was dropped when a ringing call was hung up by this phone

- **Symptom:** cancelling a consult while the extension was still ringing ended the **customer** call locally: no BYE was sent, the agent lost the call and the customer was left hanging.
- **Cause:** a fallback that detects a remote CANCEL from the SIP transport log also matched the CANCEL this phone sends when it hangs up a ringing call. It then forced the other live call, the answered customer call, to "disconnected".
- **Fix:** the fallback now reacts only to an **incoming** CANCEL, like the BYE fallback next to it, and never ends a call that is already answered. Detection of a caller hanging up a ringing incoming call (missed call) is unchanged.

## [1.12.1] - 2026-10-20

### Fix — distorted, delayed audio after a re-INVITE (Opus 24 kHz offer)

- **Symptom (reported by the PBX):** a call that started with Opus at 48 kHz later sent a re-INVITE offering Opus at 24 kHz (`maxplaybackrate=24000;sprop-maxcapturerate=24000`), for example after a network change. The PBX, which had negotiated 48 kHz, switched mid-call and the audio became distorted and delayed.
- **Cause:** when call quality (MOS) dropped, the SDK lowered the global Opus settings: sample rate 24/16/12 kHz, and a different packet time. These settings do not change the running stream. They only appear in the next SDP offer, which is the re-INVITE of the same call.
- **Fix:**
  - Opus always offers 48 kHz.
  - While a call is up, the packet time is no longer changed.
  - Only the bitrate and encoder complexity still follow the network.
  - No API change.

## [1.12.0] - 2026-10-15

### New — consult (attended) transfer, same API as the Android SDK 2.9.1

The agent can talk to a colleague before handing a customer over, like on the web app.

- `[OmiClient startConsultCall:extraHeaders:callback:]`: puts the customer (an answered audio call) on hold and calls an extension. The INVITE carries `X-Original-Caller` (the agent's extension) and `X-Parent-Call-ID` (the customer call's transaction id); these SDK values override `extraHeaders`. The callback returns `OmiConsultStartStatus`:
  - `Success`
  - `EmptyExtension`, `CanNotCallYourself`, `SameAsCustomer`
  - `SwitchboardNotConnected`, `MissingAudioPermission`
  - `NoActiveCall`, `ConsultInProgress`, `VideoCallNotSupported`
- `[OmiClient completeConsultTransfer:]`: only once the colleague has answered. Hangs up the consult call, then transfers the customer to the same extension (`extraHeaders` go on the REFER). If the transfer is rejected, cannot be sent, or has no result within 30 s, the customer is taken off hold and the call continues.
- `[OmiClient cancelConsult]`: ends the consult call and takes the customer off hold. The same happens automatically when the colleague rejects or does not answer.
- `isConsulting`, `isConsultOriginalEnded`, `getActiveCalls` (live calls with hold state and an `isConsult` flag). `getAllActiveCalls` dictionaries gain an `isConsult` key.
- Events, posted on the main queue (keys in `OmiConsult.h`), each with the call id and UUID:
  - `OMIConsultStateChangedNotification`: dialing, ringing, answered, ended, plus the SIP code.
  - `OMITransferStatusNotification`: REFER progress.
  - `OMICallHoldChangedNotification`: hold state of any call.
- Rules:
  - The consult call does not post `OMICallStateChangedNotification` and is never returned as the current call, so it does not replace the customer's call screen, record or video.
  - Hanging up during a consult ends the **customer** call, as on the web. Once only the consult is left, hanging up cancels it.
  - If the customer hangs up during a consult, the consult call continues, `isConsultOriginalEnded` becomes YES, and completing is refused.
  - While consulting, manual hold is ignored, and mute and DTMF go to the consult call once it is answered.
- **CallKit:** the consult call is shown as a second call. When the app configured `maxCall: 1`, the SDK raises CallKit's limit to 2 for the consult only and restores it afterwards; no app change is needed.
  - Before the consult call starts, the customer call is marked as holdable in CallKit and held there by the SDK. Otherwise iOS ends a call that cannot be held as soon as the second call is answered. If CallKit refuses that hold, the consult is not placed and the customer is taken off hold. After the consult the customer is resumed in CallKit too. Ordinary calls are unchanged.
  - Known: the consult call appears in the iPhone Recents list as a call to the extension. On Android it does not appear in the call log.

### Fix — CallKit hold request for a call already in that state no longer toggles it

- A CallKit "hold" or "resume" for a call that was already held or resumed used to flip its state, for example putting a call back on hold. It is now accepted without change.

### Fix — call end no longer unregisters the account while another call is still live

- When one of two calls ended (call waiting, or a consult), the SDK reset the codec settings and unregistered the SIP account even though the other call was still connected. Both are now skipped until the last call ends.

## [1.11.34] - 2026-10-13

### Fix — local camera preview rotated 90° after switching to the back camera (iOS 16 and earlier)

- **Symptom (seen on iPhone 8 Plus / iOS 16):** after switching to the back camera, our own camera preview was shown rotated 90°. The other party received correctly oriented video. iOS 17+ was not affected.
- **Cause:** on iOS before 17 the SDK set the camera orientation only for the video sent to the other party. The on-screen preview has its own setting, which iOS resets to the back camera's default (landscape) when the camera is switched.
- **Fix (OMISIP video capture):** on iOS before 17 the preview orientation is kept across a camera switch, so the preview looks exactly as before the switch. Nothing else changes. No API change.

### Change — local camera preview is no longer flipped a second time

- **Before:** the camera preview is iOS's own preview, which already mirrors the front camera and not the back camera. `OMILocalVideoView` flipped it horizontally once more, so the front camera was **not** mirrored and the back camera **was** mirrored (text read backwards). Apps had to flip it back.
- **Now:** `OMILocalVideoView.mirrorHorizontally` defaults to `NO`. The front camera is mirrored like a selfie and the back camera is shown as is, like FaceTime. The video sent to the other party is unchanged.
- **Action for apps:** if your app flips the local preview itself (for example `scaleX: -1` on the local view), remove that flip. Otherwise the preview will look reversed. Apps that need the old look can set `mirrorHorizontally = YES`.

## [1.11.33] - 2026-10-09

### Fix — no audio on either side when calling right after the SDK (re)started

- **Symptom:** a call placed shortly after the SDK started (for example the first call after the previous one ended) connected, but neither side heard anything. Video worked.
- **Cause:** the SDK applies its audio codec configuration (Opus preferred) about 200 ms after it starts. A call placed before that sent the default codec list, and the PBX chose PCMU. The codec configuration then removed PCMU, so the follow-up offer sent after the media path was set up (SIP UPDATE) offered only Opus. The PBX rejected the audio stream (`m=audio 0`).
- **Fix:** the audio codec configuration is now applied before an outgoing INVITE is sent and before an incoming call is answered.

### Change — Opus preferred, with PCMU/PCMA fallback

- Every SDP offer now lists **Opus first, then PCMU, then PCMA**. Previously offers listed Opus only, or PCMU only after a call from a peer without Opus.
- A peer that supports Opus uses Opus. Otherwise the call uses PCMU, then PCMA. Later re-INVITE/UPDATE offers always include the codec the call is using, so the PBX can no longer reject the audio stream with `m=audio 0`.
- Before each outgoing call the order is restored, so codec choices made for a previous incoming call no longer carry over. No API change.

### Fix — app freezes after a video call ends

- **Symptom:** when a video call ended (seen after a dropped call, SIP 408), the app froze completely: the call screen stayed on a blank background with a spinner and no taps were handled.
- **Cause:** `OMIVideoCallManager.cleanup` (called by the app on the main thread when the call ends) waited synchronously while the SDK stopped the camera. Stopping the camera needs the main thread to remove its preview layer, so the two waited for each other. This path became reachable in this release, because the camera indices are now detected correctly (see "switch camera" below).
- **Fix:** when `cleanup` runs on the main thread, the camera and video windows are stopped in the background without blocking the main thread. No API change.

### Fix — audio quality dropped after a network change

- **Symptom:** after switching between Wi-Fi and 4G, call statistics showed packet loss of 200–880 % and MOS 0 although the network was clean. The SDK then lowered Opus to its lowest setting (12 kbps) for the rest of the call.
- **Cause:** the re-INVITE that moves the call to the new network restarts the RTP counters, and the peer's first RTCP reports for the new stream carry a meaningless cumulative loss and jitter. The SDK used these values directly.
- **Fix:** call statistics now take a fresh reference when the stream restarts and ignore impossible jumps in reported loss (more than one second of audio per sample) and in reported jitter. Real packet loss is still measured as before. No API change.

### Fix — call does not recover after switching from Wi-Fi to 4G (or back)

- **Symptom:** during a call, turning Wi-Fi off so the phone moved to 4G: the phone was online again within ~3 s and the SIP account re-registered on the new IP, but no audio or video came back for the rest of the call.
- **Cause:** the SDK's network-change handling never started, because the lookup of calls for the SIP account ignored the account with id 0. The media path was therefore never moved to the new IP address.
- **Fix:** when the phone comes back on a different network type (Wi-Fi ↔ cellular) during a call, the SDK now runs the IP-change flow: new SIP transport and contact, then a re-INVITE that rebuilds the media path on the new IP. Reconnecting to the same type of network is unchanged. No API change.

### Fix — remote video stays frozen on the last frame after the network comes back

- **Symptom:** after a network drop, the remote view kept showing the last frame from before the drop, even though video packets were arriving again and the other side (iPhone 13 Pro) was fine.
- **Cause:** the SDK keeps the last frame on screen while reconnecting and removes it once new packets arrive. On reconnect the call renegotiates media, which restarts the packet counter from zero; the SDK compared the new count with the count from before the drop, so the frozen frame stayed until the counter caught up (about 40 s) or the call ended.
- **Fix:** when the counter restarts, the SDK takes the new count as the reference. The live video now replaces the frozen frame about 1 s after it is decoded again. No API change.

### Fix — two loading spinners on the remote video while reconnecting

- While the "reconnecting" overlay (with its spinner) was shown, the SDK's video loading spinner could appear at the same time. The SDK now shows only the overlay spinner in that case. No API change.

### Fix — switch camera does nothing on devices not set to English

- **Symptom:** tapping switch camera showed no change; repeated taps did nothing either.
- **Cause:** the SDK told the front and back cameras apart by the English words "Front"/"Back" in the camera names, but iOS localizes those names (e.g. "Camera mặt trước" / "Camera mặt sau"). On such devices both cameras were treated as the default one, so every switch re-selected the camera already in use.
- **Fix:** cameras are now classified by their real position (front/back) and type, independent of the device language. No API change.

### Fix — remote video stays blank for the whole call (OMISIP video renderer)

- **Symptom (seen on iPhone 8 Plus):** the call connected, audio worked and video packets arrived, but the remote view never showed a picture.
- **Cause:** when the remote video changed format, the renderer's stop step waited for the busy main thread while the restart had already run; the stop then finished and switched the renderer off again, so every frame afterwards was rejected.
- **Fix:** a stop that is overtaken by a newer start now leaves the renderer running. Also, after a restart the renderer again pauses while the app is in the background (the background/foreground observers were lost on the first restart). No API change.

### Fix — local camera view goes blank after the remote video changes format

- **Symptom (seen on iPhone 8 Plus / iOS 16, outgoing video):** a few seconds into the call the local camera view kept only its frame, no picture, for the rest of the call. The camera itself kept sending (the other party and the PiP self-view still saw us).
- **Cause:** when the remote video changed format, the SDK refreshed the video views and restarted the local preview by first stopping "the other" camera. On devices where the front/back camera indices are not detected, "the other" camera is the same default device, so the stop tore down the native preview of the camera in use; the restart then only reused the existing window and never recreated the preview.
- **Fix:** never stop the camera that is about to be (re)started. No API change.

### Change — connection banner moved to the bottom

- The small banner for the mild states (`Weak`, `UplinkPoor`) is now shown near the bottom, above the call controls, instead of at the top. New `OMIVideoCallManager.remoteConnectionBannerBottomInset` (points above the bottom safe area, default **160**) lets apps match their control bar height; it is capped at half the remote video view. The centered overlay of the other states is unchanged.

### Fix — false "Kết nối của người kia không ổn định" (weak connection) banner

- The remote-connection detector took its audio-rate baseline from the first sample after the call was answered, which counted all packets since the stream started (e.g. 133/s instead of the real 50/s). Normal audio then looked like < 50% of the baseline and the weak-connection banner stayed up for the rest of the call. The first sample is no longer used for the baseline.

## [1.11.32] - 2026-10-06

### Fix — video call answered from the locked screen: no audio + endless "Reconnecting"

- **No audio for the whole call:** right after CallKit activated the audio session, opening the sound device failed for every sample rate (`AUIOClient_StartIO failed`, the camera was starting at the same time) and the SDK never tried again. The sound device is now retried up to 3 times (0.4 s / 0.8 s / 1.5 s), stopping if the call is ending. Log: `[SND-1] Retrying sound device`.
- **"Reconnecting" + frozen frame over live video:** the remote-connection state treated "no audio received" as "the other party dropped" even while their video kept arriving — so a local audio problem showed `Reconnecting` with the last frame frozen for the rest of the call. Arriving video now counts as connected: `Reconnecting` / `NetworkSwitching` are only reported when audio **and** video have stopped.
- **Root cause of the missing audio (locked screen / app killed):** the audio session was configured only when the VoIP push arrived; with the app in the background and the device locked iOS refuses the PlayAndRecord category (`'!int'`), so the session stayed in the default category (no recording) and the sound device could never open. The audio session is now (re)configured when the call is answered via CallKit and again when CallKit activates the session, before the sound device opens.
- No API change.

## [1.11.31] - 2026-10-06

### New API — localized text for the remote-connection overlay

- `OMIVideoCallManager.remoteConnectionOverlayTextProvider` — a block `(OMIRemoteConnectionState) -> NSString?` that supplies the overlay text per state (multi-language apps, e.g. vi / en / km). It is called on the main queue every time the overlay updates, so a runtime language change needs no re-assignment.
- Return nil or an empty string to keep the built-in Vietnamese text. Not called for `OMIRemoteConnectionConnected` (no overlay).
- Only the text changes: dim, last-frame freeze, spinner and the top-banner layout of the mild states (`Weak`, `UplinkPoor`) stay per state. A `\n` in the text is allowed (two lines).
- Swift: `OMIVideoCallManager.shared().remoteConnectionOverlayTextProvider = { state in … }`.
- To draw a fully custom UI instead, keep using `showsRemoteConnectionOverlay = NO` with `OMICallRemoteConnectionNotification` / the delegate.
- Additive only — no behaviour change when the provider is not set.

## [1.11.30] - 2026-10-06

### Video calls — Picture-in-Picture, sharper video, connection-state UI, and stability fixes

Tested with Zalo/ZCC, web (WebRTC) ↔ mobile and mobile ↔ mobile (iOS / Android) through the OMICALL PBX.

#### 1. New — system Picture-in-Picture (iOS 15+)

- **API (`OMIVideoCallManager`):** `pictureInPictureEnabled` (default **NO**), `isPictureInPictureSupported`, `isPictureInPictureActive`, `startPictureInPicture`, `stopPictureInPicture`, optional delegate `videoCallManager:pictureInPictureDidChange:`.
- With `pictureInPictureEnabled = YES` the remote video moves into a floating PiP window when the app goes to the background during a video call, with a small **self-view** (what the other party receives) in the corner. Tapping it returns to the call screen with a seamless hand-over (no stale frozen frame).
- PiP closes automatically when the call ends — including while the app is in the background.
- Rendering uses `AVSampleBufferDisplayLayer` fed directly from the H.264 stream (new OMISIP access-unit taps), so it keeps working in the background where the regular renderer and decoder are suspended by iOS.
- **App requirements:** `audio` in `UIBackgroundModes` (VoIP apps already have it). To keep **sending** your camera while in PiP, add the **Multitasking Camera Access** capability (`com.apple.developer.avfoundation.multitasking-camera-access`, iOS 16+) to your App ID / target and explain it in App Review notes. Without it the camera pauses in PiP: the other party sees your video paused, audio continues, and the self-view hides itself.

#### 2. New — remote connection state + default overlay

- `OMIRemoteConnectionState` (`OMICall.remoteConnectionState`), `OMICallRemoteConnectionNotification` (keys: state, duration, call, call UUID string) and delegate `videoCallManager:remoteConnectionDidChange:duration:`.
- States: `Connected`, `VideoPaused`, `Weak`, `Reconnecting`, `LocalReconnecting`, `NetworkSwitching` (our Wi-Fi ↔ cellular switch interrupts media), `UplinkPoor` (the other party reports heavy loss of our media).
- The SDK shows a default overlay on the remote video (last frame dimmed + text; a small top banner for the mild states). The text is Vietnamese — set `showsRemoteConnectionOverlay = NO` to draw your own UI from the notification/delegate. The SDK never hangs up on its own.
- ⚠️ New enum values (5, 6): Swift `switch` statements over `OMIRemoteConnectionState` need a `default`/new cases; React Native / Flutter bridges should map them.

#### 3. Sharper video

- **Outgoing calls used to send a 352x288 picture upscaled** (the preview camera was opened with an incomplete format and the call reused it). The preview now opens the camera at the encoder's format.
- Good network (MOS > 4): encoder **540x960** (was 480x640), 1.5–2.0 Mbps. iOS has no 960x540 camera preset — OMISIP now picks the nearest larger preset (1280x720) and scales down instead of falling back to the smallest one.
- Received video is upscaled with linear filtering (was nearest-neighbour → blocky/soft full-screen).

#### 4. Stability fixes

- **UI froze ~2.5 s when starting an outgoing video call:** the camera opened while CallKit was activating the audio session. The camera now opens after the audio session is active; camera start/stop also run off the main thread.
- **Crash when switching Wi-Fi ↔ 4G during a video call:** removed a renderer "view swap" recovery that always crashed on iOS; video recovery (and re-INVITE) is no longer attempted while media is stalled by the network or the other party.
- **App frozen ~20 s after a re-INVITE:** the local camera view was recreated with a blocking call on the main thread (deadlock with the camera driver). Now asynchronous; the camera is also never started for a call that already ended.
- **Call duration / stats stopped after any re-INVITE or hold:** the stats timer was invalidated whenever media was briefly inactive. Fixed — note `call_secs` now keeps counting during hold.
- Keep the last good frame on screen while video is frozen / returning from background, instead of black or a broken picture; keyframe requests also sent via SIP INFO (`picture_fast_update`).
- OMISIP (OMI SIP stack): video NACK retransmission retry and PLI throttling, VideoToolbox decoder recovery after background, and upstream fixes for H.264 packetizer memory safety (security advisories), RTP/RTCP and transport races, and a SIP session use-after-free.

#### 5. PBX configuration (recommended)

- Offer **`a=rtcp-mux`** on audio and video in SDP sent to the app. The app uses a single media port per stream (one TURN relay); without rtcp-mux, RTCP (NACK / PLI / receiver reports) cannot reach either side, so lost packets are never recovered and video freezes longer. Outgoing calls already offer rtcp-mux from the SDK.
- Optional: `b=TIAS` on video to cap the app's send bitrate centrally.

#### 6. Diagnostics

- Logs: `[SDP-MEDIA]` full SDP attributes, `[CODEC-NEGOTIATED]`, `[VIDEO-RATE]` (per-second send/receive rate, loss, RTCP RR, RTT), `[REMOTE-HEALTH]`, `[CONN-OVERLAY]`, `OMISIP CAM-TIMING`, `🪟 [PiP]`.

#### Integration notes

- Run `pod install` (new source files).
- Public API changes are additive. Behaviour changes: default connection overlay ON, `call_secs` includes hold time, 540x960 outgoing video on good networks.

## [1.11.29] - 2026-07-24

### Fix — incoming call rings then ends early / crash, in the OMI forward flow

Hardens the OMI "no-answer → forward-to-self" flow (a call rings, is forwarded, and the same call is re-pushed as a new leg). Several races could make the second push ring only a few seconds and then end, or — in one case — kill the app.

- **Ring-then-end (endpoint torn down under a live call):** when the previous call ended, the endpoint's destroy grace window could elapse and destroy the endpoint at the exact moment a new INVITE was already sitting in it. The new call then had to recreate + re-register the endpoint (~5s), its INVITE arrived too late, and it was ended. The destroy is now deferred while a live SIP call is present (checked via the OMISIP call count), a recent incoming push is pending, or an app-level call exists. The forward grace window was also widened (5s → 8s) to match real PBX forward timing.
- **Ring-then-end (spam-check ran before the endpoint was ready):** if the previous call had fully destroyed the endpoint, an incoming push must recreate and re-register it before the PBX can route the INVITE (flow: push → register → INVITE). The spam-check timer could fire during that window and end a genuine call. Spam-check now waits until the endpoint is available **and** the account is registered before it can classify a call as spam; a real spam / virtual push is still ended once the endpoint is ready and no INVITE arrives.
- **Crash — `Killing app because it never posted an incoming call…`:** when a call had already ended and the **same** callId was re-pushed (PBX forward/retry), the duplicate-push guard skipped reporting to CallKit because a (now-disconnected) call object still lingered. iOS had already torn down that CallKit UI, so the re-push went unreported and PushKit killed the app. The guard now only skips when the prior call is **still live**; a re-push for an already-ended call reports to satisfy PushKit.
- **Per-leg identification:** each VoIP push carries a distinct `uuid` even when `callId` is reused across forward legs. That `uuid` is now recorded on the call (`OMICall.pushDialogUuid`) so two legs sharing a callId can be told apart. On an INVITE whose UUID doesn't match, the SDK now binds it to the call that has no OMISIP call handle yet (the leg this INVITE creates) instead of a blind last-object fallback.
- **No behaviour change** for normal single calls; all changes are additive / fail-safe and do not alter answer/hangup/media or any OMISIP call operation. Public API is additive only.

## [1.11.28] - 2026-07-22

### Fix — custom SIP proxy (hostname or IP) is now honored + normalized

Follows up on `setProxyDev:` (1.11.27): the custom proxy passed to `initWithUsername:password:realm:proxy:` now actually takes effect, including a **hostname** proxy, and any proxy string is cleaned up before use.

- **Bug:** a custom proxy given as a hostname (e.g. `pbx-test.omicrm.com:5222`) was silently dropped and the SDK fell back to the default proxy. The init path ran the proxy through `extractIPAddress:`, which only accepts a numeric IP (or a `<sip:…>` URI) and returned `nil` for a hostname; `saveProxy` then stored `DEFAULT_PROXY` instead. Only a raw IP worked before.
- **Fix:** the init path stores the caller's proxy directly (no `extractIPAddress:`), and `saveProxy` was rewritten around a new normalizer that accepts **both IP and hostname** and cleans up common variations: strips a scheme (`sip:` / `sips:` / `http(s)://`), a leading `<`, and any trailing path / SIP params / query; keeps an explicit port as-is (e.g. `:8080`) and appends `:5222` only when no port is present. A hostname is preserved (not resolved to a fixed IP), so the SIP stack resolves it via DNS at send time — keeping DNS failover and correct TLS SNI.
- **On-premise** `sipProxy` (`setOnPremiseInfoWith…sipProxy:`) now runs through the same normalizer, so an on-prem proxy given without a port / with a scheme is handled consistently. Existing well-formed values (e.g. `host:5222`) are unchanged.
- **No behaviour change** for existing integrations that already pass a valid `host:port` or IP; the legacy `vh.omicrm.com` → default mapping is preserved.

## [1.11.27] - 2026-07-22

### New API — `setProxyDev:` to keep a custom proxy / ICE config from being overwritten

Adds an opt-in flag so integrators using their own SIP proxy (passed via `initWithUsername:password:realm:proxy:`) can prevent the dynamic `network-ice-provider/list` API from replacing their proxy / STUN / TURN with the server's values.

- **New public API:** `+ (void)setProxyDev:(BOOL)value;` and `+ (BOOL)isProxyDev;` (default **NO**). Additive only — no change to existing behaviour when unset.
- **Behaviour when `YES`:** the SDK skips the dynamic ICE-provider list entirely — same effect on-premise already has:
  1. does not fetch `network-ice-provider/list`,
  2. does not apply the dynamic proxy (`applyDynamicConfiguration` returns early, so a stale cached provider can't overwrite the custom proxy either),
  3. does not read STUN / TURN from the provider cache — the app owns the full ICE / proxy config.
- **Usage:** call `[OmiClient setProxyDev:YES]` **before** login / `initWithUsername:…` (the init immediately triggers registration, which reads this flag). The value is persisted in `NSUserDefaults`, so subsequent launches honour it as well.
- **Note:** on cloud without this flag, the dynamic API still owns proxy / ICE — this flag is the supported way to keep a hand-supplied proxy authoritative without going full on-premise.

## [1.11.26] - 2026-07-20

### TURN relay overhaul — on-premise two-way audio, per-server transport, and a TCP tear-down crash fix

This release makes TURN relay work reliably for on-premise deployments (fixing carrier-grade-NAT two-way audio loss), lets each deployment pick its TURN transport, and fixes a use-after-free crash that occurred when ending a TURN-over-TCP call.

#### 1. On-premise TURN enabled + sourced from config (fixes two-way audio loss)

- **Problem:** On-premise deployments on carrier-grade NAT (e.g. LTE / enterprise firewalls) lost two-way audio. TURN was hard-disabled (`enableTurn = NO`, left over from an earlier crash workaround), so ICE only gathered host + srflx candidates — no relay candidate — and media had no viable path to the on-prem PBX.
- **Change:** TURN is enabled by default for all accounts as a safe relay fallback (`OMIAccountConfiguration`). On-premise reads its TURN server, credentials, and transport **only** from the customer config (`setOnPremiseInfoWith…turnServer:`) — it no longer calls the dynamic `network-ice-provider/list` API (that endpoint doesn't exist on-prem and its result was ignored anyway). Only OMI cloud fetches per-network TURN dynamically.
- **Fallback:** when the API is unavailable or the network is unknown (provider list empty), the SDK falls back to the default TURN server instead of dropping the relay.

#### 2. TURN transport follows the server's published `?transport=`

- New `OMITurnConnType` enum (Auto / UDP / TCP / TLS) + `connType` property on `OMITurnConfiguration`, plus `+connTypeFromURL:` / `+normalizeServerURL:` helpers.
- The App↔TURN-server transport is parsed from the TURN URL's `?transport=` parameter (or the `turns:` scheme for TLS), then the URL is normalized to bare `host:port` before it reaches the SIP stack. OMI cloud reads this from the dynamic API provider list; on-premise reads it from the configured `turnServer` (e.g. `turn-host:2222?transport=tcp`). When no transport is specified, UDP is used.
- This is independent of the SIP signaling transport and of the media/RTP transport (RTP always flows UDP through the relay once allocated).

#### 3. Fix — TURN-over-TCP use-after-free crash on END CALL (EXC_BAD_ACCESS)

- **Symptom:** Ending a call that used TURN over TCP crashed on an OMISIP worker thread — reproduced reliably on the on-premise relay (higher-latency internal path) and on END CALL from background via CallKit. Did not occur on UDP.
- **Root cause (OMISIP / underlying SIP stack):** a single TCP `recv()` can carry two back-to-back packets. Processing the first — a TURN REFRESH(lifetime=0) success response during hangup — synchronously drove the TURN session to destruction and freed it (all within the same event-pump stack, under the recursive group lock). The socket read loop then fed the second packet to the now-freed session, dereferencing freed memory.
- **Fix:** the TURN socket read loop now re-checks the session on every iteration (not just once before the loop), so a session destroyed while processing an earlier packet in the same buffer is never dereferenced again. Additional defensive guards were added on the sibling data-connection reader and the session-destroy path. Source-only change to the underlying stack; the prebuilt `OmiSIP.framework` was rebuilt.

#### 4. Diagnostics & tooling

- `[TURN-DIAG]` relay logging now reports from the ICE-transport layer (authoritative) — it logs `RELAY ALLOCATED` / `RELAY FAILED` when the relay is actually (de)allocated, instead of parsing the SDP body in `onCallSdpCreated` (which fires before ICE injects candidates and always read relay=0, a false negative).
- `HttpRequest` gained a runtime-toggleable API logger: `+ setAPILogEnabled:` (master switch — method + URL + status + elapsed) and `+ setAPILogBodyEnabled:` (also headers + request/response body). Both default OFF for release; sensitive headers (password / token / api-key / authorization) are masked. Added `[API-CHECK]` logging to `getOmiDevices` for API-health diagnostics.

#### Verified behavior (iPhone 13 Pro / iOS 26.5, on-device)

- On-premise (Chailease) over TURN **UDP** and **TCP**: relay candidate allocated, two-way audio, MOS ~4.0, packet loss ~0%.
- OMI cloud over TURN **TCP** on real 5G: outgoing + incoming (VoIP-push background) calls, END CALL from CallKit background — no crash across repeated calls, clean teardown (`OMISIP DESTROY COMPLETE`).
- The TURN-over-TCP tear-down crash no longer reproduces on the background END-CALL scenario that previously crashed every time.

#### Backward compatibility

- **No breaking changes.** No public API signature changed and the framework ABI is unchanged — existing SDK consumers need no code changes. The new `OMITurnConnType` enum, `connType` property, and class methods on `OMITurnConfiguration` / `HttpRequest` are purely additive.
- The TURN fix only adds fail-safe guards on the tear-down path; normal call flow (especially UDP) is unaffected.

#### Files touched

- `OmiKit/Classes/PublicHeaders/OMITurnConfiguration.h`, `OmiKit/Classes/SIPCore/Configurations/OMITurnConfiguration.m`
- `OmiKit/Classes/SIPCore/Configurations/OMIAccountConfiguration.m`
- `OmiKit/Classes/SIPCore/OMIAccount.m`
- `OmiKit/Classes/SIP/OmiSipUser.m`, `OmiKit/Classes/SIPCore/OMISIPLib.m`
- `OmiKit/Classes/SIPCore/OMIEndpoint.m`, `OmiKit/Classes/SIPCore/OMICall.m`, `OmiKit/Classes/SIPCore/OMICallCleanupCoordinator.m`
- `OmiKit/Classes/OmiClient.m`
- `OmiKit/Classes/SIPCore/HttpRequest.m`, `OmiKit/Classes/PublicHeaders/OMIUtils.h`
- `OmiKit/Classes/SIPCore/OMIUtils.m` (SDK_VERSION → 1.11.26)
- `OmiKit/Frameworks/OmiSIP/OmiSIP.framework` (rebuilt with the TURN-over-TCP tear-down fix)

## [1.11.25] - 2026-07-10

### Fix — Missed-call callback not fired for cancelled-while-ringing calls + duplicate "Unknown Caller" in Recents

Two related regressions for incoming calls cancelled by the caller while still ringing (caller hangs up before the callee answers):

1. The `missedCallBlock` registered via `setMissedCallBlock:` was never invoked, so consumers (including the OMICall React Native SDK) could not surface the missed call.
2. The device call history (Recents) showed a duplicate, handle-less **"Unknown Caller"** entry alongside the real missed call.

#### Root cause

- **Missed callback:** For a caller-cancel while ringing, the real CANCEL is caught first by the transport-log safety-net in `logCallBack` (which bypasses the SIP mutex deadlock). That path forced the call to `Disconnected` directly and never ran the missed-call detector. The packet-parsing detector (`wasCallMissed:`) only runs from `onTxStateChange`, whose CANCEL branch early-returns during the endpoint teardown that follows (the account lookup returns nil) — so the block was never delivered.
- **Duplicate Recents:** On a duplicate VoIP push (iOS can deliver the same push 2+ times within milliseconds), `VoIPPushHandler` reported a *dummy* CallKit call — with `CXHandleTypeGeneric value:@""` — purely to satisfy PushKit's "every push must report an incoming call" requirement. CallKit stored that handle-less dummy as an "Unknown Caller" row. A second contributor: `CallKitProviderDelegate` reported incoming never-answered calls via `reportOutgoingCallWithUUID:`, creating another handle-less entry.

#### Change

- `OMIEndpoint.m` — the `logCallBack` CANCEL safety-net now delivers the missed-call event. Added a shared helper `+ fireMissedCallBlockForCall:reason:` (mirrors `wasCallMissed:`'s caller-name handling) invoked from both the `logCallBack` CANCEL path (with the strong `OMICall*` it already holds) and the existing `wasCallMissed:` path. Removed the failing direct `CXEndCallAction` (was erroring with `CXErrorCodeRequestTransactionError` Code=4) and the redundant object-less notification from that block — the `setCallState:` → `OMICallStateDisconnected` transition already posts `OMICallStateChangedNotification` carrying the `OMICall`, which `CallKitProviderDelegate` observes to end the CallKit call.
- `OMICall.m` / `OMICall+Private.h` — added a `missedCallReported` flag (associated object) so the block fires at most once even if both detection paths run.
- `CallKitProviderDelegate.m` — `callStateChanged:` DISCONNECTED handling now branches on `call.isIncoming`: outgoing never-connected calls keep the existing `reportOutgoingCallWithUUID:` + end flow; incoming never-answered calls just end the existing CallKit record (which already carries the real `CXHandle` from `reportNewIncomingCallWithUUID:`), instead of reporting a duplicate handle-less entry.
- `VoIPPushHandler.m` — on the duplicate-push path, if push #1 has already created the `OMICall` (i.e. already reported to CallKit), the duplicate now returns without reporting anything — no dummy, no extra Recents row, and the real missed-call entry is preserved. Only when push #2 races ahead of push #1 (no `OMICall` yet) does it fall back to a dummy, now tagged with the caller's phone number (`CXHandleTypePhoneNumber`) instead of an empty generic handle, so even that fallback never shows as "Unknown Caller".

#### Verified behavior (iPhone 13 Pro / iOS 26.5, on-device)

- Incoming call cancelled while ringing: `missedCallBlock` fires exactly once with `terminateReason == OMICallTerminateReasonOriginatorCancel`.
- Recents shows a single entry with the correct caller number — no duplicate, no "Unknown Caller".
- Call answered locally: `missedCallBlock` not fired (no false missed-call).
- Duplicate VoIP push no longer creates a spurious Recents row; no `CXErrorCodeRequestTransactionError`.
- No regression to the CANCEL mutex-deadlock safety-net or the duplicate-push kill guard.

#### Backward compatibility

- No public API changed. The `missedCallBlock` signature and `terminateReason` values are unchanged — this restores the block firing for the cancelled-while-ringing case. Existing consumers (e.g. the RN SDK's `setMissedCall`) need no changes.

#### Files touched

- `OmiKit/Classes/SIPCore/OMIEndpoint.m`
- `OmiKit/Classes/SIPCore/OMICall.m`
- `OmiKit/Classes/SIPCore/OMICall+Private.h`
- `OmiKit/Classes/SIPCore/CallKitProviderDelegate.m`
- `OmiKit/Classes/Utils/VoIPPushHandler.m`

## [1.11.24] - 2026-06-22

### Fix — Force Opus mono (channel_cnt=1) for PBX compatibility

Force the Opus encoder to run in **mono (channel=1)** instead of the previous stereo (channel=2) configuration. Resolves outbound call failures (`488 Not Acceptable Here` / `Q.850 cause=88 INCOMPATIBLE_DESTINATION`) on PBX deployments that do not support Opus stereo negotiation.

#### Background

- Before this release, the SDK negotiated Opus with `channel_cnt = 2`. While most modern FreeSWITCH / Asterisk versions accept stereo Opus, several PBX deployments (and some legacy proxies in the OMI stack) only accept `opus/48000/1`. When the offer contained `channel_cnt=2`, those PBX rejected the INVITE with 488.
- Voice calls use a mono microphone source — stereo Opus offered no audible quality improvement and only increased bandwidth (~2x) and CPU.

#### Change

- In `adjustOpusConfig:sampleRate:bitRate:`, runtime `opus_cfg.channel_cnt` is forced to `1` (previously `2`) before applying via `pjmedia_codec_opus_set_default_param`.
- The codec **identifier** in PJSIP registry stays `opus/48000/2` (it is PJSIP-internal and cannot be changed from the app layer). Only the runtime encoder config changes — PJSIP will emit `a=rtpmap` with the negotiated channel count.
- `priorityForAudioCodec:` accepts both `opus/48000/1` and `opus/48000/2` as Opus identifier (backward-compat for future PJSIP versions that may rename the registry entry).

#### Verified behavior

- Outbound SDP: `m=audio <port> RTP/AVP 96 120` with `b=AS:117`, full Content-Length (~697 bytes vs ~129 bytes when broken).
- Opus encoder log: `Initialize Opus encoder, sample rate: 48000, ch: 1, avg bitrate: 48000, ptime: 10/1`.
- Sound device: `Opening sound device (speaker + mic) PCM@48000/1/10ms`.
- Tested on iPhone 13 Pro / iOS 26.5 against OMI staging (`171.244.138.14:5222`) — call connected, confirmed for 47s, BYE clean, MOS 4.06.

#### Backward compatibility

- 100% backward compatible. Mono is a strict subset of stereo in Opus negotiation per RFC 7587 — any peer that accepted stereo also accepts mono.
- No public API changed.
- Bandwidth per call drops from ~50-64 kbps to ~24-32 kbps; battery consumption marginally lower; voice quality unchanged (mono source).

#### Files touched

- `OmiKit/Classes/SIPCore/OMIEndpoint.m` — `adjustOpusConfig:sampleRate:bitRate:` forces `channel_cnt=1`. `priorityForAudioCodec:` accepts both `/1` and `/2` identifiers.

#### Notes for integrators

- No code change required. After upgrading to 1.11.24, outbound INVITE will offer Opus mono automatically.
- If a customer's PBX explicitly requires stereo Opus (rare — typically only music/broadcast use cases), contact the SDK team for a build-time toggle.

---

## [1.11.23] - 2026-06-08

### Feature — On-premise endpoint configuration

Allow customers to route SDK traffic to their own on-premise infrastructure (HTTP backends, SIP proxy, STUN, TURN) without forking the SDK. Each field is optional — set it to override, leave nil to keep the SDK default.

#### Public API

```objc
// Call ONCE in -application:didFinishLaunchingWithOptions: BEFORE any initWith… call.
+ (void)setOnPremiseInfoWithMobileSdkHost:(nullable NSString *)mobileSdkHost
                            callEventHost:(nullable NSString *)callEventHost
                            publicApiHost:(nullable NSString *)publicApiHost
                             pushInfoHost:(nullable NSString *)pushInfoHost
                              app2AppHost:(nullable NSString *)app2AppHost
                            logUploadHost:(nullable NSString *)logUploadHost
                                 sipProxy:(nullable NSString *)sipProxy
                                stunServer:(nullable NSString *)stunServer
                                turnServer:(nullable NSString *)turnServer
                              turnUsername:(nullable NSString *)turnUsername
                              turnPassword:(nullable NSString *)turnPassword;

+ (void)clearOnPremiseInfo;  // revert to SDK defaults
```

#### Behavior

- SDK swaps **only scheme + host** of internal endpoint URLs; path and query parameters are preserved 100%. Example: `https://omisdk-v1-stg.omicrm.com/mobile_sdk/internal_phone/devices/add?utm_source=ios_sdk` → `https://omisdk-v1-stg-callcenter.<customer>.com.vn/mobile_sdk/internal_phone/devices/add?utm_source=ios_sdk`.
- Config persisted in `NSUserDefaults` (key `omicall/onpremise_config_v1`) so it survives app relaunch — customers don't need to call the setter on every launch after the first.
- Override priority for SIP / media: **on-premise > dynamic API provider (network-ice-provider/list) > hardcoded default**. For HTTP: **on-premise > hardcoded default**.
- All 6 HTTP host groups, plus SIP proxy, STUN, TURN server + credentials, are independently overridable.

#### Internal refactor — endpoints centralized

- New header `OMIEndpoints.h` — single source of truth for all 19 hardcoded endpoint URL constants (previously scattered across `OmiClient.m` and `LogFileManager.m`).
- New singleton `OMIOnPremiseConfig` (`+sharedInstance`) — stores overrides, persists to NSUserDefaults, and exposes `+rewriteURL:` which transparently swaps the host of a default URL when an override is configured for that group.
- All 17 HTTP callsites in `OmiClient.m` and the log upload site in `LogFileManager.m` now go through `[OMIOnPremiseConfig rewriteURL:URL_*]`. When no override is configured, `rewriteURL:` returns the input string unchanged — zero overhead, zero behaviour change.
- SIP / STUN / TURN integration points (`OMIUtils.getProxy`, `OMIEndpoint` STUN setup, `OMIAccountConfiguration` STUN/TURN, `OMIICEProvider.createDefaultViettelProvider`) all check on-premise first and fall back to existing logic.

#### Backward compatibility

- 100% backward compatible. **Clients that do not call `setOnPremiseInfo…` see byte-for-byte identical behavior** — same URLs, same SIP proxy (`171.244.138.14:5222`), same STUN/TURN (`stun.omicrm.com:3478`, `turn.omicrm.com:2222`), same `vh.omicrm.com` migration logic in `OMIUtils.saveProxy:` / `getProxy`.
- No existing public API changed. Only two methods added.
- Independently audited for break changes — confirmed safe to release.

#### Files touched

- **NEW**: `OmiKit/Classes/OMIEndpoints.h` — 19 URL constants centralized.
- **NEW**: `OmiKit/Classes/OMIOnPremiseConfig.h` / `OMIOnPremiseConfig.m` — config store + URL resolver.
- `OmiKit/Classes/PublicHeaders/OmiClient.h` — declare `setOnPremiseInfoWith…` + `clearOnPremiseInfo`.
- `OmiKit/Classes/OmiClient.m` — extract URL constants, implement public methods, wire 17 callsites + `sendAgentCustomerRequest` helper through `rewriteURL:`.
- `OmiKit/Classes/SIPCore/LogFileManager.m` — wire log upload URL through `rewriteURL:`.
- `OmiKit/Classes/SIPCore/OMIUtils.m` — `+getProxy` checks on-premise SIP proxy first.
- `OmiKit/Classes/SIPCore/OMIEndpoint.m` — STUN endpoint config checks on-premise first.
- `OmiKit/Classes/SIPCore/Configurations/OMIAccountConfiguration.m` — per-account STUN/TURN checks on-premise first (higher priority than dynamic API provider).
- `OmiKit/Classes/SIPCore/Configurations/OMIICEProvider.m` — `+createDefaultViettelProvider` checks on-premise overrides.
- `Example/OmiKitSample/AppDelegate.m` — example usage in `-application:didFinishLaunchingWithOptions:`.

#### Notes for integrators

- To revert config: call `[OmiClient clearOnPremiseInfo]`. The persisted NSUserDefaults entry is removed.
- Default TURN credentials (`vihat` / `834610100`) are still embedded in the SDK as before — only relevant when on-premise TURN is NOT configured. Customers deploying on-premise should always provide their own TURN credentials.
- iOS Simulator cannot fully exercise CallKit outbound flow; verify end-to-end calls on a real device.

---

## [1.11.22] - 2026-06-03

### Bug Fix — `setDisplayName:forCallUUID:` still showed raw userId after 1.11.21

- **[BUG] UUID mismatch between app and CallKit** (client log, OMICall Contact Center 2026-06-03, 14:48:09). Even after 1.11.21 fixed the `CXHandle.value` issue, the app still saw the raw Zalo userId `2188926975485803225` on lockscreen. Root cause:
  - The VoIP push payload carries `callId = 77716170-FE8B-418D-8D13-A95DD7BDDB4B`. This is what `OMICall.uuid` and `OMICallStateChanged` notifications expose to the app.
  - But `VoIPPushHandler` reports CallKit with a SEPARATE UUID generated via `[CallIDsManager genCallIDGenerate:callName:]` (in the log: `callGen = 98D6ED94-B39D-443D-A003-1F5415AF6302`).
  - The app correctly called `[OmiClient setDisplayName:@"Nhat Tien Nguyen" forCallUUID:77716170-…]` (the only UUID it had), so the store wrote the mapping under the origin UUID. The 4-arg `prepareCallUpdateWithVideo` was called with `callUUID = 98D6ED94-…` (the gen UUID used for CallKit reporting) → lookup miss → fell back to the raw remoteName from SIP (empty) → CallKit kept the raw userId.

- **[FIX] Mirror the mapping onto both UUIDs + cross-lookup in resolver** (`OmiClient.m`, `OMIUtils.m`):
  1. `setDisplayName:forCallUUID:` now mirrors the mapping onto **both** the origin and the generated UUID (resolved via `CallIDsManager getCallIDOrigin:` / `getCallIDGenerate:`). Whether the app passes the origin UUID or the gen UUID, both keys end up in the store.
  2. The same method also resolves the gen UUID before invoking `reportCallWithUUID:updated:` — CallKit only knows the gen UUID, so refreshing with the origin UUID was a silent no-op.
  3. `prepareCallUpdateWithVideo:callNumber:remoteName:callUUID:` does a second lookup through the alternate UUID via `CallIDsManager` if the first lookup misses. Defensive belt-and-braces against any other call site that might pass the "other" UUID variant.

### Impact

- Zalo userId resolved to a friendly name now actually appears on lockscreen / banner — the visible bug clients reported.
- Both incoming-push and outbound-call display-name flows hit the store regardless of which UUID variant the caller uses.
- No new public API. No breaking changes. `OMIDisplayNameStore` semantics unchanged — the only change is that we now write two entries per call instead of one when both UUID variants exist.
- Auto-cleanup on call disconnect (added in 1.11.20) already removes both UUID variants thanks to the existing `removeDisplayNameForCallUUID:` calls in `CallKitProviderDelegate`, so no leak.

### Files touched

- `OmiKit/Classes/OmiClient.m` — `setDisplayName:forCallUUID:` (dual-UUID mirror + gen-UUID refresh).
- `OmiKit/Classes/SIPCore/OMIUtils.m` — `prepareCallUpdateWithVideo:callNumber:remoteName:callUUID:` (cross-UUID lookup).
- No header change. No call-site change anywhere else.

---

## [1.11.21] - 2026-06-03

### Bug Fix — CallKit silently rejected `CXCallUpdate` when display name contained letters / spaces

- **[BUG] `setDisplayName:forCallUUID:` did not refresh the lockscreen / banner — `OMIUtils.m:prepareCallUpdateWithVideo:`** (client report from OMICall Contact Center, 2026-06-03). The previous implementation wrote the human-readable name into BOTH `CXCallUpdate.localizedCallerName` AND `CXCallUpdate.remoteHandle.value`. Apple's `CXHandle` validates `value` against the declared `type`: for `CXHandleTypePhoneNumber` only digits / `+` / `-` / `(` / `)` / `.` / space are accepted. A name like `"Nhat Tien Nguyen"` or `"Trần Hoài Hưng"` contains letters → iOS silently rejected the entire update with no exception and no log. Result: the lockscreen kept showing the raw Zalo userId reported on the initial `reportNewIncomingCall`, even though `[provider reportCallWithUUID:updated:]` returned successfully.

- **[FIX]** Split the two fields per Apple semantics: `remoteHandle.value` always carries the raw phone number / userId (matches the declared type), `localizedCallerName` carries the free-form display label that overrides the visible name on lockscreen / banner / recents. The masking branch (`isPartialPhoneNumber`) now mutates the display label, never the handle value.

### Impact

- Vietnamese / Unicode contact names (e.g. `"Trần Hoài Hưng"`) now render correctly on lockscreen, banner, and the in-call CallKit overlay.
- Names resolved from a Zalo userId (`setDisplayName:forCallUUID:` flow described in 1.11.20) actually appear on the lockscreen after the app injects them.
- The recents list in the system Phone app now stores the raw number / userId in the handle (so "Call Back" dials the correct endpoint) while the visible row label uses the friendly name.
- Backward compatible: callers that never set a display name see the same behaviour as before (handle value = phone number = visible label).

### Files touched

- `OmiKit/Classes/SIPCore/OMIUtils.m` — `+prepareCallUpdateWithVideo:callNumber:remoteName:callUUID:` only. No public API change; no header change; no other call site touched.

---

## [1.11.20] - 2026-06-02

### Feature — CallKit display-name override (Zalo userId → human name)

- **[FEATURE] `+ setDisplayName:forPhone:`** (`OmiClient.h`, `OmiClient.m`) — Inject a human-friendly name for a phone number / userId. When the SDK reports the call to CallKit (lockscreen, banner, in-call UI), it shows the injected name instead of the raw value (e.g. `"Trần Hoài Hưng"` instead of `"3483125729905074927"`). Mapping is in-memory only; pass `nil` to clear a single entry.

- **[FEATURE] `+ setDisplayName:forCallUUID:`** (`OmiClient.h`, `OmiClient.m`) — Bind a name to a specific call UUID (higher priority than the phone mapping). Designed for the **Zalo VoIP push** flow where the app needs to resolve the name AFTER `reportNewIncomingCall` was already fired. The SDK automatically pushes a fresh `CXCallUpdate` via `reportCallWithUUID:updated:` so the lockscreen refreshes without waiting for the next CallKit event.

- **[FEATURE] `+ removeDisplayNameForPhone:` / `+ removeDisplayNameForCallUUID:` / `+ clearAllDisplayNames`** (`OmiClient.h`, `OmiClient.m`) — Remove individual mappings or wipe everything (call on logout).

- **[INTERNAL] `OMIDisplayNameStore`** (`OmiKit/Classes/Utils/OMIDisplayNameStore.{h,m}`) — Thread-safe singleton holding two dictionaries: `phoneMap` and `uuidMap`. Reads use a concurrent dispatch queue; writes use `dispatch_barrier_async` so lookups during a CallKit report never block. Lookup order: uuid → phone → nil (fallback to raw value).

- **[INTERNAL] `+ prepareCallUpdateWithVideo:callNumber:remoteName:callUUID:`** (`OMIUtils.h`, `OMIUtils.m`) — New overload that consults the per-UUID mapping in addition to the phone-number mapping. Existing 3-arg overload delegates to the 4-arg version with `callUUID=nil` — 100% backward compatible.

- **[INTERNAL] Updated call sites** to pass the call UUID into `prepareCallUpdateWithVideo`:
  - `CallKitProviderDelegate.reportIncomingCall:` (now uses `generatedUUID` for the mapping lookup before reporting the update)
  - `VoIPPushHandler` (the VoIP push entry point — push payload UUID is passed in)
  - `OmiClient` incoming-call branch around line 1226

### Notes

- Mapping is **in-memory only** — it's cleared on app launch and on `clearAllDisplayNames`. No `NSUserDefaults` persistence, since the app re-resolves names per session anyway.
- Per-UUID mapping wins over per-phone mapping when both exist for the same call (the UUID is the unambiguous key).
- `setDisplayName:forCallUUID:` is the recommended path for VoIP push: report CallKit immediately with the raw userId (mandatory to avoid iOS killing the app), resolve the name async, then call this API — the lockscreen updates within ~100ms.
- Avatar is **out of scope** for v1.11.20. CallKit cannot render per-call avatars; the in-call UI overlay is the app's responsibility.
- App should call `clearAllDisplayNames` on logout to drop stale entries.

---

## [1.11.19] - 2026-05-18

### Feature — Backend device registration check APIs

- **[FEATURE] `+ getOmiDevices`** (`OmiClient.h`, `OmiClient.m`) — New public API that fetches the list of devices currently registered on the OMI backend for the active SIP user. Internally calls `GET /mobile_sdk/internal_phone/device_infos` (same auth pattern as `URL_ADD_DEVICE`). Returns `NSArray<NSDictionary *>` with a compact, normalized shape per device: `device_id`, `token`, `device_type` (mapped to `"ios"` / `"android"` instead of raw int), `voip_token`, `app_id`, `created_time`, `sipNumber` (injected from `getCurrentSip`), `project_id`. Empty array on logout, empty payload, network failure, or parse error — never returns `nil`.

- **[FEATURE] `+ isCurrentDeviceRegistered`** (`OmiClient.h`, `OmiClient.m`) — Helper that calls `getOmiDevices` and checks whether the local `device_id` + `app_id` pair appears in the returned device list. Returns `NO` early when not logged in (`getCurrentSip` nil) or `device_id` empty, avoiding unnecessary HTTP. Intended for clients to verify their device record was not lost on the backend (e.g. after reinstall or backend cleanup).

- **[FEATURE] `+ needsReLogin`** (`OmiClient.h`, `OmiClient.m`) — Convenience guard built on top of `isCurrentDeviceRegistered`. Returns `YES` when a SIP user is set locally but no matching device exists on backend — i.e. the local session is stale and the user must logout + login again to re-register. Returns `NO` when not logged in (nothing to recover) or when registration is intact. Clients should call this on app foreground or before initiating critical operations.

### Notes

- No caching implemented in this version — each call performs a fresh HTTP request. Recommended usage: call once after login / on app foreground, not in tight loops. Caching may be added in a future version if production telemetry shows excessive call volume.
- These APIs are read-only diagnostics: the SDK never auto-logouts or auto-cleans up backend records. Client apps must decide the recovery action (typically: show alert → call `logoutWithCompletion:` → prompt user to login again).
- `device_type` field is normalized from the raw integer (`KEY_OMI_APP_DEVICE_TYPE_IOS = 2`) to a stable string (`"ios"` / `"android"`) so consumers do not need to know the internal enum.

---

## [1.11.18] - 2026-05-14

### Bug Fix — Compile error `Expected a type` when importing `OmiClient.h` directly

- **[BUG] `OMIPhoneMaskPolicy` type unknown when `OmiClient.h` imported without umbrella header** (`OmiClient.h`) — `OmiClient.h` declared `+setPhoneMaskPolicy:` and `+phoneMaskPolicy` using type `OMIPhoneMaskPolicy`, but did not import `Constants.h` where the type is defined. When a client app imported `OmiClient.h` directly (not via the umbrella `OmiKit.h`), the compiler could not resolve the type → "Expected a type" errors at lines 325 and 329. Fixed: added `#import "Constants.h"` to `OmiClient.h` imports. No API or behavior change.

---

## [1.11.17] - 2026-05-13

### Hardening — Defensive thread registration in `onIncomingCall` Opus reset

- **[HARDENING] Added `[OMIThread ensureThreadRegistered]` guard before OMISIP codec API calls in `onIncomingCall`** (`OMIEndpoint.m`) — Follow-up to 1.11.16. Although `onIncomingCall` runs on the OMISIP worker thread (which OMISIP itself registers), every other call site of `pjsua_codec_get_param` in the codebase (`adjustOpusConfig`, `resetOpusCodecToDefault`, `startWithCompletion`) defensively calls `[OMIThread ensureThreadRegistered]` first. Aligned the 1.11.16 Opus reset block with the rest of the codebase to prevent any edge case where the callback thread descriptor could be invalidated (e.g. after endpoint restart). If thread registration fails, the block logs a warning and skips the reset — call still proceeds normally. No behavior change on the happy path.

---

## [1.11.16] - 2026-05-05

### Bug Fix — Incoming call SDP contains `sprop-maxcapturerate=24000` after app suspension

- **[BUG] Opus codec stuck at 24kHz on incoming call 30+ min after previous bad-MOS call** (`OMIEndpoint.m`) — When a previous call ended with low MOS (MOS < 3), the SDK correctly set `opus_cfg.sample_rate = 24000` for adaptive quality. On call disconnect, `lastMOS` is reset to 0 (`checkNetworkMonitoring`). However, if the user received a new incoming call 30+ minutes later (app suspended by iOS between calls), the OMISIP endpoint lifecycle may have been reset with `endpointAvailable = NO`. In that state, `VoIPPushHandler.establishConnection` skips the 48kHz codec reset (guarded by `endpointAvailable` check) → PJSIP builds the 200 OK SDP with `sprop-maxcapturerate=24000` → PBX may reject or degrade audio quality. Fixed: added an inline Opus reset block at the top of `onIncomingCall`, the guaranteed last checkpoint before `pjsua_call_answer(180)` and `pjsua_call_answer2(200 OK)` generate any SDP. The block only fires when `opus_cfg.sample_rate != 48000` (no-op on correctly configured endpoints). Runs on the OMISIP worker thread — no additional locking required.

---

## [1.11.15] - 2026-05-04

### Bug Fixes — Mute/unmute state desync (4 bugs in `CallKitProviderDelegate.m`, `OMICall.m`, `CallingView.m`)

- **[BUG 1] iOS CallKit double-dispatch causes mute to flip twice → net state unchanged** (`CallKitProviderDelegate.m`) — iOS CallKit is known to dispatch `performSetMutedCallAction:` twice (~2ms apart) for the same `CXSetMutedCallAction`. Without a guard, `toggleMute:` executed twice: first call muted (correct), second call unmuted (wrong) → net result: no change. User had to tap twice to see any effect. Fixed: added idempotent guard `if (call.muted == action.muted) { [action fulfill]; return; }` — second dispatch sees state already matches target and skips immediately.

- **[BUG 2] Duplicate `OMICallMediaStateChangedNotification` per tap** (`CallKitProviderDelegate.m`) — `performSetMutedCallAction:` posted `OMICallMediaStateChangedNotification` after `toggleMute:` returned, but `toggleMute:` already posts the same notification internally on `PJ_SUCCESS`. Any observer received two rapid notifications per tap; if the observer toggles a boolean on each, the second reverts the first → UI shows wrong state. Fixed: removed the redundant `postNotificationName:` call — only `[action fulfill]` remains in the success branch.

- **[BUG 3] Silent early-return guards produce no log** (`OMICall.m`) — Two guards in `toggleMute:` returned `YES` (no error) without calling `pjsua_conf_connect/disconnect`: `callState != Confirmed` and `call_secs < 2`. Caller saw `muteError == nil` and assumed success. Fixed: added `OMILogWarning` to both guards to distinguish "toggled" from "skipped silently" in production logs.

- **[BUG 4] Example app bypasses CallKit for mute + inverted icon logic** (`CallingView.m`) — `btn_Mute_Action:` called `[call toggleMute:nil]` directly, bypassing `OMICallManager.toggleMuteForCall:` → CallKit native UI (lock screen, banner) never received the mute state change → app and CallKit UI diverged. Additionally, a local `_isMuted` boolean was used as UI source of truth instead of `call.muted`, causing state drift after any SDK-internal reset. Icon logic was also inverted: `_isMuted=YES` showed `mic.fill` (normal icon) instead of `mic.slash.fill` (muted icon). Fixed: (1) route through `toggleMuteForCall:` so CallKit stays in sync; (2) subscribe to `OMICallMediaStateChangedNotification` and read `call.muted` as source of truth for UI updates; (3) correct icon mapping (`mic.slash.fill` = muted, `mic.fill` = unmuted); (4) removed unused `_isMuted` local property.

### Bug Fix — `toggleMuteForCall:completion:` must be used instead of `[call toggleMute:]` directly

- **[BUG] Mute bypasses CallKit — lock screen / banner never reflects mute state** (`Example/CallingView.m`) — `btn_Mute_Action:` called `[call toggleMute:nil]` directly, bypassing `OMICallManager.toggleMuteForCall:completion:`. OMISIP conference bridge was correctly muted at the audio level, but CallKit was never notified via `CXSetMutedCallAction`. Result: lock screen mic icon and control center always showed mic active regardless of actual state. UI icon in-app was also managed via a local `_isMuted` boolean (now removed) that drifted from `call.muted` after any SDK-internal state reset. Fixed: route through `toggleMuteForCall:completion:` → `CXSetMutedCallAction` → CallKit → `performSetMutedCallAction:` → SDK posts `OMICallMediaStateChangedNotification` → UI reads `call.muted` as source of truth. This is the **correct integration pattern** all clients must follow.
- 
---

## [1.11.14] - 2026-05-04


### Bug Fixes (CRASH_REPORT v3.4.7 — SDK crashes)

- **[CRASH #1] `pjsip_timer_init_session.cold.2` — 78 crashes / 36 users** (`OMIAccount.m`) — PJSIP session timer initialization asserts an internal invariant in `on_make_call_med_tp_complete` after ICE negotiation completes. Root cause: default `PJSUA_SIP_TIMER_OPTIONAL` causes PJSIP to negotiate Session-Expires with the PBX; timing/state mismatch during ICE completion triggers the assertion. Fixed: set `acc_cfg.use_timer = PJSUA_SIP_TIMER_INACTIVE` — disables session timer negotiation entirely. PBX does not require session refresh; this is safe and correct for all call types.

- **[CRASH #7] `CallIDsManager removeCallIDGenerate:` NSRangeException — 2 crashes / 2 users** (`CallIDsManager.m`) — `callIDsArray` (shared NSMutableArray singleton) mutated concurrently from PJSIP worker thread (`onTxStateChange`) and main thread (CallKit delegate). When `callStateChanged` fires twice in rapid succession (multi-call or re-entry), the second `removeObjectsInArray:` / `objectAtIndex:` hits an empty or mutating array → NSRangeException. Fixed: added `@synchronized(self.callIDsArray)` to all read and write methods in `CallIDsManager`.

- **[BUG] Unmuting mic does not restore audio — remote cannot hear local after unmute** (`OMICall.m`) — Two bugs in `toggleMute:`:

  1. **Uninitialized `status` variable (primary bug):** `__block pj_status_t status` was declared without initialization. When any early-return guard fired (PJSIP not running, call not active, invalid slot), the block returned without assigning `status`. On most devices, the uninitialized stack value happened to be `0` (`PJ_SUCCESS`), so `self.muted = !self.muted` was executed even though no PJSIP call was made — UI showed "mic open" but `pjsua_conf_connect` was never called → remote heard silence. Fixed: initialize `status = PJ_ECANCELLED` so early-return guards never accidentally flip mute state.

  2. **Wrong conf port for video calls (secondary bug):** Code used `callInfo.media[0].stream.aud.conf_slot` for video calls without verifying that `media[0]` is actually an audio stream with `PJSUA_CALL_MEDIA_ACTIVE` status. If audio is on a different media index, `conf_connect/disconnect` targeted the wrong port — PJSIP returned `PJ_SUCCESS` (port existed but was wrong) → `self.muted` flipped but mic state unchanged. Fixed: replaced hardcoded `media[0]` with a loop scanning all `media[]` entries for the first with `type == PJMEDIA_TYPE_AUDIO` and `status == PJSUA_CALL_MEDIA_ACTIVE`. Works correctly for audio-only calls, video calls, and multi-stream configurations.
---

## [1.11.12] - 2026-04-20


### Bug Fix — Multi-call: Active call dropped when second incoming call is cancelled by caller

- **[BUG] Active call (call 1) forced disconnect when incoming call (call 2) is CANCEL'd by caller** (`OMIEndpoint.m`) — `logCallBack` CANCEL/BYE detector runs on the PJSIP transport thread as a deadlock-safe fallback for `onTxStateChange`. It iterates all calls and disconnects **the first non-disconnected call found** — with no knowledge of which call the CANCEL belongs to. With 2 active calls, call 1 (CONFIRMED) is encountered first and incorrectly forced to DISCONNECTED. `onTxStateChange` (which has the correct `call_id`) also handles the CANCEL moments later, but the damage is already done. User-initiated decline via CallKit is unaffected because it routes through `performEndCallAction` with the exact UUID. Fixed: added multi-call guard — if `getAllCalls.count > 1`, skip the logCallBack fallback and let `onTxStateChange` handle it with the correct call_id.


### Crash Fixes (v3.4.6 Production Crashes)

- **[CRASH] `pjsip_timer_init_session.cold.2` — 55 crashes, 27 users** (`sip_timer.c`) — ICE completion callback fires on OMISIP worker thread `pjsua_0` after hangup triggers `pjsip_timer_deinit_module()` → `is_initialized=FALSE`. `pjsip_timer_init_session` asserts `is_initialized` → `abort()` → SIGABRT. Fix already existed in source (`PJ_ASSERT_RETURN` → graceful return) but was in a build not yet deployed. Included in this OMISIP rebuild.

- **[CRASH] `op_disconnect_ports.cold.3` — 1 crash** (`OMIRingback.m`) — `OMIRingback dealloc` called from `onCallState` OMISIP callback (holds PJSUA_LOCK) → `OMICall dealloc` → `self.ringback = nil` → `[OMIThread runSync:]` dispatches to global queue and waits → `pjsua_conf_remove_port` needs PJSUA_LOCK → **deadlock** → timeout → `op_disconnect_ports` assertion → SIGABRT. Fixed: changed `runSync` to `runNonBlock` in `OMIRingback dealloc` — fire-and-forget, never blocks the caller.

- **[CRASH] `cancel_timer.cold.1` — 1 crash** (`pjsua_core.c`) — `pjsua_update_stun_servers(wait=false)` called during cold start (VoIP push) while `pjsua_init`'s own async STUN resolution is still running (`stun_status==PJ_EPENDING`). Both sessions race to `pj_stun_sock_destroy` → `cancel_timer` assertion inside timer heap poll → SIGABRT. Root cause fixed in OMISIP C layer: `pjsua_update_stun_servers` now checks `stun_status==PJ_EPENDING` before calling `resolve_stun_server` — if pending, only updates the server list and returns (the in-flight session will complete naturally). ObjC layer unchanged.

- **[CRASH] `pj_leave_critical_section.cold.1` — 1 crash** (`OMISIPLib.m`) — `startEndpoint` dispatches to `dispatch_get_global_queue` which is a GCD thread not registered with OMISIP. `pjsua_transport_create` internally acquires/releases `pj_mutex` → `pj_mutex_unlock` asserts unregistered thread → SIGABRT. Fixed: added `[OMIThread ensureThreadRegistered]` inside the `dispatch_sync` block before calling `startEndpointWithEndpointConfiguration`.

- **[CRASH] `pjsip_endpt_unregister_module.cold.1` — 2 crashes** — Same root cause as `pj_leave_critical_section`: GCD thread calling OMISIP during endpoint init without thread registration. Covered by the same `ensureThreadRegistered` fix in `OMISIPLib.m`.

- **[CRASH] `pjmedia_vid_stream_pause.cold.1` — 9 crashes** (`OMIVideoCallManager.m`) — `triggerVideoRecoveryAfterMediaError` waits 300ms + 200ms before calling `pjsua_call_set_vid_strm(STOP_TRANSMIT)`. During this 500ms window the call can be hung up, destroying the video stream. `pjmedia_vid_stream_pause` asserts on destroyed stream → SIGABRT. Fix (media-active guard before STOP_TRANSMIT) was already in source but not yet deployed. Included in this build.

- **[CRASH] `objc_release`/`objc_release_x0` EXC_BAD_ACCESS — 4 crashes** (`os_core_unix.c`) — OMISIP worker thread `pjsua_0` exits without `@autoreleasepool` wrapper. Autoreleased ObjC objects accumulate on the thread-local pool. When thread exits, `_pthread_tsd_cleanup` drains the pool but some objects may already be deallocated elsewhere → `objc_release` on dangling pointer → `EXC_BAD_ACCESS (KERN_INVALID_ADDRESS)`. Fixed: wrapped `worker_thread` body in `@autoreleasepool { }` inside `thread_main` in OMISIP C layer (`#ifdef __OBJC__`).

---

## [1.11.11] - 2026-04-13

### Thread Safety

- **Assertion crash: "Calling pjlib from unknown/external thread"** (`OMICall.m`, `OMIEndpoint.m`) — Two SDK functions call OMISIP C API directly without registering the calling thread:
  1. `connectDuration` getter (`OMICall.m`) — calls `pjsua_call_get_info()`. Triggered when client app reads call duration from `DispatchQueue.global()` (SwiftUI `.onChange` after background→foreground).
  2. `resetOpusCodecToDefault` (`OMIEndpoint.m`) — calls `pjsua_codec_get_param()`. Triggered from `NSNotificationCenter` observer on `[NSOperationQueue mainQueue]` during call cleanup (cuộc 1 kết thúc → cleanup → reset codec → assertion → cuộc 2 bị ảnh hưởng).
  
  Fixed: added `[OMIThread ensureThreadRegistered]` at entry of both functions. No-op for already-registered threads.

---

## [1.11.10] - 2026-04-13

### Video Call — Resolution Change Fix (FIX QQ series)

- **[ROOT CAUSE] Remote video permanently lost after resolution change** (`vid_toolbox.m`) — When remote switches resolution (e.g. 240x426 → 360x640), VideoToolbox callback detects the new size but the first decode attempt fails (err:220082, P-frame mismatch). The `FMT_CHANGED` event broadcast was inside the decode-success-only branch, so it **never fired** on decode failure. Result: vid_conf never learned the new resolution → buffer overflow (`supplied=153360, required=345600`) looped forever → VT decode cascade → re-INVITE → OMISIP mutex deadlock → video dead permanently. Fixed: moved `FMT_CHANGED` broadcast outside the success/failure branch — fires regardless of decode result. **(FIX QQ-7)**

- **[BACKUP] Direct port format update on buffer overflow** (`vid_stream.c`) — When `get_frame()` detects buffer overflow, directly update decoder port format from `codec_param->dec_fmt` (already updated by VT callback). This lets vid_conf detect size mismatch via `cmp_size()` and resize buffer even if FMT_CHANGED event is delayed. Belt-and-suspenders for QQ-7. **(FIX QQ-6)**

- **[SAFETY] Block all re-INVITE escalation from decode cascades** (`OMIEndpoint.m`) — Previously, 4 separate code paths could trigger `forceReinviteForGPURecovery`: buffer overflow handler, VT cascade >10s, FIX ZZ Phase 3 (20s), and IFRM cascade. re-INVITE destroys entire media session → SDP renegotiation often causes remote to stop sending video → OMISIP mutex deadlock. All 4 paths now send PLI + reset cascade instead. Only intentional re-INVITE (video bitrate adaptation) remains. **(FIX QQ-5)**

- **[SAFETY] Prevent main thread deadlock from stats timer** (`OMICall.m`) — `calculateStats` and `checkIfAudioPresent` used `[OMIThread runSync:]` (dispatch_sync to global queue). When called from NSTimer on main thread during re-INVITE (OMISIP mutex held), main thread blocked indefinitely → all timers stopped → MOS loop died → no recovery possible. Changed to async `[OMIThread run:]`. **(FIX QQ-3)**

### Diagnostic Logging

- **SDP diagnostic logging in `onCallSdpCreated`** — Logs media direction, port, connection address for both local and remote SDP on every SDP creation (including re-INVITE).
- **Media state diagnostic logging in `onCallMediaState`** — Logs per-media type, status, direction, window ID, and video RTP packet counters (rx/tx) after every media state change.

---

## [1.11.9] - 2026-04-06

### Registration Fix

- **Registration fails with `OMISIP_EINVALIDURI` when UDP IPv4 STUN times out** (`OMIEndpoint.m`) — When STUN server is unreachable on UDP/IPv4 (e.g. blocked port), PJSIP falls back to UDP6 transport and sets `isV6Transport = YES`. TCP4 then creates successfully, but `isV6Transport` stays `YES`. Account Contact URI is built from UDP6 link-local (`fe80::`) instead of TCP4 IPv4 → PJSIP rejects as `Invalid URI (OMISIP_EINVALIDURI)` → registration never sends. Fixed: when TCP4 creates successfully in the has-valid-IPv4 path, reset `isV6Transport = NO` so Contact URI uses correct IPv4 address.

---

## [1.11.8] - 2026-04-06

### Crash Fixes

- **[CRASH A] `endSingleCall` NSRangeException** (`OMICallManager.m`) — `self.calls[0]` was read twice: once at call-site and once inside an async `dispatch_async(main_queue)` completion block. The array can be emptied between the two reads, making the second access out-of-bounds. Fixed: capture strong reference `callToEnd = self.calls[0]` before dispatch, add bounds check (`calls.count == 0`) and nil guard before subscripting.

- **[CRASH B] `getCallIDGenerate:` NSGenericException in CallKit** (`CallIDsManager.m`) — A nil `callUUID` passed to `getCallIDGenerate:` caused the method to return nil. Callers pass this return value directly to `CXEndCallAction` / `CXSetMutedCallAction`; CallKit initializes these actions via `__NSSingleObjectEnumerator init` which throws `NSGenericException` when given nil. Stack: `getCallIDGenerate:` → `callStateChanged:` → `setCallState:` → `decline:` → `provider:performEndCallAction:`. Fixed: nil guard at entry of `getCallIDGenerate:` returns `[NSUUID UUID]` instead of nil. Also fixed `genCallIDGenerate:callName:` with nil guard to prevent storing nil strings in `callIDsArray`, which would corrupt future lookups. Added nil checks for dictionary values inside the lookup loop.

---

## [1.11.7] - 2026-03-31

### Audio Routing

- **Video call forces speaker when Bluetooth/wired headset is connected** (`OMIAudioController.m`, `configureAudioSession`) — `DefaultToSpeaker` + `overrideOutputAudioPort:Speaker` were unconditionally applied to all video calls. Fixed by checking `availableInputs` for `BluetoothHFP` / `HeadsetMic` before applying speaker override. When external audio is detected, both overrides skipped and `overrideNone` set so iOS routes naturally.

- **FIX BT-1: First outgoing video call ignores Bluetooth headset** (`CallKitProviderDelegate.m`, `handleAudioRouteChange:`) — TWS headsets (JBL, AirPods) take 10-16s to reconnect HFP after app launch. `configureAudioSession` runs at call start (~T+0.1s) before HFP is available → speaker forced. When HFP reconnects mid-call, `handleAudioRouteChange` only logged but never reconfigured audio. Fixed: when `NewDeviceAvailable` fires with BT HFP in `availableInputs` and current output is Speaker during active video call, auto-reconfigure audio session to switch to headset.

### Video Recovery

- **FIX A v2: Rapid-fire re-INVITE storm on poor network** (`OMIEndpoint.m`, `onCallMediaState`) — `onCallMediaState` unconditionally reset `_lastForceReinviteTimestamp = 0` after every re-INVITE 200 OK, bypassing the 15s cooldown. On bad network: VT decode cascade → re-INVITE → `onCallMediaState` resets cooldown → another trigger fires immediately → 3 concurrent re-INVITEs in 1.4s → SIP race condition. Fixed with conditional reset: if re-INVITE was sent recently (< 30s), refresh timestamp to `now` (keeps 15s cooldown active); if > 30s or never, reset to 0 (preserves Fix A original intent for cross-call scenarios).

- **FIX BB: Blank remote video after GPU recovery re-INVITE** (`OMIVideoPreviewView.m`, `OMIVideoCallManager.m`, `OMIEndpoint.m`) — `flag=0` re-INVITE keeps same wid + same Metal view pointer. FIX AA hides Metal before re-INVITE, but `hasShownWindow=YES` on `remoteVideoView` never reset → all notification-driven re-show paths skip (same view + `hasShownWindow=YES`) → Metal stays hidden forever. Fixed: at T+2s after re-INVITE, `reshowMetalWindowAfterGPURecovery:` directly resets `hasShownWindow=NO` and calls `showVideoWindowWithId:`, bypassing the notification-driven path. Guards: `isSetup`, `isVideoStarted`, `isRecoveryInProgress`, wid-match prevent stale callbacks.

---

## [1.11.6] - 2026-03-30

### OMISIP Framework Rebuild (sip_timer race fix)

- **[CRASH #3] `pjsip_timer_init_session` abort after ICE completion** (`pjsip/src/pjsip-ua/sip_timer.c:625`) — Race condition between ICE async callback and endpoint shutdown: user hangs up → `pjsip_timer_deinit_module()` sets `is_initialized=FALSE` → ICE timer fires late → `on_make_call_med_tp_complete` → `pjsip_timer_init_session` → `pj_assert(is_initialized)` → **SIGABRT**. Fixed by replacing `pj_assert(is_initialized)` with `PJ_ASSERT_RETURN(is_initialized, PJ_EINVALIDOP)` — converts fatal abort to graceful error return. Caller already handles `status != PJ_SUCCESS` via `goto on_error`. OMISIP framework rebuilt from source; all existing configuration preserved (video 1080p@30fps, VideoToolbox HW H.264, OpenH264, Opus 48kHz, ICE/STUN/TURN, TLS/SRTP, WebRTC AEC).

### Crash Fixes (Crashlytics v3.4.2 — 30-day report)

- **[CRASH #2] `pjmedia_port_destroy` abort on NULL port** (`OMIRingback.m`) — `dealloc` called `pjmedia_port_destroy(NULL)` when `pjmedia_tonegen_create2` failed in `init` (e.g. pool exhaustion). Added NULL guard: early-return if `ringbackPort == NULL`. Also fixed memory leak: port was never destroyed when `conf_remove_port` failed on double-stop — now always destroys port if non-NULL.

- **[CRASH #2] `OMICall` dealloc inside PJSIP C callback** (`OMIEndpoint.m`, `onTxStateChange`) — All 3 `OMICall` lookups inside `onTxStateChange` (CANCEL, BYE, ACK blocks) used `__weak OMICall *call`. ARC could release the call object mid-callback while PJSIP still holds execution. Changed to strong references to defer dealloc past the callback scope.

- **[CRASH #6] `CXCallAction` nil UUID crash** (`OMIEndpoint.m`, `onTxStateChange`) — CANCEL and BYE dispatch blocks captured `call.uuid` lazily inside `dispatch_async`. By the time the block ran on main thread, `__weak call` was already nil. Fixed by capturing UUID into a strong local variable before the `dispatch_async` block, with nil guard inside the block.

- **[CRASH #8] `NSRegularExpression` crash on nil input** (`OMIUtils.m`) — `isPhoneNumber:nil` and `formatPhoneNumber:nil` passed nil to `numberOfMatchesInString:options:range:`, which throws `NSInvalidArgumentException`. Added nil/empty guard at entry of both methods: return `NO`/`@""` immediately.

- **[CRASH #9] `pjsua_conf_connect2` assertion on invalid port** (`OMICall.m`, `toggleMute:`) — Mute triggered on a call that was already ended: `conf_slot` was invalid (≤ 0) but code fell through and called `pjsua_conf_connect`. Added `pjsua_call_is_active` guard at entry, and `return` after `conf_slot <= 0` error log.

- **[CRASH #10] `NSCFString` out-of-bounds in `wasCallMissed:`** (`OMIEndpoint.m`) — `__weak` reference to `OMICall` was released before `getCallerName:` accessed `callerName`, feeding a nil or freed string to regex. Changed to strong reference + nil guard before string operations.

---

## [1.11.5] - 2026-03-27

### Multi-Call Handling (2-layer rejection)

- **Layer 1 — VoIP Push rejection** (`VoIPPushHandler.m`, FIX MULTI-CALL) — When push B arrives while call A is ringing, auto-reject with dummy CallKit report. Fully defensive: `@try/@catch`, nil checks, array copy for mutation safety. Fallback always allows push (never blocks user by mistake).

- **Layer 2 — SIP INVITE rejection** (`OMIEndpoint.m`, FIX MULTI-CALL-2) — When INVITE B arrives on same TCP session (no push), reject with `486 Busy Here` if call A is ringing. Only rejects calls with `callId >= 0` (real INVITE matched) — push placeholders (`callId=-1`) are skipped to avoid rejecting the first call's own INVITE. Re-INVITE for same `call_id` also skipped.

- **Rule**: Call A ringing → reject B (486). Call A confirmed → allow B (CallKit shows both, user decides). No existing call → proceed normally.

### Audio

- **Speaker toggle no longer kills call** (`OMIEndpoint.m`) — AUDIO-STORM threshold increased from 30→60, window decreased from 2.0s→0.5s. Speaker switch causes ~30 underflows in 0.3s (below new threshold). Real network death causes 100+ underflows (still detected). No grace period needed — pure threshold adjustment.

### Diagnostic Logging

- **Multi-call diagnostic in performEndCallAction** (`CallKitProviderDelegate.m`) — When ending a call with multiple calls active, logs all remaining calls (uuid, state, phone, callId) + auto-uploads log file. Helps diagnose "decline call 2 kills call 1" reports from customers.

- **OMICloseCall diagnostic** (`OmiClient.m`) — Warning log when `closeAllCalls` runs with >1 active call. Helps trace unexpected multi-call teardown.

- **Endpoint init tracking** (`OMIEndpoint.m`) — Logs endpoint creation with call count context (appendLog, no upload). Helps trace rapid endpoint restart cycles seen in customer logs.

### Call Handling

- **haveAnotherCall skip disconnected/disconnecting** (`OmiClient.m`) — `getNewestCall` check now allows new calls when existing call is already `disconnected` or `disconnecting` (OMISIP cleanup delay). Previously the most common customer complaint — user couldn't redial after call ended.

- **Zombie call cleanup** (`OmiClient.m`, FIX STUCK-1/STUCK-2) — Outgoing calls stuck >60s in EARLY/CALLING/CONNECTING state are force-removed. Endpoint with stuck calls >90s are cleaned in `isSafeToRemoveSipEndpoint`. Prevents permanent "haveAnotherCall" block requiring app restart.

- **haveAnotherCall diagnostic logging** (`OmiClient.m`) — All 3 exit paths (double-tap, existing call, waitForDisconnect fail) now log full context: SIP user, endpoint state, all active calls with uuid/state/phone/createDate. Auto-uploads log file for server-side analysis. Search `[HaveAnotherCall]` in logs.

### Sample App

- **CallingView timer fix** (`ViewController.m`) — Outgoing: reuse existing CallingView at CONFIRMED instead of creating new one. Incoming: start timer in present completion block. Timer now counts correctly for both directions.

---

## [1.11.4] - 2026-03-23

### Multi-Call Support

- **New API: `endCallWithUUID:`** — End a specific call by UUID. Safe for multi-call scenarios: decline call 2 without affecting call 1.

- **New API: `endCall:andAnswerCall:`** — End current call and answer incoming call with 500ms OMISIP cleanup delay. For "End & Answer" flow when user on call 1 wants to pick up call 2.

- **New API: `getAllActiveCalls`** — Returns array of all active calls (uuid, state, phone, incoming, isVideo, isOnHold) for multi-call UI display.

- **Multi-call diagnostic logging** (`CallKitProviderDelegate.m`) — When ending a call with other calls active, logs all call states before and 1s after action. POST-CHECK verifies surviving call is still alive. Writes to LogFileManager for server upload.

- **`OMICloseCall` warning log** (`OmiClient.m`) — Logs warning with full call list when `OMICloseCall` is called with multiple active calls. Helps diagnose "decline call 2 kills call 1" customer reports.

### Call Handling

- **`haveAnotherCall` diagnostic in log file** (`OmiClient.m`) — `logHaveAnotherCallDiagnostic` now writes to `LogFileManager.appendLog` before upload. Previously diagnostic only went to CocoaLumberjack console — invisible in customer-uploaded log files.

- **`haveAnotherCall` disconnected/disconnecting fix** (`OmiClient.m`) — `startCall` no longer rejects new calls when existing call is in `disconnected` or `disconnecting` state. OMISIP cleanup delay caused false "haveAnotherCall" when user called immediately after previous call ended.

### Audio

- **AUDIO-STORM speaker toggle fix** (`OMIEndpoint.m`) — Threshold increased from 30→60, window decreased from 2s→0.5s. Speaker switch causes ~30 audio underflows in 0.3s which false-triggered call termination. Real network death (100+ underflows) still detected.

### ICE/STUN Configuration

- **STUN/TURN provider visibility** (`OmiClient.m`) — `applyDynamicConfiguration` now logs matched STUN/TURN servers from API provider. Previously only proxy was logged, STUN/TURN was silently cached without visibility.

### Sample App

- **CallingView timer fix** (`ViewController.m`) — Outgoing: reuses existing CallingView on CONFIRMED instead of creating duplicate. Incoming: starts timer in present completion block since CONFIRMED notification fires before CallingView exists.

---

## [1.11.3] - 2026-03-19

### Crash Fixes (Crashlytics top crashes — ~503 crashes eliminated)

- **NSRangeException crash** (`OMIEndpoint.h`, Crash #2/#7/#8 — 255 crashes) — `OMIEndpointStateString` macro had 3 elements but enum had 4 (`OMIEndpointClosing`). `objectAtIndex:3` on 3-element array → crash. Fixed: added `"OMIEndpointClosing"` + safe bounds check returns `"Unknown"` for any future out-of-range values.

- **EXC_BAD_ACCESS pjmedia_codec_mgr_enum_codecs** (`OMIEndpoint.m`, `OMICallStats.m`, Crash #3 — 72 crashes) — `pjsua_enum_codecs()` called with NULL codec_mgr during VoIP push cold start. 4 call sites missing NULL guard (1 already had it). Fixed: added `pjsua_get_pjmedia_endpt()` + `pjmedia_endpt_get_codec_mgr()` NULL check before every `pjsua_enum_codecs` call.

- **PushKit VoIP kill by iOS** (`VoIPPushHandler.m`, Crash #4 — 85 crashes) — Duplicate VoIP push detection (FIX PUSH-1) called `completion()` without `reportNewIncomingCall` → iOS killed app. Fixed: duplicate push path now calls `reportAndEndDummyCallWithCompletion` to satisfy PushKit requirement.

- **pjsip_timer_init_session crash** (`OMICallManager.m`, Crash #5 — 91 crashes) — `startCallToNumberNoReg` created OMISIP session while endpoint transitioning to Closing state → session pool corrupt → crash. Fixed: added `pjsua_get_state() != PJSUA_STATE_RUNNING` guard before call creation.

### Call Handling

- **OMIHaveAnotherCall false positive** (`OmiClient.m`) — `getNewestCall != nil` rejected new calls even when existing call was already `disconnected`/`disconnecting` (OMISIP cleanup delay). Most common customer complaint. Fixed: added `callState` check — only reject if existing call is truly active (not disconnected/disconnecting).

- **OMIHaveAnotherCall diagnostic logging** (`OmiClient.m`) — All 3 HaveAnotherCall exit paths now log full context (SIP user, endpoint state, all active calls with uuid/state/phone/createDate) and auto-upload log file. Search `[HaveAnotherCall]` on server to diagnose.

### Audio

- **AUDIO-STORM speaker toggle fix** (`OMIEndpoint.m`) — Toggle speaker caused ~30 audio underflows in 0.3s → AUDIO-STORM detector killed the call. Fixed: increased threshold from 30→60 and decreased window from 2s→0.5s. Speaker switch (~30 underflows) stays below threshold, real network death (100+ underflows) still detected.

### Sample App

- **CallingView timer not starting** (`ViewController.m`) — Outgoing call: CallingView presented at CALLING state, then CONFIRMED created a NEW CallingView → timer reset to 0. Fixed: CONFIRMED reuses existing CallingView, only updates `callUUID`. Incoming call: CallingView presented AT CONFIRMED → missed CONFIRMED notification. Fixed: `startCallTimer` called in present completion block.

---

## [1.11.2] - 2026-03-18

### Video Call Stability (OMISIP Metal Renderer)

- **CADisplayLink renderer replaces performSelectorOnMainThread** (`metal_dev.m`) — Metal rendering no longer competes with SwiftUI/RN/Flutter for main thread time. Frames render at display vsync via dedicated CADisplayLink, bypassing main thread entirely. Video stable 5+ minutes on SwiftUI client (was 5-8 seconds before).

- **CADisplayLink auto pause/resume on background/foreground** (`metal_dev.m`) — Prevents iOS GPU penalty box when app enters background. CADisplayLink pauses automatically via `UIApplicationDidEnterBackgroundNotification`, resumes on `UIApplicationWillEnterForegroundNotification`.

- **A/V sync threshold relaxed for VoIP** (`vid_stream.c`) — Changed sync threshold from 0ms to -100ms and MAX_SKIP_MS from 0 to 33ms (1 frame). VoIP doesn't need perfect lip-sync; showing every frame with slight delay is better than dropping frames for sync accuracy. Reduces video stutter.

### Video Recovery

- **PJ_EIGNORED codec filter** (`OMIEndpoint.m`, Fix JJ-11) — PJ_EIGNORED counter now distinguishes `vid_conf.c` Metal errors (need recovery) from `vid_toolbox.m` codec errors (harmless). Previously codec unpacketize errors false-triggered Metal recovery → re-INVITE → destroyed stable video.

- **QQ-3 grace period increased to 2000ms** (`OMIVideoPreviewView.m`) — After FORMAT_CHANGE, Metal needs up to 1.5s to stabilize. Previous 500ms grace was too short → PJ_EIGNORED during stabilization triggered recovery → GPU Timeout.

- **Foreground recovery: PLI + show Metal** (`OMIVideoPreviewView.m`, Fix BG-8) — After background→foreground, SDK sends 2 PLIs (0ms + 500ms) and ensures Metal window visible. No hide, no loading, no re-INVITE. VT decoder gets fresh IDR frame and resumes in ~1s. Watchdog handles dead decoder case (5s fallback).

- **Background Metal guard** (`OMIVideoPreviewView.m`, Fix BG-6) — `safeShowVideoWindow` and FIX AAA timer now check `UIApplicationState` before enabling Metal. Prevents catastrophic GPU penalty when FMCH timer fires during background transition.

- **Timestamp reset on foreground** (`OMIVideoPreviewView.m`, Fix BG-1) — Reset `lastSuccessfulRenderTimestamp` and `lastFrameTimestamp` in `appWillEnterForeground`. Prevents watchdog FIX-OO false positive (stale timestamp → loading shown over working video).

- **Timestamp init on executeShowVideoWindow** (`OMIVideoPreviewView.m`, Fix BG-7) — Initialize frame tracking timestamps when Metal window first shown. After cleanup+setup recovery, new view had timestamp=0 → watchdog false positive after 14s.

### Call Handling

- **Duplicate VoIP push guard** (`VoIPPushHandler.m`, Fix PUSH-1) — iOS can deliver same VoIP push 2+ times within milliseconds. Second push destroyed endpoint from first push → call died on accept. Now detects duplicate `callId` via `CallIDsManager` and skips.

### Performance

- **Production readiness optimizations** (`OMIVideoPreviewView.m`, `OMIVideoCallManager.m`) — Static variable converted to instance property for per-view debounce (C1), `dispatch_sync` replaced with `dispatch_async` for `presentsWithTransaction` (C2), strong self replaced with weak in cleanup timer (C3), 64 high-frequency log statements downgraded from INFO to DEBUG (H1).

- **Double-dispatch fix in handleMetalStreamRestarted** (`OMIVideoPreviewView.m`, Fix DD-1) — `forceHideLoadingIndicator` called directly instead of nested in `dispatch_async(main_queue)`. Reduces loading hide from 2 runloop cycles to 1.

- **Safety prepareForVideoDisplay fallback** (`OMIVideoCallManager.m`, Fix DD-2) — 1.5s delayed `prepareForVideoDisplay` call from `setupWithRemoteView` as safety net when `viewDidAppear` doesn't fire promptly (navigation push stalls during background→foreground).

---

## [1.11.0] - 2026-03-15

### Fixed

- **App freeze (deadlock) after FORMAT_CHANGE during video call** — ABBA deadlock between OMISIP decode thread (holding stream mutex, waiting for PJSUA_LOCK) and PLI retry thread (holding PJSUA_LOCK, waiting for stream mutex). `onCallMediaEvent` FMCH callback called `pjsua_call_get_info()` directly on decode thread → deadlock → app completely unresponsive.

  **Fix II** (`OMIEndpoint.m`): Capture event data (`size`, `call_id`, `med_idx`) by value before async dispatch, then wrap all FMCH processing in `[OMIThread run:^{...}]` to execute on GCD queue with OMISIP thread registration instead of on the decode thread holding stream mutex.

- **EXC_BAD_ACCESS crash after ~30s in video call** — `attemptViewSwapRecovery` called from `handlePJIgnoredBurstDetected` on GCD background thread created UIView and accessed `self.remoteContainerView.bounds` off main thread → crash at `objc_msgSend`.

  **Fix JJ-1** (`OMIVideoCallManager.m`): Wrapped UIView creation in `dispatch_sync(dispatch_get_main_queue(), ^{...})` with `[NSThread isMainThread]` guard.

- **Outgoing video call: local camera shows briefly then goes blank until CONFIRMED** — `startLocalVideoImmediately` starts camera at call initiation (`isLocalVideoInitComplete=YES`). `prepareForVideoDisplay` fires during EARLY state → after 100ms delay calls `createInternalVideoViews` → destroys localVideoView with running camera → blank screen until CONFIRMED state recreates views.

  **Fix KK** (`OMIVideoCallManager.m`): In `prepareForVideoDisplay`, skip `createInternalVideoViews` if `isLocalVideoInitComplete == YES` — both remote and local views already exist with camera running.

---

## [1.10.38] - 2026-03-15

### Fixed

- **Incoming video call: screen freezes permanently after answer** — Race condition in `handlePJIgnoredBurstDetected` re-setting `hasMetalDrawableError=YES` during the Metal stream restart stabilization window after FMCH, permanently blocking `hideLoadingIndicator`.

  **Root cause chain** (Fix QQ-3, `OMIVideoPreviewView.m`):
  1. VT decode cascade (15 errors / 0.5s) fires → `handleH264DecodeErrorBurst` (FIX PP) sets `hasMetalDrawableError=YES` + schedules 5000ms Metal recovery
  2. FMCH (format change 1920x1080→640x480) fires ~1.6s later → `handleMetalStreamRestarted` clears `hasMetalDrawableError=NO` + increments `keyframeRetryGeneration` (cancels 5000ms block) + schedules `dispatch_async(main_queue, ^{ hideLoadingIndicator })`
  3. Metal stream physically restarts immediately ("Starting Metal video stream gen=1")
  4. Within the ~100-200ms stabilization window before drawable pool is fully initialized, OMISIP delivers frames → PJ_EIGNORED burst fires
  5. `handlePJIgnoredBurstDetected` sets `hasMetalDrawableError=YES` AGAIN
  6. `dispatch_async(main_queue, ^{ hideLoadingIndicator })` from step 2 arrives, sees `hasMetalDrawableError=YES` → BLOCKED → loading spinner stuck FOREVER → user sees frozen screen

  **Fix**: Added 500ms grace period in `handlePJIgnoredBurstDetected` using existing `lastMetalStreamRestartTimestamp` property (already set in `handleMetalStreamRestarted`). PJ_EIGNORED during this window is expected (same pattern as existing camera switch guard FIX W1). After 500ms, drawable pool is fully initialized and genuine burst detection resumes normally.

---

## [1.10.37] - 2026-03-12

### Fixed

- **Outgoing video CONFIRMED state: app frozen 4.6s, video never shows** — Two-stage deadlock in `executeShowVideoWindow:` (`OMIVideoPreviewView.m`):

  **Stage 1 (Fix D)**: `[OMIThread runSync:]` → `dispatch_sync(GLOBAL_DEFAULT)` on main thread + `createViewForVideoLocalAsync` on `GLOBAL_HIGH` holding PJSUA_LOCK during camera init → 3-party deadlock. `hasShownWindow` never set → video never shown. Fixed by replacing `dispatch_sync` with `dispatch_async(GLOBAL_HIGH)`.

  **Stage 2 (Fix E)**: After Fix D, `pjsua_call_get_stream_stat` was still called on the main thread (lines 1281-1290) for packet baseline initialization. This call acquires PJSUA_LOCK → blocked main thread for 4.6s while `createViewForVideoLocalAsync` (camera restart at CONFIRMED) held the lock. Main thread frozen → `dispatch_async(GLOBAL_HIGH)` for `pjsua_vid_win_set_show` never queued → `dispatch_after` keyframe requests never fired → video never shown for the duration of the log. Fixed by moving `pjsua_call_get_stream_stat` inside the `dispatch_async(GLOBAL_HIGH)` block so the main thread is NEVER blocked on PJSUA_LOCK.

---

## [1.10.36] - 2026-03-12

### Fixed

- **Outgoing video call takes 10s+ to connect, freezes at 20s** — Three compounding bugs caused the delay and freeze:

  1. **Fix A — Premature video start at EARLY (183) state** (`OMIVideoCallManager.m`): `onCallMediaState` fired `OMIVideoRemoteReady` during 183 ringing (remote doesn't send video until `CONFIRMED`). SDK attempted to show Metal window → no frames for ~5s → 5s watchdog timer fired → re-INVITE skipped (EARLY state) → wasted 5s. Fixed by detecting outgoing+EARLY state in `handleVideoNotification:` and deferring video start to `CONFIRMED`. `pendingWindowId` stores the wid; `handleCallStateChanged` triggers `startVideoPreviewWithRetry` when CONFIRMED fires.

  2. **Fix B — New Metal views stuck with wid=-1 after CONFIRMED** (`OMIVideoCallManager.m`, `OMICall.m`): At `CONFIRMED`, `SampleVideoCallViewController` pushed → `createInternalVideoViews` destroyed old Metal views and created fresh ones. `mediaStateChanged` fired again with same wid=1 → `videoReadyNotificationPosted` flag blocked the notification → new Metal views never received their wid → black screen forever. Fixed by calling `resetVideoReadyNotificationState` on the active `OMICall` inside `createInternalVideoViews`, allowing the next `mediaStateChanged` to re-post `OMIVideoRemoteReady` to the fresh views.

  3. **Fix C — IFRM cascade fires force re-INVITE on working video** (`OMIEndpoint.m`): After ~15s of IFRM (keyframe-missing) events (normal during PLI/keyframe request cycles), `forceReinviteForGPURecovery` was called unconditionally, destroying ALL media (audio+video) and causing 5-10s freeze + audio underflow storms. Fixed by checking `checkIsVideoReceivingFrames` before escalating: if video frames are flowing normally → reset IFRM cascade tracking (no re-INVITE); if video is genuinely not flowing → escalate as before.

- **Declining call B (CallingView) causes broken state when call A is active** — CallingView was presented at `OMICallStateIncoming` (before CallKit answer). When user declined via CallingView while call A active, old CallingView not dismissed cleanly. Fixed by moving CallingView presentation to `OMICallStateConfirmed` only (after actual answer). Added dismiss-existing-CallingView guard before presenting new one (Example/ViewController.m)

### Added

- **`OMICallWaitingForEndpoint` status** — New `OMIStartCallStatus` enum value sent as intermediate callback when `startCall` is waiting for endpoint teardown. Completion block fires twice: first `OMICallWaitingForEndpoint` (client shows loading), then final status (success/fail). Sent from `startCall2` and `handleExistingEndpoint` when detecting `OMIEndpointClosing` state (OMICall.h, OmiClient.m)

---

## [1.10.35] - 2026-03-10

### Fixed

- **Rapid repeated `startCall` creates duplicate calls** — Added static `_isStartingCall` guard at `startCall:` entry to prevent concurrent call setups. When client calls `startCall` multiple times rapidly, only the first invocation proceeds; subsequent calls receive `OMIHaveAnotherCall` immediately. Guard is reset via `wrappedCompletion` in `makeCall` (covers all exit paths: success, 403, fail, register fail). Additional resets in `handleCallSetupForNumber` (disconnect fail), `startCall2` (max retry). 30-second safety timeout auto-resets the flag if stuck due to missed edge case (OmiClient.m)

- **Call immediately after hangup causes 3-5s silent freeze** — When endpoint is mid-destroy (`OMIEndpointClosing`) after previous call ended, `startOmiService` kicked off async config that raced with the ongoing destroy. Now `startCall2` detects `OMIEndpointClosing` and skips `startOmiService`, going directly to `handleEndpointNotAvailable` which properly waits for destroy completion before retrying (OmiClient.m)

- **Declining incoming call B kills audio of active call A** — `performEndCallAction` called `deactivateSoundDevice` unconditionally for every end call action. `pjsua_set_no_snd_dev()` is GLOBAL — it closes the single shared audio device for all OMISIP calls. When user declines call B while call A is active, this killed call A's audio immediately. Fixed by checking if other active calls exist before deactivating; skips `deactivateSoundDevice` when other calls are still running (CallKitProviderDelegate.m). Secondary fix: `setCallState` Disconnected handler now uses account-agnostic `getAllCalls` check alongside `activeCallsForAccount` to prevent false-empty from account mismatch triggering redundant audio deactivation (OMICall.m)

- **End call A + accept call B → audio lost on call B** — CallKit transition fires `AVAudioSessionInterruptionTypeBegan` temporarily. `audioInterruption:` unconditionally called `deactivateSoundDevice` → posted `OMIAudioControllerAudioInterrupted` → `OMICall.audioInterruption:` called `toggleHold` → re-INVITE with sendonly SDP → call B permanently on HOLD. Fixed by adding active-calls guard: when `InterruptionTypeBegan` fires and active calls exist, skip `deactivateSoundDevice` and do NOT post the interrupted notification (OMIAudioController.m)

- **Decline call B kills active call A — spam check targets wrong call** — `startCheckSpamCalls` was a GLOBAL check without per-call targeting. VoIP Push for Call B starts spam timer → user declines Call B → Call B removed → 2s timer fires → finds 1 remaining call (Call A) + empty `stateSignalSwitchBoard` → ends Call A. Fixed by adding `forCallUUID:` parameter binding spam check to the specific VoIP push call UUID. If target call no longer exists when timer fires, spam check exits early (OMICallManager.m, OMICallManager.h, VoIPPushHandler.m)

### Added

- **`OMICallWaitingForEndpoint` status** — New `OMIStartCallStatus` enum value sent as intermediate callback when `startCall` is waiting for endpoint teardown. Completion block fires twice: first `OMICallWaitingForEndpoint` (client shows loading), then final status (success/fail). Sent from `startCall2` and `handleExistingEndpoint` when detecting `OMIEndpointClosing` state (OMICall.h, OmiClient.m)

---

## [1.10.34] - 2026-03-05

### Fixed

- **Outgoing call disconnects immediately when remote answers** — Audio underflow storm detector (Fix N) was false-triggering on ringback teardown at `CONFIRMED` state. When the remote party answers, OMISIP disconnects the ringback tone port (`Conf disconnect: 1 -x- 0`) causing a brief `playdbuf/capdbuf` underflow burst (~30 underflows in 0.4s) — a normal, self-resolving audio glitch. This burst incorrectly matched the TCP RST storm threshold (30 underflows in 2s), causing `CXEndCallAction` to fire at `call_secs=0` and disconnect the call. Fixed by adding a 3-second suppression window after call enters `CONFIRMED`: underflow bursts within 3s of `CONFIRMED` are discarded and the counter reset. Real TCP RST storms (which occur after the call has been running for several seconds) are unaffected. Uses a file-scope `_lastCallConfirmedTimestamp` static (ARM64 atomic double) set in `onCallState` — safe to read from the audio thread without ObjC object access (OMIEndpoint.m)

---

## [1.10.33] - 2026-03-04

### Added

- **DNS pre-warm for TURN/STUN servers** — Added `+prewarmDNSForHosts:` class method on `OMIEndpoint` that runs `getaddrinfo` on a HIGH priority background thread to warm the OS DNS cache before OMISIP needs to resolve TURN/STUN hostnames. Called automatically in `createAccountWithSipUser:` with the actual dynamic STUN/TURN servers from the account configuration (vary per country/network). Eliminates TURN DNS cold-start delay of 5+ seconds that caused `PJ_ETIMEDOUT` on first outgoing call after a cold app launch (OMIEndpoint.m, OMIEndpoint.h, OMISIPLib.m)

### Fixed

- **`logoutWithCompletion:` always returns YES** — HTTP device deregister request is best-effort cleanup. Local SIP session is always cleared regardless of HTTP result. Returning `NO` on HTTP failure caused callers to incorrectly believe logout failed and block re-login. Completion now always called with `YES` (OmiClient.m)

---

## [1.10.32] - 2026-03-04

### Added

- **`logoutWithCompletion:` method** — Added async logout with completion callback so app can call login immediately after logout without arbitrary delay. HTTP deregister request runs on background queue; completion is always called on main thread with `success=YES/NO`. Original `logout` method preserved for backward compatibility (OmiClient.m, OmiClient.h)

### Changed

- `logout` now internally delegates to `logoutWithCompletion:nil` — identical behavior, no breaking change

---

## [1.10.31] - 2026-03-03

### Added

- **Network check before startCall (fast-fail)** — Added `isNetworkAvailable` class method (singleton Reachability) to check network before attempting SIP registration. `startCall:` and `startCallWithUuid:` now return `OMINoNetwork` immediately (<1ms) when device has no connection, instead of waiting 10-32s for SIP registration timeout. New `OMINoNetwork` status added to `OMIStartCallStatus` enum (OmiClient.m, OmiClient.h, OMICall.h)

### Changed

- `OMIStartCallStatus` enum — Added `OMINoNetwork` value for explicit no-network error detection

---

## [1.10.29] - 2026-03-02

### Critical Crash Fixes (Firebase Crashlytics)

- **P0: Speaker button causes call disconnect on iOS 18** — `OMIAudioController.setOutput:` called `setCategory:PlayAndRecord mode:VoiceChat` (missing Bluetooth options, wrong mode for video) + `setActive:YES` (conflicts with CallKit audio session ownership). iOS 18 enforces strict CallKit → audio interruption → `deactivateSoundDevice` → call disconnect. Fixed by removing `setCategory` and `setActive:YES`, keeping only `overrideOutputAudioPort:` for speaker toggle. Bluetooth path uses `setPreferredInput:` separately (OMIAudioController.m)
- **P0: pjmedia_codec_mgr_enum_codecs crash (17 crashes, 14 users)** — `pjmedia_codec_mgr` NULL during VoIP push cold start. `@try-@catch` cannot catch C-level EXC_BAD_ACCESS. Single 100ms delay insufficient. Fixed by: (1) NULL check `pjsua_get_pjmedia_endpt()` and `pjmedia_endpt_get_codec_mgr()` before `pjsua_enum_codecs`; (2) Retry mechanism `updateAudioCodecsWithRetry:` with delays 200ms→500ms→1000ms replacing single dispatch_after (OMIEndpoint.m)
- **P0: PushKit kills app — "never posted incoming call" (14 crashes, 7 users)** — iOS requires `reportNewIncomingCall` for EVERY VoIP push. Multiple early-return paths (callId nil, UUID invalid, virtual push, provider nil) called `completion()` without reporting CallKit → iOS kills app. Fixed by adding `reportAndEndDummyCallWithCompletion:` — reports dummy incoming call then immediately ends it. All early-return paths in `VoIPPushHandler.handle` and `PushKitManager.didReceiveIncomingPush` now call this method (VoIPPushHandler.m, VoIPPushHandler.h, PushKitManager.m)

### Changed

- `updateAudioCodecs` return type changed from `void` to `BOOL` (returns NO if codec manager not ready)
- Added `updateAudioCodecsWithRetry:` method with escalating delays for cold start reliability
- Exposed `reportAndEndDummyCallWithCompletion:` as public class method on VoIPPushHandler

---

## [1.10.27] - 2026-02-25

### Video Call - Critical Fixes

- **Critical: VideoToolbox H.264 decode failures causing 43s video lag** - Old code assigned Level 3.0 profile (`42001e`) for portrait videos (width < 1280), but 480x854 = 409,920 pixels exceeds Level 3.0 max (345,600) → VideoToolbox rejected ALL frames → 435 decode failures. Fixed by always using Level 4.0 (`420028`) profile which handles all resolutions up to 2M pixels. Also removed `decoderSizeChanged` condition that triggered mid-call decoder changes causing Metal stream restart and GPU Timeout (OMIEndpoint.m)
- **Critical: Incoming video call loading forever** - `reinviteWithVideoIfCalling` had wrong guard using `isVideoActive` instead of `checkIsVideoReceivingFrames`. `isVideoActive=YES` only means OMISIP opened media channel, NOT that frames are flowing (TURN CreatePermission can lag 2s+). Fixed by removing `isVideoActive` guard and relying solely on `checkIsVideoReceivingFrames` (real Metal frame count). Added 5s fallback timer after video window shown to force re-INVITE if no frames received (OMIEndpoint.m, OMIVideoCallManager.m)
- **Critical: onCallState CONFIRMED not fired after ACK** - OMISIP fires `on_tsx_state(CONFIRMED)` when UAS receives ACK but does NOT fire `on_call_state(CONFIRMED)`. This caused remote video to stay on loading forever because `reinviteWithVideoIfCalling` was never triggered. Fixed by detecting UAS INVITE CONFIRMED in `on_tsx_state` callback and manually calling `callStateChanged:` (OMIEndpoint.m, OMIVideoCallManager.m)
- **Critical: PJ_ETOOBIG (70017) → no video both sides on App→Web calls** - `reinviteWithVideoIfCalling` used `pjsua_call_update()` with `PJSUA_CALL_UPDATE_VIA` flag → triggered `OMISIP_CALL_REINIT_MEDIA` → destroyed all media BEFORE SDP generation → SDP with ICE candidates exceeded `OMISIP_MAX_PKT_LEN=4000` → PJ_ETOOBIG → media permanently lost. Fixed by: (1) Removing `pjsua_call_update()` entirely, using only `pjsua_call_reinvite2()` with flag=0; (2) Increasing outgoing call CONFIRMED delay from 2s to 5s; (3) Adding `OMISIP_MAX_PKT_LEN=8000` to config_site.h (OMIEndpoint.m, OMIVideoCallManager.m, config_site.h)
- **Critical: vid_conf buffer overflow → outgoing video loading** - OMISIP vid_conf.c internally resizes decode buffer on FMT_CHANGED (1504x1504 → 480x360 → buffer shrinks to 259,200). When remote changes to 640x480, VideoToolbox needs 460,800 bytes → overflow. Fixed by detecting "not enough buffer" log message immediately and triggering `reinviteWithVideoIfCalling` with 8s cooldown (OMIEndpoint.m)
- **Critical: VT-DECODE-ERROR cascade → 29s frozen video on outgoing calls** - 4th `onCallMediaState` (FreeSWITCH ICE renegotiation) triggered Metal addPresentedHandler errors → VT session malfunction (-12909) → cascade. Metal recovery hid/showed window creating 23s "lull" where no errors fired → normal escalation check missed it. Fixed by adding guaranteed 8s dispatch_after timer from cascade START. Also: reset `_lastForceReinviteTimestamp` in `onCallMediaState`, reduced reinvite cooldown from 30s to 15s with deferred retry, and added `isVTDecodeCascadeActive` method to prevent false RTCP-based cascade resolution (OMIEndpoint.m, OMIVideoPreviewView.m)
- **Critical: Video freeze + app unresponsive after 15s (infinite re-INVITE loop)** - Level 5.1 decoder (2912x2912 Metal port) + FMT_CHANGED resize corruption + no cooldown caused infinite loop: re-INVITE → Level 5.1 → FMT_CHANGED → corruption → 8s timer → re-INVITE → repeat. Fixed by: (1) Changed decoder from Level 5.1 to Level 4.2 (~1500x1500 Metal port); (2) Reset cascade state in FMT_CHANGED handler; (3) Reduced max hard recovery attempts to 2 with 15s cooldown; (4) Always recreate Metal views during GPU recovery to prevent corrupted CAMetalLayer reuse (OMIEndpoint.m, OMIVideoCallManager.m, OMIVideoPreviewView.m)
- **Critical: Transient VT -12909 triggers unnecessary re-INVITE → video lost + app freeze** - Single transient VT decode error (1-frame corrupt packet) triggered immediate re-INVITE → REINIT_MEDIA destroyed ALL media → ICE UPDATE → TCP RST → audio underflow storm → app freeze. Fixed by adding transient error gate: check `checkIsVideoReceivingFrames` first — if video IS receiving → send PLI burst instead of re-INVITE → wait 3s → check if cascade resolved. Only escalate to re-INVITE if cascade persists (OMIVideoPreviewView.m)
- **Critical: GPU Timeout during PLI recovery wait** - Metal window stayed active during PLI recovery → OMISIP kept sending frames to corrupted Metal port → 350+ GPU Timeout errors in 5s → GPU entered "penalty box" → ALL Metal rendering rejected 30s+. Fixed by hiding Metal window immediately when entering PLI recovery (`pjsua_vid_win_set_show(PJ_FALSE)`) → stops frame delivery → no GPU commands → no GPU Timeout (OMIVideoPreviewView.m)
- **Critical: SIP UPDATE → remote video disappears after ~1 minute** - Remote server sends SIP UPDATE with SDP renegotiation → OMISIP destroys old video stream → creates new stream with SAME window ID (wid=1) but NEW Metal UIView. Old guard `lastVideoWindowId != videoWindowId` → FALSE → notification skipped → new UIView never added to view hierarchy. Fixed by comparing OMISIP render view pointer (`pjsua_vid_win_get_info` → `wi.hwnd.info.ios.window`) instead of window ID. New `lastVideoRenderViewPtr` property detects stream recreation even when wid is unchanged (OMICall.m)
- **Critical: Background→Foreground video failure (intermittent)** - 4 compounding bugs during background→foreground transition: (1) `forceReinviteForGPURecovery` dispatch_after on main queue never fires when main queue blocked → moved to global queue; (2) cooldown timestamp set before dispatch_after (never fires = cooldown blocks all retries 15s) → moved inside block; (3) stale `lastVideoWidth` on singleton across endpoint recreations → reset on startup; (4) `lastSuccessfulRenderTimestamp` guard 2.0s too generous for background→foreground → reduced to 0.5s (OMIEndpoint.m, OMIVideoPreviewView.m)
- **Metal drawable error detection** - Metal "addPresentedHandler" errors go to stderr directly, not through OMISIP logCallBack → detection never fired. Fixed by piggybacking Metal recovery on H264 decode error burst notification (always co-occur) instead of relying on log detection (OMIVideoPreviewView.m)

### Audio Call - Critical Fixes

- **Critical: Audio underflow storm → app freeze, can't end call** - TCP RST kills SIP transport → audio device enters infinite underflow loop (50+ underflow messages in 30ms) → floods logCallBack → blocks OMISIP thread → app unresponsive. Fixed by: (1) Early return in logCallBack with static storm detection flag (skip ALL underflow messages once detected); (2) Count rapid underflow messages (threshold=30 in 2s) → force CallKit CXEndCallAction (works without OMISIP mutex) (OMIEndpoint.m)
- **Critical: Hangup deadlock → app freeze + infinite audio loop** - Cascading PJSUA_LOCK deadlock: internal thread holds lock → `pjsua_call_hangup` blocks → `deactivateSoundDevice` blocks → `dispatch_after(100ms) removeCall` on main thread → `destroyEndpoint` → main thread blocked → UI freeze. Fixed by: (1) Removed `dispatch_after removeCall` from CallKitProviderDelegate; (2) Rewritten hangup to be fully async (no semaphore wait); (3) Emergency AVAudioSession deactivation on hangup failure; (4) 5s safety timeout with forced cleanup; (5) Removed synchronous `toggleMute:` from postCallCleanup (CallKitProviderDelegate.m, OMICall.m)
- **Critical: EXC_BAD_ACCESS in handle_incoming_sip_message** - `rdata->msg_info.msg_buf` is a `char*` pointer that gets corrupted during OMISIP internal processing (ICE/TURN init + 100 Trying). `stringWithUTF8String:` tries to read from corrupted address → EXC_BAD_ACCESS (Mach exception, cannot be caught by @try-@catch). Fixed by using `rdata->pkt_info.packet` (fixed `char[]` array embedded in rdata struct) with bounds-safe `initWithBytes:length:encoding:` (OMIEndpoint.m)
- **Critical: Spam check kills answered call ("call failed" on accept from background)** - Root cause chain: (1) OMISIP reuses rdata buffer during INVITE processing → `pkt_info.packet` overwritten by 401 REGISTER response; (2) `handle_incoming_sip_message` reads REGISTER instead of INVITE → `stateSignalSwitchBoard` not set; (3) spam check timer (2s) finds empty `stateSignalSwitchBoard` → sends CXEndCallAction; (4) `performEndCallAction` calls `decline:` on already-answered call (Connecting state). Fixed by: (1) Setting `stateSignalSwitchBoard = @"INVITE\r"` directly in `onIncomingCall` (always INVITE); (2) Changed decline condition to only decline in Early state (pre-answer), Connecting/Confirmed must use hangup; (3) Added logging for rdata corruption detection (OMIEndpoint.m, CallKitProviderDelegate.m)

### Video Quality Improvements

- **Remote video artifacts "hột mè sọc sọc" (macroblocking)** - Encoder bitrate was too low (600 Kbps for 480x640@20fps = 0.098 bits/pixel). Doubled bitrate for ALL MOS tiers: MOS>4.0: 1200/1500 Kbps, MOS>3.5: 900/1200 Kbps, MOS>3.0: 600/800 Kbps, MOS>2.0: 400/600 Kbps, MOS<2.0: 300/400 Kbps. Also removed per-MOS encoder profile overrides that broke Chrome compatibility (OMIEndpoint.m)

### Changed

- **VideoToolbox Hardware Codec (H.264 HW acceleration)** - Rebuilt OmiSIP with `PJMEDIA_HAS_VID_TOOLBOX_CODEC=1`. VideoToolbox "H264/98" (PT RSV1) now available alongside OpenH264 "H264/97" in SDP, with priority=230. Reduces encode/decode latency from ~100-280ms (OpenH264 software) to ~10-30ms (VideoToolbox hardware) (OmiSIP framework, config_site.h)
- **Video glass-to-glass latency reduction (~150-400ms improvement)** - (1) Disabled OMISIP video stream rate control (`PJMEDIA_VID_STREAM_RC_NONE`) → frames sent immediately after encode (saves 50-100ms); (2) Reduced audio jitter buffer from 150ms to 60ms (`jb_init=20, jb_min_pre=20, jb_max_pre=40, jb_max=60`) → saves ~90ms A/V sync; (3) VideoToolbox HW codec → saves ~100-250ms codec latency (config_site.h, OMIEndpoint.m)
- **OMISIP max packet length** - Increased `OMISIP_MAX_PKT_LEN` from 4000 to 8000 bytes to accommodate re-INVITE SDP with ICE candidates (config_site.h)
- **Decoder profile standardization** - Always use Level 4.2 (`42002a`) for decoder instead of dynamic Level 3.0/3.1/5.1 which caused various issues (OMIEndpoint.m)
- **Example app video call improvements** - Updated SampleVideoCallViewController with improved video UI handling (SampleVideoCallViewController.m, ViewController.m)

---

## [1.10.24] - 2026-02-10

### Security
- **Disabled sensitive API body logging** in `sendAgentCustomerRequest` (OmiClient.m) and `HttpRequest.m` to prevent credential exposure in logs

### Fixed
- **Critical: NSRangeException crash in lookupAccount** - Fixed thread safety issue where OMISIP thread reads `accounts` array while main thread deallocates via `removeAccount:`. Applied atomic property + NSLock + copy-inside-lock pattern (OMIEndpoint.m)
- **Critical: NSRangeException crash in callWithCallId** - Fixed same thread safety pattern in OMICallManager for `calls` array during concurrent access from OMISIP and main threads (OMICallManager.m)
- **Critical: EXC_BAD_ACCESS crash in getAllCalls** - Fixed use-after-free crash when iterating call list during CANCEL/BYE handling. Method now returns copy instead of direct reference to prevent deallocation race condition (OMICallManager.m)
- **Critical: EXC_BAD_ACCESS in CANCEL/BYE handlers** - Added @try-@catch protection and property copying in logCallBack dispatch blocks to prevent crashes when call objects are deallocated during iteration (OMIEndpoint.m)
- **Critical: pjmedia_codec_mgr_enum_codecs crash** - Fixed race condition when enumerating codecs before OMISIP codec manager fully initialized. Added 300ms delay, retry logic with exponential backoff, and NULL checks (OMIEndpoint.m)
- **Critical: PushKit NSInternalInconsistencyException** - Fixed app termination due to unhandled exceptions in VoIP push handler. Wrapped async SIP/Audio setup in @try-@catch-@finally to prevent PushKit 20s timeout kill (VoIPPushHandler.m)
- **Property update order in OMICall.updateCallInfo** - Reordered property updates to set `callState` LAST, preventing notification observers from receiving stale `lastStatus`/`lastStatusText` values (OMICall.m)
- **OMICall dealloc notification timing** - Fixed strong reference cycles preventing timely deallocation. Enhanced dealloc method to cleanup ALL timers, notification observers, audio players, and ringback objects. Timers and observers hold strong references to self preventing ARC deallocation (OMICall.m:443-490)
- **Double removeCall cleanup pattern** - Removed redundant dispatch_after block in setCallState:Disconnected that caused double cleanup attempts. removeCall is now handled exclusively by OMICallManager.callStateChanged observer, enabling immediate deallocation after call ends (OMICall.m:584-595)
- **audioCheckTimer strong reference cycle** - Fixed missing audioCheckTimer invalidation in setCallState:Disconnected. Timer holds strong reference to self (target:self), creating circular reference that prevented call object deallocation. Now invalidates BOTH startCallCheckTimer and audioCheckTimer (OMICall.m:555-563)
- **Notification capture in dispatch_async blocks** - Fixed Example app ViewController capturing notification object in dispatch_async block. Extract call and callState BEFORE dispatch_async to prevent notification userInfo from holding strong reference to call object, enabling immediate deallocation (ViewController.m:367-373)
- **refreshMiddlewareRegistration validation** - Added proper validation to only call API when user is logged in with Agent/Customer flow. Fixed stale session data causing API errors on app startup (OmiClient.m)
- **UUID validation in refreshMiddlewareRegistration** - Made UUID optional (not required for refresh API) to fix false-positive validation failures
- **Critical: Background crash when declining call before INVITE** - Fixed assertion failure `pjsua_call_answer2` when user declines incoming call (or remote cancels) before SIP INVITE arrives. Added callId validation in `decline:`, `declineWithBusyHere:`, and `dropCall:` methods to handle VoIP push scenario where call object exists but SIP session hasn't started yet (OMICall.m:2275-2400)
- **Critical: pj_thread_this assertion crash in ensureThreadRegistered** - Fixed chicken-and-egg problem where `pj_thread_is_registered()` (a OMISIP API) was called from unregistered thread, causing assertion failure. Now checks custom tracking dictionary FIRST before calling OMISIP API to verify registration status. This prevents crash when remote CANCEL arrives and triggers audio deactivation from main thread (OMIThread.m:118-150)
- **Critical: pj_thread_register EINVAL error (status 120022)** - Fixed error when thread is already registered with OMISIP but not in tracking dictionary (occurs after endpoint destroy/recreate cycle). Status 120022 (EINVAL) is now treated as success and thread is added to tracking. This prevents "Could not create OMISIP thread" errors during endpoint restart (OMIThread.m:173-195)
- **Critical: Group lock assertion crash in onIncomingCall (immediate background crash)** - Fixed crash when incoming VoIP call arrives in background. Root cause: `handle_incoming_sip_message()` called synchronously within `onIncomingCall` callback (holding group lock) contains `dispatch_async` for notification posting (line 4104-4114). This creates race condition with OMISIP group lock owner thread → assertion failure `glock->owner == pj_thread_this()` in `grp_lock_unset_owner_thread`. Crash occurs immediately after UUID extraction, before 100 response is sent. Fixed by: (1) Removing `dispatch_async` from `handle_incoming_sip_message` and posting notification synchronously (fast operation, no async needed); (2) Dispatching answer 180 to main queue OUTSIDE callback context; (3) Wrapping entire `onIncomingCall` in @try-@catch-@finally for graceful exception handling (OMIEndpoint.m:4095-4114, 4310-4618)
- **Critical: pj_thread_this crash in destroyEndpointInstanceWithCompletion** - Fixed crash when destroying endpoint with unregistered thread. Root cause: `pjsua_acc_set_registration(i, PJ_FALSE)` called BEFORE thread registration (line 1132), causing OMISIP logging to crash with "Calling pjlib from unknown/external thread". Thread registration was placed AFTER OMISIP API calls (line 1164). Fixed by moving `[OMIThread ensureThreadRegistered]` BEFORE any OMISIP API calls (OMIEndpoint.m:1125)

### Changed
- **Call end status in state change notification** - Added `lastStatus` (OMINotificationEndCauseKey) and `lastStatusText` to OMICallStateChangedNotification userInfo when callState = Disconnected, so apps can get call end reason immediately without waiting for dealloc (OMICall.m:596-610)
- Added `lastStatusText` to OMICallDeallocNotification userInfo dictionary for better call end status tracking
- Added comprehensive logging for call state changes and dealloc events in ViewController for debugging
- Improved error logging with status code descriptions (Busy, Declined, etc.)
- Example app now logs call end status immediately from OMICallStateChangedNotification (ViewController.m:417-431)

### Documentation
- Created comprehensive crash analysis documentation in `/plans/crash-analysis/`
- Updated MEMORY.md with critical learnings about thread safety, property update order, and dealloc timing

---

## [Legacy Changes]
1. Move all  ``` #import <pjsua.h> ``` from .h files to .m files.

2. Update VSLCall class, hidden functions with ```pjsua_call_info``` structure.

move functions below

```objective-c

- (void)callStateChanged:(pjsua_call_info)callInfo;

- (void)mediaStateChanged:(pjsua_call_info)callInfo;

```

to ``` VSLCall+Private.h ``` file

3. ```VSLEndPoint.h```

change ```pj_pool_t *``` to ```void *```, it will auto cast back in .m files, no need to public it.

4. Move headers into PublicHeader folder. Hide other internal headers.

```cpp
CallKitProviderDelegate.h
Constants.h
OmiClient.h
PjSipVideo.h
PjSipVideoViewManager.h
SipInvite.h
VSLAccount.h
VSLAccountConfiguration.h
VSLAudioCodecs.h
VSLAudioController.h
VSLCall.h
VSLCallManager.h
VSLCallStats.h
VSLCodecConfiguration.h
VSLEndpoint.h
VSLEndpointConfiguration.h
VSLIceConfiguration.h
VSLIpChangeConfiguration.h
VSLLogging.h
VSLNetworkMonitor.h
VSLOpusConfiguration.h
VSLRingback.h
VSLRingtone.h
VSLStunConfiguration.h
VSLTransportConfiguration.h
VSLTurnConfiguration.h
VSLVideoCodecs.h
VialerSIPLib.h
VialerUtils.h
```
