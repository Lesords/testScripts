#!/bin/bash
# reComputer Industrial RK3588 (EVT) — 网口眼图测试前置条件自检
# 在板上以 root 运行。逐项验证 MDIO 读写通道是否可用:
#   1. mdio-netlink.ko 加载     2. stmmac-1 总线枚举
#   3. GMAC0 PHY@1 身份读取     4. 写通道 (ANAR bit8 清位->回读->复原)
#   5. 链路存活复查
# 写测试只动 advertisement 寄存器 (不会触发重协商, 不影响链路),
# 复原用不带掩码的整写 —— 注意 MASK=0x0 语义是"什么都不保留",
# 会把整个寄存器清成 DATA, 已实测踩过。
# 通道规划: end1 = GMAC0 = 常规 SSH 通道; 本脚本设计为零链路扰动,
# 但正式测眼图 (PHY 进 test mode) 时控制通道必须换 end0 或串口。
set -u
MDIO_BIN="${MDIO_BIN:-/root/mdio}"
KO="${KO:-/root/mdio-netlink.ko}"
BUS=stmmac-1
PHY=1
EXPECT_ID_HI=0x7b74
EXPECT_ID_LO=0x4412
PASS=0
FAIL=0

ok()  { echo "PASS: $*"; PASS=$((PASS + 1)); }
bad() { echo "FAIL: $*"; FAIL=$((FAIL + 1)); }

rd() { "$MDIO_BIN" "$BUS" phy "$PHY" raw "$1" 2>/dev/null \
	| sed 's/\x1b\[[0-9;]*[A-Za-z]//g' | tr -d '\r\n '; }

# 1. ko 加载状态
if lsmod | grep -q '^mdio_netlink'; then
	ok "mdio_netlink 已加载"
elif insmod "$KO" 2>/dev/null && lsmod | grep -q '^mdio_netlink'; then
	ok "mdio_netlink 本次自动加载"
else
	bad "mdio_netlink 加载失败 (dmesg 查 BTF/vermagic; 固件重编后需重出 ko)"
fi

# 2. 总线枚举
if "$MDIO_BIN" 2>/dev/null | grep -qx "$BUS"; then
	ok "总线 $BUS 枚举正常"
else
	bad "总线 $BUS 未出现 (mdio 总线列表异常)"
fi

# 3. PHY 身份
id_hi=$(rd 2)
id_lo=$(rd 3)
if [ "$id_hi" = "$EXPECT_ID_HI" ] && [ "$id_lo" = "$EXPECT_ID_LO" ]; then
	ok "PHY@1 身份 = $id_hi:$id_lo (MAE0621A)"
else
	bad "PHY@1 ID 异常: $id_hi:$id_lo (期望 $EXPECT_ID_HI:$EXPECT_ID_LO)"
fi

# 4. 写通道 (ANAR bit8 清位 -> 回读 -> 复原)
orig=$(rd 4)
if [ -z "$orig" ]; then
	bad "ANAR 读取失败"
else
	"$MDIO_BIN" "$BUS" phy "$PHY" raw 4 0x0/0xFEFF >/dev/null 2>&1
	got=$(rd 4)
	want=$(printf '0x%04x' $((orig & 0xFEFF)))
	if [ "$got" = "$want" ]; then
		ok "写通道生效 ($orig -> $got)"
	else
		bad "写通道未生效 (读回 $got, 期望 $want)"
	fi
	"$MDIO_BIN" "$BUS" phy "$PHY" raw 4 "$orig" >/dev/null 2>&1
	back=$(rd 4)
	if [ "$back" = "$orig" ]; then
		ok "ANAR 已复原 ($back)"
	else
		bad "ANAR 复原失败! 手动执行: $MDIO_BIN $BUS phy $PHY raw 4 $orig"
	fi
fi

# 5. 链路存活 (BMSR bit2 = link)
bmsr=$(rd 1)
if [ $((bmsr & 0x4)) -ne 0 ]; then
	ok "链路在网 (BMSR=$bmsr)"
else
	bad "链路掉线 (BMSR=$bmsr)"
fi

echo "----"
echo "结果: $PASS PASS / $FAIL FAIL"
[ "$FAIL" -eq 0 ]
