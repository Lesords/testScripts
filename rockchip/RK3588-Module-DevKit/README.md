# RK3588-Module-DevKit (reComputer Industrial RK3588)

> 板卡：RK3588J SoM + Industrial 载板。
> 固件：armbian vendor 内核 6.1.172，板型 `recomputer-industrial-rk3588`(GNOME 桌面)。

## 目录

- [EMMC 刷入步骤](#emmc-刷入步骤)
- [SSH 服务](#ssh-服务)
- [设备状态](#设备状态)
- [低功耗模式](#低功耗模式)
- [压力测试](#压力测试)
- [eMMC 健康状态](#emmc-健康状态)
- [NPU 测试](#npu-测试)
- [GPU 测试 (Mali G610)](#gpu-测试-mali-g610)
- [风扇](#风扇)
- [蜂鸣器](#蜂鸣器)
- [LED 灯](#led-灯)
- [GPIO 扩展 PCA9535](#gpio-扩展-pca9535)
- [eeprom](#eeprom)
- [看门狗](#看门狗)
- [双 RTC 测试](#双-rtc-测试)
- [双网口测试](#双网口测试)
- [USB 测试](#usb-测试)
- [音频测试 (ES8311)](#音频测试-es8311)
- [HDMI / DP 显示](#hdmi--dp-显示)
- [CSI 摄像头测试](#csi-摄像头测试)
- [M.2 NVMe 测试 (PCIe3x4)](#m2-nvme-测试-pcie3x4)
- [Hailo-8 测试 (M.2 Key M)](#hailo-8-测试-m2-key-m)
- [M.2 E-key](#m2-e-key)
    - [WiFi 测试 (M.2 E-key)](#wifi-测试-m2-e-key)
    - [蓝牙测试 (M.2 E-key)](#蓝牙测试-m2-e-key)
    - [蓝牙音频测试 (M.2 E-key)](#蓝牙音频测试-m2-e-key)
- [mini-PCIe](#mini-pcie)
    - [LoRa 测试 (WM1302, mini-PCIe)](#lora-测试-wm1302-mini-pcie)
    - [4G 模块测试 (EC25, mini-PCIe)](#4g-模块测试-ec25-mini-pcie)
- [通讯口](#通讯口)
    - [DI](#di)
    - [DO](#do)
    - [RS485 / RS232 测试 (CH344L)](#rs485--rs232-测试-ch344l)
    - [CAN 测试 (MCP2518FD)](#can-测试-mcp2518fd)

## EMMC 刷入步骤

```bash
# linux
upgrade_tool db rk3588_spl_loader_v1.16.113.bin
upgrade_tool wl 0 Armbian-unofficial_26.11.0-trunk_Recomputer-rk3588-industrial_resolute_vendor_6.1.172_gnome_desktop.img
upgrade_tool rd
```

## SSH 服务

默认 SSH 在第二次启动后关闭，所以需要手动打开，步骤如下：

```bash
# 通过串口进入设备，然后执行以下命令开启 SSH 服务
sudo systemctl enable ssh && systemctl start ssh
```

## 设备状态

```bash
# 电源域状态
cat /sys/kernel/debug/pm_genpd/pm_genpd_summary

# SoC 温度(风扇温控基于 soc_thermal,38°C 起步调速;zone 编号动态,先看 type)
cat /sys/class/thermal/thermal_zone*/type
cat /sys/class/thermal/thermal_zone*/temp

# CPU 频率
cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq

# CPU 节点
cd /sys/devices/system/cpu
```

## 低功耗模式

```bash
# 浅睡眠
echo freeze > /sys/power/state
# 注：浅睡眠功耗较高

# 深睡眠
echo mem > /sys/power/state
# 注：深睡眠目前 armbian 系统不支持

# 休眠
echo disk > /sys/power/state
```

## 压力测试

```bash
sudo apt install stress-ng
# 4×A76 + 4×A55 共 8 核 + 内存压力,30 分钟
stress-ng --cpu 8 --vm 4 --vm-bytes 256M --timeout 30m --metrics-brief
# 期间另开终端看热节流与风扇响应
cat /sys/class/thermal/thermal_zone*/temp
```

## eMMC 健康状态

```bash
# 查看健康状态
cat /sys/block/mmcblk*/device/life_time
# 实测 0x01 0x01(Normal)

# 或 mmc-utils 详细版
sudo apt install mmc-utils
sudo mmc extcsd read /dev/mmcblk0 | grep -E 'Pre EOL|Life Time'
# 期望:Pre EOL 0x01(Normal),Life Time 0x01 0x01
```

## NPU 测试

测试文件
```bash
rknn_benchmark_Linux.tar.gz
```

拷贝文件到 RK3588 开发板
```bash
scp rknn_benchmark_Linux.tar.gz root@<IP_ADDRESS>:/root
```

解压后进入目录
```bash
tar -zxvf rknn_benchmark_Linux.tar.gz

cd rknn_benchmark_Linux

# 执行（高负载）
./start.sh

# 单核测试(较低负载)
./open_npu.sh
```

查看 NPU 负载
```bash
cat /sys/kernel/debug/rknpu/load
```

## GPU 测试 (Mali G610)

RK3588 为 Mali-G610(panthor/CSF 体系,vendor 内核走 Arm BSP + libmali g610):

```bash
sudo apt install -y glmark2-es2-drm glmark2-es2

# 桌面占用 DRM master 时先停桌面
systemctl stop gdm
timeout 60 glmark2-es2-drm
systemctl start gdm

# GNOME/Wayland 下跑
env WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000 \
   timeout 20 glmark2-es2-wayland --off-screen >/dev/null 2>&1
# Or
WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000 glmark2-es2-wayland --off-screen

# 查看 GPU 负载
cat /sys/class/devfreq/fb000000.gpu-panthor/load
# Or
cat /sys/class/devfreq/fb000000.gpu-*/load

# 查看 GPU 电源状态(只有运行中才会开电)
cat /sys/kernel/debug/pm_genpd/pm_genpd_summary | grep -i gpu
```

## 风扇

温控 38-80°C 八档自动调速

```bash
# 按名字定位 hwmon(编号动态分配)
H=$(for d in /sys/class/hwmon/hwmon*; do [ "$(cat $d/name 2>/dev/null)" = pwmfan ] && echo $d && break; done)

# 读转速(RPM)
cat $H/fan1_input

# 手动控制(占空比 0~255;改回请设非零值,勿 unbind)
## 全速
echo 255 > $H/pwm1
## 低速
echo 100 > $H/pwm1
```

### 手动控制(fan-manual overlay)

```bash
# 部署 overlay
scp fan-manual/output/fan-manual.dtbo \
    root@<IP_ADDRESS>:/boot/dtb/rockchip/overlay/rk3588-fan-manual.dtbo

# 启用(overlays= 行存在则追加,不存在则新建)并重启
ssh root@<IP_ADDRESS> "grep -q '^overlays=' /boot/armbianEnv.txt \
    && sed -i 's/^overlays=\(.*\)/overlays=\1 rk3588-fan-manual/' /boot/armbianEnv.txt \
    || echo 'overlays=rk3588-fan-manual' >> /boot/armbianEnv.txt; reboot"

# 重启后手动控制(按名字定位 hwmon)
H=$(for d in /sys/class/hwmon/hwmon*; do [ "$(cat $d/name 2>/dev/null)" = pwmfan ] && echo $d && break; done)

# 占空比 0~255,立即生效,不会被温控抢回
echo 200 > $H/pwm1

# 转速 RPM
cat $H/fan1_input

# 回滚:overlays= 行删掉 fan-manual 重启,恢复自动温控
```

## 蜂鸣器

引脚信息
```bash
# EVT
BUZZER = GPIO3_D0(gpiochip3 line 24,纯 GPIO 无硬件 PWM)。

# DVT
BUZZER = GPIO4_C6(gpiochip4 line 22,纯 GPIO 无硬件 PWM)。
```

```bash
# libgpiod v2(gpioset --version 区分:1.6.x=v1,2.x=v2)
# EVT
## 打开
timeout -s INT 1 gpioset -c gpiochip3 24=1
## 关闭
timeout -s INT 1 gpioset -c gpiochip3 24=0

# DVT
## 打开
timeout -s INT 1 gpioset -c gpiochip4 22=1
## 关闭
timeout -s INT 1 gpioset -c gpiochip4 22=0
```

注：`timeout -s INT 1` 是避免命令阻塞，1 秒后自动退出。

## LED 灯

```bash
# 节点确认(ACT 在跳 = 心跳活着)
ls /sys/class/leds/

# 手动控制 RGB 灯
## 点亮
echo 255 > /sys/class/leds/led-user-r/brightness
echo 255 > /sys/class/leds/led-user-g/brightness
echo 255 > /sys/class/leds/led-user-b/brightness

echo 0   > /sys/class/leds/led-user-r/brightness
echo 0   > /sys/class/leds/led-user-g/brightness
echo 0   > /sys/class/leds/led-user-b/brightness

# 手动控制 ACT 灯
echo none        > /sys/class/leds/led-act/trigger
echo 255         > /sys/class/leds/led-act/brightness
# 改回心跳
echo heartbeat   > /sys/class/leds/led-act/trigger
```

## GPIO 扩展 PCA9535

I2C4 @0x21,16 路,INT = GPIO1_D5_d(Pin 112)。全部线名(= 功能):

| 线 | 名称 | 功能 | 线 | 名称 | 功能 |
| ---- | ---- | ---- | ---- | ---- | ---- |
| P00 | USER_LED_R | 红 LED | P10 | CH344L_RST | CH344L 复位 |
| P01 | USER_LED_G | 绿 LED | P11 | USB_HUB_Reset | USB hub 复位 |
| P02 | USER_LED_B | 蓝 LED | P12 | 5V_ISO_OUT_EN | RS485 隔离电源 |
| P03 | VCC3V3_SD_EN | SD 卡电源 | P13 | HP_CTL_H | 耳机功放控制 |
| P04 | 5V_ISO_OUT_CAN_EN | CAN 隔离电源 | P14 | (NC) | 测试点 |
| P05 | CAN_120R_EN | CAN 端接 | P15 | (NC) | 测试点 |
| P06 | RS485_1_120R_EN | RS485_1 端接 | P16 | 4G Module_Select | |
| P07 | RS485_2_120R_EN | RS485_2 端接 | P17 | ACT_LED | 指示 LED |

>EVT 和 DVT 的 PCA9535 芯片挂载在不同的 I2C 总线上，EVT 在 I2C4，DVT 在 I2C5。

EVT
```bash
# 确认芯片型号
cat /sys/bus/i2c/devices/4-0021/name

# 确认注册与线名
gpiodetect | grep 4-0021

# 查看引脚信息
gpioinfo -c gpiochip6
# 查看引脚状态
cat /sys/kernel/debug/gpio | grep -i 4-0021 -A 18

# 根据名字来查看引脚信息
gpioinfo HP_CTL_H

# 读写
## 读 P12
gpioget -c <pca9535的gpiochip> 12
## 写 P12
timeout -s INT 1 gpioset -c <pca9535的gpiochip> 12=1
```

DVT
```bash
# 确认芯片型号
cat /sys/bus/i2c/devices/5-0021/name

# 查看引脚信息
gpioinfo -c gpiochip6
# 查看引脚状态
cat /sys/kernel/debug/gpio | grep -i 5-0021 -A 18

# 根据名字来查看引脚信息
gpioinfo HP_CTL_H

# 读写
## 读 P12
gpioget -c <pca9535的gpiochip> 12
gpioget -c gpiochip6 12
## 写 P12
timeout -s INT 1 gpioset -c <pca9535的gpiochip> 12=1
timeout -s INT 1 gpioset -c gpiochip6 12=1
```

注：`timeout -s INT 1` 是避免命令阻塞，1 秒后自动退出。

查看中断状态
```bash
# 查看中断状态
cat /proc/interrupts | grep -i 5-0021
```
注：中断只有当引脚输入状态发生变化时才会触发，输出状态变化不会触发中断

## eeprom

```bash
# 查看 eeprom 节点
ls /sys/bus/i2c/devices/ | grep 0050

# 读 eeprom 内容
cat /sys/bus/i2c/devices/6-0050/eeprom | hexdump -C

# 写保护引脚(GPIO0_C6_u)
## 拉低解锁
timeout -s INT 1 gpioset -c gpiochip0 22=0
## 拉低锁定
timeout -s INT 1 gpioset -c gpiochip0 22=1

# 写入测试(写入后再读,应看到内容变化)
echo -n "rk35xx01B0" > /sys/bus/i2c/devices/6-0050/eeprom

# 清空
printf '\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff' | \
  dd of=/sys/bus/i2c/devices/6-0050/eeprom

# 参考测试命令
## 写入 D5 版本 board code
printf 'rk35xx01B0'        | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=0  conv=notrunc
## 写入 D4 版本 board code
printf 'rk35xx01B1'        | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=0  conv=notrunc
## 写入第一个网口的 mac 地址
printf 'b8:ae:1f:00:00:5a' | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=32 conv=notrunc
## 写入第二个网口的 mac 地址
printf 'b8:ae:1f:00:00:5b' | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=64 conv=notrunc

## 清理 board code 内容
head -c 10 /dev/zero | tr '\0' '\377' | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=0 conv=notrunc
## 清理第一个网口 mac 地址
head -c 17 /dev/zero | tr '\0' '\377' | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=32 conv=notrunc
## 清理第二个网口 mac 地址
head -c 17 /dev/zero | tr '\0' '\377' | dd of=/sys/bus/i2c/devices/6-0050/eeprom bs=1 seek=64 conv=notrunc
```

注：`timeout -s INT 1` 是避免命令阻塞，1 秒后自动退出。

uboot 阶段清理 board code 内容

```bash
gpio clear 22

i2c dev 6
# 清理 board code 内容
i2c mw 0x50 0x0.2 0xff a
# 回读 eeprom 内容
i2c md 0x50 0x0.2 10
reset
```

## 看门狗

安装 开门狗
```bash
sudo apt install watchdog
```

修改看门狗配置
```bash
sudo vim /etc/watchdog.conf
```
文件内容：
```bash
watchdog-device = /dev/watchdog

# Set the hardware timeout (default is 1 minute)
watchdog-timeout = 30

# Set the interval between tests (should be shorter than watchdog-timeout)
interval = 15

# Set system load limits
max-load-1 = 24
# max-load-5 = 18
# max-load-15 = 12

# Enable real-time priority
realtime = yes
priority = 1
```

注：`max-load-1` 限制 1 分钟平均负载，超过 24 就触发看门狗重启，满载情况下可以改大或注释掉。

启动开门狗服务
```bash
sudo systemctl start watchdog
```

测试 - 模拟系统崩溃情况
```bash
sudo sh -c "echo 1 > /proc/sys/kernel/sysrq"
sudo sh -c "echo 'c' > /proc/sysrq-trigger"
```

成功触发之后，系统会在一定时间无响应后自动重启。

注：修改配置文件之后需要重启服务才能正常使用

## 双 RTC 测试

I2C 总线分布

| 版本 | 核心板 | 底板 |
| ---- | ------ | ---- |
| EVT  | i2c6   | i2c4 |
| DVT  | i2c6   | i2c5 |

```bash
# 最简读法(无需安装包)
for r in rtc0 rtc1; do echo -n "$r: "; cat /sys/class/rtc/$r/date; cat /sys/class/rtc/$r/time; done

# 安装依赖
sudo apt install util-linux-extra

# 分辨两片 rtc(看设备挂的 i2c 总线)
for r in /sys/class/rtc/rtc?; do echo "$r $(cat $r/name) $(readlink -f $r/device)"; done

# 读两片时间(默认 hwclock 只动 rtc0,注意用 --rtc 指定)
sudo hwclock -r --rtc /dev/rtc0
sudo hwclock -r --rtc /dev/rtc1

# 写入测试
sudo hwclock --set --date "2026-10-13 12:00:00" --rtc /dev/rtc1
sudo hwclock -r --rtc /dev/rtc1
```

## 双网口测试

| 接口 | 对应 | 硬件 | 驱动 |
| ---- | ---- | ---- | ---- |
| end0 | RJ45#2 | RTL8111H(载板,PCIe2.0) | **r8168** |
| end1 | RJ45#1(带 PoE) | MAE0621A PHY(SoM 焊死,RGMII→GMAC0) | **st_gmac** |

```bash
# 驱动归属确认(实测:end0=r8168 / end1=st_gmac)
ethtool -i end0 | grep driver
ethtool -i end1 | grep driver
lspci | grep -i net
# RTL8111

# 链路与连通(end1 已实测 1000Mb/s + DHCP)
ip link set end0 up
ethtool end0 | grep -E 'Speed|Link detected'
ethtool end1 | grep -E 'Speed|Link detected'
```

网口眼图测试

```bash
# 先拷贝 ./tools/rtwftool-armel 工具到设备中
scp ./tools/rtwftool-armel root@<IP_ADDRESS>:/root/

# 使用命令
sudo ./rtwftool-armel end0
# 注：此工具主要是给 RTL8111H 测试用
```

## USB 测试

```bash
lsusb
# 期望 0424 开头的 Microchip hub(USB5744;具体 PID 以实测为准)

# 4 个 Type-A 逐一插 U 盘
lsblk
# 出现 sda
```

## 音频测试 (ES8311)

```bash
# 声卡确认
cat /proc/asound/cards

# 找 es8311 卡号(N 以实测为准)
aplay -l | grep -i es8311

# 安装工具
sudo apt install mpg123
# 播放(耳机口)
mpg123 -a hw:N,0 ./test.mp3
# 或
aplay -D plughw:N,0 ./test.wav
# 例子
mpg123 -a hw:2,0 ./test.mp3

# 录音回环(耳机麦克风采→耳机放)
arecord -D hw:N,0 -f cd | aplay -D hw:N,0 -f cd
# 例子
arecord -D hw:2,0 -f cd | aplay -D hw:2,0 -f cd

# 耳机插拔检测
cat /sys/kernel/debug/gpio | grep -i hp_DET
```

音频配置（播放没有声音时）
```bash
amixer -c 2 cset name='Headphone'         1   > /dev/null 2>&1
amixer -c 2 cset name='hp switch'         1   > /dev/null 2>&1
amixer -c 2 cset name='DAC SDP MUTE'      0   > /dev/null 2>&1
amixer -c 2 cset name='DAC DSM MUTE'      0   > /dev/null 2>&1
amixer -c 2 cset name='DAC DEM MUTE'      0   > /dev/null 2>&1
amixer -c 2 cset name='DAC INVERT'        0   > /dev/null 2>&1
amixer -c 2 cset name='DAC RAM CLR'       0   > /dev/null 2>&1
amixer -c 2 cset name='DAC RAMP RATE'     0   > /dev/null 2>&1
amixer -c 2 cset name='DAC VOLUME'        120 > /dev/null 2>&1
amixer -c 2 cset name='DAC OFFSET'        0   > /dev/null 2>&1
amixer -c 2 cset name='DAC SDP SRC MUX'   0   > /dev/null 2>&1

# 存住,下次开机免跑
alsactl store
```

音频配置（录音没有声音时）
```bash
amixer -c 2 cset name='ADC SDP MUTE'      0   > /dev/null 2>&1   # 解除 ADC 输出静音(传输层)
amixer -c 2 cset name='ADC RAM CLR'       0   > /dev/null 2>&1   # 停止清零 ADC RAM(数据层)
amixer -c 2 cset name='BCLK INVERT'       0   > /dev/null 2>&1   # I2S 时钟不反相
amixer -c 2 cset name='MCLK INVERT'       0   > /dev/null 2>&1
amixer -c 2 cset name='ALC ENABLE'        0   > /dev/null 2>&1
amixer -c 2 cset name='ALC MAX LEVEL'     0   > /dev/null 2>&1
amixer -c 2 cset name='ALC MIN LEVEL'     0   > /dev/null 2>&1
amixer -c 2 cset name='ALC WIN SIZE'      0   > /dev/null 2>&1
amixer -c 2 cset name='ALC AUTOMUTE GATE THRESHOLD' 0 > /dev/null 2>&1
amixer -c 2 cset name='ALC AUTOMUTE VOLUME'         0 > /dev/null 2>&1
amixer -c 2 cset name='ALC AUTOMUTE WINSIZE'        0 > /dev/null 2>&1
amixer -c 2 cset name='DRC ENABLE'        0   > /dev/null 2>&1
amixer -c 2 cset name='DRC MAX LEVEL'     0   > /dev/null 2>&1
amixer -c 2 cset name='DRC MIN LEVEL'     0   > /dev/null 2>&1
amixer -c 2 cset name='DRC WIN SIZE'      0   > /dev/null 2>&1
amixer -c 2 cset name='ADC OSR'           16  > /dev/null 2>&1
amixer -c 2 cset name='ADC SCALE'         4   > /dev/null 2>&1
amixer -c 2 cset name='ADC RAMP RATE'     0   > /dev/null 2>&1
amixer -c 2 cset name='ADC VOLUME'        191 > /dev/null 2>&1   # 0dB
amixer -c 2 cset name='MIC PGA GAIN'      6   > /dev/null 2>&1   # 18dB
amixer -c 2 cset name='ADC FS MODE'       0   > /dev/null 2>&1
amixer -c 2 cset name='ADC INVERTED'      0   > /dev/null 2>&1
amixer -c 2 cset name='ADC SYNC'          1   > /dev/null 2>&1
amixer -c 2 cset name='DMIC MUX'          0   > /dev/null 2>&1   # 走模拟 AMIC

# 存住,下次开机免跑
alsactl store
```

## HDMI / DP 显示

```bash
# 连接状态(插拔屏看对应输出变 connected)
cat /sys/class/drm/card*-HDMI-A-1/status
cat /sys/class/drm/card*-DP-1/status
```

## CSI 摄像头测试

摄像头信息
```bash
传感器型号：IMX708
摄像头型号：Raspberry Pi Camera Module 3
SKU：114993028
商品链接：https://www.seeedstudio.com/Raspberry-Pi-Camera-3-p-5574.html

传感器型号：IMX219
摄像头型号：Raspberry Pi Camera Module 2
SKU: 113990214
商品链接：https://www.seeedstudio.com/Raspberry-Pi-Camera-Module-V2.html
```

环境依赖
```bash
sudo apt install -y gstreamer1.0-tools gstreamer1.0-plugins-good gstreamer1.0-plugins-base
```

设备树配置
```bash
# 编辑配置文件
vim /boot/armbianEnv.txt
# 注：armbianEnv.txt 里只能有一行 overlays=

# 修改 overlay 为以下内容（四选二组合）
## 左边 - V2 摄像头
overlays=rk3588-cam1-rpi-v2
## 左边 - V3 摄像头
overlays=rk3588-cam1-rpi-v3
## 右边 - V2 摄像头
overlays=rk3588-cam0-rpi-v2
## 右边 - V3 摄像头
overlays=rk3588-cam0-rpi-v3

## 注：不同位置的摄像头可以两两组合，如下所示
overlays=rk3588-cam1-rpi-v3 rk3588-cam0-rpi-v3
```

注：12 月 21 日后的固件默认关闭摄像头，需要手动配置设备树才能使用，并且可以支持两个版本摄像头

扫描摄像头
```bash
# 当模组处于下方时，左边是 CSI1(cam1), 右边 CSI0(cam0)

# cam0 - 右边
## EVT
i2cdetect -r -y 2
## DVT
i2cdetect -r -y 3

# cam1 - 左边
i2cdetect -r -y 7
```

抓取图片
```bash
# cam0 - 右边
gst-launch-1.0 v4l2src device=/dev/video22 num-buffers=1 ! video/x-raw,width=1920,height=1080,format=NV12 ! jpegenc ! filesink location=/tmp/cam0.jpg

# cam1 - 左边
gst-launch-1.0 v4l2src device=/dev/video31 num-buffers=1 ! video/x-raw,width=1920,height=1080,format=NV12 ! jpegenc ! filesink location=/tmp/cam1.jpg
```

## M.2 NVMe 测试 (PCIe3x4)

| 插槽 | 总线 | 说明 |
| ---- | ---- | ---- |
| M.2 KEY-M (PCIE20) | pcie2x1l1 | PCIe2.0 x1(sheet 18);PERST 与 RTL8111H 共用一根线。**已插 476.9G SSD 实测枚举成功(2026-10-20)** |

```bash
lspci | grep -i nvme
# 期望出现 NVMe 控制器
sudo lspci -vvv | grep -i 'lnksta'
# 期望 Speed 8GT/s, Width x4(PCIe3.0 x4,每 lane 8GT/s)

sudo apt install nvme-cli
sudo nvme list
sudo nvme smart-log /dev/nvme0

# 读写快测
dd if=/dev/nvme0n1 of=/tmp/t bs=1M count=512 oflag=direct
dd if=/tmp/t of=/dev/null bs=1M count=512 iflag=direct
```

## Hailo-8 测试 (M.2 Key M)

包路径：`hailo/*.deb`

安装与验证
```bash
# ① 推包
scp ./hailo/hailort*.deb root@<IP_ADDRESS>:/root/

# ② 板上装两个包
dpkg -i /root/hailort*.deb

# ③ 验收：模块已自动加载 + 设备节点 + 服务
lsmod | grep hailo
ls -l /dev/hailo0
systemctl is-active hailort

# ④ 端到端：板卡识别
hailortcli scan
## 预期结果：可以查看到 Device 地址
hailortcli fw-control identify
## 预期结果：可以看到 Hailo-8 M.2 Key M 等信息
```

注：安装末尾 "Please reboot your computer..." 为固定打印，无需理会；
`/dev/hailo0` 若为 root-only，重启后按 udev 规则变 0666。

吞吐量测试
```bash
# ① 拉取模型 yolov8s.hef
wget -c https://hailo-model-zoo.s3.eu-west-2.amazonaws.com/ModelZoo/Compiled/v2.14.0/hailo8/yolov8s.hef

# ② 模型解析（输入 640x640x3 UINT8）
hailortcli parse-hef ./yolov8s.hef

# ③ 满载推理 10 秒
hailortcli run ./yolov8s.hef --time-to-run 10

# ④ 基准测试（HW-only FPS / streaming FPS / 硬件延迟）
hailortcli benchmark ./yolov8s.hef
```

注：实测 yolov8s(640x640)= 210 FPS 左右，HW 延迟 7.35 ms 左右

## M.2 E-key

| 插槽 | 总线 | 说明 |
| ---- | ---- | ---- |
| M.2 KEY-E (WIFI_BT) | pcie2x1l0 + USB2 + UART7 | **RTL8822CE 实测通过**;BT 固定 ttyS7;板载 WIFI_DISABLE(GPIO3_A2)/BT_DISABLE(GPIO1_C4) |

### WiFi 测试 (M.2 E-key)

模块型号：`RTL8822CE`
引脚信息：`GPIO1_C4 = BT_DISABLE_N`

```bash
# 1. 确认设备与驱动绑定(lspci 看到 RTL8822CE,dmesg 有 rtw_8822ce)
lspci | grep -i network
dmesg | grep rtw_8822ce | tail -3

# 2. 网络接口(注意:叫 wlP2p33s0,不是 wlan0 —— systemd 预测命名)
ip -br link | grep wl

# 3. 扫描(能看到 AP 列表 = 射频链路+固件全通)
nmcli device wifi list

# 4. 连接
## 连接开放网络
nmcli device wifi connect "SEEED-Guest"
## 连接加密网络
nmcli device wifi connect "SEEED-OFFICE" password "xxxx"
## 查看连接状态
nmcli device status

# 5. 速率/信号确认(连上后)
iw dev wlP2p33s0 link
```

### 蓝牙测试 (M.2 E-key)

```bash
# 查看 HCI 设备状态
hciconfig -a

# 扫描附近的蓝牙设备
bluetoothctl --timeout 15 -- scan on

# 连接蓝牙设备（以设备 MAC 地址为例）
bluetoothctl -- connect <MAC>
bluetoothctl -- connect D0:67:94:74:3F:CD

# 断开连接
bluetoothctl -- disconnect <MAC>
bluetoothctl -- disconnect D0:67:94:74:3F:CD

# 已配对设备列表
bluetoothctl devices

# 已连接设备的详细信息
bluetoothctl info
bluetoothctl info <MAC>
bluetoothctl info D0:67:94:74:3F:CD
```

### 蓝牙音频测试 (M.2 E-key)

方法一（手动起音频栈，独立于桌面环境）
```bash
# 环境安装(一次性)
sudo apt install pipewire-pulse wireplumber libspa-0.2-bluetooth pulseaudio-utils

export XDG_RUNTIME_DIR=/run/user/0

# ① 停掉 gdm(必须,否则 bluez sink 出不来)
systemctl stop gdm

# ② 清场:关 socket 激活(重启后 preset 会恢复 enabled,每次都要做)
#    → 杀残留进程 → 清 socket 与锁文件
systemctl --user disable --now pipewire.socket pipewire-pulse.socket \
  pipewire.service wireplumber.service pipewire-pulse.service
killall -9 pipewire wireplumber pipewire-pulse 2>/dev/null
rm -f /run/user/0/pulse/native /run/user/0/pipewire-0 /run/user/0/pipewire-0.lock \
      /run/user/0/pipewire-0-manager /run/user/0/pipewire-0-manager.lock

# ③ 手动起三件套
nohup pipewire        >/tmp/pw.log  2>&1 & sleep 2
nohup wireplumber     >/tmp/wp.log  2>&1 & sleep 2
nohup pipewire-pulse  >/tmp/pwp.log 2>&1 & sleep 4

# ④ 连接耳机(首次需先配对,见上一节蓝牙测试)
bluetoothctl -- connect D0:67:94:74:3F:CD

# ⑤ 确认 bluez sink 出现,设为默认输出并拉满音量
pactl list short sinks | grep bluez
SINK=$(pactl list short sinks | grep bluez | cut -f2)
pactl set-default-sink $SINK
pactl set-sink-volume $SINK 100%

# ⑥ 播放(耳机出声)
pw-play /root/test.mp3
```

注: 重启后 gdm 与 socket 激活都会复活，复测从 ① 重新执行整个步骤块。

方法二（复用 gdm 桌面会话的音频栈，无需停服务）
```bash
# ① 保证 gdm 在运行（桌面固件默认已运行）
systemctl is-active gdm || systemctl start gdm

# ② 连接耳机（首次需先配对，见上一节蓝牙测试）
bluetoothctl -- trust D0:67:94:74:3F:CD
bluetoothctl -- connect D0:67:94:74:3F:CD

# ③ 借用 gdm 会话的 pulse socket（gdm-greeter 的 uid 每次启动会变，动态获取）
UID_G=$(ls /run/user/ | grep -v ^0$ | head -1)
PS=unix:/run/user/$UID_G/pulse/native

# ④ 确认 bluez sink 出现，设为默认输出并拉满音量
pactl --server=$PS list short sinks | grep bluez
SINK=$(pactl --server=$PS list short sinks | grep bluez | cut -f2)
pactl --server=$PS set-default-sink $SINK
pactl --server=$PS set-sink-volume $SINK 100%

# ⑤ 播放（耳机出声）
paplay --server=$PS /root/test.mp3
```

## mini-PCIe

| 插槽 | 总线 | 说明 |
| ---- | ---- | ---- |
| mini-PCIe | SPI0_M3 | **spidev 已配置(`/dev/spidev0.0`)**;WM1302(SX1302)测试完成 |

### LoRa 测试 (WM1302, mini-PCIe)

DVT 版本需要手动拉低 `I2C_SWITCH_CTL`，i2c 才会正常识别到 lora 模块
```bash
# 拉低 I2C_SWITCH_CTL 引脚
cd /sys/class/gpio/
echo 125 > ./export
echo out > ./gpio125/direction
echo 0 > ./gpio125/value

# 扫描 lora 设备
i2cdetect -r -y 7
# 预期结果：0x39 有应答
```

模块测试命令
```bash
# 克隆仓库
git clone https://github.com/Lesords/sx1302_hal.git -b feat/recomputer-industrial-rk3588 --depth=3

# 编译
cd sx1302_hal
make

# 测试方法一：单独测试 spi 通讯
cd packet_forwarder/
../libloragw/test_loragw_com -d /dev/spidev0.0

# 测试方法二：启动 packet forwarder 验证完整链路
cd packet_forwarder/
sudo ./lora_pkt_fwd -c global_conf.json.sx1250.US915
# Or
sudo ./lora_pkt_fwd -c global_conf.json.sx1250.EU868
```

注：WM1302 模块有两个版本, US915 和 EU868, 需要根据实际模块选择对应的配置文件

### 4G 模块测试 (EC25, mini-PCIe)

模块信息
```bash
# 查看设备
lsusb | grep -i EC25

# 查看串口节点
ls /dev/ttyUSB*
```

注：识别到 4g 模块 的话 `M2B_PCIe_Reset_1V8` 需要为高电平，引脚编号为 `GPIO104`

模块串口使用命令
```bash
minicom -D /dev/ttyUSB2 -b 115200
# 需要输入 AT 命令来测试
```

AT 指令参考
```bash
纯测试：AT

查询网络信息：AT+QNWINFO

查询(U)SIM 卡的国际移动用户识别码：AT+CIMI
```

配置热插拔的 AT 指令
```bash
AT+QSIMDET=1,0
AT+QSIMSTAT=1
AT+CFUN=1,1

# 预期结果：
## 拔出 SIM 卡
+CPIN: NOT READY

## 插入 SIM 卡
+CPIN: READY
```

DNS 配置操作
```bash
# 打开配置文件
sudo vim /etc/resolv.conf

# 添加以下内容
nameserver 114.114.114.114
```

网络测试
```bash
# enx** 节点获取命令
dmesg | grep -E 'enx.*renamed'

# 测试命令
ping -I <enx**> www.baidu.com
# 例子
ping -I enx52af5d2e88d8 www.baidu.com
```

## 通讯口

注：
- EVT 的开发板中 DI_1 和 DO_2 反了，需要在板子上改线
- DI 和 DO 不共地

### DI

引脚信息
```bash
GPIO1 base -> 32

# EVT
DI_1 - GPIO1_D7_u - 31 -> GPIO63
DI_2 - GPIO1_B7_u - 15 -> GPIO47

# DVT
DI_1 - GPIO1_C1_z - 17 -> GPIO49
DI_2 - GPIO1_C0_z - 16 -> GPIO48
```

控制方法
```bash
# EVT
## DI_1
cd /sys/class/gpio
echo 63 > ./export
echo in > ./gpio63/direction
cat ./gpio63/value

## DI_2
cd /sys/class/gpio
echo 47 > ./export
echo in > ./gpio47/direction
cat ./gpio47/value

# DVT
## DI_1
cd /sys/class/gpio
echo 49 > ./export
echo in > ./gpio49/direction
cat ./gpio49/value

## DI_2
cd /sys/class/gpio
echo 48 > ./export
echo in > ./gpio48/direction
cat ./gpio48/value
```

注：默认为 1，有外部供电时为 0

### DO

引脚信息
```bash
GPIO1 base -> 32

# EVT
DO_1 - GPIO1_D6_u - 30 -> GPIO62
DO_2 - GPIO1_B6_u - 14 -> GPIO46

# DVT
DO_1 - GPIO1_C2_d - 18 -> GPIO50
DO_2 - GPIO1_C3_d - 19 -> GPIO51
```

控制方法
```bash
# EVT
## DO_1
cd /sys/class/gpio
echo 62 > ./export
echo out > ./gpio62/direction
echo 1 > ./gpio62/value

## DO_2
cd /sys/class/gpio
echo 46 > ./export
echo out > ./gpio46/direction
echo 1 > ./gpio46/value

# DVT
## DO_1
cd /sys/class/gpio
echo 50 > ./export
echo out > ./gpio50/direction
echo 1 > ./gpio50/value

## DO_2
cd /sys/class/gpio
echo 51 > ./export
echo out > ./gpio51/direction
echo 1 > ./gpio51/value
```

注：默认不导通，输出为 1 时导通，无法输出高电平

### RS485 / RS232 测试 (CH344L)

```bash
# 查看 ttyACM 设备
ls /dev/ttyACM*
# 期望 ttyACM0~3(开箱即有)

# 查看设备
lsusb | grep -i QinHeng

# 查看内核日志
dmesg | grep cdc_acm | tail -4
```

查看引脚配置状态
```bash
cat /sys/kernel/debug/gpio | grep -i 485
# 参考输出
 gpio-499 (RS485_1_120R_EN     |sysfs               ) out hi
 gpio-500 (RS485_2_120R_EN     )
cat /sys/kernel/debug/gpio | grep -i 5V_ISO
# 参考输出
 gpio-497 (5V_ISO_OUT_CAN_EN   )
 gpio-503 (5V_ISO_OUT_EN       |sysfs               ) out hi
```

手动配置引脚操作
```bash
# 拉高 5V_ISO_OUT_EN
cd /sys/class/gpio
echo 503 > ./export
echo out > ./gpio503/direction
echo 1 > ./gpio503/value

# 拉高 RS485_1_120R_EN
cd /sys/class/gpio
echo 499 > ./export
echo out > ./gpio499/direction
echo 1 > ./gpio499/value

# 拉高 RS485_2_120R_EN, 参考上诉步骤，把 499 改为 500 即可
```
注：`5V_ISO_OUT_EN` 默认拉高的话，无需手动拉高

```bash
# 安装工具
sudo apt install minicom

# RS232
minicom -D /dev/ttyACM0

# RS485-1
minicom -D /dev/ttyACM1

# RS485-2
minicom -D /dev/ttyACM2

# 接收参考命令
stty -F /dev/ttyACM0 115200 raw -echo # 可以无须配置
cat /dev/ttyACM0 &

# 手动发送参考命令
echo "rs232 test" > /dev/ttyACM0
```

注意：
- RS232 和 RS485 都无须配置波特率
- RS232 需要接地，RS485 可以不需要接地

### CAN 测试

芯片型号：`MCP2518FD`

```bash
# 安装工具
sudo apt install can-utils

# PC 端配置并启动 CAN 节点（Linux 主机）
sudo ip link set can0 up type can bitrate 500000

# 设备端启动 can（rk3588）
sudo ip link set can0 type can bitrate 500000 dbitrate 2000000 fd on
sudo ip link set can0 up

# 查看状态
ip -details link show can0
# 期望 state ERROR-ACTIVE

# 测试收发
candump can0
cansend can0 141#9C.00.00.00.00.00.00.00

# 关闭 can 接口
sudo ip link set can0 down

# 查看中断信息
cat /proc/interrupts | grep -i spi
```

回环测试
```bash
# 使能回环
sudo ip link set can0 type can bitrate 500000 dbitrate 2000000 fd on loopback on
sudo ip link set can0 up

# 自发自收
candump can0 -n 1 &
cansend can0 141#9C.00.00.00.00.00.00.11
```
