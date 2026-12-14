# 网口眼图工具 — mdio-netlink (end1 / GMAC0)

适用：reComputer Industrial RK3588，end1(GMAC0 + MAE0621A PHY，SoM 焊死)

## 目录结构

| 路径 | 内容 |
| ---- | ---- |
| `src/mdio/` | CLI 源(取自上游 wkz/mdio-tools@a1fca6b，免 autotools 集成；libmnl 1.0.5 源含于 src/libmnl) |
| `src/mdio-netlink/` | ko 源(同上游，内层 kbuild Makefile 原样) |
| `output/mdio` | 编译产物：CLI(静态链接，板上零依赖) |
| `output/mdio-netlink.ko` | 编译产物：内核模块(vermagic `6.1.172-vendor-seeed-rk3588`，已剥 .BTF) |
| `mdio-eye-readiness.sh` | 板上自检：ko / 总线 / PHY ID / 写通道 / 复原 / 链路 |

## 路线一：直接使用 output 产物

适用于板内核与产物一致(`uname -r` 为 `6.1.172-vendor-seeed-rk3588`)。

```bash
# ① 上板
scp output/mdio output/mdio-netlink.ko mdio-eye-readiness.sh root@<IP_ADDRESS>:/root/

# ② 自检
ssh root@<IP_ADDRESS> "/root/mdio-eye-readiness.sh"
# 预期结果：6 行 PASS(ko/总线/PHY ID=0x7b74:0x4412/写通道/复原/链路)
```

## 路线二：手动编译

适用于固件重编后(ko vermagic 失效)，或修改了源码；CLI 不挑内核，通常只需重编 ko

### CLI(板上编译，镜像自带 gcc；或交叉)

```bash
scp -r src/mdio root@<IP_ADDRESS>:/root/

# 方法一：板子编译
ssh root@<IP_ADDRESS> "cd /root/mdio && make"

# 方法二：交叉编译(uapi 头由 libc6-dev-arm64-cross 提供)
make -C src/mdio CC=aarch64-linux-gnu-gcc
```

### ko(板上编译需先装 linux-headers 包；或交叉)

```bash
# 前置（仅方法一需要）：安装同批次 linux-headers，镜像默认不带
# ① 板上取镜像组装时刻：
stat -c %Y /lib/modules/$(uname -r)/kernel
# ② 构建机选出对应 deb（mtime 早于且最接近①），scp 上板：
ls -t $(find output/debs -name "linux-headers-vendor-seeed-rk3588*_6.1.172-*.deb" ! -newermt @<①的时刻>) | head -1
# ③ 板上安装（缺依赖自动补）：
dpkg -i /root/linux-headers-*.deb || apt-get install -f -y
# 装错不静默：insmod 报 "disagrees about version of symbol"，换相邻批次重试

# 方法一：板子编译，前置 /lib/modules/$(uname -r)/build
cd src/mdio-netlink && make

# 方法二：交叉编译，前置内核树(含 .config)
make -C src/mdio-netlink KDIR=<内核树> ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-

# 产物必须剥 .BTF 才能加载
objcopy --remove-section .BTF src/mdio-netlink/src/mdio-netlink.ko
```

## 验证(mdio 通信)

```bash
# 以下 mdio 按实际路径替换：路线一为 /root/mdio，路线二为 /root/mdio/build/mdio

# 总线列表：应见 stmmac-1(GMAC0)
mdio

# PHY 总览：ID 0x7b74:0x4412(MAE0621A)；网线接通时 1000-full + link
mdio stmmac-1 phy 1

# BMSR：bit2=1 表示链路在网
mdio stmmac-1 phy 1 raw 1

# 1000 次连读 ANAR：无 unexpected values = 总线信号稳定
mdio stmmac-1 phy 1 bench 5

# sysfs 通道(零依赖，无需 ko)：整表 dump 32 寄存器，reg2/3 应为 0x7b74/0x4412
cat /sys/class/mdio_bus/stmmac-1/stmmac-1:01/phy_registers
```

含写通道的完整自检(写 ANAR 后自动复原)用 `mdio-eye-readiness.sh`，见路线一。

## 眼图测试(end1)

```bash
# 前提：控制通道切 end0 或串口 —— 进 test mode 后 end1 断网
# ① 停 MAC 侧状态机干扰：
ip link set end1 down

# 方法一：sysfs 通道（零依赖；PHY 在地址 01）
cd /sys/class/mdio_bus/stmmac-1/stmmac-1:01
echo 0x1f 0xd96 > phy_registers    # 进页 0xd96
echo 0x15 0xc08a > phy_registers   # 页内 0x15 = 测试配置
echo 0x1f 0x0 > phy_registers      # 回页 0
echo 0x0 0x2000 > phy_registers    # BMCR：强制 100M、关自协商
echo 0x0 0x1140 > phy_registers    # 退出：恢复自协商
echo 0x1f 0xd96 > phy_registers    # 测试配置写回测试前读到的原值(当前板 0xd098)
echo 0x15 0xd098 > phy_registers
echo 0x1f 0x0 > phy_registers      # 回页 0

# 方法二：mdio 通道（同义整写；C45(MMD3)寄存器用 mmd-c22 1:3 raw <reg> <val>）
mdio stmmac-1 phy 1 raw 0x1f 0x0d96    # 进页 0xd96
mdio stmmac-1 phy 1 raw 0x15 0xc08a    # 页内 0x15 = 测试配置
mdio stmmac-1 phy 1 raw 0x1f 0x0000    # 回页 0
mdio stmmac-1 phy 1 raw 0x00 0x2000    # BMCR：强制 100M、关自协商
mdio stmmac-1 phy 1 raw 0x00 0x1140    # 退出：恢复自协商
mdio stmmac-1 phy 1 raw 0x1f 0x0d96    # 测试配置写回测试前读到的原值(当前板 0xd098)
mdio stmmac-1 phy 1 raw 0x15 0xd098
mdio stmmac-1 phy 1 raw 0x1f 0x0000    # 回页 0

# ② 示波器抓图(>=1GHz，RJ45 夹具/差分探头，100Ω 端接)
# ③ 恢复链路：
ip link set end1 up
```

## 注意事项

- ko 必须剥 .BTF：本板 vendor 6.1 校验器拒收(insmod EINVAL + dmesg `BTF: Invalid name`)
- `raw REG DATA/MASK` 写 `(读&MASK)|DATA`；MASK=0x0 会清掉整个寄存器，复原用整写 `raw REG DATA`
