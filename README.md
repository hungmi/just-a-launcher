# just-a-launcher

**最小的 Android TV 首頁：只列出 app，閒置 0% CPU、39MB 記憶體，沒有廣告。**

一個 GridView 列出所有 TV app（LEANBACK_LAUNCHER），沒有動畫、桌布、推薦列、常駐服務。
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

## 需求

- Android TV / Google TV，Android 5.0 以上（設定 → 關於 → Android 版本）。不符的裝置安裝時會直接被拒
- 一台電腦，或一支 Android 手機 / 平板（用 Termux）
- 電視開啟開發人員選項 →「網路偵錯」；只有「無線偵錯」的電視（Android 11+ 部分機型）也可以，腳本會帶你用配對碼配對
- 電腦 / 手機和電視連同一個 Wi-Fi / 區網（訪客網路通常會隔離裝置，不行）

## 安裝

APK 在 [Releases](https://github.com/hungmi/just-a-launcher/releases/latest)，固定網址
`https://github.com/hungmi/just-a-launcher/releases/latest/download/just-a-launcher.apk`。

### 用腳本裝（電腦或 Android 手機）

```
curl -LO https://github.com/hungmi/just-a-launcher/releases/latest/download/install.sh && bash install.sh
```

`install.sh` 會自己找電視、連線、安裝、設為首頁。每一步先問你，直接按 Enter 就是「是」。
只做三件事：`adb install`、`set-home-activity`、Google TV 機型停用 launcherx 與 setupwraith，
不會移除系統 app、不 root。

- **電腦**（macOS / Linux）：要先有 adb 和 curl，缺的話腳本會告訴你怎麼裝。Windows 沒有 bash，走下面手動步驟
- **Android 手機 / 平板**：裝 [Termux](https://github.com/termux/termux-app/releases)（GitHub 或 F-Droid 版，
  Play 商店那個已停更），開起來貼上面那行。缺 adb 會問你要不要裝，Enter 就好，約 1–2 分鐘
- 電視會跳「允許 USB 偵錯嗎？」，用遙控器選「一律允許」。不小心按到取消，回來按 Enter 會再跳一次
- 腳本會列出 adb 已連著的裝置和區網掃到的電視：Enter = 第 1 台，打編號選別台，都不是就按 n 改手動輸入 IP 或配對
- 電視只有「無線偵錯」、沒有「網路偵錯」（Chromecast、Google TV Streamer 等）：清單裡沒有它就按 n → 選 2，
  照電視畫面打三組數字（配對視窗的 IP:port、6 位數配對碼、無線偵錯頁面的 port）。配對只要一次；port 每次重開
  無線偵錯都會變，之後升級或還原時按 n → 選 1，打無線偵錯頁面上的 IP:port 就好
- 升級：再跑一次同一行，`adb install -r` 會原地換新版
- 還原：`bash install.sh --restore`

### 讓 AI agent 幫你裝

想讓 Claude Code 之類能跑終端機的 agent 代勞，貼給它：

```
幫我執行 curl -LO https://github.com/hungmi/just-a-launcher/releases/latest/download/install.sh && bash install.sh
每一步用白話解釋你在做什麼，腳本問的問題先問我再回答。
```

### 手動安裝（Windows，或想知道腳本做了什麼）

1. 連線。只有「無線偵錯」的電視要先配對：點「使用配對碼配對裝置」，用視窗上的 IP:port 和配對碼跑第一行，
   再用無線偵錯頁面上的 IP:port（另一個 port）connect
   ```
   adb pair <電視 IP>:<配對 port> <配對碼>     # 只有無線偵錯的電視才需要，配對一次就好
   adb connect <電視 IP>                        # 無線偵錯的電視要帶 port：adb connect <電視 IP>:<無線偵錯 port>
   ```
2. 記下原本的首頁，還原要用
   ```
   adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME
   ```
   會列出好幾個，看 `priority=` 數字最大的那個才是現在的首頁。Google TV 機型是
   `com.google.android.apps.tv.launcherx/.home.HomeActivity`（priority=2）；`setupwraith` 是設定精靈、
   `FallbackHome` 是系統備用，都不是。
3. 安裝、設為首頁。電視沒有「選預設首頁」的 UI，一定要用第二行那個指令
   ```
   adb install -r just-a-launcher.apk
   adb shell cmd package set-home-activity --user 0 tw.hungmi.justalauncher/.MainActivity
   ```
4. 確認
   ```
   adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
   ```
   印出 `tw.hungmi.justalauncher/.MainActivity` → **完成**，按 HOME 就是新首頁，下面不用做。
   印出別的 → 繼續。Google TV 機型（BenQ GV01、小米盒子 S 2 代、Chromecast with Google TV…）
   一定會印 `com.google.android.apps.tv.launcherx/...`，set-home-activity 對它沒用。
5. 停用原本的首頁。**兩個都要停**：只停第一個，HOME 會被設定精靈（setupwraith）攔成黑畫面，
   看起來像遙控器壞了。每停一個 adb 會斷線，重連（無線偵錯的電視 connect 要帶 port）
   ```
   adb shell pm disable-user --user 0 com.google.android.apps.tv.launcherx
   adb connect <電視 IP>
   adb shell pm disable-user --user 0 com.google.android.tungsten.setupwraith
   adb connect <電視 IP>
   ```
   第 2 步列出的不是 Google TV 的話沒測過，把這兩個套件換成第 2 步列出的那個。
6. 再跑一次第 4 步的指令，印出 `tw.hungmi.justalauncher/.MainActivity` 就完成。

## 操作

D-pad 移動、OK 開 app、HOME 回首頁。「設定」用系統設定 app 那格（齒輪）。

長按 OK 會在那格上方跳出純圖示選單（左右切換、OK 執行、返回關閉）：

![長按純圖示選單](docs/screenshot-menu.png)

- **移動（四向箭頭，預設選中）**：那格變半透明，用方向鍵移到想要的位置，按 OK 或返回放下。每格都能移，順序會記住；之後新裝的 app 排在最後
- **應用程式資訊（ⓘ）**：直接打開該 app 的系統資訊頁（強制停止、清除快取、解除安裝等）；輸入端那格沒有此選項
- **隱藏（斜線眼睛）**：把這格從首頁藏起來，方便收掉移不掉的廠商預裝 app（至少會保留一格，避免首頁全空）
- **顯示已隱藏（張開眼睛）**：目前有隱藏的 app 時才會出現。進入後只列出被隱藏的 app（半透明、右上角有斜線眼睛提示），按 OK 立即取消隱藏，按返回或 HOME 離開

![已隱藏的 app 列表](docs/screenshot-hidden.png)

最後一格（HDMI 插頭圖示）打開 Google TV 內建的輸入端選單（HDMI 1 / HDMI 2 / …），跟遙控器的訊號源鍵是同一個畫面。
裝置沒有這個內建選單（`com.google.android.tv.inputplayer`）就不會出現這格。

## 使用限制

- **切換、還原首頁都要 adb**：Android TV 沒有「選預設首頁」的介面
- **app 列表、其他 launcher（Projectivy 等）裡看不到它**，設定裡歸在「系統應用程式」。刻意沒有 app 入口，
  才不會在自己的首頁裡多一格自己
- **Google TV 機型停用了 setupwraith**（腳本和手動第 5 步都會）：之後要新增 Google 帳號或 Play 商店要求重新登入時，
  先 `adb shell pm enable --user 0 com.google.android.tungsten.setupwraith`，弄完再停用
- **畫面零文字**，HDMI 那格和長按選單也都只有圖示：測試機上只要出現一個字，字型檔、排版程式庫、字元貼圖快取就多 8MB。
  零文字是 39MB 的前提
- **只在 Google TV 機型測過**（BenQ GV01 等），其他系統的首頁套件名稱不同，要照手動步驟自己換
- **刻意保持極簡**：只有排順序、隱藏 app、開應用程式資訊，不打算加桌布、狀態列、客製圖示等功能

## 還原 / 切回原本的首頁

用腳本裝的：

```
bash install.sh --restore
```

會啟用兩個套件、設回安裝時記下的首頁、移除 just-a-launcher。手動裝的照下面做：

```
adb shell cmd package set-home-activity --user 0 <原本的 launcher>/<activity>
```

原本的 launcher 用這個查：`adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME`。

安裝時有做第 5 步（停用兩個套件）的話，先開回來再設（無線偵錯的電視 connect 要帶 port）：

```
adb shell pm enable --user 0 com.google.android.apps.tv.launcherx
adb connect <電視 IP>
adb shell pm enable --user 0 com.google.android.tungsten.setupwraith
adb connect <電視 IP>
adb shell cmd package set-home-activity --user 0 com.google.android.apps.tv.launcherx/.home.HomeActivity
```

**沒有 adb 能做的**：設定 → 應用程式 → 查看所有應用程式 → 顯示系統應用程式 → 原本的首頁 app →
「啟用」/「開啟」，可以把它當一般 app 打開。**沒有 adb 不能做的**：把它設回 HOME 鍵的預設首頁，
Android TV 沒有這個介面。移除 just-a-launcher 也一樣：先用 adb 照上面還原首頁，再 `adb uninstall tw.hungmi.justalauncher`，否則按 HOME 會黑畫面。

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

量法：

```
adb shell am kill-all                                                # 先清背景 app
adb shell top -b -d 60 -n 2 -m 10                                    # 看第二段：程序 % 佔一核，第一行總量（核心數 × 100%）扣掉 idle 是全機
adb shell dumpsys gfxinfo <套件> | grep -E '^Uptime|Total frames'     # 量兩次：幀差 ÷ Uptime 差（毫秒）× 1000 = 每秒重畫
adb shell dumpsys meminfo --package <套件> | grep 'TOTAL PSS'         # --package 才含副程序，多行要加總；TOTAL PSS 已含 swap
```

不要用 `dumpsys cpuinfo`：它每 5 分鐘才更新一次，連查會拿到同一組舊數字，還可能把你按遙控器那幾秒算進去。
完整流程、切換首頁的指令和量測腳本在 [bench/](bench/README.md)。

## 技術架構

單一 Activity，約 400 行 Kotlin，APK 不到 50KB，不依賴其他 APK，不宣告任何權限。minSdk 21（Android 5.0）、targetSdk 34。

## 自己編（fork 才需要）

GitHub Actions（`.github/workflows/build.yml`）：push 到 main 就編出 artifact，推 `v*` tag 會建 Release
並附上 `just-a-launcher.apk`。需要在 repo secrets 放自己的簽名金鑰：`KEYSTORE_B64`（PKCS12 檔 base64）、
`KEYSTORE_PASSWORD`，alias `just-a-launcher`。沒有 Android SDK 的機器也能用這條路編。

## License

[MIT License](LICENSE)。非 Google、BenQ 官方產品，與其無合作關係。
