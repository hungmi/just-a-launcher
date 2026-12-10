# just-a-launcher

**最小的 Android TV 首頁：只列出 app，閒置 0% CPU、39MB 記憶體，沒有廣告。**

一個 GridView 列出所有 TV app（`LEANBACK_LAUNCHER`），沒有動畫、桌布、推薦列、常駐服務。
原本是給 BenQ GV01 投影機（Android TV 14、2GB RAM）做的，任何 Android TV / Google TV 都能用。

![just-a-launcher 首頁](docs/screenshot.png)

## 跟其他首頁比

BenQ GV01 投影機（MediaTek MT9632，4 核 A53 1.55GHz，2GB RAM，Android TV 14）閒置 5 分鐘平均：

| 閒置 | Google TV 首頁 | Google TV 僅限應用程式模式 | Projectivy Launcher* | just-a-launcher |
|---|---|---|---|---|
| 記憶體（PSS，含副程序與 swap） | 183MB | 175–190MB | 78MB | 39MB |
| 首頁程序 CPU（佔一核） | 43% | 39% | 6% | 0% |
| 畫面合成 surfaceflinger（佔一核） | 32% | 32% | 1.7% | 0% |
| **全機 CPU（四核）** | **37%** | **34%** | 13% | **12%** |
| 每秒重畫 | 60 | 60 | 0 | 0 |
| 廣告 | 有 | 頂部整頁輪播還在 | 無 | 無 |

\* 已在 Projectivy 設定中關掉動態桌布和聚焦動畫；預設設定下每秒重畫 60 次。

全機的 12% 是投影機自己的背景程式，換哪個首頁都省不掉。為什麼 Google TV 首頁慢、怎麼量，見[量測細節](#量測細節)。

## 操作

D-pad 移動、OK 開 app、HOME 回首頁。「設定」用系統設定 app 那格（齒輪）。

長按 OK 會在該格上方跳出純圖示選單（左右切換、OK 執行、返回關閉）：

![長按純圖示選單](docs/screenshot-menu.png)

- **移動（四向箭頭，預設選中）**：該格變半透明，用方向鍵移到想要的位置，按 OK 或返回放下。每格都能移，順序會記住；之後新裝的 app 排在最後
- **應用程式資訊（ⓘ）**：直接開啟該 app 的系統資訊頁（強制停止、清除快取、解除安裝等）；輸入端那格沒有此選項
- **隱藏（斜線眼睛）**：把這格從首頁隱藏，方便收掉移不掉的廠商預裝 app（至少保留一格，不會全部藏光）
- **顯示已隱藏（張開眼睛）**：目前有隱藏的 app 時才會出現。進入後只列出被隱藏的 app（半透明、右上角有斜線眼睛提示），按 OK 立即恢復顯示，按返回或 HOME 離開

![已隱藏的 app 列表](docs/screenshot-hidden.png)

**輸入端（HDMI 插頭圖示）**：預設排在最後，打開 Google TV 內建的輸入端選單（HDMI 1 / HDMI 2 / …），與遙控器的訊號源鍵相同。裝置沒有內建此選單（`com.google.android.tv.inputplayer`）就不會出現這格。

## 需求

- **電視**：Android TV / Google TV，Android 5.0 以上（設定 → 關於 → Android 版本）
- **操作裝置**：一台電腦（macOS / Linux / Windows），或一支 Android 手機 / 平板（裝 [Termux](https://github.com/termux/termux-app/releases)）
- **開啟偵錯**：電視開開發人員選項 →「網路偵錯」，或 Android 11+ 的「無線偵錯」（配對碼模式）
- **同一區網**：電腦 / 手機和電視連同一個 Wi-Fi / 區網（訪客網路通常會隔離裝置，不行）

## 安裝

APK 在 [Releases](https://github.com/hungmi/just-a-launcher/releases/latest)（固定連結：`https://github.com/hungmi/just-a-launcher/releases/latest/download/just-a-launcher.apk`）。

### 用腳本裝（推薦，macOS / Linux / Android Termux）

```bash
curl -LO https://github.com/hungmi/just-a-launcher/releases/latest/download/install.sh && bash install.sh
```

`install.sh` 會自動找電視、連線、安裝並設為首頁；每一步都會先確認，直接按 Enter 就是「是」。
只做三件事：`adb install`、`set-home-activity`，以及（Google TV 機型）停用原本首頁的兩個套件，不移除系統 app、不 root。

- **電腦**（macOS / Linux）：需有 `adb` 與 `curl`，缺的話腳本會提示安裝方式。Windows 請見下方「手動安裝」
- **Android 手機 / 平板**：裝 [Termux](https://github.com/termux/termux-app/releases)（GitHub 或 F-Droid 版，Play 商店版已停更），貼上上面那行即可；缺 `adb` 腳本會自動幫你裝
- **首次連線**：電視會跳「允許 USB 偵錯嗎？」，用遙控器選「一律允許」
- **只有「無線偵錯」的機型**（Chromecast、Google TV Streamer 等）：區網掃不到，照腳本提示選配對模式、輸入畫面上的配對碼與 port 即可
- **升級**：再跑一次同一行指令原地覆蓋（設定與排序會保留）
- **還原**：`bash install.sh --restore`

### 讓 AI agent 幫你裝

想讓 Claude Code 之類能操作終端機的 agent 代勞，貼給它：

```text
幫我下載並照這個腳本幫電視裝上 just-a-launcher：
https://github.com/hungmi/just-a-launcher/releases/latest/download/install.sh
如果終端支援互動就執行 bash install.sh，不支援互動輸入就讀腳本內容照步驟拆開執行。每一步先用白話解釋並問我確認再做。
```

<details>
<summary>手動安裝（Windows，或想知道腳本做了什麼）</summary>

1. **連線**（無線偵錯機型先 `pair` 一次，且 `connect` 要帶無線偵錯頁面上的 port）：
   ```bash
   adb pair <電視 IP>:<配對 port> <配對碼>   # 只有無線偵錯機型需要，配對一次就好
   adb connect <電視 IP>                     # 無線偵錯機型改用 <電視 IP>:<無線偵錯 port>
   ```
2. **記下原本的首頁**（還原用）：
   ```bash
   adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME
   ```
   看 `priority=` 數字最大的那筆。Google TV 機型是 `com.google.android.apps.tv.launcherx/.home.HomeActivity`（`setupwraith` 是設定精靈、`FallbackHome` 是系統備用，都不是）。
3. **安裝並設為首頁**（Android TV 沒有「選預設首頁」的介面，必須用指令）：
   ```bash
   adb install -r just-a-launcher.apk
   adb shell cmd package set-home-activity --user 0 tw.hungmi.justalauncher/.MainActivity
   ```
4. **確認是否生效**：
   ```bash
   adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
   ```
   印出 `tw.hungmi.justalauncher/.MainActivity` → **完成**。
   如果仍印出 `com.google.android.apps.tv.launcherx/...`（BenQ GV01、小米盒子 S 2 代、Chromecast with Google TV 等 Google TV 機型會這樣），繼續第 5 步。
5. **停用原本的首頁**（Google TV 兩個都要停：只停第一個會被 `setupwraith` 攔成黑畫面；每停一個 adb 會斷線需重連）：
   ```bash
   adb shell pm disable-user --user 0 com.google.android.apps.tv.launcherx
   adb connect <電視 IP>
   adb shell pm disable-user --user 0 com.google.android.tungsten.setupwraith
   adb connect <電視 IP>
   ```
   非 Google TV 機型則換成第 2 步查到的原首頁套件名。
6. 再跑一次第 4 步確認印出 `tw.hungmi.justalauncher/.MainActivity` 即完成。

</details>

## 還原 / 移除

用腳本裝的，跑這行會自動重新啟用原首頁、設回預設首頁並移除 `just-a-launcher`：

```bash
bash install.sh --restore
```

<details>
<summary>手動還原與移除（adb）</summary>

若安裝時有停用 Google TV 套件，先重新啟用（每啟用一個 adb 會斷線，重連即可；無線偵錯機型記得帶 port）：

```bash
adb shell pm enable --user 0 com.google.android.apps.tv.launcherx
adb connect <電視 IP>
adb shell pm enable --user 0 com.google.android.tungsten.setupwraith
adb connect <電視 IP>
```

接著設回原本的首頁並移除 `just-a-launcher`（**務必先還原首頁再移除**，否則按 HOME 會黑畫面）：

```bash
adb shell cmd package set-home-activity --user 0 <原本的 launcher>/<activity>
adb uninstall tw.hungmi.justalauncher
```

忘記原本的首頁可用 `adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME` 查詢（Google TV 為 `com.google.android.apps.tv.launcherx/.home.HomeActivity`）。

</details>

> 沒有 adb 時，可在「設定 → 應用程式 → 查看所有應用程式 → 顯示系統應用程式」重新啟用並打開原本的首頁，但 Android TV 沒有設定預設首頁的介面，要讓 HOME 鍵切回原本的首頁或移除 `just-a-launcher` 仍需透過 adb。

## 使用限制

- **切換、還原首頁都要 adb**：Android TV 沒有「選預設首頁」的介面
- **其他 launcher 與 app 列表裡看不到它**（系統設定裡歸在系統應用程式）：刻意不加 app 入口，避免自己出現在自己的首頁上
- **Google TV 機型停用了 `setupwraith`**：之後要新增 Google 帳號或 Play 商店要求重新登入時，先執行 `adb shell pm enable --user 0 com.google.android.tungsten.setupwraith`，完成後再停用
- **畫面零文字**（含輸入端圖示與長按選單）：測試機上只要畫出一個字，字型檔、排版庫與字元貼圖快取就會多 ~8MB；零文字是 39MB 的前提
- **主要在 Google TV 機型測過**（BenQ GV01 等）：其他 Android TV 若 `set-home-activity` 直接生效即可使用，否則需照手動步驟停用原首頁套件
- **刻意保持極簡**：只提供排順序、隱藏 app、開應用程式資訊，不打算加入桌布、狀態列、客製圖示等功能

## 量測細節

先清掉背景 app、按 HOME、焦點移到 app 格子，遙控器不碰，等 1 分鐘後連量 5 個 60 秒取平均。
Google TV 帳戶的「自動播放影片」是關的（預設開）。

Google TV 首頁閒置時每秒重畫 60 次，也就是螢幕每次更新都重畫，焦點移到哪都一樣。首頁加畫面合成
佔掉四分之三核，整台機器閒置就有近四成在忙。遙控器按鍵、影片解碼都跟它搶，這是「慢」的主因。
「僅限應用程式模式」（設定 → 帳戶和設定檔 → 帳戶）拿掉推薦列和預覽影片，但記憶體沒有穩定變少
（剛啟動 190MB、從一般模式切過去 175MB），頂部輪播廣告還在，焦點在 app 格子時光圈照樣每秒重畫 60 次，
CPU 幾乎沒變。

Projectivy 關掉動態桌布和聚焦動畫後畫面不重畫，但主執行緒每秒仍被叫醒 80 次，所以還有 6% CPU。
全機 12% 的底是 ueventd、kworker 等投影機背景程式。

RAM 的影響是非線性的。2GB 的裝置扣掉系統後可用的只有三、四百 MB，首頁少佔 140MB，
Netflix、YouTube 就能同時留在記憶體，切換 1 秒而不是被殺掉後冷啟動 10 秒。
同樣的 140MB 在 8GB 的電視上幾乎沒感覺。

<details>
<summary>量測指令</summary>

```bash
adb shell am kill-all                                                # 先清背景 app
adb shell top -b -d 60 -n 2 -m 10                                    # 看第二段：程序 % 佔一核，第一行總量（核心數 × 100%）扣掉 idle 是全機
adb shell dumpsys gfxinfo <套件> | grep -E '^Uptime|Total frames'     # 量兩次：幀差 ÷ Uptime 差（毫秒）× 1000 = 每秒重畫
adb shell dumpsys meminfo --package <套件> | grep 'TOTAL PSS'         # --package 才含副程序，多行要加總；TOTAL PSS 已含 swap
```

不要用 `dumpsys cpuinfo`：它每 5 分鐘才更新一次，連查會拿到同一組舊數字，還可能把你按遙控器那幾秒算進去。

</details>

完整流程、切換首頁的指令和量測腳本在 [bench/](bench/README.md)。

## 技術架構

單一 Activity，約 400 行 Kotlin，APK 不到 50KB，不依賴其他 APK，不宣告任何權限。minSdk 21（Android 5.0）、targetSdk 34。

## 自己編（fork 才需要）

GitHub Actions（`.github/workflows/build.yml`）：push 到 `main` 或手動觸發會編出 artifact，推 `v*` tag 會建 Release 並附上 `just-a-launcher.apk`。
需要在 repo secrets 放自己的簽名金鑰：`KEYSTORE_B64`（PKCS12 檔 base64）、`KEYSTORE_PASSWORD`，alias `just-a-launcher`。沒有 Android SDK 也能直接用這條路編。

## License

[MIT License](LICENSE)。非 Google、BenQ 官方產品，與其無合作關係。
