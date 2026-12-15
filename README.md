# Cleaning Receipt iOS App — MD Shaikh Siddique

Complete SwiftUI iOS 17+ receipt generator & emailer (plus an offline-capable iPhone Home Screen Web App) tailored to **MD Shaikh Siddique — Domestic Cleaning Assistance Services (ABN 37 289 792 110)**.

---

## Option 1: Install Native iOS `.ipa` via iTunes + Sideloadly (Windows)

### A. Generate `CleaningReceiptApp.ipa` on GitHub (Free, No Mac Needed)
1. Go to [https://github.com/new](https://github.com/new) and create a new **empty** repository (for example, `cleaning-receipt-app`). Leave **"Add a README"** unchecked.
2. Open PowerShell in this folder and run:
   ```powershell
   .\publish-to-github.ps1
   ```
   Paste your new GitHub repository URL when prompted.
3. Your browser will open the **Actions** tab on GitHub. Wait ~2 minutes for **"Build iOS IPA & Deploy iPhone PWA"** to turn green, then download **`CleaningReceiptApp.ipa`** from the **Releases** page (or workflow Artifacts).

### B. Install onto Your iPhone Using iTunes + Sideloadly
1. Make sure **iTunes** and **iCloud** (the direct Apple Win32 installers, *not* the Microsoft Store versions) are installed on Windows so the Apple USB drivers are active.
2. Plug your iPhone into your PC via USB, open **iTunes**, unlock your iPhone, and tap **Trust This Computer**.
3. Download and open **Sideloadly** ([https://sideloadly.io](https://sideloadly.io)):
   - Drag **`CleaningReceiptApp.ipa`** into Sideloadly.
   - Confirm your iPhone is selected under **iDevice**.
   - Enter your Apple ID and click **Start**.
4. On your iPhone:
   - Open **Settings → General → VPN & Device Management** → tap your Apple ID → tap **Trust**.
   - Open **Settings → Privacy & Security → Developer Mode** → toggle **ON** and restart when prompted.

---

## Option 2: Install Never-Expiring iPhone Web App (No 7-Day Renewal)

1. In your GitHub repository, open **Settings → Pages** → under **Build and deployment**, set **Source** to **GitHub Actions** (or **Deploy from a branch → `main` → `/docs`**).
2. Open your published GitHub Pages URL in **Safari** on your iPhone.
3. Tap **Share (`↑`) → Add to Home Screen → Add**.
4. Launch **Receipts** full-screen from your iPhone Home Screen anytime—even offline!
