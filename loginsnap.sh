#!/system/bin/sh
# ============================================================
#  LoginSnap - 手机端 App 登录态快照 / 恢复工具
#  用法：su -c 'sh /storage/emulated/0/临时root模块/login_snapshots/loginsnap.sh'
# ============================================================

BASE="/storage/emulated/0/临时root模块/login_snapshots"
LIST="$BASE/apps.conf"

R='\033[31m'; G='\033[32m'; Y='\033[33m'; C='\033[36m'; N='\033[0m'

if [ "$(id -u)" != "0" ]; then
  printf "${R}x 需要 root 权限运行${N}\n"
  printf "  请用: su -c 'sh %s'\n" "$0"
  exit 1
fi

mkdir -p "$BASE"

init_list() {
  [ -f "$LIST" ] && return
  cat > "$LIST" <<'EOF'
# 格式：包名|显示名称
com.dragon.read|番茄小说
tv.danmaku.bili|哔哩哔哩
com.zhihu.android|知乎
com.baidu.tieba|百度贴吧
com.xingin.xhs|小红书
com.ss.android.ugc.aweme|抖音
com.tencent.mm|微信
com.eg.android.AlipayGphone|支付宝
EOF
}

# ---------- 加载 App 列表 ----------
load_apps() {
  NUMS=0
  while IFS='|' read -r pkg name; do
    [ -z "$pkg" ] && continue
    case "$pkg" in \#*) continue;; esac
    [ -d "/data/data/$pkg" ] || continue
    NUMS=$((NUMS+1))
    eval "PKG_$NUMS=\$pkg"
    eval "NAME_$NUMS=\$name"
  done < "$LIST"
}
get_pkg()  { eval "echo \"\$PKG_$1\""; }
get_name() { eval "echo \"\$NAME_$1\""; }

# ---------- 备份 ----------
do_backup() {
  pkg="$1"; name="$2"
  d="/data/data/$pkg"
  [ -d "$d" ] || { printf "${R}x %s 未安装${N}\n" "$pkg"; return; }

  sdir="$BASE/snap_$pkg"
  mkdir -p "$sdir"
  n=1
  while [ -d "$sdir/acct_$n" ]; do n=$((n+1)); done
  n2=$(printf '%02d' "$n")

  printf "${Y}>>> 即将备份 %s (账号 %s)${N}\n" "$name" "$n2"
  printf "    继续？[y/N] "
  read -r ans
  case "$ans" in y|Y) ;; *) printf "    已取消\n"; return;; esac

  dest="$sdir/acct_$n"
  mkdir -p "$dest"

  printf "    [1/4] 停止 App...\n"
  am force-stop "$pkg" >/dev/null 2>&1
  sleep 1

  printf "    [2/4] 打包 shared_prefs...\n"
  tar -czf "$dest/prefs.tar.gz" "$d/shared_prefs" 2>/dev/null
  [ -f "$dest/prefs.tar.gz" ] || printf "${R}    x prefs 打包失败${N}\n"

  printf "    [3/4] 打包 databases...\n"
  tar -czf "$dest/db.tar.gz" "$d/databases" 2>/dev/null
  [ -f "$dest/db.tar.gz" ] || printf "${R}    x db 打包失败${N}\n"

  uv=$(dumpsys package "$pkg" 2>/dev/null | grep -m1 versionName | sed 's/.*=//')
  {
    printf 'UNAME=%s\n' "$(stat -c '%U' "$d")"
    printf 'UID=%s\n'   "$(stat -c '%u' "$d")"
    printf 'VER=%s\n'   "$uv"
    printf 'TIME=%s\n'  "$(date '+%Y-%m-%d %H:%M:%S')"
    printf 'PKG=%s\n'   "$pkg"
    printf 'NAME=%s\n'  "$name"
  } > "$dest/meta.txt"

  sz=$(du -sh "$dest" 2>/dev/null | cut -f1)
  printf "${G}    [4/4] OK  %s  (%s)${N}\n" "$dest" "$sz"
}

# ---------- 恢复 ----------
do_restore() {
  pkg="$1"; name="$2"
  sdir="$BASE/snap_$pkg"
  [ -d "$sdir" ] || { printf "${R}x %s 没有快照${N}\n" "$name"; return; }

  i=0
  for dd in "$sdir"/acct_*; do
    [ -d "$dd" ] || continue
    i=$((i+1))
    ut=$(grep -m1 '^TIME=' "$dd/meta.txt" 2>/dev/null | cut -d= -f2-)
    uv=$(grep -m1 '^VER='  "$dd/meta.txt" 2>/dev/null | cut -d= -f2-)
    SW=$(du -sh "$dd" 2>/dev/null | cut -f1)
    eval "SNAP_$i=\$dd"
    printf "    [%s] %s   %s   v%s   %s\n" "$i" "$(basename "$dd")" "$ut" "$uv" "$SW"
  done
  [ "$i" -eq 0 ] && { printf "${R}x 无可用快照${N}\n"; return; }

  printf "\n    选择要恢复的编号 (回车取消): "
  read -r sn
  [ -z "$sn" ] && { printf "    已取消\n"; return; }
  target=$(eval "echo \"\$SNAP_$sn\"")
  [ -z "$target" ] && { printf "${R}x 编号无效${N}\n"; return; }

  unmm=$(grep -m1 '^UNAME=' "$target/meta.txt" | cut -d= -f2-)
  printf "${Y}>>> 将把 %s 恢复为 %s 的状态${N}\n" "$name" "$(basename "$target")"
  printf "    注意：当前已登录账号会被覆盖！\n"
  printf "    继续？[y/N] "
  read -r ans
  case "$ans" in y|Y) ;; *) printf "    已取消\n"; return;; esac

  printf "    [1/4] 停止 App...\n"
  am force-stop "$pkg" >/dev/null 2>&1
  sleep 1

  printf "    [2/4] 解包...\n"
  tar -xzf "$target/prefs.tar.gz" -C / 2>/dev/null
  tar -xzf "$target/db.tar.gz"    -C / 2>/dev/null

  printf "    [3/4] 修复属主与 SELinux...\n"
  chown -R "$unmm:$unmm" "/data/data/$pkg" 2>/dev/null
  chown -R "$unmm:$unmm" "/data/user/0/$pkg" 2>/dev/null
  restorecon -R "/data/data/$pkg" 2>/dev/null

  printf "    [4/4] 启动 App...\n"
  act=$(cmd package resolve-activity --brief "$pkg" 2>/dev/null | tail -1)
  if [ -n "$act" ] && [ "$act" != "No activity found" ]; then
    am start -n "$act" >/dev/null 2>&1
    printf "${G}    OK 已启动: %s${N}\n" "$act"
  else
    monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    printf "${G}    OK 已启动 (monkey)${N}\n"
  fi
  printf "${G}    恢复完成，请清后台重进验证${N}\n"
}

# ---------- 选 App ----------
pick_app() {
  mode="$1"
  load_apps
  [ "$NUMS" -eq 0 ] && { printf "${R}清单里没有已安装的 App${N}\n"; sleep 2; return; }

  printf "\n"
  if [ "$mode" = backup ]; then printf "${C}--- 选择要备份的 App ---${N}\n"
  else printf "${C}--- 选择要恢复的 App ---${N}\n"; fi

  k=1
  while [ "$k" -le "$NUMS" ]; do
    np=$(get_pkg "$k"); nn=$(get_name "$k")
    cnt=$(ls -d "$BASE/snap_$np"/acct_* 2>/dev/null | wc -l)
    if [ "$mode" = backup ]; then
      printf "  %s. %s   (%s)\n" "$k" "$nn" "$np"
    else
      if [ "$cnt" -gt 0 ]; then
        printf "  %s. %s   (%s)  -- 已有 %s 个快照\n" "$k" "$nn" "$np" "$cnt"
      else
        printf "  %s. %s   (%s)  -- 无快照\n" "$k" "$nn" "$np"
      fi
    fi
    k=$((k+1))
  done
  printf "  0. 返回\n"
  printf "\n  请选择序号: "
  read -r idx
  [ "$idx" = "0" ] && return
  [ -z "$idx" ] && return
  pkg=$(get_pkg "$idx"); name=$(get_name "$idx")
  [ -z "$pkg" ] && { printf "${R}编号无效${N}\n"; sleep 1; return; }

  if [ "$mode" = backup ]; then do_backup "$pkg" "$name"
  else do_restore "$pkg" "$name"; fi
  printf "\n  按回车返回..."
  read -r _
}

# ---------- 查看快照 ----------
show_snapshots() {
  printf "\n${C}--- 已有快照 ---${N}\n"
  found=0
  for m in "$BASE"/snap_*/acct_*/meta.txt; do
    [ -f "$m" ] || continue
    found=1
    dir=$(dirname "$m")
    nm=$(grep -m1 '^NAME=' "$m" | cut -d= -f2-)
    tm=$(grep -m1 '^TIME=' "$m" | cut -d= -f2-)
    vr=$(grep -m1 '^VER='  "$m" | cut -d= -f2-)
    sz=$(du -sh "$dir" 2>/dev/null | cut -f1)
    printf "  %-12s %-8s v%-12s %s  %s\n" "$nm" "$(basename "$dir")" "$vr" "$tm" "$sz"
  done
  [ "$found" -eq 0 ] && printf "  (暂无)\n"
  printf "\n  按回车返回..."
  read -r _
}

# ---------- 管理清单 ----------
edit_list() {
  printf "\n${C}--- App 清单 ---${N}\n"
  printf "  文件: %s\n" "$LIST"
  printf "  格式: 包名|显示名称\n\n"
  cat "$LIST"
  printf "\n  [1] 添加一行\n  [2] 删除一行 (按包名)\n  [0] 返回\n"
  printf "  选择: "
  read -r e
  case "$e" in
    1) printf "  输入 包名|名称 : "; read -r line
       [ -n "$line" ] && printf '%s\n' "$line" >> "$LIST" && printf "  OK 已添加\n" ;;
    2) printf "  输入要删的包名: "; read -r del
       if [ -n "$del" ]; then
         grep -v "^$del|" "$LIST" > "$LIST.tmp" && mv "$LIST.tmp" "$LIST"
         printf "  OK 已删除\n"
       fi ;;
  esac
  sleep 1
}

# ---------- 主菜单 ----------
main_menu() {
  while true; do
    clear 2>/dev/null
    printf "${C}==============================================${N}\n"
    printf "${C}   LoginSnap - 登录态快照工具${N}\n"
    printf "${C}==============================================${N}\n"
    printf "  [1] 备份登录态\n"
    printf "  [2] 恢复登录态\n"
    printf "  [3] 查看已有快照\n"
    printf "  [4] 管理 App 清单\n"
    printf "  [0] 退出\n\n"
    printf "  请选择: "
    read -r op
    case "$op" in
      1) pick_app backup ;;
      2) pick_app restore ;;
      3) show_snapshots ;;
      4) edit_list ;;
      0) exit 0 ;;
      *) printf "  无效输入\n"; sleep 1 ;;
    esac
  done
}

init_list
main_menu