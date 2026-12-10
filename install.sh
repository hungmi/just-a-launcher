#!/usr/bin/env bash
# just-a-launcher 安裝 / 還原腳本。可在 Termux（Android 手機）、macOS、Linux 執行。
#
#   bash install.sh            安裝並設為首頁
#   bash install.sh --restore  還原原本首頁並移除
#
# 每一步都會先問，直接按 Enter 就是「是」。
# 只會做這幾件事：adb install、set-home-activity，以及（Google TV 機型）停用
# launcherx 與 setupwraith 兩個套件。不會 uninstall 系統 app、不會 root。

set -u

REPO=https://github.com/hungmi/just-a-launcher
APK_URL=$REPO/releases/latest/download/just-a-launcher.apk
PKG=tw.hungmi.justalauncher
HOME_ACT=$PKG/.MainActivity
LAUNCHERX=com.google.android.apps.tv.launcherx
SETUPWRAITH=com.google.android.tungsten.setupwraith
STATE=${HOME:-.}/.just-a-launcher-original-home
HOME_QUERY=(cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME)

SERIAL=
PICK=             # pick_from_list 的結果：選到的編號，按 n 是 0
DEFAULT_PORT=5555   # Android TV「網路偵錯」的固定 port；「無線偵錯」的 port 是隨機的，走 pair_tv

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
note() { printf '   %s\n' "$*"; }
die()  { printf '\n\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

# ask "問題" → 回傳 0 = 是；Enter 預設是
# 有終端機就從 /dev/tty 讀（curl | bash 也能用），沒有就讀 stdin
readline() {
  REPLY=
  printf '\033[33m▶ %s\033[0m' "$1" >&2   # 提示印到 stderr，prompt() 的 $(...) 才不會把提示一起接走
  { read -r REPLY </dev/tty; } 2>/dev/null && return
  read -r REPLY || die "沒有輸入（stdin 已結束），中止。"
}
ask() {
  readline "$1 [Y/n]（直接按 Enter = Y）"
  case "$REPLY" in n|N|no|NO) return 1;; *) return 0;; esac
}
# prompt "提示" → 印出使用者輸入
prompt() { readline "$1"; printf '%s' "$REPLY"; }
step() { ask "$1" || die "已取消。"; }

# </dev/null：adb shell 會把 stdin 轉給遠端，否則會吃掉使用者的回答
sh_tv()  { adb -s "$SERIAL" shell "$@" </dev/null | tr -d '\r'; }
current_home() { sh_tv "${HOME_QUERY[@]}" | tail -n 1; }
# adb shell 會把參數拼成字串交給電視的 sh 執行，任何要回灌的值都先確認長得像 套件/Activity
is_component() { printf '%s' "$1" | grep -Eq '^[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+$'; }

# ---------- 前置檢查 ----------
is_termux() { [ -n "${TERMUX_VERSION:-}" ] || [ -d /data/data/com.termux ]; }
check_tools() {
  local missing=()
  for c in adb curl; do command -v "$c" >/dev/null || missing+=("$c"); done
  # Termux 內建 curl 可能跟後來裝的套件版本對不上（CANNOT LINK EXECUTABLE），一起當缺少
  curl --version >/dev/null 2>&1 || case " ${missing[*]:-} " in *" curl "*) ;; *) missing+=(curl);; esac
  [ ${#missing[@]} -eq 0 ] && return
  say "缺少或壞掉：${missing[*]}"
  if is_termux; then
    step "Termux 可以直接裝：先 apt full-upgrade 升級全部套件（不然版本會對不上、curl 會壞），再裝 android-tools。你改過的設定檔會保留。約 1–2 分鐘，要執行嗎？"
    # 用 apt-get 不用 pkg：pkg upgrade 帶參數時會默默不升級，回傳卻是成功。
    # confdef + confold：dpkg 不會停下來問 openssl.cnf 之類的設定檔，且保留使用者改過的版本
    export DEBIAN_FRONTEND=noninteractive
    local dpkgopt=(-o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)
    apt-get -q update \
      && apt-get -q -y "${dpkgopt[@]}" full-upgrade \
      && apt-get -q -y "${dpkgopt[@]}" install android-tools curl || die "安裝失敗，請手動執行：pkg upgrade 然後 pkg install android-tools curl"
    for c in adb curl; do command -v "$c" >/dev/null || die "裝了但還是找不到 ${c}，請重開 Termux 再試。"; done
    curl --version >/dev/null 2>&1 || die "curl 還是跑不起來，請重開 Termux 再試。"
    return
  else
    note "macOS：brew install android-platform-tools   Debian/Ubuntu：sudo apt install adb curl"
    note "Arch：sudo pacman -S android-tools curl       Windows：請改用 README 手動步驟"
  fi
  exit 1
}

# ---------- 找電視 ----------
my_subnet() {
  local ip
  ip=$(ip -4 route get 1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')
  [ -z "$ip" ] && ip=$(ifconfig 2>/dev/null | awk '/inet /{print $2}' | grep -v '^127\.' | head -n 1)
  [ -z "$ip" ] && command -v ipconfig >/dev/null && ip=$(ipconfig getifaddr en0 2>/dev/null)
  [ -n "$ip" ] && printf '%s' "${ip%.*}"
}
# probe IP PORT：該 IP 的 PORT 有開 → 回傳 0
probe() {
  if command -v timeout >/dev/null; then
    timeout 0.4 bash -c 'exec 3<>"/dev/tcp/$0/$1"' "$1" "$2" 2>/dev/null
  else  # macOS 沒有 timeout
    bash -c 'exec 3<>"/dev/tcp/$0/$1"' "$1" "$2" 2>/dev/null & local pid=$!
    ( sleep 0.4; kill "$pid" 2>/dev/null ) 2>/dev/null &
    wait "$pid" 2>/dev/null
  fi
}
# scan_lan NET PORT：印出 NET.1–254 裡 PORT 有開的 IP
scan_lan() {
  local net=$1 port=$2 i
  for i in $(seq 1 254); do ( probe "$net.$i" "$port" && echo "$net.$i" ) & done
  wait
}
ask_ip() {
  say "請到電視看 IP：設定 → 網路與網際網路 → 點目前連的 Wi-Fi → 「IP 位址」"
  note "手機 / 電腦要跟電視連同一個 Wi-Fi（訪客網路會隔離裝置，不行）"
  local ip
  ip=$(prompt "輸入電視 IP（例如 192.168.1.185；無線偵錯的電視要帶 port，例如 192.168.1.185:41235）： ")
  [ -z "$ip" ] && die "沒有輸入 IP。"
  case "$ip" in *:*) SERIAL=$ip;; *) SERIAL=$ip:$DEFAULT_PORT;; esac
}
# is_ipport "1.2.3.4:5555"：IP 四段各 0–255、port 1–65535 才回傳 0。擋掉 192.168.1.1180 這類打錯
is_ipport() {
  case "$1" in *:*) ;; *) return 1;; esac
  local ip=${1%:*} port=${1##*:} o
  case "$port" in ''|*[!0-9]*) return 1;; esac
  [ "$port" -ge 1 ] && [ "$port" -le 65535 ] || return 1
  local IFS=.; set -- $ip
  [ $# -eq 4 ] || return 1
  for o; do case "$o" in ''|*[!0-9]*) return 1;; esac; [ "$o" -le 255 ] || return 1; done
}
# Android 11+ 有些電視只有「無線偵錯」（要配對碼），沒有「網路偵錯」。
# port 是隨機的、掃不到，只能請使用者照電視畫面打。配對一次就好，之後只要 connect；配對過的電視也不會再跳「允許 USB 偵錯」
pair_tv() {
  check_tools   # 配對要用 adb，先確定有裝
  say "電視：開發人員選項 → 無線偵錯 → 開啟 → 點「使用配對碼配對裝置」，會跳出一個視窗"
  local addr code out
  while :; do
    addr=$(prompt "視窗裡的「IP 位址和通訊埠」（例如 192.168.1.185:37123）： ")
    [ -z "$addr" ] && die "沒有輸入。"
    is_ipport "$addr" && break
    note "格式要是 IP:port，IP 四段各 0–255，例如 192.168.1.185:37123"
  done
  code=$(prompt "視窗裡的 6 位數配對碼： ")
  [ -z "$code" ] && die "沒有輸入。"
  out=$(adb pair "$addr" "$code" 2>&1 </dev/null)
  case "$out" in *Successfully*) note "配對成功";; *) die "配對失敗：$out";; esac
  say "按「返回」關掉視窗（有些機型會自己關）。「無線偵錯」頁面裡也有一欄「IP 位址和通訊埠」，port 跟剛才不一樣"
  local port
  port=$(prompt "「無線偵錯」頁面「IP 位址和通訊埠」冒號後面的數字（例如 41235）： ")
  [ -z "$port" ] && die "沒有輸入。"
  case "$port" in *:*) SERIAL=$port;; *) SERIAL=${addr%:*}:$port;; esac
}
# pick_from_list "標題" 項目...：印編號清單讓使用者選。PICK = 選到的編號（從 1 起），按 n 是 0
pick_from_list() {
  local title=$1; shift
  local n=$# i
  say "$title"
  for i in $(seq 1 "$n"); do note "$i) ${!i}"; done
  while :; do
    readline "Enter = 1，打編號，n = 都不是： "
    case "$REPLY" in
      "")  PICK=1; return;;
      n|N) PICK=0; return;;
      *[!0-9]*) ;;
      *) if [ "$REPLY" -ge 1 ] && [ "$REPLY" -le "$n" ]; then PICK=$REPLY; return; fi;;
    esac
    note "請打 1–$n 或 n"
  done
}
# 3. 手動：自己打 IP，或帶著配對
choose_manually() {
  note "電視：設定 → 系統 → 關於 → 「Android TV OS 版本」連按 7 下 → 回上一頁 → 開發人員選項，看裡面是哪一種："
  note "  1 = 有「網路偵錯」的電視，或已配對過的無線偵錯電視：手動輸入 IP（無線偵錯要寫 IP:port）"
  note "  2 = 只有「無線偵錯」、還沒配對過：我帶你配對"
  readline "選 1 或 2（直接按 Enter = 離開，開好再執行一次）： "
  case "$REPLY" in 1) ask_ip;; 2) pair_tv;; *) die "開好偵錯後再執行一次這個腳本。";; esac
}
# 三關：adb 已連著的 → 掃區網預設 port → 手動。每關列清單，按 n 進下一關
pick_tv() {
  # 1. adb 已連著的裝置（adb 可能還沒裝，那就跳過）
  local s model serials=() labels=()
  if command -v adb >/dev/null; then
    for s in $(adb devices 2>/dev/null | awk 'NR>1 && $2=="device"{print $1}'); do
      model=$(adb -s "$s" shell getprop ro.product.model 2>/dev/null </dev/null | tr -d '\r')
      serials+=("$s"); labels+=("$s  ${model:-?}")
    done
    if [ ${#serials[@]} -gt 0 ]; then
      pick_from_list "adb 已連著的裝置：" "${labels[@]}"
      if [ "$PICK" -gt 0 ]; then SERIAL=${serials[PICK-1]}; return; fi
    fi
  fi

  # 2. 掃區網找開著預設 port 的電視
  local net found ips
  net=$(my_subnet)
  if [ -z "$net" ]; then
    note "抓不到你的網段，無法自動掃描。"
  else
    say "掃區網 $net.1–254 找開著網路偵錯的電視（約 10 秒）…"
    found=$(scan_lan "$net" "$DEFAULT_PORT" | sort -t. -k4 -n)
    if [ -n "$found" ]; then
      ips=($found)
      pick_from_list "掃到開著網路偵錯的裝置：" "${ips[@]}"
      if [ "$PICK" -gt 0 ]; then SERIAL=${ips[PICK-1]}:$DEFAULT_PORT; return; fi
    else
      say "找不到有開網路偵錯的裝置"
    fi
  fi

  # 3. 手動
  choose_manually
}

connect_tv() {
  case "$SERIAL" in *:*) ;; *) return;; esac   # USB 裝置不用 connect
  say "連線到 $SERIAL"
  local out state
  while :; do
    out=$(adb connect "$SERIAL" 2>&1)
    state=$(adb devices | awk -v s="$SERIAL" '$1==s{print $2}')
    case "$state" in
      device)
        if adb -s "$SERIAL" shell true >/dev/null 2>&1 </dev/null; then note "已連線"; return; fi
        note "連上了但 shell 不通，重連…"; adb disconnect "$SERIAL" >/dev/null 2>&1;;
      unauthorized)
        # 第一次連會這樣。按了取消的話同一條連線不會再問，所以先斷開，重試時才會重新跳
        note "電視畫面應該跳出「允許 USB 偵錯嗎？」，請用遙控器選「一律允許」。"
        note "沒看到或不小心按了取消：按 Enter 重試會重新跳一次。"
        adb disconnect "$SERIAL" >/dev/null 2>&1;;
      offline)
        note "裝置 offline，重連…"; adb disconnect "$SERIAL" >/dev/null 2>&1;;
      *)
        note "$out"
        note "連不上。確認電視有開網路偵錯、跟你在同一個 Wi-Fi、IP 沒打錯。";;
    esac
    ask "按 Enter 重試" || die "已取消。"
  done
}
reconnect() { case "$SERIAL" in *:*) adb connect "$SERIAL" >/dev/null 2>&1; sleep 1;; esac; }

check_tv() {
  local sdk lb model
  model=$(sh_tv getprop ro.product.model)
  sdk=$(sh_tv getprop ro.build.version.sdk)
  lb=$(sh_tv pm list features | grep -c android.software.leanback)
  say "裝置：${model}（Android SDK ${sdk}）"
  [ "${sdk:-0}" -ge 21 ] || die "Android 版本太舊（SDK $sdk < 21），不支援。"
  [ "$lb" -ge 1 ] || die "這不是 Android TV（沒有 leanback），不支援。"
}

# ---------- 安裝 ----------
do_install() {
  local before
  before=$(current_home)
  say "目前的首頁：$before"
  if [ "$before" != "$HOME_ACT" ] && is_component "$before"; then
    printf '%s\n' "$before" > "$STATE"
    note "已記到 ${STATE}，還原時會用"
  fi

  step "下載並安裝 just-a-launcher？"
  local tmp; tmp=$(mktemp -d) || die "無法建立暫存目錄。"
  curl -fL --progress-bar -o "$tmp/just-a-launcher.apk" "$APK_URL" || die "下載失敗。"
  local out
  out=$(adb -s "$SERIAL" install -r "$tmp/just-a-launcher.apk" 2>&1 </dev/null)
  rm -rf "$tmp"
  case "$out" in
    *Success*) note "安裝成功，版本 $(installed_version)";;
    *OLDER_SDK*|*MISSING_FEATURE*) die "這台裝置不支援：$out";;
    *) die "安裝失敗：$out";;
  esac

  step "設為首頁？"
  sh_tv cmd package set-home-activity --user 0 "$HOME_ACT" >/dev/null
  local now; now=$(current_home)
  case "$now" in
    "$HOME_ACT") finish; return;;
    *"$LAUNCHERX"*) ;;
    *) say "首頁還是：$now"
       note "這台不是 Google TV，set-home-activity 沒生效，我沒測過，不自動處理。"
       note "可以試手動：adb shell pm disable-user --user 0 <上面那個套件名>，再重跑此腳本。"
       exit 1;;
  esac

  say "這是 Google TV 機型，set-home-activity 對它無效，要停用原本的首頁"
  note "會停用兩個套件：${LAUNCHERX}（Google TV 首頁）和 ${SETUPWRAITH}（設定精靈）。"
  note "兩個都要停，只停第一個 HOME 會變黑畫面。之後要新增 Google 帳號時再暫時啟用 setupwraith（見 README）。"
  note "可用 bash install.sh --restore 全部還原。"
  step "停用這兩個套件？"
  sh_tv pm disable-user --user 0 "$LAUNCHERX"; reconnect
  sh_tv pm disable-user --user 0 "$SETUPWRAITH"; reconnect
  sh_tv cmd package set-home-activity --user 0 "$HOME_ACT" >/dev/null
  now=$(current_home)
  [ "$now" = "$HOME_ACT" ] || die "還是不行，首頁：${now}。請到 $REPO/issues 貼上這段輸出。"
  finish
}
installed_version() { sh_tv dumpsys package "$PKG" | awk -F= '/versionName=/{print $2; exit}'; }
finish() {
  sh_tv input keyevent KEYCODE_HOME
  say "完成。just-a-launcher $(installed_version) 已是首頁，電視現在應該是黑底、一格一格的 app。"
  note "用遙控器試：D-pad 移動、OK 開 app、HOME 回來。"
  note "要還原：bash install.sh --restore"
}

# ---------- 還原 ----------
do_restore() {
  say "還原原本的首頁並移除 just-a-launcher"
  local orig=
  [ -f "$STATE" ] && orig=$(cat "$STATE")
  if [ -n "$orig" ] && ! is_component "$orig"; then
    note "$STATE 內容不像套件名稱，忽略：$orig"; orig=
  fi
  [ -n "$orig" ] && note "原本的首頁：$orig"
  step "開始還原？"
  sh_tv pm enable --user 0 "$LAUNCHERX" 2>/dev/null; reconnect
  sh_tv pm enable --user 0 "$SETUPWRAITH" 2>/dev/null; reconnect
  [ -n "$orig" ] && sh_tv cmd package set-home-activity --user 0 "$orig" >/dev/null
  adb -s "$SERIAL" uninstall "$PKG" >/dev/null 2>&1 </dev/null; reconnect
  local now; now=$(current_home)
  say "現在的首頁：$now"
  case "$now" in *"$PKG"*) die "移除失敗。";; esac
  rm -f "$STATE"
  sh_tv input keyevent KEYCODE_HOME
  note "完成。"
}

# ---------- main ----------
case "${1:-}" in
  --restore) MODE=restore;;
  "")        MODE=install;;
  *) echo "用法：bash install.sh [--restore]"; exit 2;;
esac
pick_tv       # 先找電視：掃描不需要 adb，找不到就不用白裝一堆東西
check_tools
connect_tv
check_tv
if [ "$MODE" = install ]; then do_install; else do_restore; fi
