# WiFi 模块测试文档

## 目录

- [固件信息](#固件信息)
- [一键部署步骤](#一键部署步骤)
- [手动部署步骤](#手动部署步骤)
    - [驱动适配](#驱动适配)
    - [定频相关工具](#定频相关工具)
- [定频测试步骤](#定频测试步骤)
    - [自动化脚本](#自动化脚本)
    - [手动执行命令](#手动执行命令)
- [定频参数介绍](#定频参数介绍)
- [FAQ](#faq)
    - [驱动加载失败之 Invalid parameters](#驱动加载失败之-invalid-parameters)
    - [驱动加载失败之 Invalid module format](#驱动加载失败之-invalid-module-format)
    - [蓝牙定频方法](#蓝牙定频方法)
    - [WiFi 定频 fail 问题](#wifi-定频-fail-问题)
    - [蓝牙定频 fail 问题](#蓝牙定频-fail-问题)
    - [蓝牙定频无数据包问题](#蓝牙定频无数据包问题)

## 固件信息

```bash
# v2.2.1.961
## h4 协议的蓝牙固件
a3e91b3bd74daffb133f5a522391476b  ./wq9201_oem_1_1_0366.bin

## h5 协议的蓝牙固件
b24c25e96e30b1ade844b9393de77543  ./wq9201_oem_1_1_0366.bin

# v2.2.3.94
## h4 协议的蓝牙固件
c12fccf6c377e73801b02b4329d681c0  ./wq9201_oem_1_1_0366.bin

## h5 协议的蓝牙固件
c1cd675e5eb46025eef89862fa8b0f1d  ./wq9201_oem_1_1_0366.bin
```

## 一键部署步骤

```bash
# 拷贝 package/v2.2.3.94.tar.gz 到目标板 /root 目录下
scp ./package/v2.2.3.94-*.tar.gz root@<IP_ADDRESS>:/root

# 解压
tar zxvf ./v2.2.3.94-*.tar.gz

# 进入解压目录
cd v2.2.3.94/
# 执行安装脚本
sudo ./install.sh
```

## 手动部署步骤

### 驱动适配

```bash
# 拷贝驱动到设备中
scp ./driver/wq_wlan.ko root@<IP_ADDRESS>:/lib/modules/6.1.115-vendor-rk35xx
# 注：不同的版本的内核路径可能不同，查看内核路径：echo /lib/modules/$(uname -r)

# 进入目标板
depmod -a

# 拷贝固件
scp ./firmwares/wq9201_* root@<IP_ADDRESS>:/lib/firmware

# 拷贝配置文件
scp ./configs/wq_wlan_settings.ini root@<IP_ADDRESS>:/lib/firmware

# 禁用冲突驱动（否则 wlan 驱动无法加载）
echo "blacklist btsdio" > /etc/modprobe.d/blacklist-aic8800.conf

# 禁用无用驱动（否则可能会导致蓝牙不稳定）
cat > /etc/modprobe.d/aic8800-wireless.conf <<'EOF'
blacklist aic8800_bsp
blacklist aic8800_fdrv
blacklist aic8800_btlpm
blacklist aic8800_bsp_sdio
EOF

# 替换蓝牙启动协议（否则 hci 节点数据有误）
## h5 版本的替换方法（只支持扫描，不支持连接！！！）
sed -i "s/any/3wire/" /usr/bin/aic-bluetooth
## h4 版本的替换方法（新版本，支持连接）
sed -i 's|hciattach[^>]*|btattach -B /dev/ttyS4 -N -P h4 -S 1500000 |g' /usr/bin/aic-bluetooth

## h4 版本手动执行的方法
btattach -B /dev/ttyS4 -N -P h4 -S 1500000 &
```

### 定频相关工具

```bash
# 拷贝定频固件
scp ./firmwares/定频/wq9201_* root@<IP_ADDRESS>:/lib/firmware

# 拷贝工具
scp ./tools/ioctl_app root@<IP_ADDRESS>:/usr/bin

# 默认不加载驱动（新版驱动支持重新加载，所以可以不需要禁用）
echo "blacklist wq_wlan" >> /etc/modprobe.d/blacklist.conf

# 拷贝脚本
scp ./scripts/* root@10.0.0.247:/root
```

## 定频测试步骤

### 自动化脚本

```bash
cd /root

# 以定频模式重新加载驱动
./load_ko.sh
# 注意：默认的启动脚本中参数是 fw_sys=5，用于支持蓝牙定频
# 如果测试 WiFi 定频的话需要避免蓝牙干扰，需要将 fw_sys=5 改为 fw_sys=1

# 进入定频模式
./start.sh
```

注：默认使用 root 账号

### 手动执行命令

测试命令

```bash
# 卸载驱动
rmmod wq_wlan
insmod /lib/modules/$(uname -r)/wq_wlan.ko \
  fw_dtop_sdio=wq9201_fw_dtop_1_1_mp_sdio.bin \
  fw_bt=wq9201_fw_bt_1_1_mp.bin \
  fw_wifi_sdio=wq9201_fw_wifi_1_1_dtest.bin \
  oem_name=wq9201_oem_1_1_0366.bin \
  wifi_phy_name=wq9201_phy_1_1_4366_0102.bin \
  loadfw_only=1 fw_sys=5 force_reset=1

# 进入定频模式
## dtop 切产测
ioctl_app dtop "08 00 00 00 2e 00 00 01"
## WiFi 自校准(上电后仅一次)
ioctl_app wifi "dstart 15 1 0"
## 进 verify 模式
ioctl_app wifi "mp_mode_en 0"
```

注：切换定频参数的指令可以参考 `WQ-command.txt`

## 定频参数介绍

RX sensitivity

```bash
# ANT1
## 清除RX收包数量
ioctl_app wifi "rxratecnt 0 r"

ioctl_app wifi "set_ch 7 0 0 0"
# 第一位表示设置主20MHz信道
#   20MHz是设置实际中心频率信道号
#   40MHz是设置实际中心频率信道号减2
#   80MHz是设置实际中心频率信道号减6
# 第二位表示信道带宽: 0=20M/1=40M/2=80M

# 设置RX使用天线；1代表天线1；2代表天线2
ioctl_app wifi "rx_ant_cfg 1"

# 仪器发对应速率一定数量的包后，通过下面这个命令获取返回信息
ioctl_app wifi "rxratecnt 0 5 11"
# 第一位表示模式: 0=b/g/a; 2=n; 4=ac; 5=ax
# 第二位表示速率: b/g/a/直接写，如1/2/5.5/11/6/9/ 12/18/24/36/48/54; n=0-7; ac=0-9; ax=0-11

# ANT2
ioctl_app wifi "rxratecnt 0 r"
ioctl_app wifi "set_ch 7 0 0 0"

ioctl_app wifi "rx_ant_cfg 2"
ioctl_app wifi "rxratecnt 0 5 11"
```

TX 相关命令解释

```bash
# 每次下载完固件，需先将RF端口接上仪器，再执行此命令进行内部RF自校准
dstart 15 1 0

set_ch 36 0 0 0
# 第一位表示设置主20MHz信道；20MHz是设置实际中心频率信道号；40MHz是设置实际中心频率信道号减2；80MHz是设置实际中心频率信道号减6
# 第二位表示信道带宽: 0=20M/1=40M/2=80M

force_cca 0 1
force_cca 1 1

set_power 0 19
# 这一位表示设定目标功率：19dBm
set_rate 0 6 20 0 0 0 1
# 第一位表示模式:0=b/g/a；2=n；4=ac；5=ax
# 第二位表示速率：b/g/a/直接写，如
# 1 2 5.5 11 6 9 12 18 24 36 48 54；n=0-7；ac=0-9；ax=0-11
# 第三位表示带宽：20/40/80

tx_ant_cfg 0 1 0
# 这一位表示天线，1表示path 1，2表示path 2

ampdu_prot 0
tx_mpdu 0 1000 0x1 3 2 0 0 50 16 2
# 80M包长设1500；20/40M包长设1000
# 11b后两位设1 1;其它都设16 2

cancel
# 停止发包，需要更改ch、power、rate、ant等发包参数时需先停止发包
```

## FAQ

### 驱动加载失败之 Invalid parameters

问题描述

```bash
ERROR: count not insert module /lib/modules/6.1.115-vendor-rk35xx/wq_wlan.ko: Invalid parameters
```

解决方法

```bash
cd /lib/modules/6.1.115-vendor-rk35xx/
objcopy --remove-section=.BTF wq_wlan.ko
```

### 驱动加载失败之 Invalid module format

问题描述
```bash
insmod: ERROR: could not insert module /lib/modules/6.1.172-vendor-rk35xx/wq_wlan.ko: Invalid module format
```

解决方法
```bash
rm /lib/modules/$(uname -r)/wq_wlan.ko
```

### 蓝牙定频方法

```bash
需要使用安装相应的厂测上位机软件（只有 windows 版本）

上位机需要配置以下几个路径：
app: /usr/bin/ioctl_app

ko:  /lib/modules/6.1.115-vendor-rk35xx/wq_wlan.ko
# 或者
     /lib/modules/6.1.115-vendor-seeed-rk3576/updates/dkms/wq_wlan.ko

PhyCfg: /lib/firmware/wq9201_phy_1_1_4366_0102.bin

FwDtop: /lib/firmware/wq9201_fw_dtop_1_1_mp_sdio.bin
FwWiFi: /lib/firmware/wq9201_fw_wifi_1_1_dtest.bin
FwBt:   /lib/firmware/wq9201_fw_bt_1_1_mp.bin

定频模式需要先在设备中使用 load_ko.sh 脚本加载驱动。
然后断开串口连接，在上位机软件中选择对应的串口开始初始化即可
```

### WiFi 定频 fail 问题

问题描述
```bash
CE 认证自适应测试不合格，软件里面的灵敏度拉到 -75 了还是打不断
```

解决方法
```bash
把 fw_sys=5 为 fw_sys=1，重新加载驱动即可

# 修改方法一：
将 wq_wlan_settings.ini 配置文件中的 fw_sys=5 改为 fw_sys=1

# 修改方法二：
在 load_ko.sh 脚本中将 insmod 命令中的 fw_sys=5 改为 fw_sys=1

原因：避免蓝牙干扰
```

### 蓝牙定频 fail 问题

问题描述
```bash
蓝牙定频 fail
fail 的点是：BT EDR 3DH1 DTM PRBS9 LVL3 CH78 BZ
现象是：下降沿底部不光滑，有杂波
```

解决方法
```bash
需要把蓝牙固件升级到供应商提供的最新版本(供应商自己的板子用这个固件是可以 pass 的)
```

新旧固件对比
```bash
# 旧固件信息
> md5sum ./wq9201_fw_bt_1_1_mp.bin
d24119510184473fbe7a2c1230ae3f22  ./wq9201_fw_bt_1_1_mp.bin

# 新固件信息
> md5sum ./wq9201_fw_bt_1_1_mp.bin
686524cebada29afc7aee2359ced31bf  ./wq9201_fw_bt_1_1_mp.bin
```

### 蓝牙定频无数据包问题

问题描述
```bash
2026 年 12 月 2 日，microduck 发现以下问题：
BT test FCC 跳频时会出现无数据包
```

解决方法
```bash
替换新固件（2026 年 12 月 2 日）
```

新旧固件对比
```bash
# 旧固件信息
> md5sum ./wq9201_fw_bt_1_1_mp.bin
686524cebada29afc7aee2359ced31bf  ./wq9201_fw_bt_1_1_mp.bin

# 新固件信息
> md5sum ./wq9201_fw_bt_1_1_mp.bin
8f035b0f701eaa759dcd465f0964b16b  ./wq9201_fw_bt_1_1_mp.bin
```

附带问题
```bash
# 问题描述
蓝牙定频波形不对，驻留时间有问题，不符合规范

# 解决方法
让实验室工程师手动执行扫描，不能直接用实验室的自动测试程序出结果

已知现象：和实验室常见的蓝牙调频不太相同
```
