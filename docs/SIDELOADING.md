# Installing test builds on your iPhone with Sideloadly (Windows)

Use this until the Apple Developer Program ($99/yr) is paid. After that,
TestFlight replaces it.

## What it is
Apple only lets an iPhone install apps that are **signed** (stamped by an Apple
ID that Apple trusts). The cloud build (GitHub Actions) produces an **unsigned**
`.ipa` file, which is the iPhone app package. **Sideloadly** is a Windows program
that signs that `.ipa` with your Apple ID and installs it on your iPhone over USB
or Wi-Fi.

## One-time setup

1. **Install Apple's iTunes and iCloud for Windows: the versions from Apple's
   website, NOT the Microsoft Store versions.** Sideloadly needs them to talk to
   the iPhone. If you already have the Microsoft Store versions, uninstall them
   first. Sideloadly's site links to the correct downloads.
2. **Download Sideloadly** from its official site only: https://sideloadly.io
   (skip lookalike download sites). Install and open it.
3. **Connect the iPhone by USB** and tap **Trust This Computer** on the phone.
4. **Apple ID:** a free Apple ID works. Sideloadly signs in to Apple with it to
   create the signing certificate. You can use your normal Apple ID or a
   separate free one made just for testing. A separate one keeps the risk away
   from your main account.

## Installing a build

1. In GitHub: **Actions → ios-ipa → Run workflow**. When it finishes, download
   the `.ipa` from the run's **Artifacts** (it comes zipped, so unzip it).
2. In Sideloadly: choose the `.ipa`, select your iPhone, enter your Apple ID,
   then click **Start**.
3. **First time only, on the iPhone:**
   - **Settings → General → VPN & Device Management** → tap your Apple ID →
     **Trust**.
   - **Settings → Privacy & Security → Developer Mode** → turn on → restart
     the phone, and confirm when it asks. If the option doesn't show, try
     opening the app once and it appears.
4. Open **Utility** from the home screen.

## Limits with a free Apple ID
- The app **stops opening after 7 days**. Re-install the same or a newer
  `.ipa` with Sideloadly to reset the clock. **Your data stays**, because
  re-installing over the top keeps it. Deleting the app deletes its data.
- At most **3 sideloaded apps** at a time.
- **No iCloud sync.** Widgets may or may not work. Phase 0 checks this.
- Optional: turn on Wi-Fi sync in iTunes (device → Summary → "Sync with this
  iPhone over Wi-Fi") so Sideloadly can reach the phone without the cable.
